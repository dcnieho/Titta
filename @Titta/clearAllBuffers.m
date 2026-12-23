function clearAllBuffers(obj,varargin)
    % clear all buffer, optionally only within specified time range
    obj.buffer.clearTimeRange('gaze',varargin{:});
    obj.buffer.clearTimeRange('eyeImage',varargin{:});
    obj.buffer.clearTimeRange('externalSignal',varargin{:});
    obj.buffer.clearTimeRange('timeSync',varargin{:});
    obj.buffer.clearTimeRange('notification',varargin{:});
    if nargin<2
        % positioning stream doesn't have timestamps, and clear can
        % thus only be called on it without a time range
        obj.buffer.clear('positioning');
    end
end
