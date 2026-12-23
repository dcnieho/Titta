function stopRecordAll(obj)
    obj.buffer.stop('gaze');
    if obj.buffer.hasStream('eyeOpenness'), obj.buffer.stop('eyeOpenness'); end
    obj.buffer.stop('eyeImage');
    obj.buffer.stop('externalSignal');
    obj.buffer.stop('timeSync');
    obj.buffer.stop('positioning');
    % NB: do not stop the notification stream. It should run for the
    % whole time class is initialized
end
