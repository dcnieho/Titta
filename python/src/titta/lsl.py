"""Sending and receiving eye tracker data with the Lab Streaming Layer, through TittaLSLPy."""
import importlib
import threading

from . import sdk
from .errors import ClosedError
from .names import file_name
from .struct import Struct

_PROTOCOLS = {1: 'tet-tcp://', 2: 'tobii-prp://'}


def module(version=None):
    """The TittaLSLPy module for a version of the Tobii SDK, or for the preferred one that is available."""
    error = None
    for v in sdk.VERSIONS if version is None else (version,):
        try:
            return importlib.import_module(f'TittaLSLPy_v{v}')
        except ImportError as e:
            error = error or e
    raise ImportError(f"Could not load TittaLSLPy. Install it with: pip install titta[lsl]\n{error}") from error


def lsl_version():
    """Version of the LSL library."""
    return module().get_LSL_version()


class _Connection:
    _native = None

    def _get(self):
        native = self._native
        if native is None:
            raise ClosedError('This LSL connection is closed.')
        return native

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()


class Sender(_Connection):
    """Send data of an eye tracker to other computers and programs.

    ``tracker`` is a connected ``Titta``, a :class:`titta.sdk.EyeTracker`, a discovery
    result of ``titta.sdk`` or an address.
    """

    def __init__(self, tracker, sdk_version=None):
        self._lock = threading.Lock()
        tracker = getattr(tracker, 'buffer', tracker)
        if isinstance(tracker, sdk.EyeTracker):
            if sdk_version not in (None, tracker.sdk_major_version):
                raise ValueError('The SDK version differs from that of the connected eye tracker.')
            address, sdk_version = tracker.address, tracker.sdk_major_version
        elif isinstance(tracker, str):
            address = tracker
        else:
            address, sdk_version = sdk.connection(tracker, sdk_version)
        if sdk_version is not None and not address.startswith(_PROTOCOLS[sdk_version]):
            raise ValueError(f'For version {sdk_version} of the SDK, the address should start with '
                             f'"{_PROTOCOLS[sdk_version]}", but it is "{address}".')
        self._native = module(sdk_version).Sender(address)

    def close(self):
        """Stop sending all streams. It can be called more than once."""
        with self._lock:
            native, self._native = self._native, None
        if native is not None:
            for stream in sdk.module().get_all_streams():
                native.destroy(stream)

    def get_eye_tracker(self):
        """Properties of the eye tracker."""
        return sdk.properties(self._get().get_eye_tracker())

    def get_stream_source_id(self, stream):
        """The ID with which a :class:`Receiver` can connect to this stream."""
        return self._get().get_stream_source_id(stream)

    def create(self, stream, do_start_sending=None, as_gif=None):
        """Make a stream available, and start sending unless ``do_start_sending`` is False."""
        return self._get().create(stream, do_start_sending, as_gif)

    def has_stream(self, stream):
        """Whether this stream was created."""
        return self._get().has_stream(stream)

    def start(self, stream):
        """Start sending a stream, or continue after :meth:`stop`."""
        self._get().start(stream)

    def is_streaming(self, stream):
        """Whether this stream is being sent."""
        return self._get().is_streaming(stream)

    def set_include_eye_openness_in_gaze(self, include):
        """Send eye openness together with gaze. Returns the previous setting."""
        return self._get().set_include_eye_openness_in_gaze(include)

    def stop(self, stream):
        """Stop sending a stream. It stays available on the network."""
        self._get().stop(stream)

    def destroy(self, stream):
        """Stop sending a stream, and remove it from the network."""
        self._get().destroy(stream)


def get_streams(stream=None, timeout=None):
    """Streams of Titta on the network. ``timeout`` is in seconds."""
    return [_stream_info(s) for s in module().Receiver.get_streams(stream, timeout)]


def _stream_info(info):
    out = Struct(info)
    name = out.channel_format.name
    out.channel_format = {'float32': 'float', 'double64': 'double'}.get(name, name)
    return out


class Receiver(_Connection):
    """Receive one stream, given by the ``source_id`` that :func:`get_streams` shows.

    Data are as those of :class:`titta.sdk.EyeTracker`, with the time at which each sample
    was sent and the corresponding time on this computer. Time ranges are in time of this
    computer, unless ``time_is_local_time`` is False.
    """

    def __init__(self, stream_source_id, initial_buffer_size=None, start_recording=None):
        self._lock = threading.Lock()
        self._native = module().Receiver(stream_source_id, initial_buffer_size, start_recording)
        # The ID is TittaLSL:Tobii_eyeImage@serial_number, for example
        self.type = file_name(stream_source_id.partition('Tobii_')[2].partition('@')[0])

    def close(self):
        """Stop receiving. It can be called more than once."""
        with self._lock:
            native, self._native = self._native, None
        if native is not None:
            native.stop(True)

    def get_info(self):
        """Information about the stream, as :func:`get_streams` returns."""
        return _stream_info(self._get().get_info())

    def start(self):
        """Start receiving."""
        self._get().start()

    def is_recording(self):
        """Whether data are being received."""
        return self._get().is_recording()

    def _convert(self, data):
        return sdk.convert(self.type, data)

    def consume_n(self, n=None, side=None):
        """Take ``n`` samples (default all) from the ``'start'`` (default) or ``'end'`` of the buffer."""
        return self._convert(self._get().consume_N(sdk.sample_count(n), side))

    def consume_time_range(self, start=None, end=None, time_is_local_time=None):
        """Take the samples from ``start`` up to and including ``end``."""
        return self._convert(self._get().consume_time_range(*sdk._range(start, end), time_is_local_time))

    def peek_n(self, n=None, side=None):
        """Get ``n`` samples (default 1) from the ``'start'`` or ``'end'`` (default) of the buffer. For all, use ``math.inf``."""
        return self._convert(self._get().peek_N(sdk.sample_count(n), side))

    def peek_time_range(self, start=None, end=None, time_is_local_time=None):
        """Get the samples from ``start`` up to and including ``end``."""
        return self._convert(self._get().peek_time_range(*sdk._range(start, end), time_is_local_time))

    def clear(self):
        """Remove all samples from the buffer."""
        self._get().clear()

    def clear_time_range(self, start=None, end=None, time_is_local_time=None):
        """Remove the samples from ``start`` up to and including ``end``."""
        self._get().clear_time_range(*sdk._range(start, end), time_is_local_time)

    def stop(self, clear_buffer=None):
        """Stop receiving. The data stay in the buffer by default."""
        self._get().stop(clear_buffer)
