"""The order in which calibration and validation points are shown."""
import math
from typing import NamedTuple

import numpy as np


class Point(NamedTuple):
    id: int             # row in the settings, counted from 1
    pos: tuple          # on the screen, as a fraction of its size
    pix: tuple          # on the screen, in pixels from the top left
    tracker: tuple      # for the eye tracker, as a fraction


class PointSequence:
    """Decides which point is next, when data collection for a point may start, and whether a point is tried again.

    It also keeps the record of the points that were shown. It does not draw, does not talk
    to the eye tracker, and does not read the keyboard or clock. Use it like this::

        sequence = PointSequence(points, is_cal, pace_ticks, auto_pace, is_start)
        each frame:
            if sequence.is_done: sequence.next()        until next() returns False
            sequence.draw_command()                     command for the function that draws
            sequence.shown(time, tick, ready)           after the flip
            sequence.accept(), sequence.redo()          when requested by the operator
            if sequence.can_collect(tick):
                sequence.start_collecting(time)         if not sequence.is_collecting
                sequence.received_result(result)        when calibrating
                sequence.received_data(data)            when validating
        sequence.finish(time)                           when the last point is removed

    If collecting calibration data for a point fails, it is immediately tried again. If that
    fails too, the point is shown again after all other points. Then again two attempts are
    made, for a total of four.

    - ``points``: a :class:`Point` for each point, in the order in which to show them.
    - ``pace_ticks``: minimum number of ticks between point ready and start of data collection.
    - ``auto_pace``: 0: the operator accepts each point, 1: only the first of a sequence, 2: none.
    - ``is_start``: whether these points are the start of a sequence. False for a validation
      that follows a calibration.
    """

    def __init__(self, points, is_cal, pace_ticks, auto_pace, is_start):
        self.is_done = True             # done with the current point, or before the first
        self.is_collecting = False      # data collection started for the current point
        self.collect_start = None       # time of the flip at which that was
        self.point = None               # the current point. After the last one, this stays the last one
        self.results = []               # calibration: result of the last collection for each time that a point was shown
        self.gaze = []                  # validation: gaze data, in the same way
        self._points = list(points)
        self._is_retry = [False] * len(self._points)
        self._is_cal = is_cal
        self._pace_ticks = pace_ticks
        self._auto_pace = auto_pace
        self._is_start = is_start
        self._shown = []                # each time that a point was shown: [point, time on, time off]
        self._command = ''
        self._is_new = False            # the current point has not been shown yet
        self._attempts = 0              # to collect data for the current point, since it was shown
        self._is_accepted = False
        self._ready_tick = None         # when the drawing function first allowed to collect data

    def next(self):
        """Go to the next point. Returns False if there is none."""
        current = len(self._shown)
        if current >= len(self._points):
            return False
        self.point = self._points[current]
        self._shown.append([self.point, math.nan, math.nan])
        self.is_done = self.is_collecting = False
        self._attempts = 0
        self._is_new = True
        self._command = 'new'
        self._reset_pacing()
        return True

    def _reset_pacing(self):
        # The point has to become ready again, and be accepted if needed
        self._ready_tick = None
        self._is_accepted = not (self._auto_pace == 0 or self._auto_pace == 1 and self._is_start and len(self._shown) == 1)

    def draw_command(self):
        """``'new'`` or ``'redo'`` once, then ``'draw'``."""
        command, self._command = self._command, 'draw'
        return command

    def shown(self, time, tick, ready):
        """The current point was shown. ``ready`` is what the function that drew it returned.

        Returns whether this is the first frame on which the point is shown, and the first on
        which it is ready. For an animated target there can be several frames in between.
        """
        now_on, now_ready = self._is_new, bool(ready) and self._ready_tick is None
        if now_on:
            # The flip that first shows this point also ends exposure to the previous one
            if len(self._shown) > 1:
                self._shown[-2][2] = time
            self._shown[-1][1] = time
            self._is_new = False
        if now_ready:
            self._ready_tick = tick
        return now_on, now_ready

    def finish(self, time):
        """The current point was removed from the screen."""
        self._shown[-1][2] = time

    def accept(self):
        self._is_accepted = True

    def redo(self):
        """Start over with the current point. Returns False if data collection already started."""
        if self.is_collecting:
            return False
        self._command = 'redo'
        self._reset_pacing()
        return True

    def can_collect(self, tick):
        return self._is_accepted and self._ready_tick is not None and tick > self._ready_tick + self._pace_ticks

    def start_collecting(self, time):
        """Also when trying again."""
        self.is_collecting = True
        self.collect_start = time
        self._attempts += 1

    def received_result(self, result):
        """Result of collecting calibration data. Returns True if collection should immediately start again."""
        failed = result.status != 0
        if failed and self._attempts == 1:
            return True
        current = len(self._shown) - 1
        if failed and not self._is_retry[current]:
            # Show once more, after the other points
            self._points.append(self.point)
            self._is_retry.append(True)
        self.results.append(result)
        self.is_done = True
        return False

    def received_data(self, data):
        """Validation data for the current point."""
        self.gaze.append(data)
        self.is_done = True

    def add_to(self, record):
        """Store what was shown in a record of a calibration or validation. Times are in seconds."""
        record.point_pos = np.array([(p.id, *p.pix, *p.tracker) for p, _, _ in self._shown], np.float64).reshape(-1, 5)
        record.point_ts = np.array([(p.id, on / 1e6, off / 1e6) for p, on, off in self._shown], np.float64).reshape(-1, 3)
        if self._is_cal:
            record.point_status = self.results
        else:
            record.gaze_data = self.gaze or None
