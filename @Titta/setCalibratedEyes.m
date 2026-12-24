function setCalibratedEyes(obj,eyes)
    % Legacy calibration blobs may lack a result or an eye mask.
    if isempty(eyes), eyes = [false false]; end
    if isequal(obj.calibratedEyes,eyes), return; end
    obj.calibratedEyes = eyes;
    obj.eyeHistory.systemTimeStamp(end+1) = obj.buffer.systemTimestamp;
    obj.eyeHistory.calibratedEyes(:,end+1) = eyes.';
end
