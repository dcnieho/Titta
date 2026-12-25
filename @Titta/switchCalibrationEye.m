function cleared = switchCalibrationEye(obj,eye)
    cleared = false;
    if strcmp(obj.calibrationEye,eye), return; end
    % Both individual eyes use the same monocular SDK mode. Bimonocular
    % calibration must stay in that mode between eyes or we lose the first.
    changeMode = strcmp(eye,'both')~=strcmp(obj.calibrationEye,'both');
    obj.changeAndCheckCalibEyeMode(eye);
    obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(eye)));
    if changeMode && obj.doLeaveCalibrationMode()
        obj.doEnterCalibrationMode();
        cleared = true;
    end
end
