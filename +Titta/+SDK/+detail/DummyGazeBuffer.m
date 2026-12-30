classdef DummyGazeBuffer < handle
    % PTB collects mouse events even while MATLAB is blocked in Screen('Flip').
    % Resample the history only on reads, clears and stop. No MATLAB timer
    % or PTB calls from a background MATLAB thread are needed.
    % On macOS, PTB cannot collect mouse positions. The mouse is only read on
    % each of these calls there, for all samples since the previous call.
    properties (Access=private)
        % Mouse columns: system us, left x/y/valid, right x/y/valid, 0.
        % Replay columns: system us, original column, five zeros, source ID.
        % Index the recorded structs so gaps and consumption affect every
        % field together, even across a stop/start with unread samples.
        samples = zeros(8,0)
        sources = {}
        count = 0
        recording = false
        device = []
        screens
        mouse
        buttons
        originPTB
        originUs
        next = 0
        hz
        missing
        replayTimes
    end

    methods
        function start(obj,hz,capacity,missing,replay,clock)
            validateattributes(capacity,{'numeric'},{'scalar','nonnegative','integer','finite'})
            validateattributes(missing,{'numeric'},{'real','finite','nonnegative','ncols',2})
            assert(all(missing(:,1)<=missing(:,2)),'Missing intervals must be ordered [start end] pairs.')
            if capacity>size(obj.samples,2)
                obj.samples(:,double(capacity)) = 0;
            end
            obj.missing = double(missing)*1000;
            obj.hz = hz;
            obj.next = 0;
            obj.replayTimes = [];
            if obj.count==0
                obj.sources = {};
            else
                % Keep only recordings that still have samples in the buffer.
                used = unique(obj.samples(8,1:obj.count));
                used = used(used>0);
                for k=1:numel(used)
                    idx = obj.samples(8,1:obj.count)==used(k);
                    obj.samples(8,idx) = k;
                end
                obj.sources = obj.sources(used);
            end
            if isempty(replay)
                screens = Screen('Screens');
                obj.screens = zeros(numel(screens),4);
                for k=1:numel(screens)
                    obj.screens(k,:) = Screen('GlobalRect',screens(k));
                end
                % Prefer individual displays over an overlapping virtual desktop.
                rects = obj.screens;
                [~,order] = sort((rects(:,3)-rects(:,1)).*(rects(:,4)-rects(:,2)));
                obj.screens = rects(order,:);
                if IsOSX
                    obj.readMouse();
                else
                    obj.startQueue();
                end
            else
                times = replay.systemTimeStamp;
                assert(~isempty(times) && issorted(times),'Replay needs ordered gaze timestamps.')
                obj.replayTimes = double(times(:).'-times(1));
                obj.sources{end+1} = replay;
            end
            obj.originPTB = GetSecs();
            obj.originUs = double(clock.systemTimestamp);
            obj.recording = true;
        end

        function stop(obj)
            guard = onCleanup(@() obj.releaseQueue());
            if ~isempty(obj.device), KbQueueStop(obj.device); end
            obj.update();
        end

        function delete(obj)
            obj.releaseQueue();
        end

        function data = readCount(obj,n,side,consume)
            assert(isscalar(n) && isnumeric(n) && n>=0 && n==floor(n),'Expected a nonnegative sample count.')
            obj.update();
            n = min(obj.count,double(n));
            idx = 1:n;
            if strcmp(side,'end'), idx = idx+obj.count-n; end
            data = obj.readSamples(idx);
            if consume, obj.remove(idx); end
        end

        function data = readRange(obj,first,last,consume)
            idx = obj.range(first,last);
            data = obj.readSamples(idx);
            if consume, obj.remove(idx); end
        end

        function clearRange(obj,first,last)
            obj.remove(obj.range(first,last));
        end
    end

    methods (Access=private)
        function data = readSamples(obj,idx)
            values = obj.samples(:,idx);
            data = makeGaze(values);
            if isempty(obj.sources), return; end
            ids = values(8,:);
            for id=reshape(unique(ids(ids>0)),1,[])
                cols = find(ids==id);
                recorded = obj.sources{id};
                % Only the system clock is rebased. Keep device timestamps
                % and all recorded measurements, validity and availability.
                recorded = rmfield(recorded,'systemTimeStamp');
                data = copyRecorded(data,recorded,cols,values(2,cols),numel(idx));
            end
        end

        function startQueue(obj)
            devices = GetMouseIndices();
            assert(~isempty(devices),'No Psychtoolbox mouse device found.')
            % A device has only one queue. KbQueueCreate would silently
            % delete the experiment's queue and its unread events.
            assert(~hasQueue(devices(1)),'Titta:mouseQueueInUse',...
                ['Cannot use the mouse as dummy gaze: there already is a Psychtoolbox event queue for this mouse, '...
                'created by your code or by another dummy mode instance. Either release it first '...
                '(KbQueueRelease(%d), or stop gaze recording in the other instance), or set buffer.replayGaze '...
                'to use recorded gaze instead of the mouse.'],devices(1))
            % Request absolute cursor coordinates and button transitions.
            KbQueueCreate(devices(1),[],2,100000);
            obj.device = devices(1);
            try
                KbQueueStart(obj.device);
                obj.readMouse();
            catch ME
                obj.releaseQueue();
                rethrow(ME)
            end
        end

        function readMouse(obj)
            [x,y,b] = GetMouse();
            if IsWin && numel(b)>2
                b = b([1 3 2]);     % left, middle, right there. The queue has left, right, middle
            end
            obj.mouse = [x y];
            obj.buttons = false(1,3);
            obj.buttons(1:min(3,numel(b))) = b(1:min(3,numel(b)));
        end

        function releaseQueue(obj)
            obj.recording = false;
            obj.replayTimes = [];
            if ~isempty(obj.device)
                deviceIndex = obj.device;
                obj.device = [];
                KbQueueRelease(deviceIndex);
            end
        end

        function idx = range(obj,first,last)
            obj.update();
            if isempty(first), first = -inf; end
            if isempty(last), last = inf; end
            % Both endpoints are inclusive, just like Titta.SDK.EyeTracker.
            ts = obj.samples(1,1:obj.count);
            idx = find(ts>=double(first) & ts<=double(last));
        end

        function remove(obj,idx)
            if isempty(idx), return; end
            % Both time and count queries select one contiguous interval.
            tail = idx(end)+1:obj.count;
            obj.samples(:,tail-numel(idx)) = obj.samples(:,tail);
            obj.count = obj.count-numel(idx);
        end

        function update(obj)
            if ~obj.recording, return; end
            nowPTB = GetSecs();
            if ~isempty(obj.replayTimes)
                elapsed = (nowPTB-obj.originPTB)*1e6;
                last = obj.next;
                while last<numel(obj.replayTimes) && obj.replayTimes(last+1)<=elapsed
                    last = last+1;
                end
                if last==obj.next, return; end
                cols = obj.next+1:last;
                values = zeros(8,numel(cols));
                values(1,:) = obj.replayTimes(cols);
                values(2,:) = cols;
                values(8,:) = numel(obj.sources);
                obj.append(values);
                obj.next = last;
                return
            end
            if isempty(obj.device)      % macOS, no queue
                obj.readMouse();
                obj.sampleUntil(nowPTB);
                return
            end
            % Only drain the events already queued. A continuously moving
            % mouse must not prevent a call to peekN from returning.
            for k=1:KbEventAvail(obj.device)
                event = KbEventGet(obj.device);
                if isempty(event) || event.Time<obj.originPTB, continue; end
                obj.sampleUntil(event.Time);
                if event.Type==1
                    obj.mouse = [event.X event.Y];
                elseif event.Type==0 && ismember(event.Keycode,1:3)
                    obj.buttons(event.Keycode) = event.Pressed;
                end
            end
            obj.sampleUntil(nowPTB);
        end

        function sampleUntil(obj,until)
            % Evaluate at integer sample indices to avoid cumulative rounding
            % error. An event exactly on a sample boundary affects that sample.
            nextIndex = ceil((until-obj.originPTB)*obj.hz);
            if nextIndex<=obj.next, return; end
            times = round((obj.next:nextIndex-1)*1e6/obj.hz);
            obj.next = nextIndex;
            rects = obj.screens;
            idx = find(all(obj.mouse>=rects(:,1:2) & obj.mouse<rects(:,3:4),2),1);
            if isempty(idx)
                xy = [nan;nan];
            else
                rect = rects(idx,:);
                xy = ((obj.mouse-rect(1:2))./(rect(3:4)-rect(1:2))).';
            end
            % PTB button order is left/right/middle on Windows and macOS, and
            % left/middle/right on X11. Middle invalidates both eyes.
            buttons = obj.buttons;
            if IsLinux, buttons = buttons([1 3 2]); end
            valid = ~isempty(idx) & ~buttons(1:2) & ~buttons(3);
            obj.append([times;repmat([xy;valid(1);xy;valid(2);0],1,numel(times))]);
        end

        function append(obj,values)
            if isempty(values), return; end
            % Missing samples are absent from the buffer, unlike invalid gaze.
            for k=1:size(obj.missing,1)
                drop = values(1,:)>=obj.missing(k,1) & values(1,:)<obj.missing(k,2);
                values(:,drop) = [];
            end
            if isempty(values), return; end
            values(1,:) = obj.originUs+values(1,:);
            last = obj.count+size(values,2);
            if last>size(obj.samples,2)
                obj.samples(:,max(last,2*size(obj.samples,2))) = 0;
            end
            obj.samples(:,obj.count+1:last) = values;
            obj.count = last;
        end
    end
end

function data = copyRecorded(data,source,dest,cols,n)
% Titta.SDK.EyeTracker stores one sample per column in each nested gaze field.
for name=fieldnames(source).'
    field = name{1};
    value = source.(field);
    if isstruct(value)
        if ~isfield(data,field), data.(field) = struct(); end
        data.(field) = copyRecorded(data.(field),value,dest,cols,n);
    elseif ~isempty(value)
        if numel(dest)==n
            data.(field) = value(:,cols);
        else
            % A read can span mouse samples and different recordings.
            if ~isfield(data,field)
                data.(field) = zeros(size(value,1),n,'like',value);
                if isfloat(value), data.(field)(:) = nan; end
            end
            data.(field)(:,dest) = value(:,cols);
        end
    end
end
end

function exists = hasQueue(device)
% Psychtoolbox has no query for this. Count events first, since getting an
% event removes it from the queue.
exists = KbEventAvail(device)>0;
if exists, return; end
try
    % Empty if the queue has no events. If there is no queue, PsychHID does
    % not set its output, which makes this assignment fail.
    event = PsychHID('KbQueueGetEvent',device,0); %#ok<NASGU>
    exists = true;
catch
end
end

function data = makeGaze(values)
n = size(values,2);
ts = int64(values(1,:));
data.deviceTimeStamp = ts;
data.systemTimeStamp = ts;
% Supply the same field shapes for zero, one and many samples. Mouse
% input has no pupil, eye openness or gaze origin measurements.
missing = false(1,n);
diameter = struct('diameter',nan(1,n),'valid',missing,'available',missing);
origin = struct('inUserCoords',nan(3,n),'inTrackBoxCoords',nan(3,n),'valid',missing,'available',missing);
names = {'left','right'};
for e=1:2
    idx = 2+3*(e-1);
    xy = values(idx:idx+1,:);
    valid = logical(values(idx+2,:)) & all(isfinite(xy),1);
    xy(:,~valid) = nan;
    point = struct('onDisplayArea',xy,'inUserCoords',nan(3,n),'valid',valid,'available',true(1,n));
    data.(names{e}) = struct('gazePoint',point,'pupil',diameter,'eyeOpenness',diameter,'gazeOrigin',origin);
end
end
