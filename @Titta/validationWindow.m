function [gaze,ready] = validationWindow(buffer,startTime,duration,hz)
% System timestamps are in microseconds. Allow half a sample of jitter.
count = max(1,round(duration*hz));
slack = int64(5e5/hz);
endTime = startTime+int64(duration*1e6);
ready = true;
% Allow delayed callbacks up to two sample periods (at least 10 ms).
% Keep processing display frames while waiting. Never extend the data window.
if nargout>1 && buffer.systemTimestamp<endTime+int64(max(10000,2e6/hz))
    latest = buffer.peekN('gaze',1);
    ready = ~isempty(latest) && ~isempty(latest.systemTimeStamp) && latest.systemTimeStamp(end)>=endTime;
    if ~ready, gaze = []; return; end
end
gaze = buffer.peekTimeRange('gaze',startTime-slack,endTime);
if numel(gaze.systemTimeStamp)>count
    % All MEX gaze fields have samples along the last (second) dimension.
    gaze = lastSamples(gaze,count);
end
end

function data = lastSamples(data,count)
names = fieldnames(data);
for k=1:numel(names)
    field = names{k};
    value = data.(field);
    if isstruct(value)
        data.(field) = lastSamples(value,count);
    elseif ~isempty(value)
        data.(field) = value(:,end-count+1:end);
    end
end
end
