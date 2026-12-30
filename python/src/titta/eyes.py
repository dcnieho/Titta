"""Which eyes to use, and gaze positions on the screen."""
import numpy as np

from .struct import Struct, get, has_value

_MASKS = {'both': (True, True), 'left': (True, False), 'right': (False, True)}


def eye_mask(eye):
    """Boolean array (left, right) for ``'both'``, ``'left'`` or ``'right'``."""
    if eye not in _MASKS:
        raise ValueError(f"Unknown calibration eye: {eye!r}. Expected 'both', 'left' or 'right'.")
    return np.array(_MASKS[eye])


def get_eyes_to_use(source, timestamps=None):
    """The eyes that are calibrated, which are those to use for processing gaze.

    ``source`` is a tracker, a session, a mask or ``'both'``, ``'left'`` or
    ``'right'``. Returns a boolean array (left, right). With ``timestamps`` in
    system time, it returns an array of samples by 2, as the eyes can change
    during a session. If it is not known whether the eyes are calibrated, both
    can be used.
    """
    current, history = _state(source, timestamps is not None)
    if timestamps is not None:
        timestamps = np.atleast_1d(timestamps)
        changes, masks = _merge(history)
        if changes.size:
            masks[~masks.any(axis=1)] = True
            index = np.zeros(timestamps.size, int)
            for k in range(1, changes.size):
                index[timestamps >= changes[k]] = k
            return masks[index]
    if current is None:
        current = _recorded_eyes(history, source)
    if current is None or not np.any(current):
        current = eye_mask('both')
    current = np.array(current, bool).reshape(2)
    return current if timestamps is None else np.tile(current, (timestamps.size, 1))


def get_eye_changes(source):
    """System timestamps at which the calibrated eyes changed. The first one is the initial state."""
    return _merge(_state(source, True)[1])[0]


def _state(source, need_history):
    """The current eyes if the source states them, and the calibration history."""
    if isinstance(source, str):
        return eye_mask(source), []
    if isinstance(source, (Struct, dict)):
        history = get(source, 'calibration', [])
        return None, [history] if isinstance(history, (Struct, dict)) else list(history)
    if hasattr(source, 'calibrated_eyes'):
        history = list(source.calibrate_history) if need_history else []
        if need_history and has_value(source, 'eye_history'):
            history.append(Struct(eye_history=source.eye_history))
        return source.calibrated_eyes, history
    mask = np.asarray(source)
    if mask.dtype != bool or mask.size != 2:
        raise TypeError('Expected a tracker, a session, the name of an eye or a mask of two booleans.')
    return mask, []


def _merge(history):
    changes, masks = [], []
    for entry in history:
        h = get(entry, 'eye_history')
        if h is not None:
            t = np.atleast_1d(h.system_time_stamp)
            changes.extend(t.tolist())
            masks.extend(np.asarray(h.calibrated_eyes, bool).reshape(2, t.size).T)
        elif 'calibrated_eyes' in entry and 'system_time_stamp' in entry:
            changes.append(int(entry['system_time_stamp']))
            masks.append(np.asarray(entry['calibrated_eyes'], bool).reshape(2))
    changes = np.array(changes, np.int64)
    masks = np.array(masks, bool).reshape(-1, 2)
    if changes.size:
        # Repeated calls start with the preceding state. At equal timestamps
        # the last result counts. A change applies from its exact time.
        keep = np.append(np.diff(changes) != 0, True)
        changes, masks = changes[keep], masks[keep]
        keep = np.insert(np.any(masks[1:] != masks[:-1], axis=1), 0, True)
        changes, masks = changes[keep], masks[keep]
    return changes, masks


def _recorded_eyes(history, source):
    """Eyes of a recording without a history of the calibrated eyes.

    The calibration that was selected can tell them. Consecutive calibrations
    of one eye each do not prove that both eyes were calibrated.
    """
    for entry in reversed(history):
        if 'calibrated_eyes' in entry:
            return entry['calibrated_eyes']
        selected = np.atleast_1d(get(entry, 'selected_cal', []))
        if not selected.size or not np.isfinite(selected[0]) or selected[0] < 1 or 'attempt' not in entry:
            continue
        attempt = entry['attempt'][int(selected[0]) - 1]
        cal = get(attempt, 'cal')
        if cal is None:
            break
        if isinstance(cal, list):
            if selected.size < 2 or not selected[1] > 0:
                break
            cal = cal[int(selected[1]) - 1]
        eyes = snapshot_eyes(cal)
        if eyes is not None:
            return eyes
        break
    settings = get(source, 'settings', source)
    eye = get(settings, 'calibrate_eye')
    return None if eye is None else eye_mask(eye)


def snapshot_eyes(cal):
    """The eyes for which a saved calibration applies, or None if it does not tell."""
    if has_value(cal, 'calibrated_eyes'):
        return np.array(cal['calibrated_eyes'], bool).reshape(2)
    for name in ('result', 'compute_result'):
        if has_value(cal, name):
            cal = cal[name]
            break
    status = get(cal, 'status')
    if not isinstance(status, str):
        return None
    return {'success': eye_mask('both'), 'successlefteye': eye_mask('left'),
            'successrighteye': eye_mask('right')}.get(status.lower())


def gaze_pixels(gaze, resolution, eyes=None, method='samples', min_fraction=0):
    """Gaze position in pixels, with (0,0) at the top left of the screen.

    ``eyes`` is a mask for all samples or one per sample, a tracker or a
    session. ``method`` is ``'samples'`` for one position per sample, ``'mean'``
    for the mean of all samples, or ``'latest'`` for the last usable sample. An
    eye with a smaller fraction of valid samples than ``min_fraction`` is not used.

    Returns the average of both eyes, the left eye and the right eye. If only
    one eye is usable, the average is the position of that eye.
    """
    if method not in ('samples', 'mean', 'latest'):
        raise ValueError(f"Unknown method {method!r}. Expected 'samples', 'mean' or 'latest'.")
    if gaze is None or not len(gaze) or not len(gaze.system_time_stamp):
        nothing = np.full((0, 2) if method == 'samples' else 2, np.nan)
        return nothing, nothing.copy(), nothing.copy()
    if eyes is None:
        eyes = eye_mask('both')
    elif not isinstance(eyes, (np.ndarray, list, tuple)):
        eyes = get_eyes_to_use(eyes, gaze.system_time_stamp)
    eyes = np.asarray(eyes, bool)
    pos = np.stack([gaze[e].gaze_point.on_display_area for e in ('left', 'right')]).astype(np.float64)
    valid = np.column_stack([gaze[e].gaze_point.valid for e in ('left', 'right')]).astype(bool)
    valid = valid & np.isfinite(pos).all(axis=2).T & eyes
    if min_fraction > 0:
        # Per eye, so that an unreliable eye does not disqualify the other one
        expected = len(valid) if eyes.ndim == 1 else eyes.sum(axis=0)
        valid[:, valid.sum(axis=0) < min_fraction * expected] = False
    pos[~valid.T] = np.nan
    if method == 'mean':
        pos = np.array([nanmean(p, 0) for p in pos])
    elif method == 'latest':
        # The same sample for both eyes, so that two moments in a movement are not mixed
        usable = np.flatnonzero(valid.any(axis=1))
        pos = pos[:, usable[-1] if usable.size else -1]
    left, right = pos * np.asarray(resolution, np.float64)
    both = np.where(np.isnan(right[..., :1]), left, np.where(np.isnan(left[..., :1]), right, (left + right) / 2))
    return both, left, right


def get_gaze_duration_in_area(tracker, start_time, end_time, resolution, corners, only_last_episode=False, state=None):
    """For how long a participant looked at an area of the screen, while recording gaze. For example to end a trial then.

    ``start_time`` and ``end_time`` are in microseconds on the system clock, such as from :func:`titta.time.to_system_time`.
    None for ``end_time`` is now. ``resolution`` is that of the screen, and ``corners`` are those of the area, as pairs (x, y)
    in pixels from the top left. An episode ends when gaze leaves the area, when samples are missing for more than 2.5
    sample intervals, or when other eyes were calibrated.

    Returns the duration in seconds of all episodes together, or with ``only_last_episode`` that of the last one, whether gaze
    is in the area now, and a state. Provide this state the next time, to continue where this call ended. Do so only
    for the same area and start time::

        state = None
        while True:
            duration, is_inside, state = get_gaze_duration_in_area(tracker, start, None, win.size, corners, True, state)
            if is_inside and duration > .35:
                break
    """
    if state is None:
        state = Struct(cursor=int(start_time), last=0, inside=False, total=0, episode=0, max_gap=max(1, 2.5e6 / tracker.frequency))
    else:
        state = Struct(state)
    if end_time is None:
        from .time import now
        end_time = now()
    gaze = tracker.buffer.peek_time_range('gaze', state.cursor, int(end_time))
    if gaze is not None and len(gaze.system_time_stamp):
        times = gaze.system_time_stamp.tolist()
        changes = get_eye_changes(tracker)
        position = gaze_pixels(gaze, resolution, get_eyes_to_use(tracker, gaze.system_time_stamp))[0]
        for t, inside in zip(times, in_polygon(position, corners).tolist()):
            if t < state.cursor:
                continue
            if ((changes > state.last) & (changes <= t)).any():
                state.inside, state.episode = False, 0
            if inside:
                # Only the time between samples that are both in the area counts
                if state.inside and t - state.last <= state.max_gap:
                    state.total += t - state.last
                    state.episode += t - state.last
                else:
                    state.episode = 0
            state.inside, state.last, state.cursor = inside, t, t + 1
    # The last position still counts for 50 ms, as the newest samples take some time to arrive
    is_inside = state.inside and int(end_time) - state.last <= max(50000, state.max_gap)
    return (state.episode if only_last_episode else state.total) / 1e6, is_inside, state


def in_polygon(points, corners):
    """Which points (n by 2) are in a polygon or on its edge."""
    points, corners = np.asarray(points, float).reshape(-1, 2), np.asarray(corners, float)
    if corners.ndim != 2 or corners.shape[1] != 2 or len(corners) < 3:
        raise ValueError('The corners should be three or more pairs (x, y).')
    x, y = points.T
    inside, on_edge = np.zeros(len(points), bool), np.zeros(len(points), bool)
    for (x1, y1), (x2, y2) in zip(corners, np.roll(corners, -1, axis=0)):
        side = (x - x1) * (y2 - y1) - (y - y1) * (x2 - x1)
        on_edge |= (side == 0) & (np.minimum(x1, x2) <= x) & (x <= np.maximum(x1, x2)) & (np.minimum(y1, y2) <= y) & (y <= np.maximum(y1, y2))
        # Count the edges to the right of each point
        crosses = (y1 > y) != (y2 > y)
        inside ^= crosses & ((side < 0) == (y2 > y1))
    return (inside | on_edge) & np.isfinite(points).all(axis=1)


def nanmean(x, axis):
    """Mean without NaNs. Without any values it is NaN, and there is no warning."""
    x = np.asarray(x, np.float64)
    ok = ~np.isnan(x)
    n = ok.sum(axis=axis)
    with np.errstate(invalid='ignore', divide='ignore'):
        return np.where(ok, x, 0).sum(axis=axis) / n
