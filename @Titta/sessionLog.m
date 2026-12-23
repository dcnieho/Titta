function data = sessionLog(obj)
    data = [];
    if isempty(obj.activeSDK), return; end
    data = obj.buffer.getLog(false);
    if ~isempty(data)
        data = data([data.systemTimeStamp]>=obj.logStart);
    end
end
