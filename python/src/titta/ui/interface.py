"""What the screens of a calibration interface share."""
import contextlib

from ..calibration.actions import Actions
from ..calibration.records import EXIT, SKIP
from . import rects
from .gaze import draw_fix_points


class Interface:
    """The windows, the input of the operator, and the calibration actions of the eye tracker.

    ``participant`` and ``operator`` are the canvases to draw on. They are the same if there
    is only one window.
    """

    def __init__(self, tracker, screens, inputs, kind='cal'):
        self.tracker = tracker
        self._kind = kind       # name of the settings for showing points, 'cal' or 'advcal'
        self.screens = screens
        self.input = inputs
        self.participant, self.operator = screens.participant, screens.operator
        self.has_operator = screens.has_operator
        self.actions = Actions(tracker, lambda: 'escape' in inputs.read().keys)

    @property
    def settings(self):
        return self.tracker.settings

    @property
    def display(self):
        """The settings for showing points: ``settings.cal`` or ``settings.advcal``."""
        return getattr(self.settings, self._kind)

    def fill(self, participant, operator):
        """Fill the windows with a background colour. With one window, that is the one for the participant."""
        self.participant.fill(participant)
        if self.has_operator:
            self.operator.fill(operator)

    def flip(self):
        """Show what was drawn. Returns the time in microseconds."""
        return self.screens.flip()

    def to_operator(self, positions):
        """Convert pixels of the participant's screen to those of the operator's."""
        return positions * self.screens.scale + self.screens.offset

    def shortcuts(self, events):
        """Handle the keys that work on all screens. Returns a status if the current screen should be closed."""
        if not events.shift:
            return None
        if 'escape' in events.keys:
            return EXIT
        if 's' in events.keys:
            return SKIP
        if 'd' in events.keys:
            self.participant.screenshot()
        if 'o' in events.keys and self.has_operator:
            self.operator.screenshot()
        return None

    def update_cursor(self, mouse, clickable):
        """Show a hand if the mouse is on something that can be clicked, a list of rectangles."""
        self.input.set_cursor('hand' if rects.inside(mouse, clickable).any() else None)

    # ---- points ----

    def draw_point(self, command, point, tick, stage):
        """Draw a calibration point for the participant. Returns whether data collection for it may start."""
        setup, canvas = self.display, self.participant
        if setup.draw_function is None:
            draw_fix_points(canvas, [point.pix], setup)
            return True
        canvas.release()
        canvas.activate()
        ready = setup.draw_function(canvas.win, command, point.id, self.psychopy_pixels(point.pix), tick, stage)
        if ready is None:       # else, calibration would wait forever
            raise TypeError(f'settings.{self._kind}.draw_function returned nothing. It must return True if collecting data for the '
                            'point may start, and False if not yet.')
        return bool(ready)

    def psychopy_pixels(self, pix):
        """A position in the window of the participant as PsychoPy uses it: from the centre, and upward."""
        (x, y), (w, h) = pix, self.participant.size
        return x - w / 2, h / 2 - y

    def clean_up_points(self, command='full_cleanup'):
        """Tell the function that draws the points that they are no longer shown."""
        draw = self.display.draw_function
        if draw is not None:
            self.participant.release()
            self.participant.activate()
            draw(self.participant.win, command, None, None, None, None)

    def clear(self):
        """Show empty screens."""
        color = self.display.bg_color
        self.fill(color, color)
        return self.flip()


@contextlib.contextmanager
def open_interface(tracker, win, kind='cal'):
    """An :class:`Interface` for the user's windows, which are restored at the end."""
    from .input import Input
    from .screens import Screens
    with Screens(win) as screens:
        inputs = Input(screens.operator)
        try:
            screens.show_cursor(False)
            yield Interface(tracker, screens, inputs, kind)
        finally:
            inputs.close()
