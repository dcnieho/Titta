function doEnterCalibrationMode(obj)
    qDoMonocular = ismember(obj.calibrationEye,{'left','right'});
    obj.calibrationClock = tic;
    if ~obj.buffer.enterCalibrationMode(qDoMonocular)
        error('Titta:CalibrationMode','Could not enqueue Enter. Calibration mode is already active.')
    end
    obj.waitCalibration('Enter');
    obj.setCalibratedEyes([false false]);
end
