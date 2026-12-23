function drawFixPoints(obj,wpnt,pos,fixBackSize,fixFrontSize,fixBackColor,fixFrontColor)
    % draws Thaler et al. 2012's ABC fixation point
    sz = [fixBackSize fixFrontSize];

    % draw
    for p=1:size(pos,1)
        rectH = CenterRectOnPointd([0 0        sz ], pos(p,1), pos(p,2));
        rectV = CenterRectOnPointd([0 0 fliplr(sz)], pos(p,1), pos(p,2));
        Screen('gluDisk', wpnt,obj.getColorForWindow( fixBackColor,wpnt), pos(p,1), pos(p,2), sz(1)/2);
        Screen('FillRect',wpnt,obj.getColorForWindow(fixFrontColor,wpnt), rectH);
        Screen('FillRect',wpnt,obj.getColorForWindow(fixFrontColor,wpnt), rectV);
        Screen('gluDisk', wpnt,obj.getColorForWindow( fixBackColor,wpnt), pos(p,1), pos(p,2), sz(2)/2);
    end
end
