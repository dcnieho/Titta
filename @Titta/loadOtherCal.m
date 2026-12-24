function loadOtherCal(obj,cal,calNo,skipCheck,alsoSwitchMode)
    if ~isempty(cal.cal.computedCal)    % empty when doing zero-point calibration. There is nothing to load or change then anyway, so is ok to skip. NB: rethink if user ever gains interface for changing number of calibration points
        obj.sendMessage(sprintf('LOAD CALIBRATION (%s), calibration no. %d',getEyeLbl(cal.eye),calNo));

        % first check we're in right calibration mode
        if nargin>4 && ~isempty(alsoSwitchMode) && alsoSwitchMode
            % check that current calibration mode matches that
            % of the calibration selected to be loaded.
            % If not exit, calibration mode and reenter the
            % correct one
            if ~strcmp(cal.eye,obj.calibrationEye)
                % first change eye to be calibrated
                obj.changeAndCheckCalibEyeMode(cal.eye);
                obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(obj.calibrationEye)));
                % now also change mode in all cases (as this
                % also wipes state clean, so also wanted when
                % we remain monocular, but switch from left to
                % right eye)
                obj.doLeaveCalibrationMode();
                obj.doEnterCalibrationMode();
            end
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
