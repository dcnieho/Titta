function result = waitCalibration(obj,action)
    result = obj.pollCalibration(action);
    % only a new press of escape cancels. It may still be down from the action
    % that got us here (by default, it is the key to start a recalibration)
    wasDown = true;
    while isempty(result)
        if ~strcmp(action,'Exit')
            [~,~,keys] = KbCheck();
            isDown = any(keys) && any(strcmpi(KbName(keys),'escape'));
            if isDown && ~wasDown
                error('Titta:CalibrationCancelled','Cancelled while waiting for %s.',action)
            end
            wasDown = isDown;
        end
        % Yield between polls so waiting for the SDK does not occupy a CPU core.
        WaitSecs('YieldSecs',0.001);
        result = obj.pollCalibration(action);
    end
end
