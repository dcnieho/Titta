"""Recording with Tobii Pro Lab while PsychoPy shows the stimuli."""
import atexit
import io
import math
import numbers
import re
import time as _time
import warnings
from bisect import bisect_left
from pathlib import Path

import numpy as np

from ..errors import ProLabError
from ..stimuli import screen_rect
from ..struct import Struct, get
from ..time import now, to_system_time
from . import client
from .dummy import Project
from .synchronizer import Synchronizer

_SERVICES = {'clock': 'clock', 'project': 'project', 'external_presenter': 'record/externalpresenter'}
_API_VERSION = '1'
_MIME_TYPES = {'.bmp': 'image/bmp', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.gif': 'image/gif',
               '.mp4': 'video/mp4', '.mov': 'video/mp4', '.avi': 'video/x-msvideo'}
_FILLER = '!!emptyIntervalFiller!!'     # as in MATLAB, so that a project gets it only once
_MAX_OFFSET = 2500                      # microseconds


class TalkToProLab:
    """Records with Tobii Pro Lab, and tells it what is on the screen and when.

    In Pro Lab, open an External Presenter project and go to the Record tab, where the button of
    the external presenter should say that it is not connected. ``project`` is the name of the project::

        prolab = TalkToProLab('my project')
        prolab.create_participant('subject 1', allow_existing=True)
        image_id = prolab.upload_media('image.png', 'image')

        prolab.start_recording('recording 1', *win.size)
        stimulus.draw()
        start = win.flip()
        core.wait(4)
        end = win.flip()
        prolab.send_stimulus_event(image_id, start, end, position=media_position(stimulus))
        prolab.stop_recording()

        prolab.finalize_recording()     # then confirm in Pro Lab
        prolab.close()

    It can also be used in a ``with`` statement, which calls :meth:`close`.

    ``host`` is the address of the computer with Pro Lab, if that is another one. The clocks of both
    computers are then synchronized when connecting and again when sending events, so send some
    regularly. Times are in seconds on the clock of the flips, as ``win.flip()`` returns. Do not use
    ``core.getTime()``, as that can be another clock. For other times, see ``titta.time``.

    All methods wait for the response of Pro Lab. That usually takes less than a millisecond, but
    can take longer, so upload media before the experiment and send events between trials.
    Use it from one thread at a time.

    With ``dummy=True`` nothing is recorded and Pro Lab is not needed. Everything is still checked,
    so that mistakes such as overlapping stimuli are found. ``clock`` and ``connect`` replace
    the clock and the web sockets for tests, see :class:`titta.prolab.client.Client`.
    """

    def __init__(self, project, host='localhost', *, dummy=False, clock=now, connect=None):
        self.is_two_computer_setup = not dummy and not re.fullmatch(r'localhost|127(\.\d{1,3}){3}|\[?::1\]?', host, re.IGNORECASE)
        self.project_id = self.participant_id = self.recording_id = None
        self._clients = {}
        self._clock = clock
        self._synchronizer = None
        self._is_recording = False
        self._is_dummy = dummy
        self._clear_events()
        if dummy:
            connect = Project(project, clock).connect
        try:
            self._connect(connect or client.connect, f'[{host}]' if ':' in host and host[0] != '[' else host)
            self._check_versions()
            self._check_clock()
            info = self.get_project_info()
            if info.project_name != project:
                raise ProLabError(f"Project '{project}' should be open in Pro Lab, but '{info.project_name}' is.")
            self.project_id = info.project_id
        except BaseException:
            self.close()
            raise

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    # ---- connection ----

    def _connect(self, connect, host):
        for name, path in _SERVICES.items():
            url = f'ws://{host}:8080/{path}?client_id=TittaPython'
            try:
                connection = connect(url)
            except ImportError:
                raise
            except Exception as e:
                raise ProLabError(f'Could not connect to the {name.replace("_", " ")} service of Pro Lab at {url}. '
                                  f'Is Pro Lab running, with an External Presenter project open? ({e})') from e
            self._clients[name] = client.Client(connection, self._clock)

    def _check_versions(self):
        for name in _SERVICES:
            version = self.get_api_version(name)
            if version.split('.')[0] != _API_VERSION:
                warnings.warn(f'TalkToProLab was made for version {_API_VERSION} of the {name.replace("_", " ")} service of Pro Lab, '
                              f'but this is version {version}. Check that everything works as it should.', stacklevel=4)

    def _check_clock(self):
        if self.is_two_computer_setup:
            self._synchronizer = Synchronizer(self._clock, self._get_remote_time)
            self._synchronizer.sync()
            _time.sleep(.2)     # the conversion needs syncs that are some time apart
            self._synchronizer.sync()
        offsets, durations = [], []
        for _ in range(40):
            request = self._clock()
            remote, response = self._get_remote_time()
            local = (request + response) / 2
            offsets.append(remote - (self._synchronizer.to_remote(local) if self._synchronizer else local))
            durations.append(response - request)
        offset = np.median(np.abs(offsets)) if self._synchronizer else abs(offsets[int(np.argmin(durations))])
        if offset >= _MAX_OFFSET:
            raise ProLabError(f'The clock of Pro Lab differs by {offset / 1000:.1f} ms from that of the Tobii SDK on this computer' +
                              (', after synchronizing them.' if self._synchronizer else ', while these should be the same.'))

    def _get_remote_time(self):
        clock = self._clients['clock']
        return int(clock.request('GetTimestamp')['timestamp']), clock.arrival_time

    def _project(self, operation, **fields):
        return self._clients['project'].request(operation, **fields)

    def _presenter(self, operation, **fields):
        return self._clients['external_presenter'].request(operation, **fields)

    @property
    def response_timeout(self):
        """How long to wait for a response of Pro Lab, in seconds."""
        return self._clients['project'].response_timeout

    @response_timeout.setter
    def response_timeout(self, seconds):
        for c in self._clients.values():
            c.response_timeout = seconds

    def close(self):
        """Disconnect from Pro Lab. It can be called more than once.

        If a recording is still going on, it is stopped. It can then be finalized or discarded in Pro Lab.
        """
        try:
            if self._is_recording:
                self.stop_recording()
        except ProLabError as e:
            warnings.warn(f'Could not stop the recording of Pro Lab: {e}', stacklevel=2)
        finally:
            self._set_recording(False)
            for c in self._clients.values():
                c.close()

    def get_api_version(self, service='clock'):
        """Version of a service of Pro Lab: ``'clock'``, ``'project'`` or ``'external_presenter'``."""
        if service not in _SERVICES:
            raise ValueError(f'Unknown service {service!r}. Choose from: {", ".join(_SERVICES)}')
        return self._clients[service].request('GetApiVersion')['version']

    # ---- project and participants ----

    def get_project_info(self):
        """Name and ID of the project that is open."""
        return Struct(self._project('GetProjectInfo'))

    def list_participants(self):
        """The participants in the project, with ``participant_name`` and ``participant_id``."""
        return [Struct(p) for p in self._project('ListParticipants').get('participant_list') or ()]

    def find_participant(self, name):
        """ID of a participant, or None if there is none with this name."""
        return next((p.participant_id for p in self.list_participants() if p.participant_name == name), None)

    def create_participant(self, name, allow_existing=False):
        """Add a participant, for whom the next recordings are made. Returns the ID.

        If there is one with this name already, that one is used if ``allow_existing`` is True. Otherwise it is an error.
        """
        participant = self.find_participant(name)
        if participant is None:
            participant = self._project('AddParticipant', participant_name=name)['participant_id']
        elif not allow_existing:
            raise ProLabError(f"There already is a participant '{name}' in Pro Lab.")
        self.participant_id = participant
        return participant

    # ---- media and areas of interest ----

    def list_media(self):
        """All media in the project, with fields such as ``media_name``, ``media_id`` and ``mime_type``."""
        return [Struct(m) for m in self._project('ListMedia').get('media_list') or ()]

    def find_media(self, name, must_exist=False):
        """ID of the media with this name. If there is none, returns None, or raises an error if ``must_exist`` is True."""
        media = self._find_media(name, must_exist)
        return media and media.media_id

    def _find_media(self, name, must_exist):
        media = next((m for m in self.list_media() if m.media_name == name), None)
        if media is None and must_exist:
            raise ProLabError(f"There is no media '{name}' in the project that is open in Pro Lab. Use upload_media to add it.")
        return media

    def upload_media(self, source, name):
        """Add an image or video to the project, and return its ID.

        ``source`` is a file (bmp, jpg, png, gif, mp4, mov or avi) or an image: a PIL image, such as from
        ``win.getMovieFrame()``, or an array of rows by columns, or rows by columns by 3, of type uint8.

        If the project already has media with this name, that is used, also if it looks different.
        """
        existing = self.find_media(name)
        if existing is not None:
            return existing
        if isinstance(source, (str, Path)):
            source = Path(source)
            if source.suffix.lower() not in _MIME_TYPES:
                raise ValueError(f"Pro Lab cannot use '{source}'. The type of file should be one of {', '.join(_MIME_TYPES)}")
            with open(source, 'rb') as file:
                return self._upload(file, source.stat().st_size, _MIME_TYPES[source.suffix.lower()], name)
        file = io.BytesIO()
        _image(source).save(file, 'png')
        size = file.tell()
        file.seek(0)
        return self._upload(file, size, _MIME_TYPES['.png'], name)

    def _upload(self, file, size, mime_type, name):
        if not size:
            raise ValueError(f"The file for '{name}' is empty.")
        project = self._clients['project']
        project.request('UploadMedia', mime_type=mime_type, media_name=name, media_size=size)
        done = False
        try:
            left = size
            while left:
                data = file.read(min(left, 65536))
                if not data:
                    raise OSError(f"The file for '{name}' became shorter while it was read.")
                project.send(data, 'UploadMedia')
                left -= len(data)
            done = True
        finally:
            if not done:
                project.close()     # Pro Lab waits for the rest
        return project.wait('UploadMedia')['media_id']      # comes when Pro Lab has everything

    def attach_aoi_to_image(self, media_name, aoi_name, color, vertices, tags=()):
        """Add an area of interest to an image in the project.

        ``color`` is that in which Pro Lab shows it, from 0 to 255 or as text such as ``'FF0000'``.
        ``vertices`` are the corners, as three or more pairs (x, y) in pixels from the top left of the image.
        ``tags`` are one or more tags made with :func:`make_aoi_tag`.
        """
        self._attach_aoi(media_name, 'image', aoi_name, color, [_key_frame(True, 0, vertices)], tags)

    def attach_aoi_to_video(self, media_name, aoi_name, color, key_frames, tags=()):
        """Add an area of interest that can move, appear and disappear to a video in the project.

        ``key_frames`` is a list of dicts in order of time, each with

        - ``time``: when it starts, in microseconds from the start of the video
        - ``is_active``: whether the area is there from then on
        - ``vertices``: its corners, as for :meth:`attach_aoi_to_image`. All key frames need the same number

        The area is not active before the first one. The other arguments are as for :meth:`attach_aoi_to_image`.
        """
        for k in key_frames:
            if get(k, 'is_active') is None:
                raise ValueError("Each key frame needs 'is_active', which tells whether the area is there from then on.")
        key_frames = [(bool(get(k, 'is_active')), _media_time(get(k, 'time')), get(k, 'vertices')) for k in key_frames]
        times = [k[1] for k in key_frames]
        if not times or times[0] < 0 or any(b <= a for a, b in zip(times, times[1:])):
            raise ValueError('An area of interest needs key frames with increasing times, of which the first is not negative.')
        if len({len(k[2]) for k in key_frames}) > 1:
            raise ValueError('All key frames of an area of interest need the same number of vertices.')
        if times[0]:    # Pro Lab needs one at the start
            key_frames.insert(0, (False, 0, key_frames[0][2]))
        self._attach_aoi(media_name, 'video', aoi_name, color, [_key_frame(*k) for k in key_frames], tags)

    def _attach_aoi(self, media_name, kind, name, color, key_frames, tags):
        tags = [dict(tags)] if isinstance(tags, dict) else [dict(t) for t in tags or ()]
        tags = [{k: v for k, v in t.items() if k != 'group_name' or v} for t in tags]       # without a group
        aoi = {'name': name, 'color': _hex(color), 'key_frames': key_frames, 'tags': tags}
        media = self._find_media(media_name, True)
        if kind not in media.mime_type:
            raise ValueError(f"'{media_name}' is not {'an' if kind == 'image' else 'a'} {kind}, but {media.mime_type}.")
        self._project('AddAois', media_id=media.media_id, aois=[aoi], merge_mode='replace_aois')

    # ---- recording ----

    def get_external_presenter_state(self):
        """What Pro Lab is doing.

        It is ``'ready'`` when a recording can be started, and ``'unmet'`` if something is missing for that. It
        is ``'recording'`` after :meth:`start_recording`, and ``'awaits_finalization'`` after :meth:`stop_recording`.
        """
        return self._presenter('GetState')['state']

    def start_recording(self, name, width, height, latency=None, skip_state_check=False):
        """Start recording, and return the ID of the recording. Call :meth:`create_participant` first.

        ``width`` and ``height`` are the size of the screen in pixels. ``latency`` is how much later than
        the times that are sent the screen changes, in microseconds, from 0 to 150000.
        """
        if self.participant_id is None:
            raise ProLabError('Use create_participant before start_recording.')
        fields = {'screen_width': _whole(width), 'screen_height': _whole(height)}
        if latency is not None:
            fields['screen_latency'] = _whole(latency)
        if not skip_state_check:
            state = self.get_external_presenter_state()
            # A discard has to be acknowledged by pressing a button in Pro Lab. There is none for the dummy
            if state.lower() != 'ready' and not (self._is_dummy and state == 'unmet'):
                raise ProLabError(f"Pro Lab is not ready to record. Its state is '{state}'. Go to the Record tab in Pro Lab, "
                                  'and make sure that no recording is going on.')
        response = self._presenter('StartRecording', recording_name=name, participant_id=self.participant_id, **fields)
        self.recording_id = response['recording_id']
        self._set_recording(True)
        self._clear_events()
        return self.recording_id

    def _set_recording(self, on):
        if on != self._is_recording:
            self._is_recording = on
            # So that a script that stops with an error does not leave Pro Lab recording
            (atexit.register if on else atexit.unregister)(self.close)

    def stop_recording(self):
        """Stop recording. Events can still be sent until :meth:`finalize_recording`."""
        self._presenter('StopRecording')
        self._set_recording(False)

    def finalize_recording(self):
        """Complete the recording after :meth:`stop_recording`. It then has to be confirmed in Pro Lab.

        Pro Lab needs to know what was on the screen all the time, so periods between stimuli
        are filled with a small black image.
        """
        recording = self._get_recording()
        if self._stimuli and self._stimuli[-1][1] is None:
            raise ProLabError('The last stimulus has no end time. Send an event for what was shown after it, with an end time.')
        gaps = [(a[1], b[0]) for a, b in zip(self._stimuli, self._stimuli[1:]) if a[1] is not None and a[1] < b[0]]
        if gaps:
            filler = self.upload_media(np.zeros((10, 10), np.uint8), _FILLER)
            for start, end in gaps:
                self._send_stimulus(filler, start, end)
        self._presenter('FinalizeRecording', recording_id=recording)
        self.recording_id = None
        self._clear_events()

    def discard_recording(self):
        """Remove the recording from the project, after :meth:`stop_recording`.

        This has to be acknowledged by pressing a button in Pro Lab before a new recording can be started.
        """
        self._presenter('DiscardRecording', recording_id=self._get_recording())
        self.recording_id = None
        self._clear_events()

    def _get_recording(self):
        if self.recording_id is None:
            raise ProLabError('There is no recording. Use start_recording first.')
        return self.recording_id

    # ---- events ----

    def _clear_events(self):
        self._stimuli = []      # (start, end, start in Pro Lab, end in Pro Lab) of the accepted stimuli, in order of time
        self._times = {}        # time in Pro Lab for times that were sent, if that is another computer

    def send_stimulus_event(self, media_id, start, end=None, *, position=None, background=None):
        """Tell Pro Lab when an image or video from the project was shown.

        ``start`` and ``end`` are times in seconds, as ``win.flip()`` returns. Without ``end``, it was
        shown until the next stimulus. The last stimulus of a recording needs an end. Stimuli can be sent in any
        order, but cannot overlap. One can start at the time at which the previous one ends.

        ``position`` is where it was shown, as (left, top, right, bottom) in pixels from the top left of the
        screen, rounded to whole pixels. For a PsychoPy stimulus, use :func:`media_position`. ``background`` is the color around it,
        from 0 to 255 or as text such as ``'808080'``.
        """
        self._get_recording()
        fields = {}
        if position is not None:
            position = [_whole(x) for x in position]
            fields['media_position'] = dict(zip(('left', 'top', 'right', 'bottom'), position, strict=True))
        if background is not None:
            fields['background'] = _hex(background)
        self._send_stimulus(media_id, to_system_time(start), None if end is None else to_system_time(end), **fields)

    def _send_stimulus(self, media_id, start, end, **fields):
        """With times in microseconds on the system clock."""
        fields |= {'recording_id': self._get_recording(), 'media_id': media_id}
        if end is not None and end <= start:
            raise ValueError(f'The end of a stimulus should be after its start, not {(start - end) / 1e6:.6f} s before it.')
        i = bisect_left(self._stimuli, start, key=lambda s: s[0])
        before = self._stimuli[i - 1] if i else None
        after = self._stimuli[i] if i < len(self._stimuli) else None
        if after and after[0] == start:
            raise ValueError('There already is a stimulus that starts at the same time.')
        if before and before[1] is not None and before[1] > start:
            raise ValueError(f'This stimulus starts {(before[1] - start) / 1e6:.6f} s before the end of the previous one.')
        if after and end is not None and end > after[0]:
            raise ValueError(f'This stimulus ends {(end - after[0]) / 1e6:.6f} s after the start of the next one.')

        remote = start, end
        if self._synchronizer:
            self._synchronizer.sync_if_due()
            remote = self._convert_stimulus(start, end, before, after)
        fields['start_timestamp'] = remote[0]
        if end is not None:
            fields['end_timestamp'] = remote[1]
        self._presenter('SendStimulusEvent', **fields)
        # Only keep what Pro Lab accepted
        self._stimuli.insert(i, (start, end, *remote))
        if self._synchronizer:
            self._times.update((t, r) for t, r in zip((start, end), remote) if t is not None)

    def send_custom_event(self, event_type, value=None, time=None):
        """Add an event to the timeline of Pro Lab.

        ``event_type`` can have letters, numbers, underscores and spaces. ``value`` is any text. In it, newlines
        are replaced by ``||`` and tabs by spaces. ``time`` is as for :meth:`send_stimulus_event`, by default now.
        """
        fields = {'recording_id': self._get_recording(), 'event_type': event_type}
        time = self._clock() if time is None else to_system_time(time)
        if not re.fullmatch('[a-zA-Z0-9_ ]+', event_type):
            raise ValueError(f'The type of an event can only have letters, numbers, underscores and spaces, not {event_type!r}.')
        if value is not None and value != '':
            value = re.sub('[\n\r]', '||', str(value)).replace('\t', '    ')
            fields['value'] = re.sub('[\x00-\x1f\x7f]', '', value)
        remote = time
        if self._synchronizer:
            self._synchronizer.sync_if_due()
            remote = self._convert(time)
        self._presenter('SendCustomEvent', timestamp=remote, **fields)
        if self._synchronizer:
            self._times[time] = remote

    def _convert(self, time):
        # The end of one stimulus is often the start of the next, also if there was a sync in between
        return self._times[time] if time in self._times else self._synchronizer.to_remote(time)

    def _convert_stimulus(self, start, end, before, after):
        """Times in Pro Lab for a stimulus, in the same order as those of the stimuli before and after it."""
        original = [self._convert(t) for t in (start, end) if t is not None]
        remote = list(original)
        fixed = [t in self._times for t in (start, end) if t is not None]
        low, high = -math.inf, math.inf
        if before:      # without an end, only its start matters
            k = 0 if before[1] is None else 1
            low = before[k + 2] + (start != before[k])
        if after:
            high = after[2] - ((start if end is None else end) != after[0])
        if fixed[-1]:
            high = min(high, remote[-1])
        remote[0] = min(max(remote[0], low), high - (len(remote) - 1))
        if end is not None:
            remote[1] = min(max(remote[1], remote[0] + 1), high)
        if remote[0] < low or remote[-1] > high or end is not None and remote[1] <= remote[0] or \
                any(f and a != b for f, a, b in zip(fixed, remote, original)):
            raise ProLabError(f'There is no room for the stimulus that starts at {start} between those that were already sent.')
        correction = max(abs(a - b) for a, b in zip(remote, original))
        if correction > 1000:
            warnings.warn(f'The time of the stimulus that starts at {start} was changed by {correction} microseconds, to keep the '
                          'stimuli in order. Check how well the clocks of the two computers are synchronized.', stacklevel=3)
        return remote[0], None if end is None else remote[1]

    def get_sync_history(self):
        """All synchronizations with the other computer, for example to save with the session. None if there is one computer.

        Each row has the time of the other computer, and the times here of the request and the response.
        """
        return self._synchronizer and self._synchronizer.get_history()


def make_aoi_tag(name, group=None):
    """A tag for an area of interest, which can be part of a group of tags."""
    return {'tag_name': name, 'group_name': group} if group else {'tag_name': name}


def media_position(stimulus):
    """Where a PsychoPy stimulus is on the screen, as :meth:`TalkToProLab.send_stimulus_event` needs it."""
    return [_whole(round(v, 3)) for v in screen_rect(stimulus)]


def _media_time(time):
    if isinstance(time, bool) or not isinstance(time, numbers.Real) or time % 1:     # also not NaN or infinity
        raise TypeError(f'The time of a key frame should be a whole number of microseconds, not {time!r}.')
    return int(time)


def _key_frame(is_active, time, vertices):
    vertices = np.asarray(vertices)
    if vertices.ndim != 2 or vertices.shape[1] != 2 or len(vertices) < 3 or vertices.dtype.kind not in 'iuf' or \
            not np.isfinite(vertices).all():
        raise ValueError('The vertices of an area of interest should be three or more pairs (x, y).')
    return {'is_active': is_active, 'seconds': time / 1e6, 'vertices': [{'x': _whole(x), 'y': _whole(y)} for x, y in vertices]}


def _whole(value):
    """Pro Lab needs whole numbers, such as pixels. Halves are rounded away from zero, as in MATLAB."""
    value = float(value)
    return int(math.copysign(math.floor(abs(value) + .5), value))


def _hex(color):
    """A color from 0 to 255 as hexadecimal text. One or two numbers are a gray value, and transparency is ignored."""
    if isinstance(color, str):
        color = color.lstrip('#').upper()
        if not re.fullmatch('[0-9A-F]{6}', color):
            raise ValueError(f"{color!r} is not a color such as 'FF0000'.")
        return color
    values = np.atleast_1d(np.asarray(color, float))
    if values.ndim != 1 or not 1 <= len(values) <= 4 or not ((values >= 0) & (values <= 255)).all():
        raise ValueError(f'{color!r} is not a color. Use one to four numbers from 0 to 255.')
    values = values[:3] if len(values) > 2 else values[[0, 0, 0]]
    return ''.join(f'{int(v + .5):02X}' for v in values)


def _image(source):
    try:
        from PIL import Image
    except ImportError as e:
        raise ImportError('Uploading images from memory needs the package pillow. Install it with: pip install titta[prolab]') from e
    if isinstance(source, Image.Image):
        return source
    source = np.asarray(source)
    if source.dtype != np.uint8 or not (source.ndim == 2 or source.ndim == 3 and source.shape[2] == 3):
        raise ValueError('An image should be an array of rows by columns, or rows by columns by 3, of type uint8.')
    return Image.fromarray(source)
