function [out,tick,lastFlip] = doCalPointDisplay(obj,wpnt,qCal,tick,lastFlip,qIsFirstCalAttempt)
    % LASTFLIP is Psychtoolbox time. The times in OUT are on the clock of the
    % eye tracker data, in seconds.
    %
    % status output (in out.status):
    %  1: finished succesfully (you should out.result.status though
    %     to verify that the eye tracker agrees that the
    %     calibration was successful)
    %  2: skip calibration and continue with task (shift+s)
    % -1: restart calibration/validation (r)
    % -3: abort calibration/validation and go back to setup (escape
    %     key)
    % -5: Exit completely (shift+escape)
    if nargin<6 || isempty(qIsFirstCalAttempt)
        qIsFirstCalAttempt = false;
    end
    qHasOperatorScreen  = ~isscalar(wpnt);
    qShowEyeImage       = qHasOperatorScreen && obj.buffer.hasStream('eyeImage');

    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    obj.getNewMouseKeyPress();

    % prep colors
    bgClr{1} = obj.getColorForWindow(obj.settings.cal.bgColor,wpnt(1));
    if qHasOperatorScreen
        bgClr{2} = obj.getColorForWindow(obj.settings.UI.operator.cal.bgColor,wpnt(2));
    end

    % timing is done in ticks (display refreshes) instead of time.
    % If multiple screens, get fs of participant screen as that
    % should determine tick rate (observer screen runs unsynced)
    fs = Titta.ui.screenRefreshRate(wpnt(1));

    % start recording eye images if not already started
    eyeStartTime        = [];

    % setup
    if qCal
        points              = obj.settings.cal.pointPos;
        if ~isempty(obj.settings.cal.pointPosTrackerSpace)
            pointsSDK = obj.settings.cal.pointPosTrackerSpace;
        else
            pointsSDK = points;
        end
        paceIntervalTicks   = ceil(obj.settings.cal.paceDuration   *fs);
        out                 = Titta.detail.newCalRecord('standardCal');
        extraInp            = {};
        if ~strcmp(obj.calibrationEye,'both')
            extraInp        = {obj.calibrationEye};
        end
        stage               = 'cal';
    else
        points              = obj.settings.val.pointPos;
        if ~isempty(obj.settings.val.pointPosTrackerSpace)
            pointsSDK = obj.settings.val.pointPosTrackerSpace;
        else
            pointsSDK = points;
        end
        paceIntervalTicks   = ceil(obj.settings.val.paceDuration   *fs);
        out                 = Titta.detail.newCalRecord('standardVal');
        stage               = 'val';
    end
    nPoint = size(points,1);
    if nPoint==0
        lastFlip = [];
        return;
    end
    if qShowEyeImage && ~obj.settings.cal.doRecordEyeImages
        eyeStartTime = obj.buffer.systemTimestamp;
        obj.buffer.start('eyeImage');
    end
    if qHasOperatorScreen
        oPoints = bsxfun(@plus,bsxfun(@times,points,obj.scrInfo.resolution{1})*obj.scrInfo.sFac,obj.scrInfo.offset);
        eyes = Titta.eyeMask(obj.calibrationEye);
        if ~qCal, eyes = eyes & Titta.getEyesToUse(obj); end
        drawOperatorScreenFun = @(idx,s,ps,eI,eIL) obj.drawOperatorScreen(wpnt(2),oPoints,idx,eyes,qShowEyeImage,eyeStartTime,s,ps,eI,eIL);
    else
        drawOperatorScreenFun = [];
    end

    points = [(1:nPoint).' points bsxfun(@times,points,obj.scrInfo.resolution{1}) pointsSDK];
    if (qCal && obj.settings.cal.doRandomPointOrder) || (~qCal && obj.settings.val.doRandomPointOrder)
        points = points(randperm(nPoint),:);
    end
    if isa(obj.settings.cal.drawFunction,'function_handle')
        drawFunction = obj.settings.cal.drawFunction;
    else
        drawFunction = @(wpnt,a,b,pos,c,d) obj.drawFixationPointDefault(wpnt,a,b,pos,c,d,true,false);
    end
    eyeIms  = struct('szs',zeros(2,4), 'poss',zeros(2,4), 'rect',zeros(4,4), 'rectLocal',zeros(4,4));    % state of eye images on operator screen

    % if calibrating, make sure we start with a clean slate:
    % discard data from all points, if any.
    % Specifically, Tobii eye trackers have a FIFO buffer of
    % samples per calibration coordinate. This buffer may be longer
    % than the amount of samples collected during a single
    % calibration attempt, meaning that two consecutive
    % calibrations may not be fully independent from each other.
    % This appears to be unwanted in almost all cases, so here we
    % clear the buffers for each calibration coordinate before we
    % start collecting data for them.
    % NB: already at clean state if first calibration (for this
    % eye) after mode entered, because entering calibration mode
    % clears all buffers, so can skip
    if qCal && ~qIsFirstCalAttempt
        for p=1:size(points,1)
            % queue up all the discard actions quickly
            obj.calibrationClock = tic;
            obj.buffer.calibrationDiscardData(points(p,6:7),extraInp{:});
        end
        % now we expect size(points,1) completed DiscardData
        % reports as well
        for p=1:size(points,1)
            obj.waitCalibration('DiscardData');
        end
        % the eye tracker does these actions in order, so any collection
        % that was abandoned earlier is done now. Forget about its result, or
        % it would be taken for that of the first point
        obj.pendingResults(cellfun(@(r) strcmp(r.workItem.action,'CollectData'),obj.pendingResults)) = [];
    end

    % anchor timing, get ready for displaying calibration points
    if nargin<5 || isempty(lastFlip)    % first in sequence
        flipT   = GetSecs();
    else
        flipT   = lastFlip;
    end
    qStartOfSequence = tick==-1;        % are we at the start of a calibrate/validate sequence?

    % clear screen, anchor timing, get ready for displaying calibration points
    % NB: out.status is already 1: calibration went ok, unless otherwise stated
    out.flips    = flipT;

    seq = Titta.calibration.detail.PointSequence(points,qCal,paceIntervalTicks,obj.settings.cal.autoPace,qStartOfSequence);
    if qCal
        notifyFunction = obj.settings.cal.pointNotifyFunction;
    else
        notifyFunction = obj.settings.val.pointNotifyFunction;
    end
    while true
        tick        = tick+1;
        nextFlipT   = out.flips(end)+1/1000;
        if seq.isDone
            if ~isempty(seq.point) && isa(notifyFunction,'function_handle')
                % notify current point collected
                extra = {};
                if qCal
                    extra = seq.pointStatus(end);
                end
                notifyFunction(obj,point.id,point.pos,point.pix,stage,extra{:});
            end
            % move to display next point, if there is any left to do
            if ~seq.next()
                break;
            end
            point = seq.point;
        end

        % draw
        drawCmd = seq.drawCommand();
        [eyeIms,qAllowAccept] = drawFrame(wpnt,bgClr,drawOperatorScreenFun,point.id,eyeIms,...
            @() drawFunction(wpnt(1),drawCmd,point.id,point.pix,tick,stage));

        out.flips(end+1)    = Screen('Flip',wpnt(1),nextFlipT);
        if qHasOperatorScreen
            Screen('Flip',wpnt(2),[],[],2);
        end
        [qNowOn,qNowReady] = seq.shown(out.flips(end),tick,qAllowAccept);
        if qNowOn
            sendPointMessage(obj,'ON',point,false,out.flips(end));
        end
        if qNowReady
            sendPointMessage(obj,'READY',point,false,out.flips(end));
        end

        % get user response
        [~,~,~,keyCode,shiftIsDown] = obj.getNewMouseKeyPress();
        if any(keyCode)
            keys = KbName(keyCode);
            if any(strcmpi(keys,'space')) && qAllowAccept
                % if in semi-automatic mode and first point, or if
                % manual and any point, space bars triggers
                % accepting calibration point
                seq.accept();
                sendPointMessage(obj,'MANUALACCEPT',point,false);
            elseif any(strcmpi(keys,'r'))
                out.status = -1;
                break;
            elseif any(strcmpi(keys,'escape'))
                % NB: no need to cancel calibration here,
                % leaving calibration mode is done by caller
                if shiftIsDown
                    out.status = -5;
                else
                    out.status = -3;
                end
                break;
            elseif any(strcmpi(keys,'backspace')) && seq.redo()
                % user requested to redo the current calibration/validation
                % point, and it is not too late
                sendPointMessage(obj,'REDO',point,false);
            elseif any(strcmpi(keys,'s')) && shiftIsDown
                % skip calibration
                out.status = 2;
                break;
            elseif any(strcmpi(keys,'d')) && shiftIsDown
                % take screenshot of participant screen
                takeScreenshot(wpnt(1));
            elseif any(strcmpi(keys,'o')) && shiftIsDown && qHasOperatorScreen
                % take screenshot of operator screen
                takeScreenshot(wpnt(2));
            end
        end

        % collect data for the point
        if seq.canCollect(tick)
            if qCal
                qStart = ~seq.isCollecting;
                if ~qStart
                    result = obj.pollCalibration('CollectData');
                    if ~isempty(result)
                        if result.status==0     % TOBII_RESEARCH_STATUS_OK
                            sendPointMessage(obj,'COLLECTED',point,true);
                        else
                            sendPointMessage(obj,'FAILED',point,true);
                        end
                        qStart = seq.receivedResult(result);    % immediately try again?
                    end
                end
                if qStart
                    obj.calibrationClock = tic;
                    obj.buffer.calibrationCollectData(point.tracker,extraInp{:});
                    seq.startCollecting(out.flips(end));
                    sendPointMessage(obj,'COLLECTING',point,true);
                end
            else
                if ~seq.isCollecting
                    seq.startCollecting(out.flips(end));
                    sendPointMessage(obj,'COLLECTING',point,true);
                end
                if out.flips(end)>=seq.collectStart+obj.settings.val.collectDuration
                    [dat,ready] = Titta.validationWindow(obj.buffer,Titta.getTimeAsSystemTime(seq.collectStart),obj.settings.val.collectDuration,Titta.detail.effectiveFrequency(obj.settings));
                    if ready
                        seq.receivedData(dat);
                        sendPointMessage(obj,'COLLECTED',point,true);
                    end
                end
            end
        end
    end

    % get calibration result while keeping animation on the screen
    % alive for a smooth experience
    if qCal && out.status==1
        [out,tick,flipT] = obj.computeCalibration(wpnt,out,...
            @(eI,t) drawFrame(wpnt,bgClr,drawOperatorScreenFun,[],eI,@() drawFunction(wpnt(1),'draw',point.id,point.pix,t,stage)),...
            eyeIms,tick,out.flips(end));
    end
    % During computation the last point stays visible. Its actual
    % offset is the flip that replaces it with the background.
    for w=1:length(wpnt)
        Screen('FillRect',wpnt(w),bgClr{w});
    end
    flipT = Screen('Flip',wpnt(1),flipT+1/1000);
    out.flips(end+1) = flipT;
    if qHasOperatorScreen, Screen('Flip',wpnt(2),[],[],2); end
    obj.sendMessage(sprintf('POINT OFF %d',point.id),flipT);
    seq.finish(flipT);
    out = seq.addTo(out);
    lastFlip = flipT;
    % Until here, Psychtoolbox time was needed to schedule flips. Convert all
    % at once, so that all use the same offset between the clocks
    shown    = out.pointTs(:,2:3);
    times    = double(Titta.getTimeAsSystemTime([out.flips(:); shown(:)]))/1e6;
    nFlip    = numel(out.flips);
    out.flips(:)        = times(1:nFlip);
    out.pointTs(:,2:3)  = reshape(times(nFlip+1:end),[],2);

    if qShowEyeImage && ~obj.settings.cal.doRecordEyeImages
        obj.buffer.stop('eyeImage');
        obj.buffer.clearTimeRange('eyeImage',eyeStartTime);     % clear buffer from start time until now (now=default third argument)
    end
    obj.closeEyeTextures();
end

function [eyeIms,qReady] = drawFrame(wpnt,bgClr,drawOperatorScreenFun,highlight,eyeIms,drawPoint)
% highlight is the point to indicate on the operator screen, if any
for w=1:length(wpnt)
    Screen('FillRect', wpnt(w), bgClr{w});   % needed when multi-flipping participant and operator screen, doesn't hurt when not needed
end
if ~isempty(drawOperatorScreenFun)
    [eyeIms.szs,eyeIms.poss,eyeIms.rect,eyeIms.rectLocal] = ...
        drawOperatorScreenFun(highlight,eyeIms.szs,eyeIms.poss,eyeIms.rect,eyeIms.rectLocal);
end
qReady = drawPoint();
end

function sendPointMessage(obj,what,point,qWithTracker,varargin)
if qWithTracker
    obj.sendMessage(sprintf('POINT %s %d (%.0f %.0f, in tracker space: %.3f %.3f)',what,point.id,point.pix,point.tracker),varargin{:});
else
    obj.sendMessage(sprintf('POINT %s %d (%.0f %.0f)',what,point.id,point.pix),varargin{:});
end
end
