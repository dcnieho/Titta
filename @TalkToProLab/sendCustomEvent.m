function sendCustomEvent(this,timestamp,eventType,value)
    % NB: timestamp should be provided in local time (in seconds,
    % as provided by PsychToolbox). It will be converted to Pro Lab
    % time, and if needed synchronized to function correctly when
    % running a two-computer setup. See notes in TalkToProLab
    % constructor.
    request = struct('operation','SendCustomEvent',...
        'recording_id',this.recordingID);

    % proces inputs
    if isempty(timestamp)
        timestamp = GetSecs();
    end
    timestamp = this.localBoundary(timestamp);   % convert timestamp for PTB time to Tobii system time
    eventType = Titta.utils.ensureStringIsChar(eventType);
    assert(ischar(eventType) && isrow(eventType) && ~isempty(regexp(eventType,'^[a-zA-Z0-9_ ]+$','once')), ...
        'Event type may only contain letters, numbers, underscores and spaces.')
    request.event_type = eventType;
    if nargin>3 && ~isempty(value)
        value = regexprep(value,'[\n\r]','||'); % can't contain newlines/linefeeds
        value = regexprep(value,'\t','    ');   % can't contain tabs
        request.value = regexprep(value,'[\x00-\x1F\x7F]','');
    end

    % send
    this.submit(request,timestamp);
end
