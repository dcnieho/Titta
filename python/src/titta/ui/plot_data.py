"""Data, limits and ticks for the plots of validation data. No drawing.

There are two views. ``all`` is all gaze that was recorded during validation, in pixels.
``off`` is the data that were used for each point, as the offset from that point in
degrees, with small gaps between the points.
"""
import math
from typing import NamedTuple

import numpy as np

from ..quality import get_offset_from_point
from ..struct import Struct, get

GAP = .15   # between points, relative to the duration of the data of a point
VIEWS = ('all', 'off')


class Axis(NamedTuple):
    limits: tuple       # (high, low) if the axis runs downward
    ticks: np.ndarray
    decimals: int       # for the labels of the ticks

    def labels(self):
        return [f'{t:.{self.decimals}f}' for t in self.ticks]


def prepare(validation, display_area, resolution, advanced):
    """Data for the plots, or None if there are no samples for any of the points.

    ``validation`` is a validation of a calibration record, with ``all_points`` if it is
    from an ``advanced`` calibration. The result has the views, with

    - ``t``: time (s)
    - ``x``, ``y``, ``p``, ``o``: horizontal and vertical position, pupil size and eye
      openness, eyes by samples. ``o`` is only there if ``vars`` has it.
    - ``collect_ts``: interval of the data that were used for each point (s)
    - ``point_ts`` (only ``all``): when each point was on the screen (s)

    and ``eyes`` (names, one for each row of the data), ``vars``, ``point_ids`` and ``points``.
    """
    source = _advanced(validation.all_points) if advanced else _standard(validation)
    if source is None:
        return None
    everything, parts, positions, point_ts = source
    eyes = [e for e in ('left', 'right') if e in everything]
    # Eye openness is available for both eyes or for none. If it is invalid for one, its row has nan
    openness = any('eye_openness' in everything[e] and np.any(everything[e].eye_openness.available) for e in eyes)
    names = 'xypo' if openness else 'xyp'

    def row(eye, name):
        return np.asarray(eye.eye_openness.diameter if name == 'o' else eye.pupil.diameter, np.float64)

    # All gaze
    t0 = int(everything.system_time_stamp[0])
    collect = np.array([[p.system_time_stamp[0], p.system_time_stamp[-1]] for p in parts]) - t0
    view = Struct(t=(everything.system_time_stamp - t0) / 1e6)
    view.point_ts = np.asarray(point_ts, np.float64) - t0 / 1e6
    view.collect_ts = collect / 1e6
    for k, name in enumerate('xy'):
        view[name] = np.array([np.asarray(everything[e].gaze_point.on_display_area[:, k], np.float64) * resolution[k] for e in eyes])
    for name in names[2:]:
        view[name] = np.array([row(everything[e], name) for e in eyes])
    # Leave out what comes after the last data that were used
    keep = view.t <= view.collect_ts[-1, 1]
    for name in ('t', *names):
        view[name] = view[name][..., keep]
    view.point_ts[-1, 1] = view.collect_ts[-1, 1]
    data = Struct(all=view)

    # Offsets, with the points one after the other
    start = [int(p.system_time_stamp[0]) for p in parts]
    duration = [int(p.system_time_stamp[-1]) - s for p, s in zip(parts, start)]
    gap = _round(np.mean(duration) * GAP)
    joined = {name: [] for name in ('t', *names)}
    collect = []
    for k, part in enumerate(parts):
        t = (part.system_time_stamp - start[k] + sum(duration[:k]) + k * gap) / 1e6
        joined['t'].append(t)
        collect.append((t[0], t[-1]))
        offsets = [_offset(display_area, part[e], positions[k, 3:5]) for e in eyes]
        joined['x'].append(np.array([o[0] for o in offsets]))
        joined['y'].append(np.array([o[1] for o in offsets]))
        for name in names[2:]:
            joined[name].append(np.array([row(part[e], name) for e in eyes]))
    # With nan in the gaps
    data.off = Struct({name: _join(values) for name, values in joined.items()})
    data.off.collect_ts = np.array(collect)
    data.eyes = eyes
    data.vars = names
    data.point_ids = [int(x) for x in positions[:, 0]]
    data.points = positions[:, 3:5]
    return data


def _offset(display_area, eye, point):
    angle, direction, _ = get_offset_from_point(display_area, eye, point)
    return angle * np.cos(direction), angle * np.sin(direction)


def _join(values, filler=np.nan):
    out = []
    for v in values:
        out += [v, np.full((*v.shape[:-1], 1), filler)]
    return np.concatenate(out[:-1], -1)


def _round(x):
    return math.floor(x + .5)


def _with_data(gaze, positions):
    keep = [k for k, g in enumerate(gaze) if len(g.system_time_stamp)]
    return keep, [gaze[k] for k in keep], np.atleast_2d(np.asarray(positions, np.float64))[keep]


def _standard(validation):
    keep, parts, positions = _with_data(validation.gaze_data, validation.point_pos)
    if not keep:
        return None
    return validation.all_data.gaze, parts, positions, np.atleast_2d(validation.point_ts)[keep, 1:3]


def _advanced(points):
    # Points can be collected in any order, with any time between them. Put them in the order of
    # collection with only small gaps, as long gaps would make the plot hard to read.
    keep, parts, positions = _with_data(points.gaze_data, points.point_pos)
    if not keep:
        return None
    ts = np.array([[p.system_time_stamp[0], p.system_time_stamp[-1]] for p in parts], np.int64)
    order = np.argsort(ts[:, 0], kind='stable')
    ts, positions, parts = ts[order], positions[order], [parts[k] for k in order]
    gap = _round(np.mean(ts[:, 1] - ts[:, 0]) * GAP)
    shift = np.concatenate([[0], np.cumsum(ts[:-1, 1] + gap - ts[1:, 0])]).astype(np.int64)
    ts += shift[:, None]
    moved = []
    for part, by in zip(parts, shift):
        part = Struct(part)
        part.system_time_stamp = part.system_time_stamp + by
        moved.append(part)

    def join(values, filler):
        out = [values[0]]
        for v in values[1:]:
            out += [np.full((1, *v.shape[1:]), filler, v.dtype), v]
        return np.concatenate(out)

    # A missing sample in each gap
    between = [_round((int(a) + int(b)) / 2) for a, b in zip(ts[:-1, 1], ts[1:, 0])]
    times = [moved[0].system_time_stamp]
    for t, part in zip(between, moved[1:]):
        times += [np.array([t], np.int64), part.system_time_stamp]
    everything = Struct(system_time_stamp=np.concatenate(times))
    for name in ('left', 'right'):
        if name not in moved[0]:
            continue
        eyes = [p[name] for p in moved]
        everything[name] = Struct(gaze_point=Struct(on_display_area=join([e.gaze_point.on_display_area for e in eyes], np.nan)),
                                  pupil=Struct(diameter=join([e.pupil.diameter for e in eyes], np.nan)))
        if get(eyes[0], 'eye_openness') is not None:
            everything[name].eye_openness = Struct(available=join([e.eye_openness.available for e in eyes], False),
                                                   diameter=join([e.eye_openness.diameter for e in eyes], np.nan))
    return everything, moved, positions, ts / 1e6


# ---- limits and ticks ----

def limits(data, resolution):
    """An :class:`Axis` for time and each of the variables, for each view."""
    lim = {'all': {'x': (0, resolution[0]), 'y': (0, resolution[1])}}
    both = [*_with_zero(_finite_range(data.off.x)), *_with_zero(_finite_range(data.off.y))]
    lim['off'] = dict.fromkeys('xy', _safe(both, (-1, 1)))
    out = {}
    for view in VIEWS:
        for name in 't' + data.vars[2:]:
            lim[view][name] = _safe(_finite_range(data[view][name]), (0, 1))
        out[view] = {name: Axis(lim[view][name], *_ticks(*lim[view][name])) for name in 't' + data.vars}
        # Down is positive on the screen
        out[view]['y'] = out[view]['y']._replace(limits=lim[view]['y'][::-1])
    return out


def _finite_range(values):
    values = np.asarray(values)[np.isfinite(values)]
    return (float(values.min()), float(values.max())) if values.size else ()


def _with_zero(limits):
    """Include 0, with some space so that the line at 0 is not at the edge."""
    if not limits:
        return limits
    low, high = limits
    return (-.03 * high, high) if low > 0 else (low, -.03 * low) if high < 0 else limits


def _safe(values, fallback):
    """Limits with a finite range larger than 0, whatever the data are."""
    if not values:
        return fallback
    low, high = min(values), max(values)
    largest = max(abs(low), abs(high))
    if high - low <= 1e-9 * largest:
        pad = .05 * largest or 1
        return low - pad, high + pad
    return low, high


def _ticks(low, high):
    """Ticks at round numbers, and the number of decimals that their labels need.

    Simplified from matplotlib.ticker.MaxNLocator, with the settings of its AutoLocator.
    """
    bins = 9
    span, mean = high - low, (low + high) / 2
    offset = 0 if abs(mean) / span < 100 else math.copysign(10. ** math.floor(math.log10(abs(mean))), mean)
    scale = 10. ** math.floor(math.log10(span / bins))
    steps = [s * scale for s in (.1, .2, .25, .5, 1, 2, 2.5, 5, 10, 20)]
    vmin, vmax = low - offset, high - offset
    at = next(k for k, s in enumerate(steps) if s >= (vmax - vmin) / bins)
    for step in reversed(steps[:at + 1]):
        first = math.floor(vmin / step) * step
        ticks = np.arange(_edge(step, offset, vmin - first, True), _edge(step, offset, vmax - first, False) + 1) * step + first
        if np.count_nonzero((ticks <= vmax) & (ticks >= vmin)) >= 2:
            break
    ticks = ticks + offset
    ticks = ticks[(ticks >= low) & (ticks <= high)]
    # Steps are 1, 2, 2.5 or 5 times a power of ten
    decimals = max(0, -math.floor(math.log10(step)))
    scaled = step * 10. ** decimals
    return ticks, decimals + (abs(scaled - round(scaled)) > 1e-6)


def _edge(step, offset, x, below):
    """Largest n with n*step <= x, or smallest n with n*step >= x, allowing for rounding errors."""
    d = math.floor(x / step)
    tolerance = min(.4999, max(1e-10, 10. ** (math.log10(offset / step) - 12))) if offset > 0 else 1e-10
    remainder = (x - d * step) / step
    if below:
        return d + (abs(remainder - 1) < tolerance)
    return d if abs(remainder) < tolerance else d + 1
