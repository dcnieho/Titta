function previous = configureEyeOpenness(obj,include)
    previous = [];
    if ~obj.buffer.hasStream('eyeOpenness'), return; end
    % Fusion advertises eye openness even at 250 Hz, where it cannot deliver it.
    enabled = include && ~(strcmp(obj.model,'Tobii Pro Fusion') && obj.frequency==250);
    previous = obj.buffer.setIncludeEyeOpennessInGaze(enabled);
end
