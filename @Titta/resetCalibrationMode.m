function resetCalibrationMode(obj)
    % Forced leave joins the old worker. All queued results now
    % belong to the previous session, including its Exit response.
    obj.buffer.leaveCalibrationMode(true);
    while ~isempty(obj.buffer.calibrationRetrieveResult())
    end
    obj.pendingResults = {};
end
