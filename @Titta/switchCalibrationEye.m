function switchCalibrationEye(obj,eye)
    if strcmp(obj.settings.calibrateEye,eye), return; end
    obj.changeAndCheckCalibEyeMode(eye);
    obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(eye)));
    if obj.doLeaveCalibrationMode(), obj.doEnterCalibrationMode(); end
end
