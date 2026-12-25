function [issuedLoad,clearedPrevious] = loadOtherCal(obj,cal,calNo,skipCheck,alsoSwitchMode)
    % Returns whether an ApplyCalibrationData action was issued. When
    % false, the requested calibration is already active upon return.
    % clearedPrevious tells whether calibration mode was reentered, so that
    % the eye tracker no longer has the calibration that was active before.
    issuedLoad      = ~isempty(cal.cal.computedCal);
    clearedPrevious = false;
    if ~issuedLoad
        % Zero-point calibration: there is no data to load. Reentering
        % calibration mode clears any applied calibration, for both eyes. So
        % don't do that when only the other eye is calibrated.
        obj.sendMessage(sprintf('LOAD CALIBRATION (%s), calibration no. %d (default, no calibration points)',getEyeLbl(cal.eye),calNo));
        clearedPrevious = obj.switchCalibrationEye(cal.eye);
        if any(obj.calibratedEyes & Titta.eyeMask(cal.eye))
            obj.doLeaveCalibrationMode();
            obj.doEnterCalibrationMode();
            clearedPrevious = true;
        end
    else
        obj.sendMessage(sprintf('LOAD CALIBRATION (%s), calibration no. %d',getEyeLbl(cal.eye),calNo));

        if nargin>4 && ~isempty(alsoSwitchMode) && alsoSwitchMode
            clearedPrevious = obj.switchCalibrationEye(cal.eye);
        end

        % load previous calibration
        obj.calibrationClock = tic;
        obj.buffer.calibrationApplyData(cal.cal.computedCal);

        if nargin>3 && ~isempty(skipCheck) && skipCheck
            % return immediately
            return
        end

        % wait for it to have loaded successfully
        result = obj.waitCalibration('ApplyCalibrationData');
        if result.status~=0
            error('Titta:CalibrationSDK','Error loading calibration: %s',result.statusString)
        end
        obj.setCalibratedEyes(Titta.snapshotEyes(cal.cal));
    end
end
