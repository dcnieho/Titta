function [status,tick] = drawValidationDataPlots(obj,wpnt,valData,forAdvanced,controller,tick)
    qHaveOperatorScreen = ~isscalar(wpnt);
    qHasAutoController = ~isempty(controller);
    status = 0;

    %%% prep data to plot
    data = obj.prepareValidationPlotData(valData,forAdvanced);
    if isempty(data), return; end
    axes = validationPlotLimits(data,obj.scrInfo.resolution{1});

    % get info about screen
    screenState = obj.getScreenInfo(wpnt);
    if forAdvanced
        plotSettings = obj.settings.UI.advcal.plot;
    else
        plotSettings = obj.settings.UI.plot;
    end

    plotData = obj.layoutValidationPlots(wpnt,data,axes,plotSettings,forAdvanced);
    but      = plotData.but;
    butRects = cat(1,but.rect).';

    %%% plot loop
    % prep
    % set text settings to those of the axis tick labels, those
    % will get drawn the most, so having those as bases reduces
    % unnecessary changing of font properties to a minimum
    Screen('TextFont' ,wpnt(end),plotSettings.ax.tickLbl.font, plotSettings.ax.tickLbl.style);
    Screen('TextColor',wpnt(end),plotSettings.ax.tickLbl.color);
    Screen('TextSize' ,wpnt(end),plotSettings.ax.tickLbl.size);

    % setup cursors
    cursors.rect    = butRects;
    cursors.cursor  = repmat(obj.settings.UI.cursor.clickable,1,length(cursors.rect));  % clickable items
    cursors.other   = obj.settings.UI.cursor.normal;                                    % default
    cursors.qReset  = false;
    % NB: don't reset cursor to invisible here as it will then flicker every
    % time you click something. default behaviour is good here
    cursor = Titta.ui.cursorUpdater(cursors);

    if qHaveOperatorScreen
        if forAdvanced
            bgClrP  = obj.getColorForWindow(obj.settings.advcal.bgColor,wpnt(1));
        else
            bgClrP  = obj.getColorForWindow(obj.settings.UI.val.bgColor,wpnt(1));
        end
        bgClrO      = plotData.clr.bg;
    else
        bgClrP      = plotData.clr.bg;
    end
    plotWhich = 'off';
    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    [mx,my] = obj.getNewMouseKeyPress(wpnt(end));
    while true
        tick = tick+1;
        Screen('FillRect',wpnt(1),bgClrP);
        if qHaveOperatorScreen
            Screen('FillRect',wpnt(end),bgClrO);
        end

        if qHasAutoController
            % update/check controller
            controller.tick();  % NB: ignore commands. Shouldn't be issuing any, as controller should be switched off before entering this plotter routine
            % invoke controller draw action
            controller.draw(wpnt, tick, [], [], true);
        end

        % draw axis backgrounds
        view = plotData.(plotWhich);
        Screen('FillRect',wpnt(end),plotData.clr.axBg,view.ax.rects);

        if strcmp(plotWhich,'all')
            % draw background highlight indicating when validation
            % data was collected
            if isfield(view.ax,'highLightRects')
                Screen('FillRect',wpnt(end),plotData.clr.highlight,view.ax.highLightRects);
            end

            % draw line indicating dot position
            Screen('DrawLines',wpnt(end),view.ax.dotPosLines,plotSettings.dotPosLine.width,plotData.clr.dotPosLine,[],2);
        else
            % draw stipple line indicating zero offset
            for l=1:2   % x and y panels
                Screen('DrawLines',wpnt(end),view.ax.referenceLines{l},plotSettings.referenceLine.width,plotData.clr.refLine,[],2);
            end
        end

        % draw data
        drawPlotData(wpnt(end),plotSettings.lineWidth,view,plotData.vars,plotData.clr.eyes);

        % draw axes and ticks
        Screen('DrawLines',wpnt(end),view.ax.lines     ,plotSettings.ax.lineWidth,plotData.clr.line,[],2);
        Screen('DrawLines',wpnt(end),view.ax.tickLinesX,plotSettings.ax.lineWidth,plotData.clr.line,[],2);
        Screen('DrawLines',wpnt(end),view.ax.tickLinesY,plotSettings.ax.lineWidth,plotData.clr.line,[],2);

        % draw labels
        for f=['t' plotData.vars]
            obj.drawCachedText(view.(f).tickText);
        end
        obj.drawCachedText(view.lbl.x);
        obj.drawCachedText(view.lbl.y);
        obj.drawCachedText(view.lbl.val);

        % draw buttons
        but(1).draw([mx my]);
        but(2).draw([mx my],strcmp(plotWhich,'all'));

        % draw info text, if any
        if ~isempty(plotData.infoText)
            obj.drawCachedText(plotData.infoText);
        end

        % drawing done, show
        Screen('Flip',wpnt(1),[]);
        if qHaveOperatorScreen
            Screen('Flip',wpnt(end),[],[],2);
        end

        % get user response
        [mx,my,buttons,keyCode,shiftIsDown] = obj.getNewMouseKeyPress(wpnt(end));
        % update cursor look if needed
        cursor.update(mx,my);
        if any(buttons)
            % don't care which button for now. determine if clicked on either
            % of the buttons
            qIn = Titta.ui.inRect([mx my],butRects);
            if qIn(1)
                break;
            elseif qIn(2)
                if strcmp(plotWhich,'off')
                    plotWhich = 'all';
                else
                    plotWhich = 'off';
                end
            end
        elseif any(keyCode)
            keys = KbName(keyCode);

            % these key combinations should always be available,
            % and override anything the user has set
            if any(strcmpi(keys,'escape')) && shiftIsDown
                status = -5;
                break;
            elseif any(strcmpi(keys,'s')) && shiftIsDown
                % skip calibration
                status = 2;
                break;
            elseif any(strcmpi(keys,'d')) && shiftIsDown
                % take screenshot
                takeScreenshot(wpnt(1));
            elseif any(strcmpi(keys,'o')) && shiftIsDown && qHaveOperatorScreen
                % take screenshot of operator screen
                takeScreenshot(wpnt(2));
            end

            % user-defined accelerators
            if any(strcmpi(keys,plotSettings.but.exit.accelerator))
                break;
            elseif any(strcmpi(keys,plotSettings.but.valSel.accelerator))
                if strcmp(plotWhich,'off')
                    plotWhich = 'all';
                else
                    plotWhich = 'off';
                end
            end
        end
    end

    % clean up and reset PTB state
    obj.resetScreen(wpnt,screenState);
end

function drawPlotData(win,lineWidth,view,vars,eyeClrs)
for f=1:length(vars)
    % get data on plot
    [xyo,axRect] = view.ax.dat2pix{f}(view.t.data,view.(vars(f)).data);
    % double up internal points as they are both the end of one line
    % segment and the start of the next line segment
    idxs = repmat(2:size(xyo,2),2,1);
    xyo  = xyo(:,[1 idxs(:).' end],:);

    % deal with data that would be outside the axis. Instead, move point to
    % where line segment intersects the axis, so we show as much of the
    % data as possible
    for q=1:size(xyo,3)
        i   = 1;
        idx = find(xyo(3,i:end,q),1);
        while idx
            % get other part of line segment
            idx  = idx+i-1;
            idxs = idx+[0 -1+2*mod(idx,2)];
            points = xyo(1:2,idxs,q);
            % check if line segment crosses plot axis
            if bitand(xyo(3,idxs(1),q),xyo(3,idxs(2),q))==0 && ...  % if none of the same bits are set, the line segment crosses the axis
                    all(~isnan(points(2,:)))                        % and if neither of the points is nan
                % get which axis is intersected.
                ax = nan(2,2,2);
                if bitand(xyo(3,idx,q),1)         % left axis
                    ax(:,:,1) = axRect([1 1; 2 4]);
                elseif bitand(xyo(3,idx,q),2)     % right axis
                    ax(:,:,1) = axRect([3 3; 2 4]);
                end
                if bitand(xyo(3,idx,q),4)         % bottom axis
                    ax(:,:,2) = axRect([1 3; 4 4]);
                elseif bitand(xyo(3,idx,q),8)     % top axis
                    ax(:,:,2) = axRect([1 3; 2 2]);
                end

                % calculate intersection point and place at idx
                % adapted from http://stackoverflow.com/a/1968345/3103767
                s1_x = diff(points(1,:));
                s1_y = diff(points(2,:));
                s2_x = squeeze(diff(ax(1,:,:),[],2));
                s2_y = squeeze(diff(ax(2,:,:),[],2));
                s = (-s1_y .* (points(1,1) - squeeze(ax(1,1,:))) + s1_x .* (points(2,1) - squeeze(ax(2,1,:)))) ./ (-s2_x .* s1_y + s1_x .* s2_y);
                t = ( s2_x .* (points(2,1) - squeeze(ax(2,1,:))) - s2_y .* (points(1,1) - squeeze(ax(1,1,:)))) ./ (-s2_x .* s1_y + s1_x .* s2_y);
                % if s and t in [0 1] we've got an intersection within the
                % line segments. Use this to know which intersection point
                % to use (in some edge cases there are two, of which only
                % one is valid)
                iIdx = find(s>=0&s<=1&t>=0&t<=1,1); % if intersecting exactly the axis corner, there will be two valid intersections, choose one (doesn't matter which one as they are the same)
                if isempty(iIdx)
                    % data-line did not intersect axis (e.g. two points,
                    % one that is left of left axis and other that is below
                    % bottom axis) may not intersect the axis in all cases,
                    % can be too far left and too far below.
                    xyo(1:2,idx,q) = nan;
                else
                    % next compute intersection coordinate
                    xInt = points(1,1) + (t(iIdx) .* s1_x);
                    yInt = points(2,1) + (t(iIdx) .* s1_y);

                    % move point that is outside line further up the line segment
                    % so that it is exactly at the axis
                    xyo(1:2,idx,q) = [xInt yInt];
                end
            else
                % can't do anything with this data point as the other part of
                % the line segment is missing or also not on the plot, remove
                % it
                xyo(1:2,idx,q) = nan;
            end

            % move forward in data
            i   = idx+1;
            idx = find(xyo(3,i:end,q),1);
        end

        % deal with data points flanked by missing on both sides. we need
        % to make these into very short lines so that they are still
        % visible on the plot
        [don,doff] = Titta.utils.bool2bounds(~isnan(xyo(2,:,q)));
        if any(doff-don+1<=2)
            % since we double up data for plotting, an isolated point
            % flanked by missing on both sides will show up as data length
            % of 2 (unless at start or end of data, where it will be 1
            % get where this happens, and change that line segment into a
            % short line so that it is visible on the plot. remove the
            % next line segment
            % make line segment that is just as long as its wide
            idxs = don(doff-don+1<=2);  % this always gets the end of a line segment
            for l=1:length(idxs)
                if idxs(l)==1
                    % special case: start of data
                    xyo(1:2,idxs(l)+[ 0 1],q) = [xyo(1,idxs(l))+[ 0 1]*lineWidth  ; xyo(2,idxs([l l]))];
                elseif idxs(l)==size(xyo,2)
                    % special case: end of data
                    xyo(1:2,idxs(l)+[-1 0],q) = [xyo(1,idxs(l))+[-1 0]*lineWidth  ; xyo(2,idxs([l l]))];
                else
                    xyo(1:2,idxs(l)+[-1 0],q) = [xyo(1,idxs(l))+[-1 1]*lineWidth/2; xyo(2,idxs([l l]))];
                    % remove next line segment
                    xyo(1:2,idxs(l)+1,q) = nan;
                end
            end
        end

        Screen('DrawLines',win,xyo(1:2,:,q),lineWidth,eyeClrs{q},[],2);
    end
end
end
