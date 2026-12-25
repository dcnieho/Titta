function [out,tick,flipT] = computeCalibration(obj,wpnt,out,drawFrame,eyeIms,tick,flipT)
    % Compute and apply the calibration, and retrieve its data. Meanwhile, keep
    % the animation on the screen alive for a smooth experience by calling
    % eyeIms = drawFrame(eyeIms,tick) for each frame. eyeIms is the state of the
    % eye images on the operator screen.
    %
    % out is the calibration record, fields result, computedCal and
    % calibratedEyes are filled in. If the calibration was not successful, only
    % result is. The returned tick and flipT are those of the last frame, these
    % frames are not stored in out.flips.
    obj.calibrationClock = tic;
    obj.buffer.calibrationComputeAndApply();
    computeResult   = [];
    calData         = [];
    while isempty(calData)
        tick    = tick+1;
        eyeIms  = drawFrame(eyeIms,tick);
        flipT   = Screen('Flip',wpnt(1),flipT+1/1000);
        if ~isscalar(wpnt)
            Screen('Flip',wpnt(2),[],[],2);
        end
        [~,~,keys] = KbCheck();
        if any(keys) && any(strcmpi(KbName(keys),'escape'))
            error('Titta:CalibrationCancelled','Cancelled while waiting for calibration.')
        end

        % first get computeAndApply result, then get calibration data
        if isempty(computeResult)
            computeResult = obj.pollCalibration('Compute');
            if ~isempty(computeResult)
                if ~strncmpi(computeResult.calibrationResult.status,'Success',7)
                    % calibration unsuccessful, we bail now
                    break;
                end
                % issue command to get calibration data
                obj.calibrationClock = tic;
                obj.buffer.calibrationGetData();
            end
        else
            calData = obj.pollCalibration('GetCalibrationData');
        end
    end
    out.result = fixupTobiiCalResult(computeResult.calibrationResult,Titta.eyeMask(obj.calibrationEye));
    if ~isempty(calData)
        out.computedCal     = calData.calibrationData;
        out.calibratedEyes  = obj.calibratedEyes;
    end
end
