function gaps = stimulusGaps(times,final)
% Intervals are sorted by start time. An end of -1 means the next stimulus
% implicitly ends this one, so there is no gap to fill between them.
if isempty(times), gaps = []; return; end
if nargin<2, final = true; end
assert(~final || times(end,2)~=-1,'The final stimulus requires an explicit end timestamp')
assert(all(diff(times(:,1))>0),'Duplicate stimulus start timestamps')
assert(all(times(:,2)==-1 | times(:,2)>times(:,1)),'Invalid stimulus duration')
delta = times(2:end,1)-times(1:end-1,2);
assert(all(delta>=0),'Overlapping stimulus intervals')
gaps = find(delta>0 & times(1:end-1,2)~=-1);
end
