function val = processValData(obj,val,duration)
    % Keep raw data from both eyes, but report only the requested eyes
    % that were successfully calibrated. Allow uncalibrated validation.
    eyes = Titta.eyeMask(obj.calibrationEye) & Titta.getEyesToUse(obj);
    val.calibratedEyes = obj.calibratedEyes;
    val.validatedEyes = eyes;
    if isempty(val.gazeData) || ~any(eyes), return; end
    expected = max(1,round(duration*Titta.detail.effectiveFrequency(obj.settings)));

    % compute validation accuracy per point, noise levels,
    % percentage missing
    for p=length(val.gazeData):-1:1
        if eyes(1)
            val.quality(p).left  = obj.getDataQuality(val.gazeData(p).left ,val.pointPos(p,4:5),val.gazeData(p).systemTimeStamp,expected);
        end
        if eyes(2)
            val.quality(p).right = obj.getDataQuality(val.gazeData(p).right,val.pointPos(p,4:5),val.gazeData(p).systemTimeStamp,expected);
        end
    end
    if eyes(1)
        lefts  = [val.quality.left];
    end
    if eyes(2)
        rights = [val.quality.right];
    end
    [l,r] = deal([]);
    for f={'acc2D','acc1D','RMS1D','STD1D','dataLoss'}
        if eyes(1)
            l = Titta.detail.mynanmean([lefts.(f{1})],2);
        end
        if eyes(2)
            r = Titta.detail.mynanmean([rights.(f{1})],2);
        end
        val.(f{1}) = [l r];
    end
end
