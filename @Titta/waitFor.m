function [success,sample] = waitFor(obj,stream,timeout,requireValid)
    % Wait for a new gaze sample or eye image without consuming it.
    % [success,sample] = tracker.waitFor(stream,timeout,requireValid)
    % Timeout is in seconds (default 5). With no outputs a timeout
    % throws an error. For gaze, requireValid accepts either calibrated eye.
    if nargin<3 || isempty(timeout), timeout = 5; end
    if nargin<4 || isempty(requireValid), requireValid = false; end
    if nargin<2 || ~(ischar(stream) && isrow(stream) || isstring(stream) && isscalar(stream)) || ...
            ~any(strcmp(stream,{'gaze','eyeImage'}))
        error('Titta:UnsupportedWaitStream','waitFor supports only ''gaze'' and ''eyeImage''.')
    end
    stream = char(stream);
    validateattributes(timeout,{'numeric'},{'real','scalar','finite','nonnegative'})
    validateattributes(requireValid,{'logical'},{'scalar'})
    gaze = strcmp(stream,'gaze');
    if requireValid && ~gaze
        error('Titta:InvalidWaitOption','requireValid applies only to gaze.')
    end
    if isempty(obj.buffer)
        error('Titta:NotInitialized','Call init before waitFor.')
    end
    % Gaze and eye openness share one buffer even with merging off.
    recording = obj.buffer.isRecording(stream);
    if gaze && ~recording && obj.buffer.isRecording('eyeOpenness')
        if requireValid
            error('Titta:GazeNotRecording','Only eyeOpenness is recording. Start gaze to wait for valid gaze points.')
        end
        recording = true;
    end
    if ~recording
        error('Titta:StreamNotRecording','The %s stream is not recording. Start it before calling waitFor.',stream)
    end
    if requireValid, eyes = Titta.getEyesToUse(obj); end
    started = tic;
    first = obj.buffer.systemTimestamp+int64(1);
    success = false;
    sample = [];
    while true
        if requireValid
            % Inspect all arrivals since the previous poll, as a valid
            % sample may already have been followed by an invalid one.
            data = obj.buffer.peekTimeRange(stream,first);
            if ~isempty(data.systemTimeStamp)
                valid = false(size(data.systemTimeStamp));
                if eyes(1), valid = valid | data.left.gazePoint.valid; end
                if eyes(2), valid = valid | data.right.gazePoint.valid; end
                idx = find(valid,1);
                if ~isempty(idx)
                    if nargout>1, sample = gazeColumn(data,idx); end
                    success = true;
                    return
                end
                first = data.systemTimeStamp(end)+int64(1);
            end
        else
            data = obj.buffer.peekN(stream,1);
            if ~isempty(data.systemTimeStamp) && data.systemTimeStamp(end)>=first
                sample = data;
                success = true;
                return
            end
        end
        remaining = double(timeout)-toc(started);
        if remaining<=0
            if nargout==0
                error('Titta:WaitTimeout','Timed out after %g seconds waiting for %s data.',timeout,stream)
            end
            return
        end
        pause(min(.001,remaining));
    end
end

function data = gazeColumn(data,idx)
% Gaze fields have one column per sample, including XYZ coordinates.
for name=fieldnames(data).'
    value = data.(name{1});
    if isstruct(value)
        data.(name{1}) = gazeColumn(value,idx);
    elseif ~isempty(value)
        data.(name{1}) = value(:,idx);
    end
end
end
