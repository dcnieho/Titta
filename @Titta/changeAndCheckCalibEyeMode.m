function changeAndCheckCalibEyeMode(obj,mode)
    mode = Titta.utils.ensureStringIsChar(mode);
    Titta.eyeMask(mode); % validate before changing state
    if ismember(mode,{'left','right'}) && ~isempty(obj.buffer)
        assert(obj.hasCap('CanDoMonocularCalibration'),'You requested calibration of only the %s eye, but this %s does not support monocular calibrations. Set mode to ''both''',mode,obj.settings.tracker);
    end

    % finally, update selected mode
    obj.calibrationEye = mode;
end
