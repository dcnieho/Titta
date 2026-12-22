function rows = trialQuality(gaze,onset,offset,hz,eye)
% Use stimulus boundaries, including periods with no samples at either end.
duration = double(offset-onset)/1000;
assert(duration>0,'Stimulus duration must be positive')
expected = max(1,round(duration*hz/1000));
sel = gaze.systemTimeStamp>=onset & gaze.systemTimeStamp<offset;
received = nnz(sel);
missing = 100*max(0,1-received/expected);
rows = cell(0,10);
for side={'left','right'}
    if ~strcmp(eye,'both') && ~strcmp(eye,side{1}), continue; end
    valid = 0;
    longest = duration;
    invalid = nan; % no received samples means no denominator
    if received
        g = gaze.(side{1}).gazePoint;
        flags = g.valid(sel);
        usable = flags(:).' & all(isfinite(g.onDisplayArea(:,sel)),1);
        valid = nnz(usable);
        if valid
            % Estimate the longest dropout in nominal sample intervals.
            % Include the leading and trailing periods without valid gaze.
            time = double(gaze.systemTimeStamp(sel)-onset)/1000;
            time = time(usable);
            gaps = [time(1) diff(time(:).')-1000/hz duration-time(end)-1000/hz];
            longest = round(max(gaps)*hz/1000)*1000/hz;
        end
        invalid = 100*(1-valid/received);
    end
    rows(end+1,:) = {side{1},duration,hz,expected,received,valid,missing,invalid,100*max(0,1-valid/expected),longest};
end
end
