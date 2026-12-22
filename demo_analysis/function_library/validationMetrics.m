function metrics = validationMetrics(session)
% Return left/right pairs for accuracy, RMS, STD (degrees) and data loss
% (%). Missing eyes and sessions without usable validation stay NaN.
metrics = nan(1,8);
if isempty(session) || session.wasSkipped || isempty(session.selectedCal), return; end
sel = session.selectedCal;
if ~isfinite(sel(1)) || sel(1)<1, return; end
attempt = session.attempt{sel(1)};
if ~isfield(attempt,'val'), return; end
% Search newest first. Standard calibration needs a successful validation.
% For advanced calibration, use the latest allPoints summary for the selected
% calibration, skipping cancelled or discarded validations.
for k=numel(attempt.val):-1:1
    val = attempt.val{k};
    if isempty(val), continue; end
    if strcmp(session.type,'advanced')
        if val.whichCal~=sel(2) || ~isfield(val,'allPoints') || (isfield(val,'wasCancelled') && val.wasCancelled) || ...
                (isfield(val,'wasDiscarded') && val.wasDiscarded), continue; end
        val = val.allPoints;
    elseif val.status~=1
        continue
    end
    if ~all(isfield(val,{'acc1D','RMS1D','STD1D','dataLoss'})), continue; end
    values = [val.acc1D(:) val.RMS1D(:) val.STD1D(:) 100*val.dataLoss(:)];
    if size(values,1)==2
        metrics = values(:).';
    else
        metrics(1+strcmp(attempt.eye,'right'):2:end) = values;
    end
    return
end
end
