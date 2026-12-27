function out = getDataQuality(obj,gazeData,valPointPos,timestamps,expected)
    % Get horizontal and vertical angular offsets from the validation target.
    if isempty(timestamps)
        offsets  = nan(2,0);
        qInvalid = false(1,0);
    else
        [angles,direction,qInvalid] = obj.getOffsetFromPoint(gazeData,valPointPos);
        offsets = bsxfun(@times,angles,[cos(direction); sin(direction)]);
    end
    out = Titta.validationQuality(offsets,qInvalid,timestamps,expected,Titta.detail.effectiveFrequency(obj.settings));
end
