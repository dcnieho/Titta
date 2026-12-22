function [map,n] = heatFrame(events,sigma,res,window,opt)
% Only the portion of a fixation or sample overlapping the window counts.
w = min(events(:,2),window(2))-max(events(:,1),window(1));
keep = w>0;
a = events(keep,:);
w = w(keep);
map = zeros(res(2),res(1));
n = 0;
if isempty(w), return; end
if ~opt.weightDuration, w(:) = 1; end
[~,~,id] = unique(a(:,5));
n = max(id);
if opt.normalize
    total = accumarray(id,w);
    w = w./total(id)/n;
elseif isfield(opt,'mode') && strcmp(opt.mode,'window')
    % A participant with missing data contributes proportionally less.
    % Average repeated presentations before averaging participants.
    w = w./a(:,7)/(opt.windowMs*opt.participantCount);
end
for k=unique(a(:,6)).'
    sel = a(:,6)==k;
    map = map+gaussianMap(res,a(sel,3:4),w(sel),sigma(k,:),opt.gridStep);
end
end
