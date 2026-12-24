function [headRects,headCursors] = headSelectionRects(headORect,margin,cursors)
headRects = repmat(headORect.',1,9);
% add resize handle points
rs = GrowRect(headORect,-margin,-margin);
rb = GrowRect(headORect, margin, margin);
%%% corners
% left-upper
headRects(:,1) = [rb(1) rb(2) rs(1) rs(2)];
% right-upper
headRects(:,2) = [rs(3) rb(2) rb(3) rs(2)];
% left-lower
headRects(:,3) = [rb(1) rs(4) rs(1) rb(4)];
% right-lower
headRects(:,4) = [rs(3) rs(4) rb(3) rb(4)];
%%% edges
% upper
headRects(:,5) = [rs(1) rb(2) rs(3) rs(2)];
% lower
headRects(:,6) = [rs(1) rs(4) rs(3) rb(4)];
% left
headRects(:,7) = [rb(1) rs(2) rs(1) rs(4)];
% right
headRects(:,8) = [rs(3) rs(2) rb(3) rs(4)];
% drag rect should be the smaller rect itself
headRects(:,9) = rs;
% corresponding cursors
headCursors = [cursors.sizetopleft cursors.sizetopright cursors.sizebottomleft cursors.sizebottomright ...
    cursors.sizetop cursors.sizebottom cursors.sizeleft cursors.sizeright ...
    cursors.normal];
end
