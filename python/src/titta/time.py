"""Times.

Functions that tell Titta when something happened, such as ``send_message``, take times on the clock of the flips,
in seconds, as returned by ``win.flip()``. That clock is ``psychopy.logging.defaultClock``. For other times:

- For the current time, leave out the time in ``send_message``. For the current time on the clock of the flips,
  use ``logging.defaultClock.getTime()``, with ``logging`` from ``psychopy``.
- ``key.tDown`` of a key press is a time of Psychtoolbox, use :func:`from_ptb`.
- Do not use ``core.getTime()``. PsychoPy can use another clock for the flips, and does so in each experiment that is
  made with Builder. The two then differ by seconds.
- Do not use a clock of your own, such as ``core.Clock()``. Titta cannot know when it was last reset.

Timestamps in the data are in whole microseconds on the system clock of the Tobii SDK, and so are the time ranges
of ``tracker.buffer``. Use :func:`to_system_time` to get these for the time of a flip.

On Windows, PsychoPy and Psychtoolbox use the same clock as the Tobii SDK. On Linux and macOS
their clocks differ, and are converted with an offset that is measured.
"""
import functools
import math
import numbers
import os

_sources = {}   # functions that read a clock, looked up once
_MAX_AHEAD = 500000     # a time further in the future is from another clock. Times can be as old as the user wants


def now():
    """The current time on the system clock, in microseconds."""
    return _source('tobii')()


def from_ptb(seconds):
    """The time on the clock of the flips for one of Psychtoolbox, such as ``psychtoolbox.GetSecs()`` or that of a key press.

    Both are in seconds.
    """
    return _convert(seconds, 'psychtoolbox', 'psychopy') - _psychopy_start()


def to_system_time(seconds):
    """The time on the system clock, in microseconds, for a time on the clock of the flips in seconds, as ``win.flip()`` returns.

    Do not use ``core.getTime()``, which can be another clock. See the top of this module.
    """
    if isinstance(seconds, bool) or not isinstance(seconds, numbers.Real):
        raise TypeError(f'{seconds!r} is not a time. Use a time in seconds, as win.flip() returns.')
    if math.isfinite(seconds) and seconds >= 0:
        time = flip_time(seconds)
        if time <= now() + _MAX_AHEAD:
            return time
    raise ValueError(f'{seconds!r} is not a time on the clock of the flips in seconds, as win.flip() returns. For a time of '
                     'Psychtoolbox, such as key.tDown, use titta.time.from_ptb. Do not use core.getTime() or a clock of '
                     'your own, but psychopy.logging.defaultClock.getTime().')


def flip_time(seconds):
    """As :func:`to_system_time`, without the checks. For what ``win.flip()`` returned to Titta itself."""
    return round(_convert(seconds + _psychopy_start(), 'psychopy', 'tobii') * 1e6)


def _psychopy_start():
    # win.flip() counts from here. Look it up each time, as Builder replaces this clock, and changes it after a pause
    from psychopy import logging
    return logging.defaultClock.getLastResetTime()


def _source(name):
    if name not in _sources:
        if name == 'tobii':
            from . import sdk
            _sources[name] = sdk.module().get_system_timestamp
        elif name == 'psychtoolbox':
            from psychtoolbox import GetSecs
            _sources[name] = GetSecs
        else:
            from psychopy.clock import getTime
            _sources[name] = getTime
    return _sources[name]


def _read(name):
    time = _source(name)()
    return time / 1e6 if name == 'tobii' else time


def _convert(seconds, clock, to):
    return float(seconds) if os.name == 'nt' else _convert_measured(float(seconds), clock, to)


@functools.lru_cache(10000)
def _convert_measured(seconds, clock, to):
    # Remembered, so that the same time always gives the same result, such as for the end of a stimulus and the start of the next
    return seconds + _offset(clock, to)


def _offset(clock, to):
    """What to add to the time of one clock to get that of another, in seconds, from the fastest of three measurements."""
    best = None
    for _ in range(3):
        before = _read(clock)
        other = _read(to)
        after = _read(clock)
        if best is None or after - before < best[0]:
            best = after - before, other - (before + after) / 2
    return best[1]
