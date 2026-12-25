function restoreCalibration(obj,wpnt,state,mode,controller,saved)
    if ~isempty(controller) && ismethod(controller,'shutdown')
        cleanupStep(@() controller.shutdown());
    end
    if ~obj.calibrationComplete
        draw = obj.settings.(mode).drawFunction;
        if isa(draw,'function_handle')
            cleanupStep(@() draw(wpnt(1),'fullCleanUp',nan,nan,nan,nan));
        end
        cleanupStep(@() obj.resetCalibrationMode());    % NB: also drops results that arrive after this
        cleanupStep(@() obj.closeEyeTextures());
        obj.settings = saved.settings;
        % Keep confirmed state changes even if the operator aborted before
        % logCalib. Never infer a successful SDK operation during cleanup.
        if ~isempty(obj.eyeHistory) && numel(obj.eyeHistory.systemTimeStamp)>1
            if strcmp(mode,'advcal'), kind = 'advanced'; else, kind = 'standard'; end
            aborted = struct('type',kind,'aborted',true,'attempt',{{}},'selectedCal',nan,...
                'calibratedEyes',obj.calibratedEyes,'eyeHistory',obj.eyeHistory,...
                'systemTimeStamp',obj.eyeHistory.systemTimeStamp(end));
            obj.calibrateHistory{end+1} = aborted;
        end
        obj.eyeHistory = [];
        cleanupStep(@() obj.stopRecordAll());
        cleanupStep(@() setTracker(obj,saved.frequency,saved.trackingMode));
    end
    if ~isempty(saved.mergeOpenness)
        cleanupStep(@() obj.buffer.setIncludeEyeOpennessInGaze(saved.mergeOpenness));
    end
    for idx = 1:numel(saved.streams)
        if strcmp(saved.streams{idx},'eyeImage')
            cleanupStep(@() obj.buffer.start('eyeImage',[],saved.asGif));
        else
            cleanupStep(@() obj.buffer.start(saved.streams{idx}));
        end
    end
    if all(ismember(wpnt,Screen('Windows')))
        cleanupStep(@() obj.resetScreen(wpnt,state));
    end
    obj.pendingResults = {};
end

function cleanupStep(fun)
try
    fun();
catch ME
    warning('Titta:Cleanup','%s',ME.message)
end
end

function setTracker(obj,freq,mode)
if obj.frequency~=freq, obj.frequency = freq; end
if ~strcmp(obj.trackingMode,mode), obj.trackingMode = mode; end
end
