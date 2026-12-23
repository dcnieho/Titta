function systemTime = getTimeAsSystemTime(PTBtime)
    % Get Tobii system time or convert a Psychtoolbox timestamp.
    %
    %    SYSTEMTIME = Titta.getTimeAsSystemTime() uses GetSecs when
    %    available, otherwise the SDK clock. No tracker is needed.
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

    persistent onLinux useGetSecs
    if isempty(onLinux)
        onLinux = isunix && ~ismac;
    end
    if nargin<1
        % Resolve the clock once, keeping file lookups out of timed loops.
        if isempty(useGetSecs)
            useGetSecs = exist('GetSecs','file')==3;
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
    end
    systemTime = int64(PTBtime*1e6);
end
