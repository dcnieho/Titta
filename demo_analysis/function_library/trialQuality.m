function rows = trialQuality(gaze,onset,offset,hz,eye)
% Use stimulus boundaries, including periods with no samples at either end.
duration = double(offset-onset)/1000;
assert(duration>0,'Stimulus duration must be positive')
expected = max(1,round(duration*hz/1000));
sel = gaze.systemTimeStamp>=onset & gaze.systemTimeStamp<offset;
received = nnz(sel);
missing = 100*max(0,1-received/expected);
rows = cell(0,9);
for side={'left','right'}
    if ~strcmp(eye,'both') && ~strcmp(eye,side{1}), continue; end
    valid = 0;
    invalid = nan; % no received samples means no denominator
    if received
        g = gaze.(side{1}).gazePoint;
        flags = g.valid(sel);
        usable = flags(:).' & all(isfinite(g.onDisplayArea(:,sel)),1);
        valid = nnz(usable);
        invalid = 100*(1-valid/received);
    end
    rows(end+1,:) = {side{1},duration,hz,expected,received,valid,missing,invalid,100*max(0,1-valid/expected)};
end
end
