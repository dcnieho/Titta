function out = logCalib(obj,out)
    out.calibratedEyes = obj.calibratedEyes;
    out.eyeHistory = obj.eyeHistory;
    out.systemTimeStamp = obj.buffer.systemTimestamp;
    obj.eyeHistory = [];
    % log to messages which calibration was selected
    if ~isnan(out.selectedCal)
        add = '';
        if out.wasSkipped
            add = ' (note that operator skipped instead of accepted calibration)';
        end
        if strcmp(out.type,'advanced')
            if out.selectedCal(2)==0
                calStr  = 'none';
                add     = '';   % note not relevant (in case there is any) if no calibration
            else
                calStr = sprintf('attempt %d, cal %d',out.selectedCal);
            end
        else
            calStr = sprintf('no. %d',out.selectedCal);
        end
        str = sprintf('%s%s',calStr,add);
    else
        str = 'none';
    end
    obj.sendMessage(sprintf('CALIBRATION (%s) APPLIED: %s',getEyeLbl(obj.calibrationEye),str));

    % store calibration info in calibration history, for later
    % retrieval if wanted
    if isempty(obj.calibrateHistory)
        obj.calibrateHistory{1} = out;
    else
        obj.calibrateHistory{end+1} = out;
    end
end
