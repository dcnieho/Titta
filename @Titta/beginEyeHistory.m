function beginEyeHistory(obj,eye,previous)
    if isempty(eye)
        eye = 'both';
        if isfield(previous,'selectedCal') && ~isempty(previous.selectedCal) && previous.selectedCal(1)>0
            eye = previous.attempt{previous.selectedCal(1)}.eye;
        end
    end
    obj.changeAndCheckCalibEyeMode(eye);
    % Start a fresh timeline even when prepopulating from an older call.
    obj.eyeHistory = struct('systemTimeStamp',obj.buffer.systemTimestamp,...
                            'calibratedEyes',obj.calibratedEyes.');
end
