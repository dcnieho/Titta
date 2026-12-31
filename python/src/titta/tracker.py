"""The Titta class: connection, settings, messages and data of a recording session."""
import importlib.metadata
import math
import platform
import sys
import threading
import time as _time
import warnings
from pathlib import Path

import numpy as np

from . import dummy as _dummy
from . import sdk
from .errors import SampleTimeoutError, TittaError, TrackerNotFoundError
from .eyes import get_eyes_to_use
from .io.session import Session
from .quality import last_samples
from .settings import FIXED, Settings, get_defaults
from .struct import Messages, Struct
from .time import now, to_system_time

STREAMS = {'gaze': 'gaze', 'eye_images': 'eye_image', 'external_signals': 'external_signal', 'time_sync': 'time_sync',
           'notifications': 'notification'}


class Titta:
    """A Tobii eye tracker in an experiment.

    ``settings`` is what :meth:`get_defaults` returns, after changing what is needed, or
    the name of an eye tracker model. With ``dummy=True``, the mouse is used instead of an
    eye tracker::

        settings = Titta.get_defaults('Tobii Pro Spectrum')
        tracker = Titta(settings)
        tracker.init()
        tracker.buffer.start('gaze')
        ...
        tracker.buffer.stop('gaze')
        session = tracker.collect_session_data()
        session.save('recordings/subject01')
        tracker.deinit()

    It can also be used in a ``with`` statement, which calls :meth:`init` and :meth:`deinit`::

        with Titta(settings) as tracker:
            tracker.buffer.start('gaze')
            ...
            session = tracker.collect_session_data()
        session.save('recordings/subject01')

    Messages can be sent and ``tracker.buffer`` can be used from any thread. Everything
    else should be done in the thread that has the window.
    """

    get_defaults = staticmethod(get_defaults)

    def __init__(self, settings, dummy=False):
        if isinstance(settings, str):
            settings = get_defaults(settings)
        if not isinstance(settings, Settings):
            raise TypeError('Provide the settings from Titta.get_defaults(), or the name of an eye tracker model.')
        self._settings = settings.normalized().freeze()
        self._dummy = bool(dummy)
        self._lock = threading.Lock()   # for messages
        self._buffer = None
        self._logging = None
        self._reset()

    def _reset(self):
        with self._lock:
            self._messages = Messages()
        self.calibrate_history = []
        self.eye_history = None
        self.calibration_eye = 'both'
        self.calibrated_eyes = np.zeros(2, bool)
        self.geom = Struct()
        self.eye_image_canvas_size = None

    def __enter__(self):
        if not self.is_initialized:
            self.init()
        return self

    def __exit__(self, *_):
        self.deinit()

    # ---- settings ----

    @property
    def settings(self):
        """The settings in use. Use :meth:`get_options` and :meth:`set_options` to change them."""
        return self._settings

    def get_options(self):
        """A copy of the settings, to change and pass to :meth:`set_options`."""
        return self._settings.copy()

    def set_options(self, settings):
        """Change the settings. If one cannot be used, nothing is changed.

        When connected, the options that select the eye tracker keep their value.
        """
        if not isinstance(settings, Settings):
            raise TypeError('Provide settings, as get_options() returns them.')
        settings = settings.copy()
        old = self._settings
        if self.is_initialized:
            for name in FIXED:
                setattr(settings, name, getattr(old, name))
        settings = settings.normalized()
        # Without changes, do not use the eye tracker, as that would wait if it is calibrating
        changes = [k for k in ('freq', 'tracking_mode', 'include_eye_openness_in_gaze') if getattr(settings, k) != getattr(old, k)]
        if self.is_initialized and changes:
            try:
                self._configure(settings, changes)
            except Exception:
                try:
                    self._configure(old, changes)
                except Exception as e:
                    warnings.warn(f'Could not restore the previous configuration of the eye tracker: {e}')
                raise
        self._settings = settings.freeze()

    def _configure(self, settings, changes=('freq', 'tracking_mode')):
        if 'freq' in changes:
            self._buffer.frequency = settings.freq
        if 'tracking_mode' in changes and not self._dummy:
            self._buffer.tracking_mode = settings.tracking_mode
        self._configure_eye_openness(self._buffer, settings.include_eye_openness_in_gaze)

    @staticmethod
    def _configure_eye_openness(buffer, include):
        """Returns the previous setting, or None if the eye tracker does not measure eye openness."""
        if not buffer.has_stream('eye_openness'):
            return None
        # A Fusion says it can also do this at 250 Hz, but then delivers no gaze at all
        possible = not (buffer.model == 'Tobii Pro Fusion' and buffer.frequency == 250)
        return buffer.set_include_eye_openness_in_gaze(bool(include) and possible)

    # ---- connection ----

    @property
    def is_initialized(self):
        """Whether there is a connection, so between :meth:`init` and :meth:`deinit`."""
        return self._buffer is not None

    @property
    def buffer(self):
        """The connection, with the data streams. See :class:`titta.sdk.EyeTracker`."""
        if self._buffer is None:
            raise TittaError('There is no connection to an eye tracker. Call init() first, or use Titta in a with statement.')
        return self._buffer

    def init(self, tracker=None):
        """Find the eye tracker that the settings describe, and connect to it.

        ``tracker`` skips the search. It is an address or a result of
        ``titta.sdk.find_all_eye_trackers()``.
        """
        if self.is_initialized:
            raise TittaError('Titta is already initialized.')
        self.geom = Struct()
        if self._dummy:
            buffer = _dummy.EyeTracker(self._settings.sdk_version)
            buffer.frequency = self._settings.freq
            self._buffer = buffer
            return
        settings = self._settings
        found, version = _find(settings, tracker)
        logging = _Logging(version)
        buffer = None
        try:
            buffer = sdk.EyeTracker(found)
            if settings.license_file:
                _apply_licenses(buffer, settings.license_file)
                found = buffer.info     # licences can change what the eye tracker can do
            _set(buffer, 'frequency', settings.freq, 'sampling frequency', 'tracking frequencies', settings.tracker,
                 [f'{f:g}' for f in found.supported_frequencies])
            if settings.tracking_mode:
                _set(buffer, 'tracking_mode', settings.tracking_mode, 'mode', 'tracking modes', settings.tracker,
                     [repr(m) for m in found.supported_modes],
                     ' If a mode you expect is missing, check whether the eye tracker firmware is up to date.')
            if buffer.frequency != settings.freq:
                raise TittaError(f'The eye tracker does not run at the requested sampling frequency ({settings.freq:g} Hz), '
                                 f'but at {buffer.frequency:g} Hz.')
            self._configure_eye_openness(buffer, settings.include_eye_openness_in_gaze)
            geom = Struct(display_area=buffer.display_area)
            if version == 1:
                try:
                    box = buffer.get_track_box()
                except Exception:
                    box = None      # not all eye trackers have one
                if box is not None:
                    # Size at the middle depth, in cm
                    box.half_width = float(box.front_upper_right[0] + box.back_upper_right[0]) / 20
                    box.half_height = float(box.front_upper_right[1] + box.back_upper_right[1]) / 20
                    geom.track_box = box
        except BaseException:
            if buffer is not None:
                buffer.close()
            logging.release()
            raise
        self.geom = geom
        self.eye_image_canvas_size = (600, 300) if settings.tracker == 'Tobii Pro Fusion' else None
        self._logging = logging
        self._buffer = buffer
        if tracker is None and version != settings.sdk_version:
            warnings.warn(f'SDK v2 was expected to find {found.model} ({found.serial_number}) but did not. Titta found and '
                          'connected to the tracker using SDK v1. Update Tobii Eye Tracker Manager to the latest version and '
                          'install the driver for your eye tracker if available.', stacklevel=2)

    def deinit(self):
        """Stop recording, disconnect, and forget the data of the session. It can be called more than once.

        Call :meth:`collect_session_data` before it. Returns the log messages of the Tobii SDK, if any.
        """
        buffer, self._buffer = self._buffer, None
        logging, self._logging = self._logging, None
        log = None
        try:
            if buffer is not None:
                buffer.close()
        finally:
            try:
                if logging is not None:
                    try:
                        log = logging.get()
                    finally:
                        logging.release()
            finally:
                self._reset()
        return log

    # ---- the eye tracker ----

    @property
    def system_info(self):
        """All properties of the eye tracker."""
        return self.buffer.info

    @property
    def device_name(self):
        """Name that was given to the eye tracker."""
        return self.buffer.device_name

    @property
    def serial_number(self):
        """Serial number of the eye tracker."""
        return self.buffer.serial_number

    @property
    def model(self):
        """Model of the eye tracker."""
        return self.buffer.model

    @property
    def firmware_version(self):
        """Firmware version of the eye tracker."""
        return self.buffer.firmware_version

    @property
    def runtime_version(self):
        """Runtime version of the eye tracker."""
        return self.buffer.runtime_version

    @property
    def address(self):
        """Address of the eye tracker."""
        return self.buffer.address

    @property
    def capabilities(self):
        """What the eye tracker can do, such as ``'CanDoMonocularCalibration'``."""
        return self.buffer.capabilities

    def has_cap(self, capability):
        """Whether the eye tracker can do something, such as ``'CanDoMonocularCalibration'``."""
        return capability in self.buffer.capabilities

    @property
    def supported_frequencies(self):
        """Sampling frequencies that the eye tracker can use, in Hz."""
        return self.buffer.supported_frequencies

    @property
    def supported_modes(self):
        """Tracking modes that the eye tracker can use."""
        return self.buffer.supported_modes

    @property
    def frequency(self):
        """Sampling frequency in Hz reported by the SDK. Changing it also changes ``settings.freq``.

        The ``X2-30_Compact`` reports 40 Hz here and delivers 30 gaze samples per second.
        For sample counts and timing, use :func:`titta.quality.effective_frequency` with
        ``tracker.settings``.
        """
        return self.buffer.frequency

    @frequency.setter
    def frequency(self, frequency):
        self._change('freq', 'frequency', frequency)

    @property
    def tracking_mode(self):
        """The tracking mode. Changing it also changes ``settings.tracking_mode``."""
        return self.buffer.tracking_mode

    @tracking_mode.setter
    def tracking_mode(self, mode):
        self._change('tracking_mode', 'tracking_mode', mode)

    def _change(self, name, attribute, value):
        self.buffer     # raises an error if there is no connection
        settings = self.get_options()
        setattr(settings, name, value)
        self.set_options(settings)
        # Some eye trackers (Spark) also change these by themselves, and the settings then already had this value
        if not self._dummy and getattr(self.buffer, attribute) != value:
            setattr(self.buffer, attribute, value)

    # ---- messages ----

    def send_message(self, text, time=None):
        """Store a message with a time, by default the current time.

        ``time`` is a time on the clock of the flips in seconds, such as that of a stimulus::

            stimulus.draw()
            t = win.flip()
            tracker.send_message('STIM ON', t)

        For the time of a key press, use ``titta.time.from_ptb(key.tDown)``. Do not use
        ``core.getTime()``, as that can be another clock, see ``titta.time``. Returns the time that was
        stored, which is in microseconds, as the timestamps of gaze.
        """
        return self._store_message(text, None if time is None else to_system_time(time))

    def _store_message(self, text, time=None):
        """Store a message with a time that already is in microseconds on the system clock."""
        if not isinstance(text, str):
            raise TypeError('A message must be text.')
        time = now() if time is None else time
        with self._lock:
            self._messages.append((time, text))
        if self._settings.debug_mode:
            print(f'{time}: {text}')
        return time

    def get_messages(self):
        """All messages so far, as (time, text) pairs."""
        with self._lock:
            return Messages(self._messages)

    # ---- data ----

    def wait_for(self, stream='gaze', timeout=5, require_valid=False):
        """Wait until a new sample arrives and return it. It stays in the buffer.

        ``stream`` is ``'gaze'`` or ``'eye_image'``. With ``require_valid``, wait for gaze that
        is valid for one of the calibrated eyes. Raises ``SampleTimeoutError`` after ``timeout`` seconds.
        """
        if stream not in ('gaze', 'eye_image'):
            raise ValueError("wait_for supports only 'gaze' and 'eye_image'.")
        if not (isinstance(timeout, (int, float)) and math.isfinite(timeout) and timeout >= 0):
            raise ValueError('The timeout must be a number of seconds.')
        if require_valid and stream != 'gaze':
            raise ValueError('require_valid applies only to gaze.')
        buffer = self.buffer
        # Gaze and eye openness are in the same buffer
        if not buffer.is_recording(stream) and not (stream == 'gaze' and buffer.is_recording('eye_openness')):
            raise TittaError(f'The {stream} stream is not recording. Start it before calling wait_for.')
        if require_valid and not buffer.is_recording('gaze'):
            raise TittaError('Only eye_openness is recording. Start gaze to wait for valid gaze points.')
        eyes = [e for e, use in zip(('left', 'right'), get_eyes_to_use(self)) if use]
        end = _time.perf_counter() + timeout
        first = buffer.system_timestamp + 1
        while True:
            if require_valid:
                # All samples since the last time, as a valid one can already be followed by an invalid one
                data = buffer.peek_time_range(stream, first)
                if len(data.system_time_stamp):
                    valid = np.flatnonzero(np.any([data[e].gaze_point.valid for e in eyes], axis=0))
                    if valid.size:
                        return last_samples(first_samples(data, valid[0] + 1), 1)
                    first = int(data.system_time_stamp[-1]) + 1
            else:
                data = buffer.peek_n(stream, 1)
                if len(data.system_time_stamp) and data.system_time_stamp[-1] >= first:
                    return data
            remaining = end - _time.perf_counter()
            if remaining <= 0:
                raise SampleTimeoutError(f'Timed out after {timeout:g} seconds waiting for {stream} data.')
            _time.sleep(min(.001, remaining))

    def stop_record_all(self):
        """Stop all streams, except notifications, which are recorded during the entire session."""
        for stream in ('gaze', 'eye_openness', 'eye_image', 'external_signal', 'time_sync', 'positioning'):
            if stream != 'eye_openness' or self.buffer.has_stream(stream):
                self.buffer.stop(stream)

    def clear_all_buffers(self, start=None, end=None):
        """Remove the data of all streams, or those in a range of system timestamps."""
        for stream in STREAMS.values():
            self.buffer.clear_time_range(stream, start, end)
        if start is None and end is None:
            self.buffer.clear('positioning')

    def consume_all_data(self, start=None, end=None):
        """Take the data of all streams from the buffers, or those in a range of system timestamps."""
        data = Struct({name: self.buffer.consume_time_range(stream, start, end) for name, stream in STREAMS.items()})
        if start is None and end is None:
            self.buffer.clear('positioning')    # it has no timestamps and is only for display
        return data

    def collect_session_data(self):
        """Stop recording and take all data, to add to and save.

        Returns a :class:`titta.Session` with calibrations, messages, information about the eye
        tracker and the software, settings, the log of the Tobii SDK, and data of all streams.
        """
        buffer = self.buffer
        self.stop_record_all()
        session = Session(
            calibration=list(self.calibrate_history),
            messages=self.get_messages(),
            system_info=buffer.info,
            software_info=_software_info(buffer),
            geometry=Struct(self.geom),
            settings=Struct(self._settings))
        session.tobii_log = self._logging.get() if self._logging else None
        session.data = self.consume_all_data()
        return session

    # ---- calibration ----

    def calibrate(self, win, eye=None, *, flag=3, previous=None):
        """Position the participant, calibrate, and validate the calibration.

        ``win`` is the PsychoPy window for the participant, or a pair of windows of which the
        second is for the operator. The participant then only sees what is needed, and the
        operator also sees live gaze and eye images. With one window, both look at that.

        ``eye`` is ``'both'`` (default), ``'left'`` or ``'right'``. With previous calibrations,
        the default is the eye of the one that was selected.

        ``previous`` is what an earlier call returned. Its calibrations can then be chosen
        again, and the selected one is loaded.

        ``flag`` is only needed to calibrate the eyes one after the other. Use 1 for the first
        eye, to enter calibration mode but not leave it, and 2 for the second eye, to only leave
        it. The default, 3, does both. When also using ``previous``, the calibration of the
        first eye should not be replaced, as loading one for the second eye would undo that.

        Returns a :class:`titta.Struct` with all attempts, ``selected_cal`` (the number of the
        attempt that is in use, counted from 1, or NaN) and ``was_skipped``. It is also added
        to ``tracker.calibrate_history``, which is stored with the session. With a dummy eye
        tracker, nothing is shown and None is returned.

        These keys work on all screens:

        - shift-escape: stop, which raises :class:`titta.CalibrationAborted`
        - shift-s: skip. If nothing was calibrated yet, the eye tracker keeps the calibration
          that it had
        - shift-d, shift-o: save an image of the participant's or operator's screen in the
          current folder

        While points are shown:

        - escape: back to the setup screen
        - r: start again with the first point
        - backspace: show the current point again, if its data are not being collected yet
        - space: accept the current point, see ``settings.cal.auto_pace``

        The setup and results screens have buttons, which show their keys. These can be changed
        in ``settings.ui.button``. Buttons that are not visible can still be used with their key.
        On the results screen with two windows, holding shift while switching gaze on also shows
        it to the participant.
        """
        self.buffer     # an error if there is no connection
        if self._dummy:
            return None
        from .ui.standard import calibrate
        return calibrate(self, win, eye, flag, previous)

    def calibrate_advanced(self, win, eye=None, *, previous=None, controller=None):
        """Position the participant, calibrate and validate, for participants who cannot follow instructions.

        ``win`` is a pair of PsychoPy windows, for the participant and for the operator. The
        operator decides which point is shown when, sees immediately how good the data are,
        and can collect or remove the data of single points.

        ``eye`` is ``'both'`` (default), ``'left'`` or ``'right'``. With a previous calibration,
        the default is its eye.

        ``previous`` is what an earlier call returned. Its selected calibration is loaded, to
        be validated again and used, or replaced.

        ``controller`` calibrates or validates automatically when the operator switches it on.
        It is an object with the methods of :class:`titta.Controller`.

        Returns a :class:`titta.Struct` with all attempts, ``selected_cal`` and ``was_skipped``.
        ``selected_cal`` has two numbers, which count from 1:
        ``attempt[selected_cal[0] - 1].cal[selected_cal[1] - 1]`` is the calibration in use. If the
        second is 0, there is none, and the eye tracker uses its default. The result is also
        added to ``tracker.calibrate_history``, which is stored with the session. With a dummy
        eye tracker, nothing is shown and None is returned.

        The settings are in ``settings.advcal`` and ``settings.ui.advcal``, and for the buttons in
        ``settings.ui.button.advcal``. A ``point_notify_function`` in ``settings.advcal.cal`` or
        ``settings.advcal.val`` is told what happens, see :class:`titta.PointEvent`.

        **Points.** Click a point on the operator's screen or press its number to show it and
        collect its data. More points can be clicked while the eye tracker is busy, and these
        are then done one after the other. Do the same with shift held down to remove the data
        of a point. If that point is queued or shown again, the first time only cancels that and
        keeps its data. What is not possible while the eye tracker is busy is ignored, and its
        button is grey.

        **Keys.** These always work:

        - shift-escape: stop, which raises :class:`titta.CalibrationAborted`
        - shift-s: skip. The calibration that is active stays in use
        - shift-d, shift-o: save an image of the participant's or operator's screen in the
          current folder
        - escape: cancel all queued points

        The keys of the buttons can be changed in the settings. By default:

        - space: use the current calibration and continue
        - m: change between calibration and validation
        - enter: compute a calibration from the points that were collected. With shift: do that
          automatically from now on, or no longer
        - d: remove the calibration and all data for it
        - s: menu to save the current calibration (+), or load one that was saved
        - c: menu to change the eye. The button is not visible by default
        - e: show the eye images
        - g: show gaze to the operator. With shift: also to the participant
        - h: show the head of the participant. With shift: also to the participant. The display
          can be moved and resized with the mouse, with shift to keep its proportions
        - p: plots of the validation data
        - a: switch the controller on or off

        Please cite this article when you use this function: Niehorster, D.C., Whitham, W., Lake,
        B.R., Schapiro, S.J., Andolina, I.M. & Yorzinski, J.L. (2024). Enhancing eye tracking for
        nonhuman primates and other subjects unable to follow instructions: Adaptive calibration
        and validation of Tobii eye trackers with the Titta toolbox. Behavior Research Methods.
        https://doi.org/10.3758/s13428-024-02540-y
        """
        self.buffer     # an error if there is no connection
        if self._dummy:
            return None
        from .ui.advanced import calibrate_advanced
        return calibrate_advanced(self, win, eye, previous, controller)


class _Logging:
    """The log of the SDK is shared by everything in this process. The last user stops and empties it, if Titta started it."""
    _lock = threading.Lock()
    _users = {}
    _owned = {}

    def __init__(self, version):
        with self._lock:
            if not self._users.get(version):
                self._owned[version] = not sdk.is_logging(version)
                if self._owned[version] and not sdk.start_logging(version):
                    raise TittaError('Could not start the log of the Tobii SDK.')
            self._users[version] = self._users.get(version, 0) + 1
        self.version = version
        self.start = sdk.module(version).get_system_timestamp()

    def get(self):
        """Log since the start of this session."""
        log = sdk.get_log(self.version)
        keep = log.system_time_stamp >= self.start
        return Struct({k: log[k][keep] if isinstance(log[k], np.ndarray) else [x for x, use in zip(log[k], keep) if use]
                       for k in log})

    def release(self):
        with self._lock:
            self._users[self.version] -= 1
            if not self._users[self.version] and self._owned[self.version]:
                sdk.stop_logging(self.version)
                sdk.get_log(self.version, True)


def _find(settings, tracker):
    """Find the eye tracker. Returns its discovery result and the version of the SDK."""
    if tracker is None:
        versions = [settings.sdk_version]
        if settings.sdk_version == 2 and settings.allow_sdk_fallback:
            versions.append(1)
        address = None
    elif isinstance(tracker, str):
        versions, address = [settings.sdk_version], tracker
    else:
        address, version = sdk.connection(tracker)
        versions = [version]
    seen = []
    for version in versions:
        try:
            sdk.module(version)
        except ImportError as e:
            if version == versions[0]:
                raise
            seen.append(f'SDK v{version} unavailable ({e})')
            continue
        attempts = 1 if address else min(settings.num_tries, 2) if version == 2 else settings.num_tries
        for attempt in range(attempts):
            if attempt:
                waits = np.atleast_1d(settings.connect_retry_wait)
                _time.sleep(float(waits[min(attempt, len(waits)) - 1]))
            if address:
                found = [sdk.get_eye_tracker_from_address(address, version)]
            else:
                try:
                    found = sdk.find_all_eye_trackers(version)
                except Exception as e:
                    if version == versions[0]:
                        raise
                    seen.append(f'SDK v{version} discovery failed ({e})')
                    break
            seen += [f'SDK v{version}: {t.model} ({t.serial_number})' for t in found]
            match = _select(found, settings)
            if match is not None:
                return match, version
    detail = ', '.join(dict.fromkeys(seen)) or 'No eye trackers found.'
    if address:
        detail = f'At {address}. {detail}'
    if settings.serial_number:
        detail = f'Requested serial {settings.serial_number}. {detail}'
    raise TrackerNotFoundError(f'Could not find {settings.tracker}. {detail}')


def _select(found, settings):
    matches = [t for t in found if t.model == settings.tracker]
    serial = settings.serial_number
    if len(matches) > 1 and not serial:
        raise TittaError(f'Multiple {settings.tracker} trackers found. Specify a serial number.')
    if serial and (not serial.startswith('*') or len(matches) > 1):
        matches = [t for t in matches if t.serial_number == serial.removeprefix('*')]
    if len(matches) > 1:
        raise TittaError('Multiple trackers match the requested model and serial number.')
    return matches[0] if matches else None


def _apply_licenses(buffer, files):
    files = [files] if isinstance(files, (str, Path)) else list(files)
    results = buffer.apply_licenses([Path(f).read_bytes() for f in files])
    failed = [f'  {r} ({f})' for r, f in zip(results, files) if r != 'TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_OK']
    if failed:
        raise TittaError("The following provided license(s) couldn't be applied:\n" + '\n'.join(failed))


def _set(buffer, name, value, what, plural, model, possible, hint=''):
    try:
        setattr(buffer, name, value)
    except Exception as e:
        raise TittaError(f'Error setting tracker {what} to {value!r}. Possible {plural} for this {model} are '
                         f'[{", ".join(possible)}].{hint}\n{e}') from e


def first_samples(data, count):
    """The first samples of all columns of a stream."""
    return Struct({k: first_samples(data[k], count) if isinstance(data[k], Struct) else data[k][:count] for k in data})


def _software_info(buffer):
    def version(package):
        try:
            return importlib.metadata.version(package)
        except importlib.metadata.PackageNotFoundError:
            return ''
    from . import __version__
    return Struct(
        platform=platform.platform(), python_version=platform.python_version(),
        psychopy_version=version('psychopy'), psychtoolbox_version=version('psychtoolbox'),
        titta_version=__version__, tobii_sdk_version=version('TittaPy'),
        titta_py_file=Path(getattr(sys.modules.get(f'TittaPy_v{buffer.sdk_major_version}'), '__file__', '') or '').name,
        lsl_version=version('TittaLSLPy'))
