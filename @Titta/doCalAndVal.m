function out = doCalAndVal(obj,wpnt,kCal,out)
    % determine if calibrating or revalidating
    qDoCal = ~Titta.detail.hasValue(out,'cal');

    % get data streams started
    out.eye = obj.calibrationEye;
    eyeLbl  = getEyeLbl(obj.calibrationEye);
    if qDoCal
        calStartT   = obj.sendMessage(sprintf('START CALIBRATION ROUTINE (%s), calibration no. %d',eyeLbl,kCal));
        iVal        = 1;
    else
        iVal = length(out.val)+1;
        valStartT = obj.sendMessage(sprintf('START VALIDATION ROUTINE (%s), calibration no. %d, validation no. %d',eyeLbl,kCal,iVal));
    end
    obj.buffer.start('gaze');
    if obj.settings.cal.doRecordEyeImages && obj.buffer.hasStream('eyeImage')
        obj.buffer.start('eyeImage');
    end
    if obj.settings.cal.doRecordExtSignal && obj.buffer.hasStream('externalSignal')
        obj.buffer.start('externalSignal');
    end
    obj.buffer.start('timeSync');

    % do calibration
    if qDoCal
        % show display
        [out.cal,tick,lastFlip] = obj.doCalPointDisplay(wpnt,true,-1,[],kCal==1);
        out.cal.data        = obj.consumeAllData(calStartT);
        out.cal.timestamp   = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
        if out.cal.status==1
            if ~isempty(obj.settings.cal.pointPos)
                % if valid calibration retrieve data, so user can select different ones
                if ~strncmpi(out.cal.result.status,'Success',7) % 1:7 so e.g. SuccessLeftEye is also supported
                    % calibration failed, back to setup screen
                    out.cal.status = -3;
                    obj.sendMessage(sprintf('CALIBRATION FAILED (%s), calibration no. %d',eyeLbl,kCal));
                    Screen('TextFont', wpnt(end), obj.settings.UI.cal.errMsg.font, obj.settings.UI.cal.errMsg.style);
                    Screen('TextSize', wpnt(end), obj.settings.UI.cal.errMsg.size);
                    for w=wpnt
                        Screen('FillRect', w, obj.getColorForWindow(obj.settings.cal.bgColor,w));
                    end
                    DrawFormattedText(wpnt(end),obj.settings.UI.cal.errMsg.string,'center','center',obj.getColorForWindow(obj.settings.UI.cal.errMsg.color,wpnt(end)),obj.settings.UI.cal.errMsg.wrapAt);
                    Screen('Flip',wpnt(1),[]);
                    if length(wpnt)>1
                        Screen('Flip',wpnt(2),[],[],2);
                    end
                    obj.getNewMouseKeyPress();
                    keyCode = false;
                    while ~any(keyCode)
                        [~,~,~,keyCode] = obj.getNewMouseKeyPress();
                    end
                else
                    obj.sendMessage(sprintf('CALIBRATION SUCCEEDED (%s), calibration no. %d',eyeLbl,kCal));
                end
            else
                % can't actually calibrate if user requested no
                % calibration points: result and computedCal stay
                % empty in that case.
                % A calibration that is still active on the eye tracker
                % for this eye (e.g. loaded from a previous session) must be
                % cleared. This clears both eyes, so don't do it when only
                % the other eye is calibrated.
                if any(obj.calibratedEyes & Titta.eyeMask(obj.calibrationEye))
                    obj.doLeaveCalibrationMode();
                    obj.doEnterCalibrationMode();
                end
                obj.sendMessage(sprintf('NO CALIBRATION POINTS, DEFAULT APPLIED (%s), calibration no. %d',eyeLbl,kCal));
            end
        end
        obj.sendMessage(sprintf('STOP CALIBRATION ROUTINE (%s), calibration no. %d',eyeLbl,kCal));
        if ~isempty(lastFlip)
            calLastFlip = {tick,lastFlip};
        else
            calLastFlip = {-1};
        end

        if out.cal.status~=1
            obj.stopRecordAll();
            obj.clearAllBuffers(calStartT);    % clean up data
            if out.cal.status~=-1
                % -1 means restart calibration from start. if we do not
                % clean up here, we e.g. get a nice animation of the
                % point back to the center of the screen, or however
                % the user wants to indicate change of point. Clean up
                % in all other cases, or we would maintain drawstate
                % accross setup screens and such.
                % So, send cleanup message to user function (if any)
                if isa(obj.settings.cal.drawFunction,'function_handle')
                    obj.settings.cal.drawFunction(wpnt(1),'fullCleanUp',nan,nan,nan,nan);
                end
                for w=wpnt
                    Screen('FillRect', w, obj.getColorForWindow(obj.settings.cal.bgColor,w));
                end
                Screen('Flip',wpnt(1),[]);
                if length(wpnt)>1
                    Screen('Flip',wpnt(2),[],[],2);
                end
            end
            out.status = out.cal.status;
            return;
        end
    else
        calLastFlip = {-1};
    end

    % do validation
    if qDoCal
        % if we just did a cal, add message that now we're entering
        % validation mode
        valStartT = obj.sendMessage(sprintf('START VALIDATION ROUTINE (%s), calibration no. %d, validation no. %d',eyeLbl,kCal,iVal));
        obj.clearAllBuffers(calStartT);    % clean up data from calibration
    end
    % show display
    out.val{iVal} = obj.doCalPointDisplay(wpnt,false,calLastFlip{:});
    obj.sendMessage(sprintf('STOP VALIDATION ROUTINE (%s), calibration no. %d, validation no. %d',eyeLbl,kCal,iVal));
    out.val{iVal}.allData   = obj.consumeAllData(valStartT);
    out.val{iVal}.timestamp = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
    obj.stopRecordAll();
    obj.clearAllBuffers(valStartT);    % clean up data
    % compute accuracy etc
    if out.val{iVal}.status==1
        out.val{iVal} = obj.processValData(out.val{iVal},obj.settings.val.collectDuration);
    end

    if out.val{iVal}.status~=-1   % see comment above about why not when -1
        % cleanup message to user function (if any)
        if isa(obj.settings.cal.drawFunction,'function_handle')
            obj.settings.cal.drawFunction(wpnt(1),'fullCleanUp',nan,nan,nan,nan);
        end
    end
    out.status = out.val{iVal}.status;

    % clear flip
    for w=wpnt
        Screen('FillRect', w, obj.getColorForWindow(obj.settings.cal.bgColor,w));
    end
    Screen('Flip',wpnt(1),[]);
    if length(wpnt)>1
        Screen('Flip',wpnt(2),[],[],2);
    end
end
