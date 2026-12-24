function [dur,currentlyInArea,state] = getGazeDurationInArea(EThndl,tobiiStartT,tobiiEndT,winRes,poly,qOnlyLastFix,state)
% Return duration in seconds for the most recent in-area episode
% when qOnlyLastFix is true, or for all episodes combined otherwise.
% Pass state back only for the same polygon and start time as the end
% time advances. Timestamps and accumulated durations are in microseconds.
if nargin<7 || isempty(state)
    state = struct('eyes',Titta.getEyesToUse(EThndl),'cursor',int64(tobiiStartT),'last',int64(0),'inside',false, ...
        'total',0,'episode',0,'maxGap',max(1,2.5e6/EThndl.frequency));
end
if isempty(tobiiEndT), tobiiEndT = EThndl.buffer.systemTimestamp; end
% The cursor advances one microsecond beyond each processed timestamp
% so repeated calls do not count samples twice.
gaze = EThndl.buffer.peekTimeRange('gaze',state.cursor,tobiiEndT);
if ~isempty(gaze) && ~isempty(gaze.systemTimeStamp)
    % Combine the valid eyes and convert to pixels before testing the polygon.
    [eyes,changes] = Titta.getEyesToUse(EThndl,gaze.systemTimeStamp);
    pos = Titta.gazePixels(gaze,winRes,eyes);
    inside = inpolygon(pos(1,:),pos(2,:),poly(1,:),poly(2,:));
    for i=1:numel(inside)
        t = gaze.systemTimeStamp(i);
        if t<state.cursor, continue; end
        if any(changes>state.last & changes<=t)
            state.inside = false;
            state.episode = 0;
        end
        state.eyes = eyes(:,i).';
        dt = double(t-state.last);
        if inside(i)
            % Count time only between consecutive in-area samples. A gap longer
            % than 2.5 nominal sample intervals starts a new episode, so missing
            % data cannot extend a fixation.
            if state.inside && dt<=state.maxGap
                state.total = state.total+dt;
                state.episode = state.episode+dt;
            else
                state.episode = 0;
            end
        end
        state.inside = inside(i);
        state.last = t;
        state.cursor = t+1;
    end
end
% Treat the last position as current for 50 ms or 2.5 sample intervals,
% whichever is longer. Older samples cannot establish gaze at the end time.
currentlyInArea = state.inside && double(tobiiEndT-state.last)<=max(50000,state.maxGap);
if qOnlyLastFix, dur = state.episode/1e6; else, dur = state.total/1e6; end
end
