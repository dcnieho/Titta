function out = validationQuality(offsets,invalid,timestamps,expected,hz)
% Offsets are angular errors, one column per received sample.
invalid            = invalid | ~all(isfinite(offsets),1);
offsets(:,invalid) = nan;

% 1. Accuracy
out.offs     = offsets;
out.acc2D    = Titta.detail.mynanmean(offsets,2);
out.acc1D    = hypot(out.acc2D(1),out.acc2D(2));

% 2. RMS sample-to-sample displacement
% Exclude pairs with non-increasing timestamps or gaps longer than
% 1.5 nominal sample intervals. Timestamps are in microseconds.
delta        = diff(offsets,1,2);
gaps         = double(diff(timestamps));
delta(:,gaps<=0 | gaps>1.5e6/hz) = nan;
out.RMS2D    = sqrt(Titta.detail.mynanmean(delta.^2,2));
out.RMS1D    = hypot(out.RMS2D(1),out.RMS2D(2));

% 3. Standard deviation
out.STD2D    = mynanstd(offsets,[],2);
out.STD1D    = hypot(out.STD2D(1),out.STD2D(2));

% 4. Data loss
% Count both invalid and missing samples against the expected sample count.
out.dataLoss = 100*(1-min(1,nnz(~invalid)/expected));
end
