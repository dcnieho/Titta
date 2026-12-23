function changeAndCheckCalibEyeMode(obj,mode)
    if nargin<2 || isempty(mode)
        mode = obj.settings.calibrateEye;
    end
    % check requested eye calibration mode
    assert(ismember(mode,{'both','left','right'}),'Monocular/binocular recording setup ''%s'' not recognized. Supported modes are [''both'', ''left'', ''right'']',mode)
    if ismember(mode,{'left','right'}) && ~isempty(obj.buffer)
        assert(obj.hasCap('CanDoMonocularCalibration'),'You requested recording from only the %s eye, but this %s does not support monocular calibrations. Set mode to ''both''',mode,obj.settings.tracker);
    end

    % finally, update selected mode
    obj.settings.calibrateEye = mode;
    % and set which eyes are calibrated
    switch obj.settings.calibrateEye
        case 'both'
            obj.calibrateLeftEye  = true;
            obj.calibrateRightEye = true;
        case 'left'
            obj.calibrateLeftEye  = true;
            obj.calibrateRightEye = false;
        case 'right'
            obj.calibrateLeftEye  = false;
            obj.calibrateRightEye = true;
    end
end
