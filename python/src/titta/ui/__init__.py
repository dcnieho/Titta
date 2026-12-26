"""Drawing and input for the calibration interfaces. Needs PsychoPy.

For use in experiments, there is :func:`draw_live_gaze`.

The interfaces draw through :class:`titta.ui.canvas.Canvas`, in pixels with (0, 0) at the
top left. Colours are (red, green, blue, opacity), 0 to 255. Rectangles are (left, top,
right, bottom).
"""
from .gaze import draw_live_gaze

__all__ = ['draw_live_gaze']
