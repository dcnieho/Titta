function out = adcsToUcs(obj,data)
    % data is a 2xN matrix of normalized coordinates
    xVec = obj.geom.displayArea.topRight-obj.geom.displayArea.topLeft;
    yVec = obj.geom.displayArea.bottomRight-obj.geom.displayArea.topRight;
    out  = bsxfun(@plus,obj.geom.displayArea.topLeft,bsxfun(@times,data(1,:),xVec)+bsxfun(@times,data(2,:),yVec));
end
