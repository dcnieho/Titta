function time = sendMessage(obj,str,time)
    % Store timestamped message
    %
    %    TIME = Titta.sendMessage(MESSAGE) stores the message
    %    MESSAGE with the current system timestamp.
    %
    %    TIME is the timestamp (in microseconds) indicating the eye
    %    tracker's system time at which the timestamp was stored.
    %
    %    TIME = Titta.sendMessage(MESSAGE,TIMESTMP) stores MESSAGE
    %    with the provided TIMESTAMP.
    %
    %    TIMESTAMP should be provided in seconds (will be stored as
    %    microseconds). Candidate times are the timestamps provided
    %    by PsychToolbox, such as the timestamp returned by
    %    Screen('Flip') or keyboard functions such as KbEventGet.
    %    These directly correspond to the eye tracker's system time
    %    on Windows, and are transparently remapped to system time
    %    on Linux with less than 20 microsecond error.
    %
    %    See also TITTA.GETMESSAGES, TITTA.GETTIMEASSYSTEMTIME

    if nargin>=3
        time = obj.getTimeAsSystemTime(time);
    elseif ~isempty(obj.buffer)
        time = obj.buffer.systemTimestamp;
    else
        % Messages can also be logged before init.
        time = Titta.getTimeAsSystemTime();
    end
    str = Titta.utils.ensureStringIsChar(str);
    assert(ischar(str) && (isrow(str) || isempty(str)),'Message must be a character vector or scalar string.')
    obj.msgs.append({time,str});
    if obj.settings.debugMode
        fprintf('%d: %s\n',time,str);
    end
end
