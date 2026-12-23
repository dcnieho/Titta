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
    timestamp = Titta.getTimeAsSystemTime(timestamp);   % convert timestamp for PTB time to Tobii system time
    request.event_type= eventType;
    if nargin>3 && ~isempty(value)
        value = regexprep(value,'[\n\r]','||'); % can't contain newlines/linefeeds
        value = regexprep(value,'\t','    ');   % can't contain tabs
        request.value = value;
    end

    % send
    this.submit(request,timestamp);
end
