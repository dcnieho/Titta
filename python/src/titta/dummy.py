"""An eye tracker that does not exist, for developing experiments without one.

Gaze is where the mouse is. A pressed left or right mouse button makes the gaze of that eye
invalid, the middle button that of both. It can also be played back from a recording.
"""
import atexit
import os
import sys
import threading
import weakref

import numpy as np

from . import sdk
from .errors import ClosedError, TittaError
from .struct import Struct
from .time import now

QUEUE_SIZE = 100000     # 50 s of a 1000 Hz mouse
DRAIN_INTERVAL = .1     # s
STREAMS = ('gaze', 'eye_openness', 'eye_image', 'external_signal', 'time_sync', 'positioning', 'notification')


class EyeTracker:
    """Has the methods of :class:`titta.sdk.EyeTracker`. Only the gaze stream delivers data."""

    def __init__(self, sdk_version=None):
        self.sdk_major_version = sdk_version or (sdk.available_sdks() or [None])[0]
        # Rows with start and end in ms after the start of recording, during which there are no samples
        self.missing_intervals = np.empty((0, 2))
        # Gaze of a recording (session.data.gaze) to play back, instead of using the mouse
        self.replay_gaze = None
        self._frequency = 60.
        self._history = _History()
        self._calibrating = False
        self._closed = False

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    @property
    def closed(self):
        return self._closed

    def _check(self, stream=None):
        if self._closed:
            raise ClosedError('This eye tracker connection is closed.')
        if stream is not None and stream not in STREAMS:
            raise ValueError(f'Requested stream "{stream}" is not recognized. Supported streams are: {", ".join(STREAMS)}')
        return stream == 'gaze'

    def close(self):
        self._closed = True
        self._history.stop()

    # ---- properties ----

    @property
    def sdk_version(self):
        return sdk.sdk_version(self.sdk_major_version)

    @property
    def system_timestamp(self):
        return now()

    @property
    def info(self):
        self._check()
        return Struct(model='Dummy', sdk_version=self.sdk_version, sdk_major_version=self.sdk_major_version,
                      frequency=self._frequency, capabilities=self.capabilities)

    device_name = serial_number = firmware_version = runtime_version = address = tracking_mode = ''
    model = 'Dummy'
    capabilities = ['CanDoMonocularCalibration']
    supported_modes = []
    display_area = None

    @property
    def supported_frequencies(self):
        return np.empty(0)

    @property
    def frequency(self):
        self._check()
        return self._frequency

    @frequency.setter
    def frequency(self, frequency):
        self._check()
        if not (np.isfinite(frequency) and frequency > 0):
            raise ValueError('The frequency must be a positive number.')
        if self._history.recording:
            raise TittaError('Stop recording before changing the frequency.')
        self._frequency = float(frequency)

    def get_track_box(self):
        return None

    def apply_licenses(self, licenses):
        return []

    def clear_licenses(self):
        pass

    # ---- calibration, which does nothing ----

    def enter_calibration_mode(self, do_monocular):
        self._check()
        self._calibrating = True
        return True

    def is_in_calibration_mode(self, issue_error_if_not=None):
        return self._calibrating

    def leave_calibration_mode(self, force=None):
        self._calibrating = False
        return True

    def calibration_collect_data(self, coordinates, eye=None):
        pass

    def calibration_discard_data(self, coordinates, eye=None):
        pass

    def calibration_compute_and_apply(self):
        pass

    def calibration_get_data(self):
        pass

    def calibration_apply_data(self, calibration_data):
        pass

    def calibration_get_status(self):
        return ''

    def calibration_retrieve_result(self):
        return None

    # ---- streams ----

    def has_stream(self, stream):
        return self._check(stream)

    def set_include_eye_openness_in_gaze(self, include):
        return False

    def start(self, stream, initial_buffer_size=None, as_gif=None):
        if not self._check(stream):
            return False
        self._history.start(self._frequency, initial_buffer_size or 4096, self.missing_intervals, self.replay_gaze)
        return True

    def eye_images_as_gif(self):
        return False

    def is_recording(self, stream):
        return self._check(stream) and self._history.recording

    def consume_n(self, stream, n=None, side=None):
        return self._read(stream, self._history.count(n, side or 'start'), True)

    def consume_time_range(self, stream, start=None, end=None):
        return self._read(stream, self._history.range(*sdk._range(start, end)), True)

    def peek_n(self, stream, n=None, side=None):
        return self._read(stream, self._history.count(1 if n is None else n, side or 'end'), False)

    def peek_time_range(self, stream, start=None, end=None):
        return self._read(stream, self._history.range(*sdk._range(start, end)), False)

    def _read(self, stream, select, consume):
        return self._history.read(select, consume) if self._check(stream) else _empty(stream)

    def clear(self, stream):
        if self._check(stream):
            self._history.read(self._history.range(None, None), True, False)

    def clear_time_range(self, stream, start=None, end=None):
        if self._check(stream):
            self._history.read(self._history.range(*sdk._range(start, end)), True, False)

    def stop(self, stream, clear_buffer=None):
        if not self._check(stream):
            return False
        self._history.stop()
        if clear_buffer:
            self.clear(stream)
        return True


class _History:
    """Samples of the dummy gaze.

    Psychtoolbox records the mouse in a queue, also while Python is busy with something
    else. Samples are made from it when they are read, and by a thread that keeps the
    queue from getting full, as Python crashes if that happens.
    """
    # Columns for the mouse: time, x, y, left valid, right valid, 0
    # Columns for playback: time, row in the recording, three unused, number of the recording

    def __init__(self):
        self._lock = threading.RLock()
        self._samples = np.zeros((0, 6))
        self._n = 0
        self._sources = []
        self.recording = False
        self._mouse = None
        self._thread = self._wake = None
        this = weakref.ref(self)    # atexit should not keep this object alive
        self._at_exit = lambda: this() and this().stop()

    def start(self, frequency, capacity, missing, replay):
        with self._lock:
            if self.recording:
                return
            missing = np.asarray(missing, np.float64).reshape(-1, 2) * 1000
            if not (np.isfinite(missing).all() and (missing >= 0).all() and (missing[:, 0] <= missing[:, 1]).all()):
                raise ValueError('missing_intervals must be rows with a start and an end in ms, in that order.')
            if capacity > len(self._samples):
                self._grow(int(capacity))
            self._missing, self._frequency, self._next = missing, frequency, 0
            # Keep only the recordings of which there still are samples
            used = np.unique(self._samples[:self._n, 5]).astype(int)
            used = used[used > 0]
            for new, old in enumerate(used, 1):
                self._samples[:self._n, 5][self._samples[:self._n, 5] == old] = new
            self._sources = [self._sources[k - 1] for k in used]
            self._replay = None
            if replay is not None:
                t = np.atleast_1d(replay.system_time_stamp)
                if not t.size or (np.diff(t) < 0).any():
                    raise ValueError('Gaze to play back must have samples, in the order of their timestamps.')
                self._replay = (t - t[0]).astype(np.float64)
                self._sources.append(replay)
            else:
                self._mouse = _Mouse()
            self._origin = now()
            self.recording = True
            if self._mouse:
                self._wake = threading.Event()
                self._thread = threading.Thread(target=_drain, args=(weakref.ref(self), self._wake),
                                                name='titta dummy mouse', daemon=True)
                self._thread.start()
                atexit.register(self._at_exit)

    def stop(self):
        with self._lock:
            if not self.recording:
                return
            try:
                self._update()
            finally:
                self.recording = False
                thread, self._thread = self._thread, None
                if self._mouse:
                    self._wake.set()
                    atexit.unregister(self._at_exit)
                    mouse, self._mouse = self._mouse, None
                    mouse.release()
        if thread and thread is not threading.current_thread():
            thread.join(1)

    def __del__(self):
        try:
            self.stop()
        except Exception:
            pass

    # ---- reading ----

    def count(self, n, side):
        """Select a number of samples."""
        if side not in ('start', 'end'):
            raise ValueError(f'Requested buffer side "{side}" is not recognized. It is "start" or "end".')
        n = sdk.sample_count(n)

        def select():
            k = self._n if n is None else min(self._n, n)
            return slice(0, k) if side == 'start' else slice(self._n - k, self._n)
        return select

    def range(self, start, end):
        """Select samples by time. Both ends are included."""
        def select():
            t = self._samples[:self._n, 0]
            a = 0 if start is None else np.searchsorted(t, start, 'left')
            b = self._n if end is None else np.searchsorted(t, end, 'right')
            return slice(int(a), int(max(a, b)))
        return select

    def read(self, select, consume, output=True):
        with self._lock:
            self._update()
            part = select()
            data = self._make(self._samples[part].copy()) if output else None
            if consume and part.stop > part.start:
                rest = self._samples[part.stop:self._n].copy()
                self._samples[part.start:part.start + len(rest)] = rest
                self._n = part.start + len(rest)
            return data

    def _make(self, rows):
        n = len(rows)
        data = _gaze(n)
        data.device_time_stamp[:] = data.system_time_stamp[:] = rows[:, 0]
        for eye, column in (('left', 3), ('right', 4)):
            point = data[eye].gaze_point
            point.valid[:] = (rows[:, column] > 0) & np.isfinite(rows[:, 1:3]).all(axis=1)
            point.available[:] = True
            point.on_display_area[point.valid] = rows[point.valid, 1:3]
        for k, source in enumerate(self._sources, 1):
            to = np.flatnonzero(rows[:, 5] == k)
            if to.size:
                _copy_recorded(data, source, to, rows[to, 1].astype(int), n)
        return data

    # ---- making samples ----

    def _grow(self, size):
        samples = np.zeros((size, 6))
        samples[:self._n] = self._samples[:self._n]
        self._samples = samples

    def _update(self):
        if not self.recording:
            return
        if self._replay is not None:
            last = int(np.searchsorted(self._replay, now() - self._origin, 'right'))
            rows = np.zeros((last - self._next, 6))
            rows[:, 0] = self._replay[self._next:last]
            rows[:, 1] = np.arange(self._next, last)
            rows[:, 5] = len(self._sources)
            self._next = last
            self._append(rows)
            return
        until = now()
        for time in self._mouse.events():
            self._sample(time)
            self._mouse.apply()
        self._sample(until)

    def _sample(self, until):
        # Times follow from the number of the sample, so that rounding errors do not add up
        end = int(np.ceil((until - self._origin) * self._frequency / 1e6))
        if end > self._next:
            rows = np.zeros((end - self._next, 6))
            rows[:, 0] = np.round(np.arange(self._next, end) * 1e6 / self._frequency)
            rows[:, 1:5] = self._mouse.state()
            self._next = end
            self._append(rows)

    def _append(self, rows):
        # Missing samples are not in the buffer, unlike invalid ones
        for a, b in self._missing:
            rows = rows[(rows[:, 0] < a) | (rows[:, 0] >= b)]
        if len(rows):
            rows[:, 0] += self._origin
            if self._n + len(rows) > len(self._samples):
                self._grow(max(self._n + len(rows), 2 * len(self._samples)))
            self._samples[self._n:self._n + len(rows)] = rows
            self._n += len(rows)


def _drain(history, wake):
    """Runs in a thread. It does not keep the history alive."""
    while not wake.wait(DRAIN_INTERVAL):
        h = history()
        if h is None:
            return
        # Do not wait for the lock: whoever has it empties the queue, or stops this thread
        if h._lock.acquire(blocking=False):
            try:
                h._update()
            finally:
                h._lock.release()
        del h


class _Mouse:
    """The mouse, recorded with a queue of Psychtoolbox."""

    def __init__(self):
        try:
            from psychtoolbox import GetSecs, PsychHID
        except ImportError as e:
            raise TittaError('Using the mouse as gaze needs the package psychtoolbox, which PsychoPy installs. '
                             'Without it, set buffer.replay_gaze to use recorded gaze.') from e
        self._hid, self._clock = PsychHID, GetSecs
        mice = [d for d in PsychHID('Devices', 1) if d['usagePageValue'] == 1 and d['usageValue'] == 2]
        if not mice:
            raise TittaError('Psychtoolbox found no mouse.')
        self._device = int(mice[0]['index'])
        if self._has_queue():
            raise TittaError(
                'Cannot use the mouse as gaze: there already is a Psychtoolbox event queue for this mouse, made by your '
                "code or by another dummy eye tracker. Either release it first (PsychHID('KbQueueRelease', "
                f'{self._device}), or stop recording gaze in the other one), or set buffer.replay_gaze to use recorded gaze.')
        self._screens = _screens()
        self._pos = _mouse_position()
        self._buttons = _mouse_buttons()
        self._event = None
        # Psychtoolbox refuses to record positions on macOS, see ``events``
        PsychHID('KbQueueCreate', self._device, None, 0 if sys.platform == 'darwin' else 2, QUEUE_SIZE)
        try:
            PsychHID('KbQueueStart', self._device)
            self._offset = now() - GetSecs() * 1e6 if os.name != 'nt' else 0
            self._start = GetSecs()
        except BaseException:
            self.release()
            raise

    def _has_queue(self):
        # Count the events first, as getting one removes it from the queue. Without
        # a queue, the event is None, and otherwise it is an empty array.
        if self._hid('KbQueueFlush', self._device, 0) > 0:
            return True
        return self._hid('KbQueueGetEvent', self._device)[0] is not None

    def events(self):
        """Yield the time of each event. Its effect is applied by ``apply``."""
        if sys.platform == 'darwin':    # no positions in the queue there
            self._pos = _mouse_position()
        # Only those that are there now, so that a mouse that keeps moving does not keep us here
        for _ in range(int(self._hid('KbQueueFlush', self._device, 0))):
            event = self._hid('KbQueueGetEvent', self._device)[0]
            if not isinstance(event, dict):
                return
            if event['Time'] >= self._start:
                self._event = event
                yield event['Time'] * 1e6 + self._offset

    def apply(self):
        event = self._event
        if event['Type'] == 1:
            self._pos = event['X'], event['Y']
        elif event['Type'] == 0 and 1 <= event['Keycode'] <= 3:
            self._buttons[int(event['Keycode']) - 1] = bool(event['Pressed'])

    def state(self):
        """Position on the screen as a fraction, and which eyes are valid."""
        if self._pos is None:
            return np.nan, np.nan, 0, 0
        x, y = self._pos
        left, right, middle = self._buttons if not sys.platform.startswith('linux') else \
            (self._buttons[0], self._buttons[2], self._buttons[1])
        for x0, y0, w, h in self._screens:
            if x0 <= x < x0 + w and y0 <= y < y0 + h:
                return (x - x0) / w, (y - y0) / h, not (left or middle), not (right or middle)
        return np.nan, np.nan, 0, 0

    def release(self):
        try:
            self._hid('KbQueueStop', self._device)
        finally:
            self._hid('KbQueueRelease', self._device)


def _screens():
    try:
        import pyglet
    except ImportError as e:
        raise TittaError('Using the mouse as gaze needs PsychoPy. Without it, set buffer.replay_gaze to use recorded gaze.') from e
    display = (pyglet.canvas if hasattr(pyglet, 'canvas') else pyglet.display).get_display()
    return [(s.x, s.y, s.width, s.height) for s in display.get_screens()]


def _mouse_buttons():
    """Which buttons are down, in the order of the numbers that Psychtoolbox gives them on this system."""
    if os.name == 'nt':
        import ctypes
        left, right, middle = (bool(ctypes.WinDLL('user32').GetAsyncKeyState(k) & 0x8000) for k in (1, 2, 4))
    else:
        try:    # only known for the windows of PsychoPy
            from psychopy import event
            left, middle, right = map(bool, event.mouseButtons)
        except Exception:
            return [False] * 3
    return [left, middle, right] if sys.platform.startswith('linux') else [left, right, middle]


def _mouse_position():
    """Position on the desktop, or None if it is not known until the mouse moves."""
    if os.name == 'nt':
        import ctypes
        from ctypes import wintypes
        point = wintypes.POINT()
        return (point.x, point.y) if ctypes.WinDLL('user32').GetCursorPos(ctypes.byref(point)) else None
    try:
        from psychopy import visual
        window = visual.window.openWindows[0]()
        x, y = window.winHandle._mouse_x, window.winHandle._mouse_y
        x0, y0 = window.winHandle.get_location()
        return x0 + x, y0 + window.winHandle.height - y
    except Exception:
        return None


def _gaze(n):
    """Gaze without any measurements."""
    def eye():
        nan = lambda *shape: np.full((n, *shape), np.nan, np.float32)
        no = lambda: np.zeros(n, bool)
        return Struct(
            gaze_point=Struct(on_display_area=nan(2), in_user_coords=nan(3), valid=no(), available=no()),
            pupil=Struct(diameter=nan(), valid=no(), available=no()),
            gaze_origin=Struct(in_user_coords=nan(3), valid=no(), available=no()),
            eye_openness=Struct(diameter=nan(), valid=no(), available=no()))
    return Struct(device_time_stamp=np.zeros(n, np.int64), system_time_stamp=np.zeros(n, np.int64), left=eye(), right=eye())


def _empty(stream):
    """What the eye tracker returns if there are no samples."""
    ints = lambda *names: Struct({name: np.empty(0, np.int64) for name in names})
    if stream == 'eye_openness':
        return _gaze(0)
    if stream == 'positioning':
        return Struct({eye: Struct(user_position=np.empty((0, 3), np.float32), valid=np.empty(0, bool)) for eye in ('left', 'right')})
    if stream == 'time_sync':
        return ints('system_request_time_stamp', 'device_time_stamp', 'system_response_time_stamp')
    if stream == 'notification':
        return Struct(ints('system_time_stamp'), notification=[], explanation=[], value=[])
    out = ints('device_time_stamp', 'system_time_stamp')
    if stream == 'external_signal':
        out.value, out.change_type = np.empty(0, np.uint32), np.empty(0, np.uint8)
    else:
        for name in ('region_id', 'region_top', 'region_left', 'type', 'camera_id', 'is_gif', 'image'):
            out[name] = [] if name in ('type', 'image') else np.empty(0, bool if name == 'is_gif' else np.int32)
    return out


def _copy_recorded(data, source, to, rows, n):
    """Copy recorded samples. Only their system time is new."""
    for name in source:
        value = source[name]
        if isinstance(value, Struct):
            if name not in data:
                data[name] = Struct()
            _copy_recorded(data[name], value, to, rows, n)
        elif name != 'system_time_stamp' and isinstance(value, np.ndarray) and value.size:
            if to.size == n:
                data[name] = value[rows]
            else:
                # Samples of the mouse and of different recordings can be in the buffer together
                if name not in data or data[name].dtype != value.dtype:
                    fill = np.nan if value.dtype.kind == 'f' else 0
                    old = data[name] if name in data else None
                    data[name] = np.full((n, *value.shape[1:]), fill, value.dtype)
                    if old is not None:
                        data[name][:] = old
                data[name][to] = value[rows]
