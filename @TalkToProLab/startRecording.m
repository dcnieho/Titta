function recordingID = startRecording(this,name,scrWidth,scrHeight,scrLatency,skipStateCheck)
    % first check if we're in the right state, unless requested
    % that we skip that
    if nargin<6 || isempty(skipStateCheck) || ~skipStateCheck
        state = this.getExternalPresenterState();
        assert(strcmpi(state,'ready'),'TalkToProLab: startRecording: Tobii Pro Lab is not in the expected state. Should be ''ready'', is ''%s''. Make sure Pro Lab is on the recording tab and that currently no recording is active',state);
    end
    % scrLatency is optional
    request = struct('operation','StartRecording',...
        'recording_name',name,...
        'participant_id',this.participantID,...
        'screen_width'  ,scrWidth,...
        'screen_height' ,scrHeight);
    if nargin>=5 && ~isempty(scrLatency)
        request.screen_latency = scrLatency;
    end
    this.clientEP.send(request);
    resp            = waitForResponse(this.clientEP,'StartRecording');
    recordingID     = resp.recording_id;
    this.recordingID= recordingID;
    this.resetEvents();
end
