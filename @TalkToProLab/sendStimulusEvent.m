function sendStimulusEvent(this,mediaID,mediaPosition,startTimeStamp,endTimeStamp,background,qDoTimeConversion)
    % mediaPosition, endTimeStamp, background are optional, can be
    % left empty or not provided in call
    % NB: startTimeStamp and endTimeStamp should be provided in
    % local time (in seconds, as provided by PsychToolbox). These
    % will be converted to Pro Lab time, and if needed synchronized
    % to function correctly when running a two-computer setup. See
    % notes in TalkToProLab constructor.
    % qDoTimeConversion (from s to ms) is for internal use, do not
    % set it unless you know what you are doing.
    if nargin<7 || qDoTimeConversion
        qDoTimeConversion = true;
    end
    request = struct('operation','SendStimulusEvent',...
        'recording_id',this.recordingID,...
        'media_id',mediaID);

    % process input arguments
    % 1. media position
    if ~isempty(mediaPosition)
        % coordinate system is same as PTB, with (0,0) in top-left
        request.media_position = struct(...
            'left'  , mediaPosition(1),...
            'top'   , mediaPosition(2),...
            'right' , mediaPosition(3),...
            'bottom', mediaPosition(4)...
            );
    end
    % 2. start time
    st = startTimeStamp;
    et = int64(-1);
    if qDoTimeConversion, st = this.localBoundary(st); end
    if nargin>4 && ~isempty(endTimeStamp)
        et = endTimeStamp;
        if qDoTimeConversion, et = this.localBoundary(et); end
        assert(et>st,'Stimulus end must follow its start')
    end
    if nargin>5 && ~isempty(background)
        if isnumeric(background)    % else we assume its a hexadecimal string already
            % turn into RGBA so that user can provide also single gray
            % value, etc
            background = round(Titta.utils.color2RGBA(background));
            background = reshape(dec2hex(background(1:3),2).',1,[]);
        end
        request.background = background;
    end

    % send
    if qDoTimeConversion
        this.submit(request,int64([st et]));
    else
        % Filler timestamps are already in Pro Lab time.
        times = int64([st et]);
        this.transmit(request,times,times);
    end
end
