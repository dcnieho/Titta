function plotData = layoutValidationPlots(obj,wpnt,data,axes,plotSettings,forAdvanced)
    % Prepare everything drawValidationDataPlots draws. data is the output of
    % prepareValidationPlotData and axes that of validationPlotLimits.
    %
    % plotData.all and plotData.off, the two views, have fields:
    %   t, and the variables in data.vars
    %               data, and the text caches of the tick labels (tickText)
    %   lbl         text caches of the labels: x, y (one per panel) and val (one
    %               per point)
    %   ax          rects of the panels, lines to draw (lines, tickLinesX,
    %               tickLinesY, and dotPosLines or referenceLines depending on
    %               the view), highLightRects ('all', if not advanced), and
    %               dat2pix, functions that convert data to pixels
    % The other fields are:
    %   vars        variables, one panel for each
    %   clr         colors for the window
    %   infoText    text cache, or empty
    %   but         buttons
    win                 = wpnt(end);
    res                 = obj.scrInfo.resolution{end};
    resP                = obj.scrInfo.resolution{1};
    vars                = data.vars;
    numPanel            = length(vars);
    nPoint              = length(data.pointIDs);
    qTrackerSpacePos    = ~forAdvanced && ~isempty(obj.settings.cal.pointPosTrackerSpace);
    views               = {'all','off'};
    settings            = plotSettings.ax;
    halfAxLineWidth     = settings.lineWidth/2;

    % colors
    plotData.vars           = vars;
    plotData.clr.eyes       = obj.getColorForWindow(plotSettings.eyeColors(data.eyes),win);     % one per row of data
    plotData.clr.bg         = obj.getColorForWindow(plotSettings.bgColor,win);
    plotData.clr.axBg       = obj.getColorForWindow(settings.bgColor,win);
    plotData.clr.line       = obj.getColorForWindow(settings.lineColor,win);
    plotData.clr.highlight  = obj.getColorForWindow(settings.highlightColor,win);
    plotData.clr.dotPosLine = obj.getColorForWindow(plotSettings.dotPosLine.color,win);
    plotData.clr.refLine    = obj.getColorForWindow(plotSettings.referenceLine.color,win);

    %%% prep text (draw to cache, determine size)
    % for each kind of text, set text settings to those of that text to reduce
    % unnecessary changing of font properties to a minimum
    setFont(win,settings.tickLbl);
    for v=views
        for f=['t' vars]
            plotData.(v{1}).(f).data = data.(v{1}).(f);
            ax = axes.(v{1}).(f);
            for q=length(ax.ticks):-1:1
                tickText(q) = getText(obj,win,settings.tickLbl,sprintf(ax.tickFmt,ax.ticks(q)));
            end
            plotData.(v{1}).(f).tickText = tickText;
            clear tickText
        end
    end

    setFont(win,settings.axisLbl);
    for v=views
        plotData.(v{1}).lbl.x = getText(obj,win,settings.axisLbl,settings.axisLbls.x);
        if strcmp(v{1},'all')
            lbls = settings.axisLbls.full;
        else
            lbls = settings.axisLbls.offset;
        end
        for l=1:numPanel
            plotData.(v{1}).lbl.y(l) = getText(obj,win,settings.axisLbl,lbls{l},'xlayout','center','transform',{'rotate',-90});
        end
    end

    setFont(win,settings.valLbl);
    for v=views
        if strcmp(v{1},'all') && ~qTrackerSpacePos
            fmt = '%d @ (%.0f,%.0f)';
            fac = resP;
        else
            fmt = '%d @ (%.2f,%.2f)';
            fac = [1 1];
        end
        for q=nPoint:-1:1
            plotData.(v{1}).lbl.val(q) = getText(obj,win,settings.valLbl,sprintf(fmt,data.pointIDs(q),data.pointsTrackSpace(q,:).*fac));
        end
    end
    plotData.infoText = [];
    if qTrackerSpacePos
        plotData.infoText = getText(obj,win,settings.valLbl,'Shown gaze positions are in tracker space','baseColor',settings.axisLbl.color);
    end

    %%% layout the screen
    % buttons, top right
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,win));
    but(1)  = Titta.ui.PTBButton(plotSettings.but.exit  , true, win, funs, obj.settings.UI.button.margins);
    but(2)  = Titta.ui.PTBButton(plotSettings.but.valSel, true, win, funs, obj.settings.UI.button.margins);
    yPosTop     = .02*res(2);
    butSz       = but(1).rect(3)-but(1).rect(1);
    but(1).rect = OffsetRect(but(1).rect, -but(1).rect(1)+res(1)-5-butSz, yPosTop);
    butSz       = but(2).rect(3)-but(2).rect(1);
    but(2).rect = OffsetRect(but(2).rect, -but(2).rect(1)+but(1).rect(1)-15-butSz, yPosTop);
    plotData.but = but;

    % position info text, if any, at same height as buttons
    if ~isempty(plotData.infoText)
        plotData.infoText = obj.repositionTextCache(plotData.infoText,[10-plotData.infoText.bbox(1) but(2).rect(2)-plotData.infoText.bbox(2)]);
    end

    % figure out where to put plots
    % total size occupied by panels
    scrUsed     = res .* (1-sum(reshape(plotSettings.scrMargins,2,[])));
    margins     = res([1 1 2 2]) .* plotSettings.scrMargins;
    % size of each panel, including y-labels, excluding x-label as only under
    % last panel
    panelPad    = res(2) * plotSettings.panelPad;
    panelSz     = [scrUsed(1) (scrUsed(2)-(numPanel-1)*panelPad)/numPanel];

    % position axes, with space for the labels
    for v=views
        tickText = {};
        for f=vars
            tickText{end+1} = plotData.(v{1}).(f).tickText; %#ok<AGROW>
        end
        yTickTextWidth.(v{1})   = max(cellfun(@(t) max(textSize(t,1)),tickText));
        yLblTextWidths.(v{1})   = textSize(plotData.(v{1}).lbl.y,1);
        labelSpace  = halfAxLineWidth + settings.tickLbl.pad + yTickTextWidth.(v{1}) + settings.axisLbl.pad + max(yLblTextWidths.(v{1}));
        xspaceLeft  = (res(1)-panelSz(1))/2+labelSpace;
        plotData.(v{1}).ax.rects = [...
            xspaceLeft*ones(1,numPanel);
            margins(3)+(0:numPanel-1)*(panelSz(2)+panelPad);
            xspaceLeft*ones(1,numPanel)+panelSz(1)-labelSpace;
            margins(3)+(0:numPanel-1)*(panelSz(2)+panelPad) + panelSz(2)
            ];
    end
    % make sure axes have same position for both views, so they don't jump
    rects                   = [max(plotData.all.ax.rects(1:2,:),plotData.off.ax.rects(1:2,:)); min(plotData.all.ax.rects(3:4,:),plotData.off.ax.rects(3:4,:))];
    plotData.all.ax.rects   = rects;
    plotData.off.ax.rects   = rects;

    % position all other stuff
    tickLength = settings.tickLength*res(2);
    for v=views
        tt = v{1};
        % axis lines
        idxs = [1 1 1 3; 2 4 4 4];
        plotData.(tt).ax.lines = rects(bsxfun(@plus,repmat(idxs,1,numPanel),4*floor((0:4*numPanel-1)/4)));

        tickLinesX = cell(1,numPanel);
        tickLinesY = cell(1,numPanel);
        plotData.(tt).ax.dat2pix = cell(numPanel,1);
        for p=1:numPanel
            % make functions for converting data positions to pixel positions
            % in axis
            xAx         = axes.(tt).t;
            yAx         = axes.(tt).(vars(p));
            dat2pixfun  = @(x,y) dat2pix(x,y,xAx.lim,yAx.lim,rects(:,p));
            plotData.(tt).ax.dat2pix{p} = dat2pixfun;

            % tick lines: from the axis inward
            tickLinesX{p} = tickLines(dat2pixfun(xAx.ticks,repmat(yAx.lim(1),size(xAx.ticks))),[0 -tickLength].');
            tickLinesY{p} = tickLines(dat2pixfun(repmat(xAx.lim(1),size(yAx.ticks)),yAx.ticks),[ tickLength 0].');

            % y tick labels, left of the tick
            text = plotData.(tt).(vars(p)).tickText;
            for r=1:length(text)
                text(r) = centerText(obj,text(r),tickLinesY{p}(1,2*r-1)-halfAxLineWidth-settings.tickLbl.pad-textSize(text(r),1)/2, tickLinesY{p}(2,2*r-1));
            end
            plotData.(tt).(vars(p)).tickText = text;
        end
        plotData.(tt).ax.tickLinesX = cat(2,tickLinesX{:});
        plotData.(tt).ax.tickLinesY = cat(2,tickLinesY{:});

        % x tick labels, only below the last panel
        text = plotData.(tt).t.tickText;
        xTickTextHeight = max(textSize(text,2));
        for r=1:length(text)
            text(r) = centerText(obj,text(r),tickLinesX{end}(1,2*r-1), tickLinesX{end}(2,2*r-1)+halfAxLineWidth+settings.tickLbl.pad+textSize(text(r),2)/2);
        end
        plotData.(tt).t.tickText = text;

        % axis labels
        lbl = plotData.(tt).lbl;
        for p=1:numPanel
            lbl.y(p) = centerText(obj,lbl.y(p),rects(1,1)-halfAxLineWidth-settings.tickLbl.pad-yTickTextWidth.(tt)-settings.axisLbl.pad-yLblTextWidths.(tt)(p)/2, (rects(2,p)+rects(4,p))/2);
        end
        labelSpace  = halfAxLineWidth + settings.tickLbl.pad + xTickTextHeight + settings.axisLbl.pad + textSize(lbl.x,2);
        lbl.x       = centerText(obj,lbl.x,(rects(1,end)+rects(3,end))/2, rects(4,end)+labelSpace-textSize(lbl.x,2)/2);

        % validation point labels, above first panel
        for q=1:nPoint
            pos         = plotData.(tt).ax.dat2pix{1}(mean(data.(tt).collectTs(q,:)),0);
            lbl.val(q)  = centerText(obj,lbl.val(q),pos(1), rects(2,1)-settings.valLbl.pad-textSize(lbl.val(q),2)/2);
        end
        plotData.(tt).lbl = lbl;
    end

    % background highlight indicating when validation data was collected when
    % plotting all. Panels first, then points
    if ~forAdvanced
        plotData.all.ax.highLightRects = nan(4,nPoint*numPanel);
        for q=1:nPoint
            pos = plotData.all.ax.dat2pix{1}(data.all.collectTs(q,:),[0 0]);
            plotData.all.ax.highLightRects(:,(1:numPanel)+(q-1)*numPanel) = [repmat(pos(1,1),1,numPanel); rects(2,:); repmat(pos(1,2),1,numPanel); rects(4,:)];
        end
    end

    % line indicating dot position, in x and y panels
    plotData.all.ax.dotPosLines = nan(2,nPoint*2*2);
    for q=1:nPoint
        for r=1:2
            pos = plotData.all.ax.dat2pix{r}(data.all.pointTs(q,:),data.pointsTrackSpace(q,r).*[1 1].*resP(r));
            plotData.all.ax.dotPosLines(:,(q-1)*4+(r-1)*2+(1:2)) = pos(1:2,:);
        end
    end

    % stippled line indicating zero offset, in x and y panels
    plotData.off.ax.referenceLines = cell(2,1);
    for p=1:2
        axWidth     = rects(3,p)-rects(1,p);
        xLim        = axes.off.t.lim;
        sPerPix     = diff(xLim)/axWidth;

        numStipple  = axWidth/sum(plotSettings.referenceLine.stipple);
        stippleSec  = plotSettings.referenceLine.stipple*sPerPix;
        stippleT    = cumsum([0 repmat(stippleSec,1,ceil(numStipple))]) + xLim(1);
        stippleT(stippleT>xLim(2)) = [];
        if mod(length(stippleT),2)==1
            if stippleT(end)==xLim(2)
                stippleT(end) = [];
            else
                stippleT = [stippleT xLim(2)]; %#ok<AGROW>
            end
        end

        stipple     = plotData.off.ax.dat2pix{p}(stippleT,zeros(size(stippleT)));
        plotData.off.ax.referenceLines{p} = stipple(1:2,:);
    end
end

function setFont(win,font)
Screen('TextFont' ,win,font.font, font.style);
Screen('TextColor',win,font.color);
Screen('TextSize' ,win,font.size);
end

function cache = getText(obj,win,font,text,varargin)
% extra inputs override the default color
cache = obj.getTextCache(win,sprintf('<font=%s><size=%d>%s',font.font,font.size,text),[],'baseColor',font.color,varargin{:});
end

function sz = textSize(cache,dim)
% width (dim 1) or height (dim 2) for each text
rects   = cat(1,cache.bbox);
sz      = rects(:,dim+2)-rects(:,dim);
end

function cache = centerText(obj,cache,x,y)
[cx,cy] = RectCenterd(cache.bbox);
cache   = obj.repositionTextCache(cache,[x-cx y-cy]);
end

function lines = tickLines(starts,offset)
% line from each start, for Screen('DrawLines')
lines               = starts(1:2,repelem(1:size(starts,2),2));
lines(:,2:2:end)    = bsxfun(@plus,lines(:,2:2:end),offset);
end

function [xyo,axRect] = dat2pix(x,y,xlim,ylim,axRect)

if size(x,1)==1 && size(y,1)>1
    % spread additional data columns over third dimension
    x = repmat(x(:).',1,1,size(y,1));
    y = permute(y,[3 2 1]);
else
    % ensure row vectors
    x = x(:).';
    y = y(:).';
end

% check if axis flipped
qFlipX = xlim(2)<xlim(1);
if qFlipX
    xlim = xlim([2 1]);
end
qFlipY = ylim(2)<ylim(1);
if qFlipY
    ylim = ylim([2 1]);
end

% normalize data to limits
xyo = [(x-xlim(1))./(xlim(2)-xlim(1)); (y-ylim(1))./(ylim(2)-ylim(1)); zeros(size(x))];

% flip data if axis is flipped
if qFlipX
    xyo(1,:,:) = 1-xyo(1,:,:);
end
if qFlipY
    xyo(2,:,:) = 1-xyo(2,:,:);
end

% mark data points that are outside limits, so we can deal with those how
% we want. mark with bitflags as data can be both outside x and y axis
for p=1:size(xyo,3)
    xyo(3,xyo(1,:,p)<0,p) = 1;                          % outside of left y axis
    xyo(3,xyo(1,:,p)>1,p) = 2;                          % outside of right y axis
    xyo(3,xyo(2,:,p)<0,p) = xyo(3,xyo(2,:,p)<0,p)+4;    % outside of bottom x axis
    xyo(3,xyo(2,:,p)>1,p) = xyo(3,xyo(2,:,p)>1,p)+8;    % outside of top x axis
end

% place in axis rect
xyo(1,:,:) = xyo(1,:,:)*(axRect(3)-axRect(1))+axRect(1);
xyo(2,:,:) = xyo(2,:,:)*(axRect(2)-axRect(4))+axRect(4);    % note that y increases downward in pixels, so need to do reverse here: higher in plot is lower y
end
