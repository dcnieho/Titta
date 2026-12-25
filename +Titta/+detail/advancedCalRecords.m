function cals = advancedCalRecords(attempt,whichCal)
% Collect the calibration records that contributed to calibration whichCal of
% an advanced calibration attempt, in chronological order. The last one gets
% the calibration itself. Empty if whichCal is 0. Data that were discarded
% after the calibration was computed did contribute to it.
idxs    = [];
points  = [];
% find last successful action for each point
for c=whichCal:-1:1
    rec = attempt.cal{c};
    if isnan(rec.point(1)) || any(points==rec.point(1)) || rec.wasCancelled
        continue;
    end
    isDiscard   = Titta.detail.hasValue(rec,'discardStatus');
    if isDiscard || (Titta.detail.hasValue(rec,'collectStatus') && rec.collectStatus.status==0)
        % if this is a discard, older data of the point did not contribute
        points  = [points rec.point(1)]; %#ok<AGROW>
        if ~isDiscard || rec.discardStatus.status==0
            idxs    = [c idxs]; %#ok<AGROW>
        end
    end
end
fields  = {'point','timestamp','collectStatus','discardStatus'};
cals    = cell(1,length(idxs));
for c=1:length(idxs)
    cals{c} = Titta.detail.newCalRecord('advancedCal');
    for f=1:length(fields)
        if isfield(attempt.cal{idxs(c)},fields{f})
            cals{c}.(fields{f}) = attempt.cal{idxs(c)}.(fields{f});
        end
    end
end
% calibration data, etc
if ~isempty(cals)
    cals{end}.computeResult  = attempt.cal{whichCal}.computeResult;
    cals{end}.computedCal    = attempt.cal{whichCal}.computedCal;
    cals{end}.calibratedEyes = Titta.snapshotEyes(attempt.cal{whichCal});
end
end
