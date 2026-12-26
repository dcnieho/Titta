"""The window of the participant and, optionally, that of the operator."""
import warnings

from ..time import flip_time
from .canvas import Canvas


class Screens:
    """Prepares the windows for a calibration interface, and restores them at the end of a ``with`` statement.

    ``win`` is the window of the participant, or that and the window of the operator.
    Everything for the operator is shown on ``operator``, which is the window of the
    participant if there is only one.
    """

    def __init__(self, win):
        windows = list(win) if isinstance(win, (list, tuple)) else [win]
        if len(windows) not in (1, 2) or len({id(w) for w in windows}) != len(windows):
            raise ValueError('Provide the window of the participant, or that and another one for the operator.')
        self.canvases = [Canvas(w) for w in windows]
        self.participant, self.operator = self.canvases[0], self.canvases[-1]
        self.has_operator = len(windows) == 2
        # Converts pixels of the participant to those of the operator
        (w, h), (wo, ho) = self.participant.size, self.operator.size
        self.scale = min(wo / w, ho / h) if self.has_operator else 1
        self.offset = (wo - w * self.scale) / 2, (ho - h * self.scale) / 2
        self._restore = []
        if getattr(self.participant.win, 'waitBlanking', True) is False:
            raise ValueError('The window of the participant is opened with waitBlanking=False. The time of a flip is then not known.')

    def __enter__(self):
        try:
            for canvas in self.canvases:
                self._prepare(canvas.win)
            if self.has_operator:
                self._no_vsync(self.operator)
        except BaseException:
            self.__exit__()
            raise
        return self

    def __exit__(self, *_):
        for canvas in self.canvases:
            self._attempt(canvas.release)
        steps, self._restore = self._restore, []
        for step in reversed(steps):
            self._attempt(step)
        # Remove our drawing
        for canvas in self.canvases:
            self._attempt(canvas.win.flip)

    @staticmethod
    def _attempt(step):
        try:
            step()
        except Exception as e:
            warnings.warn(f'Problem when restoring a window: {e}')

    def _prepare(self, win):
        # Stimuli that are always drawn would be on top of the interface
        if hasattr(win, '_toDraw') and hasattr(win, '_toDrawDepths'):
            stimuli = win._toDraw, win._toDrawDepths
            self._restore.append(lambda: (setattr(win, '_toDraw', stimuli[0]), setattr(win, '_toDrawDepths', stimuli[1])))
            win._toDraw, win._toDrawDepths = [], []
        else:
            warnings.warn('This version of PsychoPy does not allow Titta to hide stimuli that have autoDraw on.')
        blend = win.blendMode
        self._restore.append(lambda: (win._setCurrent(), win.setBlendMode(blend, log=False)))
        win._setCurrent()
        win.setBlendMode('avg', log=False)
        visible = win.mouseVisible
        self._restore.append(lambda: setattr(win, 'mouseVisible', visible))

    def _no_vsync(self, canvas):
        # Else, the flips of the two windows wait for each other
        handle = canvas.win.winHandle
        previous = getattr(handle, 'vsync', True)

        def set_vsync(on):
            canvas.activate()
            handle.set_vsync(on)
        self._restore.append(lambda: set_vsync(previous))
        set_vsync(False)

    @property
    def refresh_rate(self):
        """That of the participant's screen, in Hz."""
        win = self.participant.win
        # PsychoPy measures it, unless the window was opened with checkTiming=False
        measured = getattr(win, '_monitorFrameRate', None)
        if measured:
            return measured
        # Not known for some displays (0 or 1), and the pixel clock on Linux before pyglet 2.1
        rate = getattr(win.winHandle.screen.get_mode(), 'rate', None) or 0
        return rate if 1 < rate <= 1000 else 60

    def show_cursor(self, visible=True):
        """Show the mouse in the window of the operator."""
        self.operator.win.mouseVisible = visible

    def flip(self):
        """Show what was drawn. Returns the time at which the participant sees it, in microseconds."""
        for canvas in self.canvases:
            canvas.release()
        win = self.participant.win
        time = flip_time(win.flip())
        if self.has_operator:
            self.operator.win.flip()
        return time
