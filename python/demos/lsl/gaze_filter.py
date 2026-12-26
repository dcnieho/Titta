"""A filter that makes gaze steadier while the eyes are still, and follows fast eye movements immediately."""
import math

import numpy as np


class OlssonFilter:
    """The real-time filter of Olsson (2007), Real-time and offline filters for eye tracking.

    http://kth.diva-portal.org/smash/get/diva2:573446/FULLTEXT01.pdf. All times are in ms.
    """

    def __init__(self, time_window=50, distance=25, fast=.5, slow=300, reset_time=100):
        self.time_window = time_window      # the average gaze position during this time is compared to that just before it
        self.distance = distance            # if these are further apart, in pixels, this is an eye movement
        self.fast, self.slow = fast, slow   # time constant during and after an eye movement, and while the eyes are still
        self.reset_time = reset_time        # time to go from the fast to the slow one after an eye movement
        self.reset()

    def reset(self):
        self._position = np.full(2, np.nan)
        self._last_movement = -math.inf
        self._interval = None
        self._samples = []                  # time and position, the oldest first

    def add(self, time, position):
        """Add a sample, and return the filtered position. If the sample has no gaze (NaN), that is the previous one."""
        position = np.asarray(position, float)
        if not np.isfinite(position).all():
            return self._position
        self._samples.append((time, position))
        count = len(self._samples)
        self._samples = [s for s in self._samples if time - s[0] <= 2 * self.time_window]
        is_full = len(self._samples) < count

        before = [p for t, p in self._samples if time - t > self.time_window]
        recent = [p for t, p in self._samples if time - t <= self.time_window]
        if before and math.dist(np.mean(before, axis=0), np.mean(recent, axis=0)) > self.distance:
            self._last_movement = time
        elapsed = time - self._last_movement
        constant = self.slow
        if elapsed <= self.reset_time:
            constant = min(self.fast + (self.slow - self.fast) * (elapsed / self.reset_time) ** 2, self.slow)

        if self._interval is None and is_full and len(self._samples) > 1:
            self._interval = (self._samples[-1][0] - self._samples[0][0]) / (len(self._samples) - 1)
        if self._interval:
            weight = constant / self._interval
            self._position = (position + weight * self._position) / (1 + weight)
        else:       # not enough samples yet
            self._position = np.mean([p for _, p in self._samples], axis=0)
        return self._position
