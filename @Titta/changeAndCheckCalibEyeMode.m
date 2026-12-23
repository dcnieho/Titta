function changeAndCheckCalibEyeMode(obj,mode)
    if nargin<2 || isempty(mode)
        mode = obj.settings.calibrateEye;
    end
    % check requested eye calibration mode
    eyes = Titta.eyeMask(mode);
    if ismember(mode,{'left','right'}) && ~isempty(obj.buffer)
        assert(obj.hasCap('CanDoMonocularCalibration'),'You requested recording from only the %s eye, but this %s does not support monocular calibrations. Set mode to ''both''',mode,obj.settings.tracker);
    end

    % finally, update selected mode
    obj.settings.calibrateEye = mode;
    % and set which eyes are calibrated
    obj.calibrateLeftEye  = eyes(1);
    obj.calibrateRightEye = eyes(2);
end
