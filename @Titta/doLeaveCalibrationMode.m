function issuedLeave = doLeaveCalibrationMode(obj)
    obj.calibrationClock = tic;
    % If calibration mode was already inactive, no Exit was queued
    % and there will be no corresponding result to wait for.
    issuedLeave = obj.buffer.leaveCalibrationMode();
    if issuedLeave, obj.waitCalibration('Exit'); end
    obj.pendingResults = {};
end
