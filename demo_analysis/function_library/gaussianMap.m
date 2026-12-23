function map = gaussianMap(res,xy,w,sigma,step)
% Sum weighted Gaussians at pixel centres. The x and y factors are
% separable, so one matrix product sums a batch without a 3D image stack.
width = res(1);
height = res(2);
if isempty(w), map = zeros(height,width); return; end
if step>0
    % Deposit each point on four neighbouring grid nodes. Extend the grid
    % beyond the stimulus so edge fixations retain their Gaussian tails.
    pad = ceil(4*sigma./step)+1;
    n = ceil(res./step)+2*pad+1;
    pos = xy./step+pad+1;
    ij = floor(pos);
    ok = all(ij>=1 & ij<n,2);
    ij = ij(ok,:);
    frac = pos(ok,:)-ij;
    grid = zeros(n(2),n(1));
    for dx=0:1
        for dy=0:1
            weights = w(ok).*(1-abs(frac(:,1)-dx)).*(1-abs(frac(:,2)-dy));
            grid = grid+accumarray(ij(:,[2 1])+[dy dx],weights,size(grid));
        end
    end
    [y,x,w] = find(grid);
    if isempty(w), map = zeros(height,width); return; end
    xy = ([x y]-1-pad)*step;
end
xPixels = (1:width)-.5;
yPixels = (1:height)-.5;
for first=1:512:numel(w)
    k = first:min(first+511,numel(w));
    gx = exp(-.5*((xPixels-xy(k,1))/sigma(1)).^2);
    gy = exp(-.5*((yPixels-xy(k,2))/sigma(2)).^2);
    part = gy.'*(gx.*w(k));
    if first==1, map = part; else, map = map+part; end
end
map = map/(2*pi*prod(sigma));
end
