function guard = calibrationGuard(obj,wpnt,state,mode,controller)
    streams = {'gaze','eyeOpenness','eyeImage','externalSignal','timeSync','positioning'};
    active = cellfun(@(s) obj.buffer.hasStream(s) && obj.buffer.isRecording(s),streams);
    saved.streams = streams(active);
    saved.asGif = any(strcmp(saved.streams,'eyeImage')) && obj.buffer.eyeImagesAsGif();
    saved.frequency = obj.frequency;
    saved.trackingMode = obj.trackingMode;
    saved.settings = obj.settings;
    obj.pendingResults = {};
    obj.calibrationComplete = false;
    validateattributes(obj.settings.calibrationTimeout,{'numeric'},{'scalar','finite','positive'})
    % Both calibration interfaces need openness for the head display.
    saved.mergeOpenness = obj.configureEyeOpenness(true);
    guard = onCleanup(@() obj.restoreCalibration(wpnt,state,mode,controller,saved));
end
