function img = gazeOverlay(img,xy,radius,color,alpha,connect)
% Draw a translucent dot or line segment, clipping at image boundaries.
if isempty(xy) || any(~isfinite(xy(:))), return; end
lo = max(1,floor(min(xy,[],1)-radius));
hi = min([size(img,2) size(img,1)],ceil(max(xy,[],1)+radius));
x = lo(1):hi(1);
y = lo(2):hi(2);
if isempty(x) || isempty(y), return; end
dx = x-.5-xy(1,1);
dy = y.'-.5-xy(1,2);
if connect
    delta = xy(2,:)-xy(1,:);
    t = min(1,max(0,(dx*delta(1)+dy*delta(2))/max(eps,sum(delta.^2))));
    dx = dx-t*delta(1);
    dy = dy-t*delta(2);
end
a = alpha*min(1,max(0,radius+.5-hypot(dx,dy)));
img(y,x,:) = uint8(double(img(y,x,:)).*(1-a)+reshape(color,1,1,3).*a);
end
