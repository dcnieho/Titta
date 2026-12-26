"""Stands in for Tobii Pro Lab, to try an experiment without it."""
import json


class Project:
    """A project without participants and media. It answers requests as Pro Lab does, but records nothing."""

    def __init__(self, name, clock):
        self.name = name
        self.clock = clock
        self.participants, self.media = [], []
        self.recordings = 0
        self.state = 'ready'

    def connect(self, url):
        return _Connection(self)

    def answer(self, request):
        operation = request['operation']
        result = getattr(self, '_' + operation)(request)
        return {'operation': operation, 'status_code': 0, **(result or {})}

    def _GetApiVersion(self, request):
        return {'version': '1.0'}

    def _GetTimestamp(self, request):
        return {'timestamp': str(self.clock())}

    def _GetProjectInfo(self, request):
        return {'project_id': 'dummy-project', 'project_name': self.name}

    def _ListParticipants(self, request):
        return {'participant_list': self.participants}

    def _AddParticipant(self, request):
        new = {'participant_name': request['participant_name'], 'participant_id': f'dummy-participant-{len(self.participants) + 1}'}
        self.participants.append(new)
        return {'participant_id': new['participant_id']}

    def _ListMedia(self, request):
        return {'media_list': self.media}

    def _UploadMedia(self, request):
        pass

    def media_received(self, request):
        """The second answer to UploadMedia, when all its data arrived."""
        new = {k: request[k] for k in ('media_name', 'mime_type', 'media_size')} | {'media_id': f'dummy-media-{len(self.media) + 1}'}
        self.media.append(new)
        return {'operation': 'UploadMedia', 'status_code': 0, 'media_id': new['media_id']}

    def _AddAois(self, request):
        return {'imported_aoi_count': len(request['aois'])}

    def _GetState(self, request):
        return {'state': self.state}

    def _StartRecording(self, request):
        self.recordings += 1
        self.state = 'recording'
        return {'recording_id': f'dummy-recording-{self.recordings}'}

    def _StopRecording(self, request):
        self.state = 'awaits_finalization'

    def _FinalizeRecording(self, request):
        self.state = 'ready'

    _DiscardRecording = _FinalizeRecording

    def _SendStimulusEvent(self, request):
        pass

    _SendCustomEvent = _SendStimulusEvent


class _Connection:
    def __init__(self, project):
        self._project = project
        self._upload = None
        self._missing = 0       # bytes of the upload
        self._answers = []
        self._is_open = True

    def send(self, data):
        if not self._is_open:
            raise ConnectionError('it is closed')
        if isinstance(data, str):
            request = json.loads(data)
            answer = self._project.answer(request)
            if request['operation'] == 'UploadMedia':
                self._upload, self._missing = request, request['media_size']
        else:
            self._missing -= len(data)
            if self._missing:
                return
            answer = self._project.media_received(self._upload)
        self._answers.append(json.dumps(answer))

    def recv(self, timeout=None):
        if not self._answers:
            raise TimeoutError
        return self._answers.pop(0)

    def close(self):
        self._is_open = False
