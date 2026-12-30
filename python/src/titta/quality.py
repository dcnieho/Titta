"""Quality of the data that are recorded during validation."""
import numpy as np

from .eyes import eye_mask, get_eyes_to_use, nanmean
from .struct import Struct, Table, get


def get_cal_val_points(stage, count=None, margin_x=None, margin_y=None):
    """Standard positions for ``'calibration'`` or ``'validation'``, as points by (x, y).

    Positions are fractions of the screen. The margin is the distance from the
    edge, and applies to both axes if ``margin_y`` is not given.
    """
    if stage not in ('calibration', 'validation'):
        raise ValueError("Specify 'calibration' or 'validation'.")
    if count is None:
        count = 5 if stage == 'calibration' else 4
    x = margin_x if margin_x is not None else 0.1 if stage == 'calibration' else 0.2
    y = margin_y if margin_y is not None else x
    if not (0 <= x < 0.5 and 0 <= y < 0.5):
        raise ValueError('Margins must be at least 0 and less than 0.5.')
    layouts = {
        0: np.empty((0, 2)),
        1: [(.5, .5)],
        3: [(x, y), (.5, .5), (1 - x, 1 - y)],
        4: [(.5, y), (x, .5), (1 - x, .5), (.5, 1 - y)],
        5: [(x, y), (x, 1 - y), (.5, .5), (1 - x, y), (1 - x, 1 - y)],
    }
    if count in layouts:
        return np.array(layouts[count], np.float64)
    if count not in (9, 13):
        raise ValueError('Supported point counts are 0, 1, 3, 4, 5, 9 and 13.')
    points = np.array([(px, py) for py in (y, .5, 1 - y) for px in (x, .5, 1 - x)])
    if count == 13:
        points = np.vstack([points, (points[[0, 2, 6, 8]] + .5) / 2])
        points = points[np.lexsort((points[:, 0], points[:, 1]))]
    return points


def adcs_to_ucs(display_area, pos):
    """Convert positions on the display area (samples by 2) to user coordinates in mm (samples by 3)."""
    corner = {k: np.asarray(display_area[k], np.float64).reshape(3) for k in ('top_left', 'top_right', 'bottom_right')}
    pos = np.atleast_2d(pos)
    return corner['top_left'] + pos[:, :1] * (corner['top_right'] - corner['top_left']) \
        + pos[:, 1:2] * (corner['bottom_right'] - corner['top_right'])


def get_offset_from_point(display_area, eye_data, point):
    """Angle in degrees between gaze and a point, its direction on the screen, and which samples are invalid."""
    invalid = ~(np.atleast_1d(eye_data.gaze_origin.valid).astype(bool) & np.atleast_1d(eye_data.gaze_point.valid).astype(bool))
    origin, on_screen, gaze = (np.array(a, np.float64) for a in (
        eye_data.gaze_origin.in_user_coords, eye_data.gaze_point.on_display_area, eye_data.gaze_point.in_user_coords))
    for a in (origin, on_screen, gaze):
        a[invalid] = np.nan     # the SDK does not guarantee this
    point = np.asarray(point, np.float64).reshape(2)
    offset = (on_screen - point) * [display_area.width, display_area.height]
    direction = np.arctan2(offset[:, 1], offset[:, 0])
    a = adcs_to_ucs(display_area, point) - origin
    b = gaze - origin
    angle = np.degrees(np.arctan2(np.linalg.norm(np.cross(a, b), axis=1), (a * b).sum(axis=1)))
    return angle, direction, invalid


def validation_quality(offsets, invalid, timestamps, expected, freq):
    """Accuracy, precision and data loss from angular offsets (samples by 2)."""
    offsets = np.array(offsets, np.float64).reshape(-1, 2)
    invalid = np.asarray(invalid, bool) | ~np.isfinite(offsets).all(axis=1)
    offsets[invalid] = np.nan
    acc = nanmean(offsets, 0)
    delta = np.diff(offsets, axis=0)
    # Leave out pairs whose order is wrong, or between which samples are missing
    gaps = np.diff(np.asarray(timestamps, np.int64))
    delta[(gaps <= 0) | (gaps > 1.5e6 / freq)] = np.nan
    rms = np.sqrt(nanmean(delta ** 2, 0))
    n = np.count_nonzero(~invalid)
    std = np.sqrt(nanmean((offsets - acc) ** 2, 0) * (n / (n - 1) if n > 1 else 1))
    return Struct({
        'offs': offsets.T,      # as in MATLAB, horizontal and vertical by samples
        'acc2D': acc, 'acc1D': float(np.hypot(*acc)),
        'RMS2D': rms, 'RMS1D': float(np.hypot(*rms)),
        'STD2D': std, 'STD1D': float(np.hypot(*std)),
        'dataLoss': 100 * (1 - min(1, n / expected)),
    })


def get_data_quality(display_area, eye_data, point, timestamps, expected, freq):
    """Quality of the gaze of one eye on one validation point."""
    timestamps = np.atleast_1d(timestamps)
    if not timestamps.size:
        return validation_quality(np.empty((0, 2)), [], [], expected, freq)
    angle, direction, invalid = get_offset_from_point(display_area, eye_data, point)
    return validation_quality(angle[:, None] * np.column_stack([np.cos(direction), np.sin(direction)]),
                              invalid, timestamps, expected, freq)


def effective_frequency(settings, model=None):
    """Expected gaze sampling rate in Hz, or None if the settings omit the frequency.

    Use this rate to calculate expected sample counts and the interval between samples.
    The optional ``model`` overrides ``settings.tracker``. If neither identifies the tracker,
    the function returns ``settings.freq`` unchanged.

    The SDK reports 40 Hz for the ``X2-30_Compact``, which delivers 30 samples per second.
    For this model, the function converts 40 Hz to 30 Hz. Otherwise, a complete one-second
    validation with 30 valid samples would appear to have lost 25% of its data.
    All other model and frequency combinations retain the configured rate.

    Keep using ``settings.freq`` to configure the tracker. For saved recordings, use
    :func:`titta.analysis.get_frequency`.
    """
    freq = get(settings, 'freq')
    if model is None:
        model = get(settings, 'tracker')
    if freq == 40 and model == 'X2-30_Compact':
        return 30.
    return None if freq is None else float(freq)


def process_validation(tracker, val, duration):
    """Add quality measures to a validation, for the requested eyes that are calibrated."""
    eyes = eye_mask(tracker.calibration_eye) & get_eyes_to_use(tracker)
    val.calibrated_eyes = tracker.calibrated_eyes
    val.validated_eyes = eyes
    if not get(val, 'gaze_data') or not eyes.any():
        return val
    freq = effective_frequency(tracker.settings)
    expected = max(1, round_half_up(duration * freq))
    names = [e for e, use in zip(('left', 'right'), eyes) if use]
    targets = np.atleast_2d(val.point_pos)[:, 3:5]
    val.quality = [Struct({e: get_data_quality(tracker.geom.display_area, gaze[e], target, gaze.system_time_stamp, expected, freq)
                           for e in names}) for gaze, target in zip(val.gaze_data, targets)]
    val['acc2D'] = np.column_stack([nanmean([q[e].acc_2d for q in val.quality], 0) for e in names])
    for name in ('acc1D', 'RMS1D', 'STD1D', 'dataLoss'):
        val[name] = np.array([nanmean([q[e][name] for q in val.quality], 0) for e in names])
    return val


def validation_window(buffer, start_time, duration, freq, check_ready=True):
    """Gaze during the last ``duration`` s from ``start_time``, or None if it has not all arrived."""
    count = max(1, round_half_up(duration * freq))
    end_time = start_time + round_half_up(duration * 1e6)
    # Allow for delays of two samples, at least 10 ms. The window itself never becomes longer.
    if check_ready and buffer.system_timestamp < end_time + round_half_up(max(10000, 2e6 / freq)):
        latest = buffer.peek_n('gaze', 1)
        if not len(latest.system_time_stamp) or latest.system_time_stamp[-1] < end_time:
            return None
    gaze = buffer.peek_time_range('gaze', start_time - round_half_up(5e5 / freq), end_time)
    return last_samples(gaze, count) if len(gaze.system_time_stamp) > count else gaze


def last_samples(data, count):
    """The last samples of all columns of a stream."""
    return Struct({k: last_samples(data[k], count) if isinstance(data[k], Struct) else data[k][-count:] for k in data})


def number(x, spec):
    """Format a number. NaN and Inf are written as in MATLAB."""
    return format(float(x), spec).replace('nan', 'NaN').replace('inf', 'Inf')


def round_half_up(x):
    """Round as MATLAB does, halves away from zero."""
    return int(np.floor(abs(x) + 0.5)) * (1 if x >= 0 else -1)


def latest_validation(attempt, which_cal=None):
    """Number and data of the last usable validation, or (None, None).

    Numbers start at 1. Supply ``which_cal`` for advanced calibration.
    """
    vals = get(attempt, 'val', [])
    for k in range(len(vals), 0, -1):
        episode = vals[k - 1]
        if not episode or get(episode, 'was_cancelled', False):
            continue
        discarded = get(episode, 'was_discarded', False)
        if which_cal is None:
            if discarded or episode.status != 1:
                continue
            return k, episode
        if episode.which_cal != which_cal:
            continue
        # Discarding can remove the last point. An older validation is then obsolete.
        points = get(episode, 'all_points')
        return (None, None) if discarded or not points else (k, points)
    return None, None


def get_validation_quality_message(calibration, selected_cal=None):
    """Text with the quality of a validation, for each point and eye. Titta also stores this as a message.

    ``calibration`` is what a calibration returned, one of its attempts, or a validation. For
    an attempt, ``selected_cal`` is its number, or a pair of numbers if it is from an
    advanced calibration.
    """
    if 'quality' in calibration:
        val, text = calibration, 'Data Quality (computed from validation)'
    else:
        if 'attempt' in calibration:
            selected = np.atleast_1d(calibration.selected_cal if selected_cal is None else selected_cal)
            if not selected.size or not np.isfinite(selected[0]) or selected[0] < 1:
                return 'CALIBRATION: no calibration selected'
            advanced, attempt = calibration.type == 'advanced', calibration.attempt[int(selected[0]) - 1]
        elif selected_cal is None:
            raise ValueError('Also provide the number of this attempt.')
        else:
            selected, attempt = np.atleast_1d(selected_cal), calibration
            advanced = selected.size > 1
        k, val = latest_validation(attempt, selected[1] if advanced else None)
        if val is None and not advanced:
            return 'CALIBRATION: validation not available'
        text = f'{int(selected[0])} Data Quality'
        if val is not None and (advanced or 'quality' in val):
            text += f' (computed from validation {k})'
    if val is None or 'quality' not in val:
        return f'CALIBRATION {text}: validation not available'
    deg = '\N{DEGREE SIGN}'
    lines = [f'CALIBRATION {text}:', f'point\tacc ({deg})\taccX ({deg})\taccY ({deg})\tSTD ({deg})\tRMS ({deg})\tdata loss (%)']

    def row(name, *values, loss):
        return '\t'.join([name, *(number(x, '.4f') for x in values), number(loss, '.1f')])
    acc = np.asarray(val.acc_2d, np.float64).reshape(2, -1)
    for e, eye in enumerate(val.quality[0]):
        lines.append(f'{eye} eye:')
        for k, (point, quality) in enumerate(zip(np.atleast_2d(val.point_pos), val.quality), 1):
            q = quality[eye]
            x, y = np.ravel(q.acc_2d)
            lines.append(row(f"{k} @ ({number(point[1], '.0f')},{number(point[2], '.0f')})", q.acc_1d, x, y, q.std_1d, q.rms_1d, loss=q.data_loss))
        mean = [np.atleast_1d(val[name])[e] for name in ('acc_1d', 'std_1d', 'rms_1d', 'data_loss')]
        lines.append(row('   average   ', mean[0], *acc[:, e], *mean[1:3], loss=mean[3]))
    return '\n'.join(lines)


SUMMARY_COLUMNS = {
    'session': np.int64, 'type': str, 'attempt': np.int64, 'calibration': np.int64, 'validation': np.int64,
    'selected': bool, 'skipped': bool, 'discarded': bool, 'requested_eye': str, 'calibrated_eyes': str, 'eye': str,
    'timestamp': str, 'points': float, 'accuracy': float, 'offset_x': float, 'offset_y': float,
    'rms': float, 'std': float, 'data_loss': float}


def get_validation_summary(history):
    """Table with one row per eye and completed validation, in the order of recording.

    ``history`` is what a calibration returns, or ``session.calibration``.
    """
    if history is None:
        history = []
    if isinstance(history, (Struct, dict)):
        history = [history]
    rows = []
    for s, session in enumerate(history, 1):
        if not session or not get(session, 'attempt'):
            continue
        advanced = session.type == 'advanced'
        skipped = bool(get(session, 'was_skipped', False))
        sel = np.atleast_1d(get(session, 'selected_cal', []))
        for i, attempt in enumerate(session.attempt, 1):
            selected = None
            if sel.size and sel[0] == i:
                if not advanced:
                    selected = latest_validation(attempt)[0]
                elif sel.size > 1:
                    selected = latest_validation(attempt, sel[1])[0]
            for j, episode in enumerate(get(attempt, 'val', []), 1):
                if not episode or get(episode, 'was_cancelled', False):
                    continue
                if advanced:
                    cal, v = episode.which_cal, get(episode, 'all_points')
                else:
                    cal, v = 1, episode if episode.status == 1 else None
                if v is None or not all(k in v for k in ('acc_1d', 'rms_1d', 'std_1d', 'data_loss')):
                    continue
                eyes = v.validated_eyes if 'validated_eyes' in v else eye_mask(attempt.eye)
                calibrated = 'unknown'
                if get(v, 'calibrated_eyes') is not None:
                    left, right = np.asarray(v.calibrated_eyes, bool).reshape(2)
                    calibrated = ('none', 'left', 'right', 'both')[left + 2 * right]
                values = [np.atleast_1d(v[k]) for k in ('acc_1d', 'rms_1d', 'std_1d', 'data_loss')]
                names = [e for e, use in zip(('left', 'right'), np.asarray(eyes, bool).reshape(2)) if use]
                offset = np.asarray(v.acc_2d, float).reshape(2, -1) if 'acc_2d' in v else np.full((2, 2), np.nan)
                points = len(np.atleast_2d(v.point_pos)) if 'point_pos' in v else np.nan
                for e, eye in enumerate(names):
                    acc, rms, std, loss = (x[e] for x in values)
                    rows.append((s, session.type, i, cal, j, selected == j, skipped,
                                 bool(get(episode, 'was_discarded', False)), attempt.eye, calibrated, eye,
                                 get(episode, 'timestamp', ''), points, acc, *offset[:, e], rms, std, loss))
    columns = list(zip(*rows)) or [()] * len(SUMMARY_COLUMNS)
    return Table({name: list(c) if kind is str else np.array(c, kind)
                  for (name, kind), c in zip(SUMMARY_COLUMNS.items(), columns)})
