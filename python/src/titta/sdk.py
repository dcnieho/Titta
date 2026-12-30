"""Finding and using eye trackers with the Tobii SDK, through TittaPy.

There are two versions of the SDK. Version 2 is for recent eye trackers, version 1 for
older ones. Both can be used at the same time.
"""
import importlib
import numbers
import re
import sys
import threading
import warnings

import numpy as np

from .errors import ClosedError, TittaError
from .struct import Struct, get

VERSIONS = (2, 1)   # in order of preference
_modules = {}


def module(version=None):
    """The TittaPy module for a version of the SDK, or for the preferred one that is available."""
    if version is None:
        error = None
        for version in VERSIONS:
            try:
                return module(version)
            except ImportError as e:
                error = error or e
        raise error
    if version not in VERSIONS:
        raise ValueError(f'Unknown version of the Tobii SDK: {version!r}. It is 1 or 2.')
    if version not in _modules:
        try:
            _modules[version] = importlib.import_module(f'TittaPy_v{version}')
        except ImportError as e:
            raise ImportError(f'Could not load TittaPy for version {version} of the Tobii SDK: {e}') from e
    return _modules[version]


def available_sdks():
    """Versions of the SDK that can be loaded, in order of preference."""
    out = []
    for version in VERSIONS:
        try:
            module(version)
            out.append(version)
        except ImportError:
            pass    # not installed, or a library that it needs is missing
    return out


def sdk_version(version=None):
    """Full version number of the Tobii SDK."""
    return module(version).get_SDK_version()


def find_all_eye_trackers(version=None):
    """Find eye trackers with all available versions of the SDK, or only the given one.

    An eye tracker that is found with both is listed once, with its address for each
    version in ``available_sdks`` and ``available_addresses``. Pass one of the results
    to ``Titta.init`` or :class:`EyeTracker` to connect to it.
    """
    versions = available_sdks() if version is None else [version]
    if not versions:
        module()    # raises an error that tells what is wrong
    trackers = []
    for v in versions:
        _merge(trackers, [_info(d, v) for d in module(v).find_all_eye_trackers()])
    return trackers


def get_eye_tracker_from_address(address, version=None):
    """Information about the eye tracker at an address.

    Without ``version``, version 1 of the SDK is tried if version 2 cannot find it.
    """
    versions = available_sdks() if version is None else [version]
    if not versions:
        module()
    for v in versions:
        try:
            return _info(module(v).get_eye_tracker_from_address(address), v)
        except Exception as e:
            unavailable = re.search('TOBII_RESEARCH_STATUS_SE_(NOT_AVAILABLE|CONNECTION_FAILED|NOT_SUPPORTED)', str(e))
            if v == versions[-1] or not (unavailable or address.startswith('tet-tcp://')):
                raise
            error = e
    raise error


def start_logging(version=None, initial_buffer_size=None):
    """Start recording the log of the SDK. It is shared by all connections in this process."""
    return module(version).start_logging(initial_buffer_size)


def get_log(version=None, clear=False):
    """Log messages and stream errors, in columns."""
    return _log(module(version).get_log(clear))


def stop_logging(version=None):
    """Stop recording the log of the SDK."""
    module(version).stop_logging()


def is_logging(version=None):
    """Whether the log of the SDK is being recorded."""
    return module(version).is_logging()


def connection(tracker, version=None):
    """Address and SDK version to use for a discovery result."""
    if not all(k in tracker for k in ('address', 'sdk_major_version')):
        raise TittaError('Expected one eye tracker from titta.sdk.find_all_eye_trackers().')
    if version is None or version == tracker.sdk_major_version:
        return tracker.address, int(tracker.sdk_major_version)
    versions = get(tracker, 'available_sdks', [])
    if version not in versions:
        raise TittaError(f'This eye tracker was not found with version {version} of the SDK.')
    return tracker.available_addresses[versions.index(version)], version


class EyeTracker:
    """A connection to an eye tracker, with access to its data streams.

    ``tracker`` is a result of :func:`find_all_eye_trackers` or an address. The streams
    are ``gaze``, ``eye_openness``, ``eye_image``, ``external_signal``, ``time_sync``,
    ``positioning`` and ``notification``. Notifications are recorded from the start.

    ``peek`` methods leave the data in the buffer, ``consume`` methods remove them. Data
    have the same structure as in a session file, with a row for each sample.
    """

    def __init__(self, tracker, sdk_version=None):
        self._lock = threading.Lock()
        self._native = None
        if isinstance(tracker, str):
            address = tracker
            if sdk_version is None:
                module()    # raises an error if there is none
                sdks = available_sdks()
                sdk_version = 1 if address.startswith('tet-tcp://') and 1 in sdks else sdks[0]
        else:
            address, sdk_version = connection(tracker, sdk_version)
        self.sdk_major_version = sdk_version
        self._module = module(sdk_version)
        self._static = {}
        self._native = self._module.EyeTracker(address)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    def __repr__(self):
        native = self._native
        return f'<titta.sdk.EyeTracker {"(closed)" if native is None else native!r}>'

    @property
    def closed(self):
        """Whether :meth:`close` was called."""
        return self._native is None

    def _get(self):
        # The caller holds a reference until its call is done, also if another thread closes the connection
        native = self._native
        if native is None:
            raise ClosedError('This eye tracker connection is closed.')
        return native

    def close(self):
        """Stop all streams, leave calibration mode and disconnect. It can be called more than once."""
        with self._lock:
            native, self._native = self._native, None
        if native is None:
            return
        errors = []

        def attempt(what, function, *args):
            try:
                return function(*args)
            except Exception as e:
                errors.append(f'{what}: {e}')

        for stream in self._module.get_all_streams():
            if attempt(f'checking {stream}', native.has_stream, stream) and \
                    attempt(f'checking {stream}', native.is_recording, stream):
                attempt(f'stopping {stream}', native.stop, stream, True)
        if attempt('checking calibration mode', native.is_in_calibration_mode):
            attempt('leaving calibration mode', native.leave_calibration_mode, True)
        if errors:
            warnings.warn('Problems when closing the eye tracker connection:\n  ' + '\n  '.join(errors), stacklevel=2)

    # ---- properties of the eye tracker ----

    @property
    def sdk_version(self):
        """Version of the Tobii SDK that is used."""
        return self._module.get_SDK_version()

    @property
    def system_timestamp(self):
        """The current time in microseconds."""
        return self._module.get_system_timestamp()

    @property
    def info(self):
        """All properties of the eye tracker, as they are now."""
        return _info(self._get().info, self.sdk_major_version)

    def _fixed(self, name):
        """A property that does not change. It is read once, as reading it blocks other Python threads."""
        native = self._get()
        if name not in self._static:
            self._static[name] = getattr(native, name)
        return self._static[name]

    @property
    def device_name(self):
        """Name that was given to the eye tracker."""
        return self._get().device_name

    @device_name.setter
    def device_name(self, name):
        self._get().device_name = name

    @property
    def serial_number(self):
        """Serial number of the eye tracker."""
        return self._fixed('serial_number')

    @property
    def model(self):
        """Model of the eye tracker."""
        return self._fixed('model')

    @property
    def firmware_version(self):
        """Firmware version of the eye tracker."""
        return self._fixed('firmware_version')

    @property
    def runtime_version(self):
        """Runtime version of the eye tracker."""
        return self._fixed('runtime_version')

    @property
    def address(self):
        """Address of the eye tracker."""
        return self._fixed('address')

    @property
    def capabilities(self):
        """What the eye tracker can do, such as ``'CanDoMonocularCalibration'``."""
        return [_camel(c.name) for c in self._fixed('capabilities')]

    @property
    def supported_frequencies(self):
        """Sampling frequencies that the eye tracker can use, in Hz."""
        return np.array(self._fixed('supported_frequencies'), np.float64)

    @property
    def supported_modes(self):
        """Tracking modes that the eye tracker can use."""
        return list(self._fixed('supported_modes'))

    @property
    def frequency(self):
        """Sampling frequency in Hz."""
        return float(self._get().frequency)

    @frequency.setter
    def frequency(self, frequency):
        self._get().frequency = float(frequency)

    @property
    def tracking_mode(self):
        """The tracking mode, one of :attr:`supported_modes`."""
        return self._get().tracking_mode

    @tracking_mode.setter
    def tracking_mode(self, mode):
        self._get().tracking_mode = mode

    @property
    def display_area(self):
        """Position of the screen in user coordinates, in mm."""
        return Struct({k: np.array(v, np.float64) if isinstance(v, (list, tuple)) else float(v)
                       for k, v in self._get().display_area.items()})

    @display_area.setter
    def display_area(self, area):
        self._get().display_area = {k: [float(x) for x in area[k]] if np.ndim(area[k]) else float(area[k]) for k in area}

    def get_track_box(self):
        """The volume in which the eye tracker works. Only version 1 of the SDK has this."""
        native = self._get()
        if not hasattr(native, 'get_track_box'):
            raise TittaError('Version 2 of the Tobii SDK does not provide the track box.')
        return Struct({k: np.array(v, np.float64) for k, v in native.get_track_box().items()})

    def apply_licenses(self, licenses):
        """Apply the contents (bytes) of one or more licence files. Returns the result for each."""
        licenses = [licenses] if isinstance(licenses, (bytes, bytearray)) else licenses
        result = self._get().apply_licenses([bytes(x) for x in licenses])
        self._static.clear()
        return [_constant('LICENSE_VALIDATION_RESULT', r) for r in result]

    def clear_licenses(self):
        """Remove the licences that were applied."""
        self._get().clear_licenses()
        self._static.clear()

    # ---- calibration ----
    # These methods return immediately. Get the results from calibration_retrieve_result.

    def enter_calibration_mode(self, do_monocular):
        """Calibration is only possible in this mode. ``do_monocular`` is needed to calibrate one eye."""
        return self._get().enter_calibration_mode(do_monocular)

    def is_in_calibration_mode(self, issue_error_if_not=None):
        """Whether the eye tracker is in calibration mode."""
        return self._get().is_in_calibration_mode(issue_error_if_not)

    def leave_calibration_mode(self, force=None):
        """Leave calibration mode. With ``force``, also if another program entered it."""
        return self._get().leave_calibration_mode(force)

    def calibration_collect_data(self, coordinates, eye=None):
        """Collect data for a point. The coordinates are from 0 to 1, and ``eye`` is ``'left'``, ``'right'`` or both (default)."""
        self._get().calibration_collect_data([float(x) for x in coordinates], eye)

    def calibration_discard_data(self, coordinates, eye=None):
        """Discard the data of a point."""
        self._get().calibration_discard_data([float(x) for x in coordinates], eye)

    def calibration_compute_and_apply(self):
        """Compute a calibration from the collected data, and use it."""
        self._get().calibration_compute_and_apply()

    def calibration_get_data(self):
        """Get the calibration that is in use, as bytes."""
        self._get().calibration_get_data()

    def calibration_apply_data(self, calibration_data):
        """Use a calibration that :meth:`calibration_get_data` provided earlier."""
        self._get().calibration_apply_data(bytes(calibration_data))

    def calibration_get_status(self):
        """The state, such as ``'AwaitingCalPoint'``."""
        return _camel(self._get().calibration_get_status().name)

    def calibration_retrieve_result(self):
        """The next result, or None if there is none (yet)."""
        result = self._get().calibration_retrieve_result()
        return None if result is None else _calibration_result(result)

    # ---- streams ----

    def has_stream(self, stream):
        """Whether the eye tracker can deliver this stream."""
        return self._get().has_stream(stream)

    def set_include_eye_openness_in_gaze(self, include):
        """Record eye openness together with gaze. Returns the previous setting."""
        return self._get().set_include_eye_openness_in_gaze(include)

    def start(self, stream, initial_buffer_size=None, as_gif=None):
        """Start recording. Returns whether that worked. ``as_gif`` is only for eye images."""
        return self._get().start(stream, initial_buffer_size, as_gif)

    def eye_images_as_gif(self):
        """Whether eye images are recorded as GIF files."""
        return self._get().eye_images_as_gif()

    def is_recording(self, stream):
        """Whether this stream is being recorded."""
        return self._get().is_recording(stream)

    def consume_n(self, stream, n=None, side=None):
        """Take ``n`` samples (default all) from the ``'start'`` (default) or ``'end'`` of the buffer."""
        return convert(stream, self._get().consume_N(stream, sample_count(n), side))

    def consume_time_range(self, stream, start=None, end=None):
        """Take the samples from ``start`` up to and including ``end``, in microseconds on the system clock."""
        return convert(stream, self._get().consume_time_range(stream, *_range(start, end)))

    def peek_n(self, stream, n=None, side=None):
        """Get ``n`` samples (default 1) from the ``'start'`` or ``'end'`` (default) of the buffer. For all, use ``math.inf``."""
        return convert(stream, self._get().peek_N(stream, sample_count(n), side))

    def peek_time_range(self, stream, start=None, end=None):
        """Get the samples from ``start`` up to and including ``end``, in microseconds on the system clock."""
        return convert(stream, self._get().peek_time_range(stream, *_range(start, end)))

    def clear(self, stream):
        """Remove all samples from the buffer."""
        self._get().clear(stream)

    def clear_time_range(self, stream, start=None, end=None):
        """Remove the samples from ``start`` up to and including ``end``, in microseconds on the system clock."""
        self._get().clear_time_range(stream, *_range(start, end))

    def stop(self, stream, clear_buffer=None):
        """Stop recording. Returns whether that worked. The data stay in the buffer by default."""
        return self._get().stop(stream, clear_buffer)


def _range(start, end):
    for t in (start, end):
        if t is not None and (isinstance(t, bool) or not isinstance(t, numbers.Integral)):
            raise TypeError(f'A time range is in whole microseconds, not {t!r}. '
                            'For a time of PsychoPy, such as from win.flip(), use titta.time.to_system_time.')
    return tuple(None if t is None else int(t) for t in (start, end))


# ---- conversion of what TittaPy returns, to the names and texts that are in session files ----

def _camel(name):
    return ''.join(part[:1].upper() + part[1:] for part in name.split('_'))


def sample_count(n):
    """Check a number of samples. Infinity means all of them."""
    if n is None:
        return None
    if isinstance(n, numbers.Real) and n == np.inf:
        return sys.maxsize
    if isinstance(n, bool) or not isinstance(n, numbers.Real) or n != n or n < 0 or n != int(n):
        raise ValueError('The number of samples must be a whole number of at least 0, or infinity.')
    return int(n)


def _constant(prefix, value):
    return f'TOBII_RESEARCH_{prefix}_{value.name.upper()}'


def properties(info):
    """Properties of an eye tracker, from those of the native package."""
    out = Struct(info)
    out.frequency = float(out.frequency)
    out.capabilities = [_camel(c.name) for c in out.capabilities]
    out.supported_frequencies = np.array(out.supported_frequencies, np.float64)
    out.supported_modes = list(out.supported_modes)
    return out


def _info(info, version):
    out = properties(info)
    out.sdk_version = module(version).get_SDK_version()
    out.sdk_major_version = version
    out.available_sdks = [version]
    out.available_addresses = [out.address]
    return out


def _merge(trackers, others):
    """Add discovery results, or only their address if the eye tracker is known already."""
    for other in others:
        for known in trackers:
            if other.serial_number and known.serial_number:
                match = other.serial_number == known.serial_number
            else:
                match = bool(other.address) and other.address in known.available_addresses
            if match:
                if other.sdk_major_version not in known.available_sdks:
                    known.available_sdks.append(other.sdk_major_version)
                    known.available_addresses.append(other.address)
                break
        else:
            trackers.append(other)


def _log(entries):
    names = ('type', 'machine_serial_number', 'system_time_stamp', 'source', 'level_or_error', 'message')
    out = Struct({name: [e[name] for e in entries] for name in names})
    out.system_time_stamp = np.array(out.system_time_stamp, np.int64)
    is_error = [e == 'stream error' for e in out.type]
    out.source = [_constant('STREAM_ERROR_SOURCE' if e else 'LOG_SOURCE', x) for x, e in zip(out.source, is_error)]
    out.level_or_error = [_constant('STREAM_ERROR' if e else 'LOG_LEVEL', x) for x, e in zip(out.level_or_error, is_error)]
    return out


def convert(stream, data):
    """Give data of a stream the structure that they have in a session file."""
    out = Struct({k: data[k] for k in ('remote_system_time_stamp', 'local_system_time_stamp') if k in data})
    if stream in ('gaze', 'eye_openness'):
        out.device_time_stamp = data['device_time_stamp']
        out.system_time_stamp = data['system_time_stamp']
        for eye in ('left', 'right'):
            def group(name, **columns):
                fields = {k: _columns(data, f'{eye}_{name}_{source}') for k, source in columns.items()}
                return Struct({**fields, 'valid': data[f'{eye}_{name}_valid'], 'available': data[f'{eye}_{name}_available']})
            out[eye] = Struct(
                gaze_point=group('gaze_point', on_display_area='on_display_area', in_user_coords='in_user_coordinates'),
                pupil=group('pupil', diameter='diameter'),
                gaze_origin=group('gaze_origin', in_user_coords='in_user_coordinates'),
                eye_openness=group('eye_openness', diameter='diameter'))
    elif stream == 'positioning':
        for eye in ('left', 'right'):
            out[eye] = Struct(user_position=_columns(data, f'{eye}_user_position'), valid=data[f'{eye}_user_position_valid'])
    elif stream == 'notification':
        out.system_time_stamp = data['system_time_stamp']
        out.notification = ['TOBII_RESEARCH_NOTIFICATION_' + x.name.upper().removeprefix('NOTIFICATION_')
                            for x in data['notification_type']]
        out.explanation = list(data['explanation'])
        out.value = [float(f) if f is not None else
                     Struct({k: np.array(v, np.float64) if np.ndim(v) else float(v) for k, v in area.items()}) if area is not None
                     else text for f, area, text in zip(data['output_frequency'], data['display_area'], data['errors_or_warnings'])]
    else:
        for name in data:
            out[name] = data[name]
        if stream == 'eye_image':
            out.type = ['TOBII_RESEARCH_EYE_IMAGE_TYPE_' + x.name.upper().removesuffix('_IMAGE') for x in data['type']]
        elif stream == 'external_signal':
            out.change_type = np.array([x.value for x in data['change_type']], np.uint8)
    return out


def _columns(data, name):
    if name in data:
        return data[name]
    return np.column_stack([data[f'{name}_{axis}'] for axis in 'xyz' if f'{name}_{axis}' in data])


def _calibration_result(r):
    item = r['work_item']
    out = Struct(work_item=Struct(action=_camel(item['action'].name)), status=r['status'], status_string=r['status_string'])
    if 'coordinates' in item:
        out.work_item.coordinates = np.array(item['coordinates'], np.float64)
    if 'eye' in item:
        out.work_item.eye = item['eye']
    if 'calibration_data' in item:
        out.work_item.calibration_data = np.frombuffer(item['calibration_data'], np.uint8)
    if 'calibration_result' in r:
        result = r['calibration_result']
        status = _camel(result['status'].name)
        out.calibration_result = Struct(status=status[0].lower() + status[1:], points=[Struct(
            position=np.array([p['position_on_display_area_x'], p['position_on_display_area_y']], np.float64),
            samples=Struct({eye: _calibration_samples(p, eye) for eye in ('left', 'right')})) for p in result['points']])
    if 'calibration_data' in r:
        out.calibration_data = np.frombuffer(r['calibration_data'], np.uint8)
    return out


def _calibration_samples(point, eye):
    # Positions are x and y by samples, as in the files
    name = f'samples_{eye}_position_on_display_area'
    validity = [_camel(v.name) for v in point[f'samples_{eye}_validity']]
    return Struct(position=np.array([point[f'{name}_x'], point[f'{name}_y']], np.float64),
                  validity=[v[0].lower() + v[1:] for v in validity])
