function gaze = validationWindow(buffer,startTime,duration,hz)
% System timestamps are in microseconds. Allow half a sample of jitter.
count = max(1,round(duration*hz));
slack = int64(5e5/hz);
gaze = buffer.peekTimeRange('gaze',startTime-slack,startTime+int64(duration*1e6));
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
