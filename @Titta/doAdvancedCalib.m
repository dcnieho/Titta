function out = doAdvancedCalib(obj,wpnt,out,currentSelection,controller)
    % Runs the advanced calibration interface. What the interface may do and
    % the resulting calibration records are determined by
    % Titta.calibration.detail.AdvancedCalState (state). What it looks like
    % is in ui, see setupAdvancedUI()

    % init key, mouse state
    [~,~,obj.keyState]      = KbCheck();
    [~,~,obj.mouseState]    = GetMouse();

    startT                  = obj.sendMessage('START ADVANCED CALIBRATION ROUTINE');
    obj.buffer.start('gaze');
    obj.buffer.start('positioning');
    if obj.settings.advcal.doRecordEyeImages && obj.buffer.hasStream('eyeImage')
        obj.buffer.start('eyeImage');
    end
    if obj.settings.advcal.doRecordExtSignal && obj.buffer.hasStream('externalSignal')
        obj.buffer.start('externalSignal');
    end
    obj.buffer.start('timeSync');

    ui = setupAdvancedUI(obj,wpnt,controller);

    % prep point drawer
    if isa(obj.settings.advcal.drawFunction,'function_handle')
        drawFunction    = obj.settings.advcal.drawFunction;
    else
        drawFunction    = @(wpnt,a,b,pos,c,d) obj.drawFixationPointDefault(wpnt,a,b,pos,c,d,true,true);
    end

    % setup calibration state. If we have a previously loaded calibration,
    % start by loading it and go to validation mode
    setup.calPoints     = obj.settings.advcal.cal.pointPos;
    setup.valPoints     = obj.settings.advcal.val.pointPos;
    setup.resolution    = obj.scrInfo.resolution{1};
    setup.eye           = obj.calibrationEye;
    setup.device        = obj.settings.tracker;
    setup.autoCalibrate = obj.settings.advcal.cal.autoCalibrate;
    setup.hasAuto       = ui.hasAuto;
    setup.now           = @() datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
    state = Titta.calibration.detail.AdvancedCalState(setup);
    if all(isnan(currentSelection))
        state.start();
    else
        state.start(out.attempt,currentSelection);
    end
    runAdvancedRequests(obj,wpnt,state,drawFunction);

    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    [ui.mousePos(1),ui.mousePos(2)] = obj.getNewMouseKeyPress(wpnt(end));

    tick                    = 0;
    out.flips               = GetSecs();    % anchor timing
    while isempty(state.finished)
        % draw plot overlay instead of interface if wanted
        if ui.qShowPlot
            [~,episode]  = state.validation();
            [st,tick]    = obj.drawValidationDataPlots(wpnt, episode, true, controller, tick);
            ui.qShowPlot = false;
            if ~~st
                state.perform(struct('type','finish','status',st));
                break;
            end
            ui.auto.qForceUpdate = true;    % may have missed an update
        end

        % check if done computing or loading calibration
        if ismember(state.phase(),{'computing','loading'})
            checkTracker(obj,wpnt,state,drawFunction);
        end

        % start showing or discarding next queued point, if any
        state.startNext();
        runAdvancedRequests(obj,wpnt,state,drawFunction);

        ui = updateAdvancedUI(obj,wpnt,ui,state);

        % draw loop
        while true
            tick        = tick+1;
            nextFlipT   = out.flips(end)+1/1000;

            % collect or discard data for point
            if ~isempty(state.pending) && strcmp(state.pending.kind,'DiscardData')
                checkTracker(obj,wpnt,state,drawFunction);
            end
            if ~isempty(state.active) && out.flips(end)>state.active.readyTime+obj.settings.advcal.(state.stage).paceDuration
                advancePoint(obj,wpnt,state,drawFunction,out.flips(end));
            end

            % update/check controller
            commands = {};
            if ui.hasAuto.cal || ui.hasAuto.val
                commands    = controller.tick();
                statusText  = controller.getStatusText(ui.auto.qForceUpdate);
                if ~isempty(statusText)
                    if strcmp(statusText,'!!clear_status')
                        statusText = '';
                    end
                    ui.auto.statusText  = statusText;
                    ui.auto.qUpdate     = true;
                end
                ui.auto.qForceUpdate = false;
            end

            ui = drawAdvancedUI(obj,wpnt,ui,state,controller,tick);

            % on participant screen, draw fixation point if
            % currently active
            qAllowAccept = false;
            if ~isempty(state.active)
                drawCmd = 'draw';
                if state.active.isNew
                    drawCmd = 'new';
                end
                qAllowAccept = drawFunction(wpnt(1),drawCmd,state.active.point,state.points.(state.stage).pix(state.active.point,:),tick,state.stage);
            end

            % drawing done, show
            out.flips(end+1) = Screen('Flip',wpnt(1),nextFlipT);
                               Screen('Flip',wpnt(2),[],[],2);
            logFrameMessages(obj,state,out.flips(end));

            % if drawer indicate ready for calibrate and we were
            % awaiting such message, process it
            if ~isempty(state.active)
                state.pointDrawn(qAllowAccept,out.flips(end));
                runAdvancedRequests(obj,wpnt,state,drawFunction);
            end

            % process controller commands, including those that had to wait
            state.runCommands(commands);
            % get user response
            ui = handleAdvancedInput(obj,wpnt,ui,state);
            runAdvancedRequests(obj,wpnt,state,drawFunction);

            % break out of draw loop if anything needs updating, or to check
            % if the eye tracker is done
            if ui.qUpdate || ui.auto.qUpdate || state.hasChanges() || ~isempty(state.finished) || ismember(state.phase(),{'computing','loading'})
                break;
            end
        end
    end

    % if the eye tracker is still busy, wait for the result, so that we know
    % which calibration it ends up with. Not when aborting, then we leave
    % calibration mode right away
    while state.finished~=-5 && ~isempty(state.pending)
        if ~checkTracker(obj,wpnt,state,drawFunction)
            WaitSecs('YieldSecs',0.001);
        end
    end
    logFrameMessages(obj,state);

    % stored on the clock of the eye tracker data, in seconds
    out.flips       = double(Titta.getTimeAsSystemTime(out.flips))/1e6;

    % return selected cal
    out.attempt     = state.attempts;
    out.status      = state.finished;
    out.selectedCal = [state.kCal state.whichCal];

    % if wanted, notify user callback that this routine is being
    % exited
    stage = state.stage;
    if isa(obj.settings.advcal.(stage).pointNotifyFunction,'function_handle') && obj.settings.advcal.(stage).useExtendedNotify
        obj.settings.advcal.(stage).pointNotifyFunction(obj,[],[],[],stage,[stage '_finished'],out);
    end

    % clean up
    drawFunction(wpnt(1),'fullCleanUp',nan,nan,nan,nan);    % make sure calibration display gets a change to tear down whatever it has allocated
    HideCursor;
    obj.buffer.stop('positioning');
    obj.buffer.stop('gaze');
    obj.sendMessage('STOP ADVANCED CALIBRATION ROUTINE');
    obj.buffer.clear('positioning');                % this one is not meant to be kept around (useless as it doesn't have time stamps). So just clear completely.
    if ui.qHasEyeIm
        obj.buffer.stop('eyeImage');
        obj.closeEyeTextures();
        % NB: buffer is cleared below by the clearAllBuffers() call
    end
    if obj.buffer.hasStream('externalSignal')
        obj.buffer.stop('externalSignal');
    end

    out.allData   = obj.consumeAllData(startT);
    obj.stopRecordAll();
    obj.clearAllBuffers(startT);                    % clean up data buffers
end

function isDone = checkTracker(obj,wpnt,state,drawFunction)
    % See if the outstanding eye tracker action is done, and process its
    % result
    kind    = state.pending.kind;
    result  = obj.pollCalibration(kind);
    isDone  = ~isempty(result);
    if ~isDone
        return
    end
    switch kind
        case 'Compute'
            % also for the event that is sent to the controller
            result.calibrationResult = fixupTobiiCalResult(result.calibrationResult,Titta.eyeMask(obj.calibrationEye));
            state.complete(result,result.calibrationResult);
        case 'GetCalibrationData'
            state.complete(result,obj.calibratedEyes);
        otherwise
            state.complete(result);
    end
    runAdvancedRequests(obj,wpnt,state,drawFunction);
end

function advancePoint(obj,wpnt,state,drawFunction,flipTime)
    % The active point has been shown long enough. Start collecting data for
    % it, or check if that is done
    if strcmp(state.active.phase,'displaying')
        state.beginSampling(flipTime);
        runAdvancedRequests(obj,wpnt,state,drawFunction);
    elseif strcmp(state.stage,'cal')
        checkTracker(obj,wpnt,state,drawFunction);
    elseif flipTime>=state.active.startTime+obj.settings.advcal.val.collectDuration
        [gazeData,ready] = Titta.validationWindow(obj.buffer,Titta.getTimeAsSystemTime(state.active.startTime),obj.settings.advcal.val.collectDuration,Titta.detail.effectiveFrequency(obj.settings));
        if ready
            state.completeValidation(gazeData);
            runAdvancedRequests(obj,wpnt,state,drawFunction);
        end
    end
end

function logFrameMessages(obj,state,varargin)
    % log messages about what is shown, with the time of the flip if provided
    messages = state.takeFrameMessages();
    for m=1:length(messages)
        obj.sendMessage(messages{m},varargin{:});
    end
end
