function runAdvancedRequests(obj,wpnt,state,drawFunction)
    % Carry out what Titta.calibration.detail.AdvancedCalState requests, see
    % there for a description of the requests
    requests = state.takeRequests();
    while ~isempty(requests)
        for r=1:length(requests)
            request = requests{r};
            switch request{1}
                case 'message'
                    obj.sendMessage(request{2:end});
                case 'notify'
                    notify(obj,state,request{2:end});
                case 'tracker'
                    startTrackerAction(obj,request{2:end});
                case 'reenter'
                    if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                        obj.doEnterCalibrationMode();
                    end
                case 'eye'
                    obj.changeAndCheckCalibEyeMode(request{2});
                    obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(obj.calibrationEye)));
                case 'calibratedEyes'
                    obj.setCalibratedEyes(request{2});
                case 'aggregate'
                    val = state.validationData();
                    if ~isempty(val)
                        state.setValidationQuality(obj.processValData(val,obj.settings.advcal.val.collectDuration));
                    end
                case 'drawerCleanUp'
                    drawFunction(wpnt(1),'sequenceCleanUp',nan,nan,nan,nan);
                otherwise
                    error('Titta: advanced calibration: unknown request ''%s''',request{1})
            end
        end
        requests = state.takeRequests();
    end
end

function notify(obj,state,which,stage,point,event,result)
    % notify user callback, if any
    setup = obj.settings.advcal.(which);
    if ~isa(setup.pointNotifyFunction,'function_handle')
        return
    end
    pointInfo = {[],[],[]};
    if ~isempty(point)
        pointInfo = {point,state.points.(stage).pos(point,:),state.points.(stage).pix(point,:)};
    end
    if setup.useExtendedNotify
        setup.pointNotifyFunction(obj,pointInfo{:},stage,event,result);
    elseif strcmp(event,'cal_collect_done')
        setup.pointNotifyFunction(obj,pointInfo{:},stage,result);
    elseif strcmp(event,'val_collect_done')
        setup.pointNotifyFunction(obj,pointInfo{:},stage);
    end
end

function startTrackerAction(obj,kind,arg)
    eyeArg = {};
    if ~strcmp(obj.calibrationEye,'both')
        eyeArg = {obj.calibrationEye};
    end
    obj.calibrationClock = tic;
    switch kind
        case 'CollectData'
            obj.buffer.calibrationCollectData(arg,eyeArg{:});
        case 'DiscardData'
            obj.buffer.calibrationDiscardData(arg,eyeArg{:});
        case 'Compute'
            obj.buffer.calibrationComputeAndApply();
        case 'GetCalibrationData'
            obj.buffer.calibrationGetData();
        case 'ApplyCalibrationData'
            obj.buffer.calibrationApplyData(arg);
    end
end
