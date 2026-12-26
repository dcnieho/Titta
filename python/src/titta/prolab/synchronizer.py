"""Relates the clock of this computer to that of another one."""
import math

import numpy as np


class Synchronizer:
    """Converts times of this computer to those of the computer with Pro Lab.

    ``clock`` returns the time here. ``remote_clock`` returns the time there, and the time here at
    which that answer arrived. All times are in microseconds.
    """
    fit_syncs = 15          # number of syncs that determine the conversion, so that it follows changes in drift
    round_trips = 30        # per sync, of which the fastest is used
    first_interval = 5      # ms between syncs. It doubles after each sync
    last_interval = 15000

    def __init__(self, clock, remote_clock):
        self._clock = clock
        self._remote_clock = remote_clock
        self._history = []      # times of (remote computer, request, response)
        self._interval = 0
        self._last = -math.inf
        self._local = self._remote = 0
        self._slope = 1         # time here per time there

    def sync(self):
        best = None
        for _ in range(self.round_trips):
            request = self._clock()
            remote, response = self._remote_clock()
            if best is None or response - request < best[2] - best[1]:
                best = remote, request, response
        self._history.append(best)
        # The remote clock is assumed to be read halfway between request and response
        remote, request, response = np.array(self._history[-self.fit_syncs:], np.int64).T
        x0, y0 = remote[0], request[0]      # the numbers are large, so fit differences
        x = (remote - x0).astype(float)
        y = ((request - y0) + (response - y0)) / 2
        dx = x - x.mean()
        self._slope = float(dx @ (y - y.mean()) / (dx @ dx)) if dx.any() else 1
        self._remote, self._local = (int(x0), float(x.mean())), (int(y0), float(y.mean()))
        if not self._interval:
            self._interval = self.first_interval
        elif self._is_due():
            self._interval = min(self._interval * 2, self.last_interval)
        self._last = self._clock()

    def sync_if_due(self):
        if self._is_due():
            self.sync()

    def _is_due(self):
        return self._clock() > self._last + self._interval * 1000

    def to_remote(self, time):
        (x0, x), (y0, y) = self._remote, self._local
        return x0 + round(x + (time - y0 - y) / self._slope)

    def get_history(self):
        """One row per sync: the time of the other computer, and the times here of the request and the response."""
        return np.array(self._history, np.int64).reshape(-1, 3)
