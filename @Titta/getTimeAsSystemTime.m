function systemTime = getTimeAsSystemTime(PTBtime)
    % Get Tobii system time or convert a Psychtoolbox timestamp.
    %
    %    SYSTEMTIME = Titta.getTimeAsSystemTime() uses GetSecs when
    %    available, otherwise the SDK clock. On macOS it always uses the
    %    SDK clock. No tracker is needed.
    %
    %    SYSTEMTIME = Titta.getTimeAsSystemTime(PTBTIME) maps the
    %    provided PTBTIME to Tobii SYSTEMTIME.
    %
    %    PTBTIME is PsychtoolBox time (e.g. from GetSecs, audio or
    %    video timestamps, PsychHID timestamps, etc). PTB time is
    %    in seconds.
    %
    %    SYSTEMTIME is Tobii system time in microseconds. It may be
    %    using a different computer clock than PTB time. In that
    %    case, this function not only converts from seconds to
    %    microseconds, but also remaps the time between the clocks.
    %
    %    See also TITTA.SENDMESSAGE

    persistent onLinux onMac useGetSecs
    if isempty(onLinux)
        onMac   = ismac;
        onLinux = isunix && ~onMac;
    end
    if nargin<1
        % Resolve the clock once, keeping file lookups out of timed loops.
        if isempty(useGetSecs)
            % On macOS, the SDK does not use the clock of GetSecs.
            useGetSecs = ~onMac && exist('GetSecs','file')==3;
        end
        if ~useGetSecs
            systemTime = Titta.SDK.getSystemTimestamp();
            return
        elseif onLinux
            % The SDK uses CLOCK_MONOTONIC, the fourth output.
            [~,~,~,PTBtime] = GetSecs('AllClocks');
        else
            PTBtime = GetSecs();
        end
    elseif onLinux
        % Explicit Linux PTB timestamps use CLOCK_REALTIME. Refresh
        % the offset on every conversion to track NTP adjustments.
        [PTBgs,~,~,PTBmono] = GetSecs('AllClocks');
        PTBtime = PTBtime-PTBgs+PTBmono;
    elseif onMac
        % GetSecs stops while the computer sleeps and is not adjusted to
        % real time, unlike the clock of the SDK (CLOCK_MONOTONIC). Measure
        % the offset on every conversion, as it changes.
        systemTime = int64(PTBtime*1e6+clockOffset());
        return
    end
    systemTime = int64(PTBtime*1e6);
end

function offset = clockOffset()
    % SDK time minus GetSecs in microseconds. Uses the tightest of three
    % readings, in case one is interrupted.
    width = inf;
    for k=1:3
        before = GetSecs();
        now = Titta.SDK.getSystemTimestamp();
        after = GetSecs();
        if after-before<width
            width = after-before;
            offset = double(now)-(before+after)/2*1e6;
        end
    end
end
