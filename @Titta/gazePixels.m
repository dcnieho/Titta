function [pos,left,right] = gazePixels(gaze,resolution,eyes,method,minFraction)
% 0: per sample, 1: window mean, 2: latest usable sample. Invalid eyes
% never contribute, even when the SDK supplied finite coordinates.
% eyes may be [left right], a 2-by-N mask, a tracker or session data.
if nargin<3 || isempty(eyes), eyes = [true true]; end
if nargin<4, method = 0; end
if nargin<5, minFraction = 0; end
if isempty(gaze) || isempty(gaze.systemTimeStamp)
    left = nan(2,double(method~=0));
    right = left;
    pos = left;
    return
end
if isstruct(eyes) || isa(eyes,'Titta')
    eyes = Titta.getEyesToUse(eyes,gaze.systemTimeStamp);
elseif isvector(eyes)
    eyes = eyes(:);
end
left = gaze.left.gazePoint.onDisplayArea;
right = gaze.right.gazePoint.onDisplayArea;
valid = [gaze.left.gazePoint.valid;gaze.right.gazePoint.valid] & ...
        [all(isfinite(left),1);all(isfinite(right),1)] & eyes;
% Apply the minimum valid fraction per eye over the entire window.
% An unreliable eye should not disqualify the other eye.
if minFraction>0
    if size(eyes,2)==1
        expected = size(valid,2);
    else
        expected = sum(eyes,2);
    end
    valid(sum(valid,2)<minFraction*expected,:) = false;
end
left(:,~valid(1,:)) = nan;
right(:,~valid(2,:)) = nan;
switch method
    case 1
        left = mean(left,2,'omitnan');
        right = mean(right,2,'omitnan');
    case 2
        % Use a single timestamp for both eyes to avoid combining samples
        % taken at different points in a movement.
        idx = find(any(valid,1),1,'last');
        if isempty(idx), idx = size(valid,2); end
        left = left(:,idx);
        right = right(:,idx);
    case 0
    otherwise
        error('Unknown gaze aggregation method')
end
left = left.*resolution(:);
right = right.*resolution(:);
% Average the two eyes when both are usable. With monocular data or
% a temporary loss of one eye, use the remaining eye alone.
pos = (left+right)/2;
onlyLeft = isnan(right(1,:));
onlyRight = isnan(left(1,:));
pos(:,onlyLeft) = left(:,onlyLeft);
pos(:,onlyRight) = right(:,onlyRight);
end
