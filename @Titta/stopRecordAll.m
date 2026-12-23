function stopRecordAll(obj)
    obj.buffer.stop('gaze');
    obj.buffer.stop('eyeImage');
    obj.buffer.stop('externalSignal');
    obj.buffer.stop('timeSync');
    obj.buffer.stop('positioning');
    % NB: do not notification stream, that is supposed to run for
    % whole time class is initialized
end
