function metrics = recordingMetrics(history)
% Combine the validation results of all calibration calls in a recording,
% see validationMetrics for the output. Each eye's metrics come from the
% last call with a usable validation for that eye. This supports eyes that
% were calibrated in separate calls, and ignores aborted calls.
metrics = nan(1,8);
for k=1:numel(history)
    current = validationMetrics(history{k});
    if all(isnan(current)), continue; end
    for eye=1:2
        cols = eye:2:8;
        if any(~isnan(current(cols)))
            metrics(cols) = current(cols);
        elseif isfield(history{k},'calibratedEyes') && numel(history{k}.calibratedEyes)==2 && ~history{k}.calibratedEyes(eye)
            % this call replaced the calibration that was in use for this eye
            metrics(cols) = nan;
        end
    end
end
end
