function result = pollCalibration(obj,action)
    if toc(obj.calibrationClock)>obj.settings.calibrationTimeout
        error('Titta:CalibrationTimeout','Timed out waiting for %s.',action)
    end
    idx = find(cellfun(@(r) strcmp(r.workItem.action,action),obj.pendingResults),1);
    if ~isempty(idx)
        result = obj.pendingResults{idx};
        obj.pendingResults(idx) = [];
    else
        result = obj.buffer.calibrationRetrieveResult();
        if isempty(result), return; end
        if ~strcmp(result.workItem.action,action)
            % A cancelled collection may finish during a discard.
            if ~(strcmp(action,'DiscardData') && strcmp(result.workItem.action,'CollectData'))
                obj.pendingResults{end+1} = result;
            end
            result = [];
            return
        end
    end
    % Collection has its own retry policy. Apply failures are handled
    % by the caller so the operator can keep the previous selection.
    if result.status~=0 && ~ismember(action,{'CollectData','ApplyCalibrationData'})
        error('Titta:CalibrationSDK','%s failed: %s',action,result.statusString)
    end
    if strcmp(action,'Compute')
        field = 'calibrationResult';
    elseif strcmp(action,'GetCalibrationData')
        field = 'calibrationData';
    else
        return
    end
    if ~isfield(result,field) || isempty(result.(field)) || ...
            (strcmp(action,'Compute') && ~all(isfield(result.calibrationResult,{'status','points'})))
        error('Titta:CalibrationPayload','%s returned no %s (%s).',action,field,result.statusString)
    end
    if strcmp(action,'Compute')
        % The second monocular compute can report success for both eyes.
        eyes = Titta.snapshotEyes(result.calibrationResult);
        if ~isempty(eyes), obj.setCalibratedEyes(eyes); end
    end
end
