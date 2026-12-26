"""Menu of which one item can be chosen with the mouse or the keyboard."""
import numpy as np

from . import rects

MARGIN = 10         # around the items
PAD = 3             # between items
ITEM_HEIGHT = 45
ARROW_WIDTH = 30    # at the left of an item


class Menu:
    """A menu around ``center``. ``setup`` are the menu settings, such as ``settings.ui.val.menu``.

    :meth:`click` and :meth:`key` tell what happened, and which item (counted from 0) was chosen:

    - ``'none'``: the menu is not open, and the input is not for the menu.
    - ``'chosen'``: an item was chosen. The menu stays open, close it when the choice is accepted.
    - ``'closed'``: the menu was closed. If this was by a click outside the menu, that click
      should also be handled by whatever is there. The button that opens the menu should
      then not open it again.
    - ``'handled'``: the input was for the menu, there is nothing more to do.
    """

    def __init__(self, canvas, setup, width, center=None, close_keys=(), last_item_keys=()):
        self.is_open = False
        self.active = None              # item that is the current state
        self.selected = None            # item with the arrow
        self.close_keys = [close_keys] if isinstance(close_keys, str) else list(close_keys)    # besides escape
        self.last_item_keys = last_item_keys    # if set, the last item is chosen with these and not with its number
        self.rects = np.empty((0, 4))
        self._canvas = canvas
        self._setup = setup
        self._width = width
        self._center = canvas.center if center is None else center
        self._texts = []
        self._arrow = canvas.text('->', setup.text, (255, 0, 0, 255))

    def set_items(self, strings, active=None):
        n = len(strings)
        x, y = self._center
        height = n * (ITEM_HEIGHT + PAD) - PAD
        left, top = x - self._width / 2, y - height / 2
        tops = top + np.arange(n) * (ITEM_HEIGHT + PAD)
        self.rects = np.stack([np.full(n, left), tops, np.full(n, left + self._width), tops + ITEM_HEIGHT], 1)
        self._back = rects.grow((left, top, left + self._width, top + height), MARGIN)
        self._texts = [self._canvas.text(s, self._setup.text).move(*rects.center(r)) for s, r in zip(strings, self.rects)]
        self.active = active
        self._reset()

    def _reset(self):
        self.selected = len(self.rects) - 1 if self.active is None else self.active

    def open(self):
        self.is_open = True
        self._reset()

    def close(self):
        self.is_open = False

    def click(self, pos):
        """Handle a click. Returns what happened and the item."""
        if not self.is_open:
            return 'none', None
        hit = np.flatnonzero(rects.inside(pos, self.rects))
        if hit.size:
            return 'chosen', int(hit[0])
        if rects.inside(pos, self._back)[0]:
            return 'handled', None
        self.close()
        return 'closed', None

    def key(self, keys):
        """Handle new key presses, a list of names. Returns what happened and the item."""
        if not self.is_open:
            return 'none', None
        n = len(self.rects)
        numbers = [int(k[-1]) for k in keys if k.removeprefix('num_') in tuple('123456789')]
        if 'escape' in keys or any(k in self.close_keys for k in keys):
            self.close()
            return 'closed', None
        if numbers:
            if numbers[0] <= n - bool(self.last_item_keys):
                return 'chosen', numbers[0] - 1
        elif any(k in self.last_item_keys for k in keys):
            return 'chosen', n - 1
        elif 'return' in keys or 'num_enter' in keys:
            return 'chosen', self.selected
        elif 'up' in keys:
            self.selected = max(self.selected - 1, 0)
        elif 'down' in keys:
            self.selected = min(self.selected + 1, n - 1)
        return 'handled', None      # an open menu gets all keys

    def draw(self, enabled=True):
        """If ``enabled`` is False, the items are greyed out."""
        if not self.is_open:
            return
        canvas, setup = self._canvas, self._setup
        canvas.rects(self._back, setup.bg_color)
        canvas.rects(self.rects, [setup.item_color_active if k == self.active else setup.item_color for k in range(len(self.rects))])
        for text in self._texts:
            text.draw()
        if not enabled:
            canvas.rects(self.rects, (127, 127, 127, 160))
        left, top, _, bottom = self.rects[self.selected]
        self._arrow.move(left + ARROW_WIDTH / 2, (top + bottom) / 2).draw()
