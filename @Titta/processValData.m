function val = processValData(obj,val,duration)
    % remove unneeded data
    if isempty(val.gazeData), return; end
    expected = max(1,round(duration*obj.settings.freq));
    if ~obj.calibrateLeftEye
        val.gazeData    = rmfield(val.gazeData    ,'left');
        if isfield(val,'allData') && isstruct(val.allData.gaze) && isfield(val.allData.gaze,'left')
            val.allData.gaze= rmfield(val.allData.gaze,'left');
        end
    end
    if ~obj.calibrateRightEye
        val.gazeData    = rmfield(val.gazeData    ,'right');
        if isfield(val,'allData') && isstruct(val.allData.gaze) && isfield(val.allData.gaze,'right')
            val.allData.gaze= rmfield(val.allData.gaze,'right');
        end
    end

    % compute validation accuracy per point, noise levels,
    % percentage missing
    for p=length(val.gazeData):-1:1
        if obj.calibrateLeftEye
            val.quality(p).left  = obj.getDataQuality(val.gazeData(p).left ,val.pointPos(p,4:5),val.gazeData(p).systemTimeStamp,expected);
        end
        if obj.calibrateRightEye
            val.quality(p).right = obj.getDataQuality(val.gazeData(p).right,val.pointPos(p,4:5),val.gazeData(p).systemTimeStamp,expected);
        end
    end
    if obj.calibrateLeftEye
        lefts  = [val.quality.left];
    end
    if obj.calibrateRightEye
        rights = [val.quality.right];
    end
    [l,r] = deal([]);
    for f={'acc2D','acc1D','RMS1D','STD1D','dataLoss'}
        if obj.calibrateLeftEye
            l = Titta.detail.mynanmean([lefts.(f{1})],2);
        end
        if obj.calibrateRightEye
            r = Titta.detail.mynanmean([rights.(f{1})],2);
        end
        val.(f{1}) = [l r];
    end
end
