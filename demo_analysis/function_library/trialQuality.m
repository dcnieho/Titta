function rows = trialQuality(gaze,onset,offset,hz,eye)
% Use stimulus boundaries, including periods with no samples at either end.
duration = double(offset-onset)/1000;
assert(duration>0,'Stimulus duration must be positive')
[~,changes] = Titta.getEyesToUse(eye);
edges = [onset changes(changes>onset & changes<offset) offset];
active = Titta.getEyesToUse(eye,edges(1:end-1));
sel = gaze.systemTimeStamp>=onset & gaze.systemTimeStamp<offset;
samples = find(sel);
use = Titta.getEyesToUse(eye,gaze.systemTimeStamp(samples));
rows = cell(0,9);
sides = {'left','right'};
for e=1:2
    if ~any(active(e,:)), continue; end
    % Use time, including periods without samples, to derive the denominator.
    duration = double(active(e,:))*double(diff(edges)).'/1000;
    expected = max(1,round(duration*hz/1000));
    idx = samples(use(e,:));
    received = numel(idx);
    missing = 100*max(0,1-received/expected);
    valid = 0;
    invalid = nan; % no received samples means no denominator
    if received
        g = gaze.(sides{e}).gazePoint;
        flags = g.valid(idx);
        usable = flags(:).' & all(isfinite(g.onDisplayArea(:,idx)),1);
        valid = nnz(usable);
        invalid = 100*(1-valid/received);
    end
    rows(end+1,:) = {sides{e},duration,hz,expected,received,valid,missing,invalid,100*max(0,1-valid/expected)};
end
end
