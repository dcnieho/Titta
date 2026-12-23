function [angs1D,offOnScreenDir,qInvalid] = getOffsetFromPoint(obj,gazeData,pointOnScreenDA)
    % prep: ensure invalid data is nan. This is not fully
    % guaranteed by the Pro SDK
    qInvalid = ~gazeData.gazeOrigin.valid | ~gazeData.gazePoint.valid;
    gazeData.gazeOrigin.inUserCoords(:,qInvalid) = nan; % NB: gaze data is not returned, so can set potentially valid gaze origins to nan here also
    gazeData.gazePoint.onDisplayArea(:,qInvalid) = nan;
    gazeData.gazePoint.inUserCoords (:,qInvalid) = nan;

    pointOnScreenUCS = obj.adcsToUcs(pointOnScreenDA.');
    offOnScreenADCS  = bsxfun(@minus,gazeData.gazePoint.onDisplayArea,pointOnScreenDA.');
    offOnScreenCm    = bsxfun(@times,offOnScreenADCS,[obj.geom.displayArea.width,obj.geom.displayArea.height].');
    offOnScreenDir   = atan2(offOnScreenCm(2,:),offOnScreenCm(1,:));

    vecToPoint  = bsxfun(@minus,pointOnScreenUCS,gazeData.gazeOrigin.inUserCoords);
    gazeVec     = gazeData.gazePoint.inUserCoords-gazeData.gazeOrigin.inUserCoords;
    angs1D      = angleBetweenVectors(vecToPoint,gazeVec);
end

function angle = angleBetweenVectors(a,b)
angle = atan2(sqrt(sum(cross(a,b,1).^2,1)),dot(a,b,1))*180/pi;
end
