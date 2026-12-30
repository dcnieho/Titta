"""Mouse and keyboard of the operator."""
import sys
from typing import NamedTuple

import numpy as np

_SHIFT = {'shift', 'lshift', 'rshift'}


class Events(NamedTuple):
    """What happened since the last time."""
    mouse: tuple        # current position (x, y)
    clicked: bool       # a mouse button was pressed
    released: bool
    keys: tuple         # names of keys that were pressed, such as PsychoPy uses
    shift: bool         # whether shift is down
    keys_released: tuple


class Input:
    """New presses of keys and mouse buttons. Keys that were down at the start are ignored.

    The mouse only counts in the window of ``canvas``. Keys count whichever window is in
    front, so that the operator can use them while the participant looks at another one.
    """

    def __init__(self, canvas):
        self._canvas = canvas
        self._window = handle = canvas.win.winHandle
        self._check, self._names = _keyboard()
        self._down = self._keys_down()
        self._pos = getattr(handle, '_mouse_x', 0), getattr(handle, '_mouse_y', 0)
        self._clicked = self._released = False
        self._cursor = None
        self._cursors = {}
        self._handlers = {
            'on_mouse_motion': lambda x, y, dx, dy: self._moved(x, y),
            'on_mouse_drag': lambda x, y, dx, dy, buttons, modifiers: self._moved(x, y),
            'on_mouse_enter': self._moved,
            'on_mouse_press': lambda x, y, button, modifiers: self._button(x, y, '_clicked'),
            'on_mouse_release': lambda x, y, button, modifiers: self._button(x, y, '_released')}
        # PsychoPy's own handlers are called too
        handle.push_handlers(**self._handlers)

    def _moved(self, x, y):
        self._pos = x, y

    def _button(self, x, y, what):
        self._pos = x, y
        setattr(self, what, True)

    def _keys_down(self):
        return np.ravel(self._check('KbCheck')[2]) != 0

    @property
    def mouse(self):
        # On a Mac with a Retina screen, pyglet counts in points of several pixels
        size = self._canvas.size
        scale = [a / b if b else 1 for a, b in zip(size, self._window_size())]
        return float(self._pos[0] * scale[0]), float(size[1] - self._pos[1] * scale[1])

    def _window_size(self):
        return self._window.get_size() if sys.platform == 'darwin' else self._canvas.size

    def read(self):
        """Presses and releases since the previous call."""
        self._window.dispatch_events()
        down = self._keys_down()
        new, old = down & ~self._down, self._down & ~down
        self._down = down
        shift = not _SHIFT.isdisjoint(self._key_names(down))
        events = Events(self.mouse, self._clicked, self._released, self._key_names(new), shift, self._key_names(old))
        self._clicked = self._released = False
        return events

    def _key_names(self, which):
        return tuple(self._names[k + 1] for k in np.flatnonzero(which).tolist() if k + 1 in self._names)

    def reset(self):
        """Forget what was pressed until now, for example when another screen is shown."""
        self.read()

    def set_cursor(self, name=None):
        """Shape of the mouse cursor: None for an arrow, or a name of pyglet, such as ``'hand'`` or ``'size_up'``."""
        if name == self._cursor:
            return
        if name not in self._cursors:
            self._cursors[name] = self._window.get_system_mouse_cursor(name)
        self._window.set_mouse_cursor(self._cursors[name])
        self._cursor = name

    def close(self):
        if self._window is not None:
            self.set_cursor()
            self._window.remove_handlers(**self._handlers)
            self._window = None


def keys_down():
    """Names of the keys that are down now, such as PsychoPy uses."""
    check, names = _keyboard()
    return tuple(names[k + 1] for k in np.flatnonzero(np.ravel(check('KbCheck')[2])).tolist() if k + 1 in names)


def _keyboard():
    try:
        from psychtoolbox import PsychHID
    except ImportError as e:
        raise ImportError('The calibration interface reads the keyboard with the package psychtoolbox, '
                          f'which could not be loaded: {e}') from e
    from psychopy.hardware import keyboard
    return PsychHID, keyboard.keyNames
