function [x,y] = tobii_get_gaze(samples,ts_field,filters,client,scrRes,eyes)
[x,y] = deal(nan);
if isempty(samples.(ts_field)), return; end
samples.systemTimeStamp = samples.(ts_field);
xy = Titta.gazePixels(samples,scrRes,eyes);
qFilter = strcmp(filters(:,1),client);
if ~any(qFilter)
    x = xy(1,end);
    y = xy(2,end);
    return
end
filter = filters{qFilter,2};
times = double(samples.systemTimeStamp)/1000; % microseconds to milliseconds
for i=1:numel(times)
    [x,y] = filter.addSample(times(i),xy(1,i),xy(2,i));
end
end
