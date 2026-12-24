function [out,tick] = doCalPointDisplay(obj,wpnt,qCal,tick,lastFlip,qIsFirstCalAttempt)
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
    szs                 = zeros(2,4);
    poss                = zeros(2,4);
    eyeImageRectLocal   = zeros(4,4);
    eyeImageRect        = zeros(4,4);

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
        tick0v              = nan;
        out                 = Titta.detail.newCalRecord('standardVal');
        stage               = 'val';
    end
    nPoint = size(points,1);
    if nPoint==0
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
    end

    points = [points pointsSDK bsxfun(@times,points,obj.scrInfo.resolution{1}) [1:nPoint].' ones(nPoint,1)]; %#ok<NBRAK>
    if (qCal && obj.settings.cal.doRandomPointOrder) || (~qCal && obj.settings.val.doRandomPointOrder)
        points = points(randperm(nPoint),:);
    end
    if isa(obj.settings.cal.drawFunction,'function_handle')
        drawFunction = obj.settings.cal.drawFunction;
    else
        drawFunction = @(wpnt,a,b,pos,c,d) obj.drawFixationPointDefault(wpnt,a,b,pos,c,d,true,false);
    end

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
            obj.buffer.calibrationDiscardData(points(p,3:4),extraInp{:});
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

    currentPoint    = 0;
    needManualAccept= @(cp) obj.settings.cal.autoPace==0 || (obj.settings.cal.autoPace==1 && qStartOfSequence && cp==1);
    advancePoint    = true;
    pointOff        = 0;
    nCollecting     = 0;
    tick0p          = nan;
    while true
        tick        = tick+1;
        nextFlipT   = out.flips(end)+1/1000;
        if advancePoint
            % notify current point collected, if user defined a
            % function for that
            if currentPoint
                if qCal
                    fun = obj.settings.cal.pointNotifyFunction;
                    extra = {out.pointStatus{currentPoint}}; %#ok<CCAT1>
                else
                    fun = obj.settings.val.pointNotifyFunction;
                    extra = {};
                end
                if isa(fun,'function_handle')
                    fun(obj,pointId,points(currentPoint,1:2),points(currentPoint,5:6),stage,extra{:});
                end
            end

            % move to display next point. NB: currentPoint is the position in
            % the sequence, pointId identifies the point to the user
            currentPoint = currentPoint+1;
            % check any points left to do
            if currentPoint>size(points,1)
                pointOff = 1;
                break;
            end
            pointId = points(currentPoint,7);
            out.pointPos(end+1,1:5) =  points(currentPoint,[7 5 6 3 4]);    % that is: [ID pos_screen_pix_x pos_screen_pix_y pos_tracker_norm_x pos_tracker_norm_y]
            out.pointTs (end+1,1:3) = [points(currentPoint, 7) nan nan];
            % check if manual acceptance needed for this point
            haveAccepted = ~needManualAccept(currentPoint);     % if not needed, we already have it

            % get ready for next point
            qWaitForAllowAccept = true;
            qLoggedAccept       = false;
            advancePoint        = false;
            qNewPoint           = true;
            tick0p              = nan;
            drawCmd             = 'new';
        end

        % call drawer function
        for w=1:length(wpnt)
            Screen('FillRect', wpnt(w), bgClr{w});   % needed when multi-flipping participant and operator screen, doesn't hurt when not needed
        end
        if qHasOperatorScreen
            [szs,poss,eyeImageRect,eyeImageRectLocal] = ...
                drawOperatorScreenFun(pointId,szs,poss,eyeImageRect,eyeImageRectLocal);
        end
        qAllowAccept        = drawFunction(wpnt(1),drawCmd,pointId,points(currentPoint,5:6),tick,stage);
        drawCmd             = 'draw';   % clear any command other than 'draw'
        if qWaitForAllowAccept && qAllowAccept
            tick0p              = tick;
            qWaitForAllowAccept = false;
        end

        out.flips(end+1)    = Screen('Flip',wpnt(1),nextFlipT);
        if qHasOperatorScreen
            Screen('Flip',wpnt(2),[],[],2);
        end
        if qNewPoint
            if size(out.pointTs,1)>1
                % The flip that first shows this point also ends exposure to the previous one.
                out.pointTs(end-1,3) = out.flips(end);
            end
            out.pointTs(end,2) = out.flips(end);
            obj.sendMessage(sprintf('POINT ON %d (%.0f %.0f)',pointId,points(currentPoint,5:6)),out.flips(end));
            nCollecting     = 0;
            qNewPoint       = false;
        end
        if ~qLoggedAccept && ~qWaitForAllowAccept
            % The drawer now allows collection. For an animated target this
            % can be several flips after POINT ON.
            obj.sendMessage(sprintf('POINT READY %d (%.0f %.0f)',pointId,points(currentPoint,5:6)),out.flips(end));
            qLoggedAccept = true;
        end

        % get user response
        [~,~,~,keyCode,shiftIsDown] = obj.getNewMouseKeyPress();
        if any(keyCode)
            keys = KbName(keyCode);
            if any(strcmpi(keys,'space')) && qAllowAccept
                % if in semi-automatic mode and first point, or if
                % manual and any point, space bars triggers
                % accepting calibration point
                haveAccepted    = true;
                obj.sendMessage(sprintf('POINT MANUALACCEPT %d (%.0f %.0f)',pointId,points(currentPoint,5:6)));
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
            elseif any(strcmpi(keys,'backspace')) && ~nCollecting && (qCal || isnan(tick0v))
                % notify user requested to redo the current
                % calibration/validation point, if not too late
                % because data collection for it already started
                drawCmd             = 'redo';
                % wait again for at least paceInterval ticks before
                % will start data collection
                tick0p              = nan;
                qWaitForAllowAccept = true;
                qLoggedAccept       = false;
                obj.sendMessage(sprintf('POINT REDO %d (%.0f %.0f)',pointId,points(currentPoint,5:6)));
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

        % accept point
        if haveAccepted && tick>tick0p+paceIntervalTicks
            if qCal
                if ~nCollecting
                    % start collection
                    obj.calibrationClock = tic;
                    obj.buffer.calibrationCollectData(points(currentPoint,3:4),extraInp{:});
                    nCollecting = 1;
                    obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                else
                    % check status
                    callResult  = obj.pollCalibration('CollectData');
                    if ~isempty(callResult)
                        if strcmp(callResult.workItem.action,'CollectData') && callResult.status==0     % TOBII_RESEARCH_STATUS_OK
                            % success, next point
                            advancePoint = true;
                            obj.sendMessage(sprintf('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                        else
                            % failed
                            obj.sendMessage(sprintf('POINT FAILED %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                            if nCollecting==1
                                % if failed first time, immediately try again
                                obj.calibrationClock = tic;
                                obj.buffer.calibrationCollectData(points(currentPoint,3:4),extraInp{:});
                                nCollecting = 2;
                                obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                            else
                                % if still fails, retry one more time at end of
                                % point sequence (if this is not already a retried
                                % point)
                                if points(currentPoint,8)
                                    points = [points; points(currentPoint,:)]; %#ok<AGROW>
                                    points(end,8) = 0;  % indicate this is a point that is being retried so we don't try forever
                                end
                                % next point
                                advancePoint = true;
                            end
                        end
                    end
                    if advancePoint
                        out.pointStatus{currentPoint} = callResult;
                    end
                end
            else
                if isnan(tick0v)
                    tick0v = out.flips(end);
                    obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                end
                if out.flips(end)>=tick0v+obj.settings.val.collectDuration
                    [dat,ready] = Titta.validationWindow(obj.buffer,Titta.getTimeAsSystemTime(tick0v),obj.settings.val.collectDuration,obj.settings.freq);
                    if ready
                        if isempty(out.gazeData)
                            out.gazeData = dat;
                        else
                            out.gazeData(end+1,1) = dat;
                        end
                        tick0v = nan;
                        % next point
                        advancePoint = true;
                        obj.sendMessage(sprintf('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',pointId,points(currentPoint,[5:6 3:4])));
                    end
                end
            end
        end
    end

    % calibration/validation finished
    lastPoint = currentPoint-pointOff;

    % get calibration result while keeping animation on the screen
    % alive for a smooth experience
    if qCal && out.status==1
        % compute calibration
        obj.calibrationClock = tic;
        obj.buffer.calibrationComputeAndApply();
        computeResult   = [];
        calData         = [];
        flipT           = out.flips(end);
        while true
            tick    = tick+1;
            for w=1:length(wpnt)
                Screen('FillRect', wpnt(w), bgClr{w});
            end
            if qHasOperatorScreen
                [szs,poss,eyeImageRect,eyeImageRectLocal] = ...
                    drawOperatorScreenFun([],szs,poss,eyeImageRect,eyeImageRectLocal);
            end
            drawFunction(wpnt(1),'draw',pointId,points(lastPoint,5:6),tick,stage);
            flipT   = Screen('Flip',wpnt(1),flipT+1/1000);
            if qHasOperatorScreen
                Screen('Flip',wpnt(2),[],[],2);
            end
            [~,~,keys] = KbCheck();
            if any(keys) && any(strcmpi(KbName(keys),'escape'))
                error('Titta:CalibrationCancelled','Cancelled while waiting for calibration.')
            end

            % first get computeAndApply result, then get
            % calibration data
            if isempty(computeResult)
                computeResult = obj.pollCalibration('Compute');
                if ~isempty(computeResult)
                    if ~strncmpi(computeResult.calibrationResult.status,'Success',7)
                        % calibration unsuccessful, we bail now
                        break;
                    else
                        % issue command to get calibration data
                        obj.calibrationClock = tic;
                        obj.buffer.calibrationGetData();
                    end
                end
            else
                calData = obj.pollCalibration('GetCalibrationData');
                if ~isempty(calData), break; end
            end
        end
        out.result = fixupTobiiCalResult(computeResult.calibrationResult,Titta.eyeMask(obj.calibrationEye));
        if ~isempty(calData)
            out.computedCal = calData.calibrationData;
            out.calibratedEyes = obj.calibratedEyes;
        end
    end
    % During computation the last point stays visible. Its actual
    % offset is the flip that replaces it with the background.
    for w=1:length(wpnt)
        Screen('FillRect',wpnt(w),bgClr{w});
    end
    flipT = Screen('Flip',wpnt(1),flipT+1/1000);
    out.flips(end+1) = flipT;
    if qHasOperatorScreen, Screen('Flip',wpnt(2),[],[],2); end
    obj.sendMessage(sprintf('POINT OFF %d',pointId),flipT);
    out.pointTs(end,3) = flipT;

    if qShowEyeImage && ~obj.settings.cal.doRecordEyeImages
        obj.buffer.stop('eyeImage');
        obj.buffer.clearTimeRange('eyeImage',eyeStartTime);     % clear buffer from start time until now (now=default third argument)
    end
    obj.closeEyeTextures();
end
