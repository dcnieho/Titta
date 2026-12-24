function gaps = stimulusGaps(times,final)
% Intervals are sorted by start time. An end of -1 means the next stimulus
% implicitly ends this one, so there is no gap to fill between them.
if isempty(times), gaps = []; return; end
if nargin<2, final = true; end
assert(~final || times(end,2)~=-1,'The final stimulus requires an explicit end timestamp')
i = find(diff(times(:,1))<=0,1);
if ~isempty(i)
    error('TalkToProLab:DuplicateStart','Duplicate stimulus start timestamps at %d us.',times(i,1))
end
i = find(times(:,2)~=-1 & times(:,2)<=times(:,1),1);
if ~isempty(i)
    error('TalkToProLab:InvalidDuration','Invalid stimulus duration from %d to %d us.',times(i,1),times(i,2))
end
explicit = times(1:end-1,2)~=-1;
delta = times(2:end,1)-times(1:end-1,2);
i = find(explicit & delta<0,1);
if ~isempty(i)
    error('TalkToProLab:Overlap','Overlapping stimulus intervals. Stimulus starting at %d us ends at %d us, after the next start at %d us.',...
        times(i,1),times(i,2),times(i+1,1))
end
gaps = find(explicit & delta>0);
end
