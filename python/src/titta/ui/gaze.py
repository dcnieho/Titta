"""Points to look at, and recent gaze."""
import numpy as np

from ..settings import EYE_COLORS, to_rgba


def draw_fix_points(canvas, positions, setup, scale=1):
    """Fixation points that are best for looking at steadily (ABC of Thaler et al., 2013).

    ``setup`` has the sizes and colours, for example ``settings.cal``.
    """
    back, front = setup.fix_back_size * scale, setup.fix_front_size * scale
    positions = np.asarray(positions, float).reshape(-1, 2)
    canvas.discs(positions, back, setup.fix_back_color)
    bars = np.array([(-back, -front, back, front), (-front, -back, front, back)]) / 2
    canvas.rects(np.tile(positions, 2)[:, None] + bars, setup.fix_front_color)
    canvas.discs(positions, front, setup.fix_back_color)


def draw_gaze(canvas, gaze, duration, colors, resolution, scale=1, offset=(0, 0), size=4):
    """Gaze of the last ``duration`` seconds. Older gaze is more transparent.

    ``colors`` are for the left and right eye. An eye without a colour (None) is not shown.
    ``resolution`` is that of the screen of the participant. ``scale`` and ``offset``
    convert its pixels to those of this screen.
    """
    if not len(gaze.system_time_stamp):
        return
    age = (gaze.system_time_stamp[-1] - gaze.system_time_stamp) / 1e6 / duration
    for eye, color in zip(('left', 'right'), colors):
        if color is None:
            continue
        point = gaze[eye].gaze_point
        use = np.asarray(point.valid, bool) & (age >= 0) & (age <= 1)
        shades = np.tile(np.array(color, np.float32), (np.count_nonzero(use), 1))
        shades[:, 3] *= 1 - age[use] * 2 / 3
        canvas.discs(point.on_display_area[use] * resolution * scale + offset, size, shades)


def draw_live_gaze(win, gaze, duration=.5, *, eye_colors=EYE_COLORS, resolution=None, size=4):
    """Draw recent gaze of the participant in a PsychoPy window, for example that of an operator.

    ``gaze`` is what the buffer has now. Of this, the last ``duration`` seconds are drawn, and older gaze is
    more transparent::

        gaze = tracker.buffer.peek_n('gaze', round(.5 * tracker.frequency))
        draw_live_gaze(operator_win, gaze, .5, resolution=win.size)
        operator_win.flip()

    ``resolution`` is the size of the window of the participant. If that differs from the size of ``win``, gaze is
    scaled to fit in it. ``eye_colors`` are for the left and right eye, 0 to 255. Use None for an eye to not show it.
    ``size`` is the diameter of the dots in pixels. This is drawn on top of what was drawn before, and does not flip.
    """
    from .canvas import Canvas
    canvas = Canvas(win)
    resolution = np.asarray(canvas.size if resolution is None else resolution, float)
    scale = min(np.array(canvas.size) / resolution)
    offset = (np.array(canvas.size) - resolution * scale) / 2
    draw_gaze(canvas, gaze, duration, [None if c is None else to_rgba(c) for c in eye_colors], resolution, scale, offset, size)
    canvas.release()
