function data = consumeAllData(obj,varargin)
    data.gaze           = obj.buffer.consumeTimeRange('gaze',varargin{:});
    data.eyeImages      = obj.buffer.consumeTimeRange('eyeImage',varargin{:});
    data.externalSignals= obj.buffer.consumeTimeRange('externalSignal',varargin{:});
    data.timeSync       = obj.buffer.consumeTimeRange('timeSync',varargin{:});
    data.notifications  = obj.buffer.consumeTimeRange('notification',varargin{:});
    % NB: positioning stream is not consumed as it will be useless
    % for later analysis (it doesn't have timestamps, and is meant
    % for visualization only). It is cleared however, consistent
    % with effect of the above
    if nargin<2
        % positioning stream doesn't have timestamps, and clear can
        % thus only be called on it without a time range
        obj.buffer.clear('positioning');
    end
end
