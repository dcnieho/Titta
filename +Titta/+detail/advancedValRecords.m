function idxs = advancedValRecords(attempt,whichCal)
% Indices of the validation records that hold the current data of each point
% for calibration whichCal, in chronological order. A point whose last
% measurement was discarded has no data: an older measurement of that point is
% not used again.
idxs    = [];
points  = [];
if ~Titta.detail.hasValue(attempt,'val'), return; end
for p=length(attempt.val):-1:1
    rec = attempt.val{p};
    if isempty(rec) || isnan(rec.point(1)) || rec.whichCal~=whichCal || rec.wasCancelled || any(points==rec.point(1))
        continue;
    end
    if rec.wasDiscarded
        points = [points rec.point(1)]; %#ok<AGROW>
    elseif Titta.detail.hasValue(rec,'gazeData')
        points = [points rec.point(1)]; %#ok<AGROW>
        idxs   = [p idxs]; %#ok<AGROW>
    end
end
end
