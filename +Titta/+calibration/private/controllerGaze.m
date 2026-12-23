function [pos,left,right,time,onScreen] = controllerGaze(frame,res,method,minValid,maxAge)
% Frame and gaze timestamps are in microseconds. The controller uses
% milliseconds for maxAge and the returned time. Use the latest sample
% time for fresh data and the frame time when gaze is missing or stale.
time = double(frame.time)/1000;
gaze = frame.gaze;
if ~isempty(gaze) && ~isempty(gaze.systemTimeStamp)
    latest = double(gaze.systemTimeStamp(end))/1000;
    if time-latest>maxAge
        gaze = [];
    else
        oldest = frame.time-int64(maxAge*1000);
        if gaze.systemTimeStamp(1)<oldest
            % Exclude older samples even if the latest one is fresh, so gaze
            % from before the current window cannot influence the decision.
            recent = gaze.systemTimeStamp>=oldest;
            gaze.left.gazePoint.valid = gaze.left.gazePoint.valid & recent;
            gaze.right.gazePoint.valid = gaze.right.gazePoint.valid & recent;
        end
        time = latest;
    end
end
eyes = [true true]; % Offline replay may not supply calibration metadata.
if isfield(frame,'eyes'), eyes = frame.eyes; end
[pos,left,right] = Titta.gazePixels(gaze,res,eyes,method,minValid);
onScreen = all(pos>0 & pos<res(:));
end
