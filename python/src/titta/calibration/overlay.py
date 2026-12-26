"""Outlines and crosses that the controllers draw, mostly for the operator."""
import numpy as np


class Overlay:
    """Draws in one window, in pixels from its center with y upward. Colours are 0 to 255."""

    def __init__(self, win):
        from psychopy import visual
        options = {'units': 'pix', 'colorSpace': 'rgb255', 'autoLog': False}
        self.win = win
        self._rect = visual.Rect(win, fillColor=None, **options)
        self._circle = visual.Circle(win, radius=.5, edges=128, fillColor=None, **options)
        self._line = visual.ShapeStim(win, vertices=[(0, 0), (1, 1)], closeShape=False, fillColor=None, **options)
        self._bar = visual.Rect(win, lineColor=None, **options)

    def rect(self, pos, size, color, width):
        self._outline(self._rect, pos, size, color, width)

    def circle(self, pos, radius, color, width):
        self._outline(self._circle, pos, (2 * radius, 2 * radius), color, width)

    def _outline(self, stimulus, pos, size, color, width):
        stimulus.pos, stimulus.size, stimulus.lineColor, stimulus.lineWidth = pos, size, color, width
        stimulus.draw()

    def sector(self, direction, margin, radius, color, width):
        """What lies within ``margin`` degrees of a direction from the center, further away than ``radius``."""
        angles = np.radians(np.linspace(direction - margin, direction + margin, 32))
        arc = np.column_stack([np.cos(angles), np.sin(angles)])
        far = 2 * max(self.win.size)
        self._line.vertices = np.vstack([arc[0] * far, arc * radius, arc[-1] * far])
        self._line.lineColor, self._line.lineWidth = color, width
        self._line.draw()

    def cross(self, pos, size, color):
        """``size`` is the length and the thickness."""
        if np.isnan(pos).any():
            return
        self._bar.pos, self._bar.fillColor = pos, color
        for s in (size, size[::-1]):
            self._bar.size = s
            self._bar.draw()
