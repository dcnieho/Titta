function pointIdxs = calibrationPointIds(allPointsNormPos,calResultPoints)
% Which calibration points the points in a calibration result refer to.
pointIdxs = [];
for p=1:length(calResultPoints)
    qPoint      = sum(abs(bsxfun(@minus,allPointsNormPos,calResultPoints(p).position(:).'))<0.0001,2)==2;
    assert(sum(qPoint)==1,'unknown or not unique calibration point: [%s]',num2str(calResultPoints(p).position(:).'));
    pointIdxs   = [pointIdxs find(qPoint)]; %#ok<AGROW>
end
end
