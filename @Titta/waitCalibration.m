function result = waitCalibration(obj,action)
    result = obj.pollCalibration(action);
    while isempty(result)
        if ~strcmp(action,'Exit')
            [~,~,keys] = KbCheck();
            if any(keys) && any(strcmpi(KbName(keys),'escape'))
                error('Titta:CalibrationCancelled','Cancelled while waiting for %s.',action)
            end
        end
        % Yield between polls so waiting for the SDK does not occupy a CPU core.
        WaitSecs('YieldSecs',0.001);
        result = obj.pollCalibration(action);
    end
end
