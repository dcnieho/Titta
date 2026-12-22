function [fixAOI] = detAOIfix(AOIs,ppx,ppy,scrRes,stimRect,imgScale)
%
% For each fixation (ppx, ppy), check if it is in any of the AOIs.
% Fixations can be in multiple AOIs if AOIs overlap
%
% output (cell array):
%   kolom 1: fixation ID, sequential by input
%   kolom 2: AOI nr
%   kolom 3: AOI naam


% prepare output
fixAOI = cell(length(ppx),3);
fixAOI(:,1) = num2cell((1:numel(ppx)).');

% filter out fixations not on the screen
ppx         = ppx(:);
ppy         = ppy(:);
% PTB rectangles are zero-based, inclusive at top/left and exclusive at bottom/right.
qOnscreen = ppx>=0 & ppy>=0 & ppx<scrRes(1) & ppy<scrRes(2);

fixAOI(~qOnscreen,2) = {-2};
fixAOI(~qOnscreen,3) = {'off screen'};

% filter fixations not on stimulus
qOnstim = qOnscreen & ppx>=stimRect(1) & ppy>=stimRect(2) & ppx<stimRect(3) & ppy<stimRect(4);
osI         = find(qOnstim);

fixAOI(qOnscreen&~qOnstim,2) = {-1};
fixAOI(qOnscreen&~qOnstim,3) = {'off stimulus'};

% select onscreen data + scale up and offset data
wx = 1+floor((ppx(qOnstim)-stimRect(1))*imgScale(1));
wy = 1+floor((ppy(qOnstim)-stimRect(2))*imgScale(end));

if isempty(wx)
    % no fixations on screen
    % already filled output, return
    return;
end

if isempty(AOIs)
    % no AOIs for this stimulus, so no fixations on an AOI
    % early exit
    fixAOI(qOnstim,2) = {0};
    fixAOI(qOnstim,3) = {'other'};
    warning('No AOIs found for stimulus')
    return;
end

% Each row of hits represents an on-stimulus fixation and each column
% an AOI. Read just the fixation pixels from each mask instead of
% stacking the full masks into a 3D array.
sz = size(AOIs(1).bool);
idx = sub2ind(sz,min(wy,sz(1)),min(wx,sz(2)));
hits = false(numel(idx),numel(AOIs));
for k=1:numel(AOIs)
    hits(:,k) = AOIs(k).bool(idx);
end
% Keep one "other" row for each fixation outside all AOIs. Replace the
% rows for hits with one row per fixation/AOI pair, since AOIs can overlap.
fixAOI(osI,2) = {0};
fixAOI(osI,3) = {'other'};
fixAOI(osI(any(hits,2)),:) = [];
[mask,row] = find(hits.');
names = {AOIs.name};
fixAOI = [fixAOI; num2cell(osI(row(:))) num2cell(mask(:)) reshape(names(mask),[],1)];

% sort by fix ID to keep original order
[~,i]  = sort([fixAOI{:,1}]);
fixAOI = fixAOI(i,:);
