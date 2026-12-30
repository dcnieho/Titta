"""Validation results of a recording."""
import numpy as np

from ..eyes import eye_mask, nanmean
from ..quality import get_validation_summary, latest_validation
from ..struct import get

_METRICS = ('accuracy', 'rms', 'std', 'data_loss')


def recording_metrics(history):
    """Accuracy, precision (rms and std), all in degrees, and data loss (%) of a recording.

    ``history`` is ``session.calibration``. The numbers of each eye come from the last calibration with
    a usable validation for that eye. Eyes can so be calibrated one after the other, and calibrations that were
    aborted do not count. Returns a dict with names such as ``accuracy_left``. What is not known is NaN.
    """
    out = {f'{name}_{eye}': np.nan for name in _METRICS for eye in ('left', 'right')}
    for calibration in history or []:
        summary = get_validation_summary(calibration)
        found = {eye: k for k, (eye, selected) in enumerate(zip(summary.eye, summary.selected)) if selected
                 and not all(np.isnan(summary[name][k]) for name in _METRICS)}
        if not found:
            continue
        calibrated = get(calibration, 'calibrated_eyes')
        for e, eye in enumerate(('left', 'right')):
            if eye in found:
                out |= {f'{name}_{eye}': float(summary[name][found[eye]]) for name in _METRICS}
            elif calibrated is not None and not np.ravel(calibrated)[e]:
                # This calibration replaced the one that this eye had
                out |= {f'{name}_{eye}': np.nan for name in _METRICS}
    return out


def saved_validations(calibration, selected_only=True):
    """Yield (attempt, validation, eye, data) for the validations of a calibration whose gaze data were saved.

    ``calibration`` is one element of ``session.calibration``. Attempts and validations are counted from 1. With
    ``selected_only``, there is only the last usable validation of the calibration that was selected.
    """
    if not calibration or not get(calibration, 'attempt'):
        return
    advanced = calibration.type == 'advanced'
    selected = np.atleast_1d(get(calibration, 'selected_cal', []))
    for i, attempt in enumerate(calibration.attempt, 1):
        if selected_only:
            if not selected.size or selected[0] != i or advanced and selected.size < 2:
                continue
            j, val = latest_validation(attempt, selected[1] if advanced else None)
            found = [(j, val)]
        else:
            found = [(j, _usable(val, advanced)) for j, val in enumerate(get(attempt, 'val', []), 1)]
        for j, val in found:
            if val is not None and get(val, 'gaze_data'):
                yield i, j, attempt.eye, val


def saved_calibrations(calibration, selected_only=True):
    """Yield (attempt, calibration, eye, result) for the calibrations of which the eye tracker returned the samples.

    ``calibration`` is one element of ``session.calibration``. Attempts and calibrations are counted from 1, and an attempt of
    the standard procedure has one calibration. With ``selected_only``, there is only the one that was selected.
    """
    if not calibration or not get(calibration, 'attempt'):
        return
    advanced = calibration.type == 'advanced'
    selected = np.atleast_1d(get(calibration, 'selected_cal', []))
    for i, attempt in enumerate(calibration.attempt, 1):
        if selected_only and (not selected.size or selected[0] != i):
            continue
        cals = get(attempt, 'cal')
        for j, cal in enumerate(cals or [] if advanced else [cals], 1):
            if advanced and selected_only and (selected.size < 2 or selected[1] != j):
                continue
            result = get(cal, 'compute_result' if advanced else 'result') if cal else None
            if result is not None and get(result, 'points'):
                yield i, j, attempt.eye, result


def _usable(val, advanced):
    if not val or get(val, 'was_cancelled', False) or get(val, 'was_discarded', False):
        return None
    return get(val, 'all_points') if advanced else val if val.status == 1 else None


def plot_validation(validation, eye='both', title='', axes=None):
    """Draw the gaze samples of a validation, and lines from each point to the mean gaze position.

    Positions are fractions of the screen. Returns the matplotlib axes.
    """
    points = np.atleast_2d(validation.point_pos)[:, 3:5]
    data = validation.gaze_data if isinstance(validation.gaze_data, list) else [validation.gaze_data]
    eyes = np.ravel(validation.validated_eyes).astype(bool) if 'validated_eyes' in validation else eye_mask(eye)
    lines, samples = [title], {}
    names = [name for name, use in zip(('left', 'right'), eyes) if use]
    for k, name in enumerate(names):
        if 'acc_1d' in validation:
            acc, rms, std, loss = (np.atleast_1d(validation[field])[k] for field in ('acc_1d', 'rms_1d', 'std_1d', 'data_loss'))
            lines.append(f'{name}: accuracy {acc:.2f}°, RMS {rms:.2f}°, SD {std:.2f}°, data loss {loss:.1f}%')
        positions = [gaze[name].gaze_point for gaze in data]
        samples[name] = [position.on_display_area[np.asarray(position.valid, bool)] for position in positions]
    return _plot_points(points, samples, lines, axes)


def plot_calibration(result, eye='both', title='', axes=None):
    """Draw the gaze samples that the eye tracker used for a calibration, and lines from each point to their mean position.

    ``result`` comes from :func:`saved_calibrations`. Positions are fractions of the screen. Returns the matplotlib axes.
    """
    data = result.points if isinstance(result.points, list) else [result.points]
    points = np.array([np.ravel(point.position) for point in data])
    samples = {name: [np.reshape(point.samples[name].position, (-1, 2))[np.array(point.samples[name].validity) == 'validAndUsed']
                      if get(point.samples[name], 'position') is not None else np.empty((0, 2)) for point in data]
               for name, use in zip(('left', 'right'), eye_mask(eye)) if use}
    return _plot_points(points, samples, [title, *samples], axes)


def _plot_points(points, samples, lines, axes):
    if axes is None:
        from matplotlib import pyplot as plt
        axes = plt.figure(figsize=(11, 7)).add_subplot()
    for name, positions in samples.items():
        color = 'tab:red' if name == 'left' else 'tab:blue'
        for point, xy in zip(points, positions):
            xy = xy[np.isfinite(xy).all(axis=1)]
            if len(xy):
                axes.plot(*xy.T, '.', color=color, markersize=4, label=f'{name} eye')
                axes.plot(*np.array([point, nanmean(xy, 0)]).T, '-', color=color, linewidth=2)
    axes.plot(*points.T, 'o', markerfacecolor='none', markeredgecolor='black', markeredgewidth=1.5)
    axes.set(xlim=(0, 1), ylim=(1, 0), xlabel='horizontal position (fraction of the screen)',
             ylabel='vertical position (fraction of the screen)', title='\n'.join(lines))
    handles = dict(zip(*axes.get_legend_handles_labels()[::-1]))
    if handles:
        axes.legend(handles.values(), handles.keys(), loc='upper right')
    return axes
