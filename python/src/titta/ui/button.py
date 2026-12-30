"""Buttons."""
import math

from . import rects


class Button:
    """``setup`` is a button of the settings, ``style`` that of the text on it.

    Text and colours can be given per state: normal, with the mouse on the button, and
    switched on. The size follows from the text. Set ``rect`` to put it in its place.
    """

    def __init__(self, canvas, setup, style, margins, visible=True):
        self.accelerators = key_names(setup)
        self.enabled = True     # if False, it is greyed out. Whoever handles clicks should then ignore it
        self._canvas = canvas
        self._style = style
        self._margins = margins
        strings = [setup.string] if isinstance(setup.string, str) else setup.string
        self._strings, self._text, self._fill, self._edge = (_per_state(x) for x in (
            strings, setup.text_color, setup.fill_color, setup.edge_color))
        self._texts = None
        self._rect = None
        self.visible = bool(setup.visible and visible)

    @property
    def visible(self):
        return self._visible

    @visible.setter
    def visible(self, visible):
        self._visible = bool(visible)
        if self._visible and self._texts is None:
            self._texts = [self._canvas.text(s, self._style, c, x_layout='center') for s, c in zip(self._strings, self._text)]
            w, h = (max(t.size[k] for t in self._texts) for k in (0, 1))
            size = w + 2 * self._margins[0], h + 2 * self._margins[1]
            self.rect = (0, 0, *size) if self._rect is None else self._rect

    @property
    def rect(self):
        """The place of the button. Far outside the screen if the button is not visible."""
        return self._rect if self._visible else (-10000,) * 4

    @rect.setter
    def rect(self, rect):
        self._rect = tuple(rect)
        for text in self._texts or ():
            text.center_on(*rects.center(rect))

    @property
    def size(self):
        return rects.size(self.rect)

    def contains(self, pos):
        return self._visible and bool(rects.inside(pos, self._rect)[0])

    def is_pressed(self, keys):
        """Whether one of these keys belongs to the button."""
        return any(k in self.accelerators for k in keys)

    def draw(self, mouse, active=False):
        if not self._visible:
            return
        canvas = self._canvas
        state = 2 if active else 1 if self.enabled and self.contains(mouse) else 0
        shadow = 6 * math.sqrt(.5)
        canvas.rects(rects.offset(self._rect, shadow, shadow), (0, 0, 0, 127))
        shift = shadow / 2 if active else 0     # pressed: closer to its shadow
        rect = rects.offset(self._rect, shift, shift)
        canvas.rects(rect, self._fill[state])
        canvas.frame(rect, self._edge[state], 3 if state == 1 else 2)
        self._texts[state].draw(shift, shift)
        if not self.enabled:
            canvas.rects(rect, (127, 127, 127, 160))


def key_names(setup):
    """The keys of a button in the settings."""
    keys = setup.accelerator
    return (keys,) if isinstance(keys, str) else tuple(keys)


def place_row(buttons, size):
    """Put the visible buttons next to each other, at the bottom of a screen of this size. Returns the top of the row."""
    buttons = [b for b in buttons if b.visible]
    if not buttons:
        return round(size[1] * .95)
    gap, bottom = size[0] * .04, size[1] - 8
    x = (size[0] - sum(b.size[0] for b in buttons) - gap * (len(buttons) - 1)) / 2
    for b in buttons:
        w, h = b.size
        b.rect = (x, bottom - h, x + w, bottom)
        x += w + gap
    return min(b.rect[1] for b in buttons)


def _per_state(values):
    if not isinstance(values[0], (tuple, list, str)):
        values = [values]       # one colour
    if not 1 <= len(values) <= 3:
        raise ValueError('Provide one to three texts or colours for a button.')
    return [values[k] for k in ((0, 0, 0), (0, 0, 1), (0, 1, 2))[len(values) - 1]]
