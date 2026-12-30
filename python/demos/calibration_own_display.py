"""Calibrate with a display of your own, which is defined in this file.

The display is described under "Your own calibration display" in README.md. This one shows a
square that turns around, and gets smaller at each new point.
"""
from psychopy import core, visual

from titta import Titta


class TurningSquare:
    """A square that turns, and shrinks at each new point."""

    def __init__(self, size=80, final_size=20, duration=.6, speed=180):
        self.size, self.final_size = size, final_size       # in pixels
        self.duration = duration                            # of shrinking, in seconds
        self.speed = speed                                  # in degrees per second
        self.clock = core.Clock()
        self.square = None

    def __call__(self, win, command, point_id, pos, tick, stage):
        """Titta calls this for each frame. It draws, but should not flip."""
        if command in ('sequence_cleanup', 'full_cleanup'):
            return      # nothing to forget or to release here
        if self.square is None:
            self.square = visual.Rect(win, 1, 1, units='pix', fillColor='white', lineColor='black', lineWidth=3)
        if command in ('new', 'redo'):
            self.clock.reset()
        time = self.clock.getTime()
        progress = min(time / self.duration, 1)
        self.square.pos = pos
        self.square.ori = time * self.speed
        self.square.size = self.size + (self.final_size - self.size) * progress
        self.square.draw()
        # Only collect data once it is small, as the participant then looks at its center
        return progress == 1


settings = Titta.get_defaults('Tobii Pro Spectrum')
settings.cal.draw_function = TurningSquare()

win = visual.Window(fullscr=True, units='pix', color='gray', multiSample=True, numSamples=4, infoMsg='')
tracker = Titta(settings)
tracker.init()
tracker.calibrate(win)
tracker.collect_session_data().save('./own_display', append_version=True)
tracker.deinit()
win.close()
