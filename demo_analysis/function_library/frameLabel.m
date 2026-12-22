function frame = frameLabel(frame,label,origin)
% Small bitmap digits for timecodes and fixation numbers. No graphics
% window or font renderer is needed when exporting a batch of videos.
if nargin<3, origin = [6 6]; end
chars = '0123456789.- sn=';
patterns = [7 5 5 5 7;2 6 2 2 7;7 1 7 4 7;7 1 7 1 7;5 5 7 1 1;...
    7 4 7 1 7;7 4 7 5 7;7 1 1 1 1;7 5 7 5 7;7 5 7 1 7;...
    0 0 0 0 2;0 0 7 0 0;0 0 0 0 0;7 4 7 1 7;0 0 6 5 5;0 7 0 7 0];
[~,index] = ismember(label,chars);
bitmap = false(7,4*numel(label)+1);
for k=1:numel(label)
    bitmap(2:6,4*k-2:4*k) = bitand(patterns(index(k),:).',[4 2 1])>0;
end
scale = max(1,round(size(frame,2)/500));
patch = uint8(255*kron(bitmap,ones(scale)));
x = round(origin(1))+(1:size(patch,2));
y = round(origin(2))+(1:size(patch,1));
ix = x>0 & x<=size(frame,2);
iy = y>0 & y<=size(frame,1);
frame(y(iy),x(ix),:) = repmat(patch(iy,ix),1,1,3);
end
