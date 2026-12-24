function frame = controllerFrame(tracker,windowMs,hz,readKeys)
% Only this live adapter reads the tracker, host clock and keyboard.
frame.eyes = Titta.eyeMask(tracker.calibrationEye);
frame.gaze = tracker.buffer.peekN('gaze',max(1,round(windowMs*hz/1000)));
frame.time = tracker.buffer.systemTimestamp; % system microseconds
frame.keys = {};
if readKeys
    [down,~,codes] = KbCheck();
    if down, frame.keys = cellstr(KbName(codes)); end
end
end
