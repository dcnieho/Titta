function doEnterCalibrationMode(obj)
    qDoMonocular = ismember(obj.settings.calibrateEye,{'left','right'});
    if qDoMonocular
        assert(obj.hasCap('CanDoMonocularCalibration'),'You requested calibrating only the %s eye, but this %s does not support monocular calibrations. Set settings.calibrateEye to ''both''',obj.settings.calibrateEye,obj.settings.tracker);
    end
    obj.calibrationClock = tic;
    if ~obj.buffer.enterCalibrationMode(qDoMonocular)
        error('Titta:CalibrationMode','Could not enqueue Enter. Calibration mode is already active.')
    end
    obj.waitCalibration('Enter');
end
