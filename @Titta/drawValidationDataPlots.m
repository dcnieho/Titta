function [status,tick] = drawValidationDataPlots(obj,wpnt,valData,forAdvanced,controller,tick)
    qHaveOperatorScreen = ~isscalar(wpnt);
    qHasAutoController = ~isempty(controller);
    % get info about screen
    status = 0;
    if forAdvanced, points = valData.allPoints; else, points = valData; end
    keep = arrayfun(@(g) ~isempty(g.systemTimeStamp),points.gazeData);
    if ~any(keep), return; end
    screenState = obj.getScreenInfo(wpnt);

    %%% prep data to plot:
    gapSize = 0.15;  % 15% gap
    if ~forAdvanced
        plotSettings = obj.settings.UI.plot;
        allGaze     = valData.allData.gaze;
        choppedGaze = valData.gazeData;
        pointPos = valData.pointPos;
        pointTs  = valData.pointTs;
        choppedGaze = choppedGaze(keep);
        pointPos = pointPos(keep,:);
        pointTs = pointTs(keep,:);
    else
        plotSettings = obj.settings.UI.advcal.plot;
        choppedGaze = valData.allPoints.gazeData.';
        pointPos = valData.allPoints.pointPos;
        choppedGaze = choppedGaze(keep);
        pointPos = pointPos(keep,:);

        % these two we have to create
        pointTsUs   = [arrayfun(@(d) d.systemTimeStamp(1),choppedGaze) arrayfun(@(d) d.systemTimeStamp(end),choppedGaze)];
        [~,idx]     = sort(pointTsUs(:,1));
        pointTsUs   = pointTsUs(idx,:);
        pointPos    = pointPos(idx,:);
        choppedGaze = choppedGaze(idx,:);
        % fake the time signal as absolute placement is not
        % relevant here and large whitespace just makes the plot
        % hard to read
        dur     = diff(pointTsUs,[],2);
        gapDur  = int64(mean(dur)*gapSize);
        offs    = cumsum([0; pointTsUs(1:end-1,2)+gapDur-pointTsUs(2:end,1)]);
        pointTsUs = bsxfun(@plus,pointTsUs,offs);
        % also adjust gaze timestamps
        for e=1:length(choppedGaze)
            choppedGaze(e).systemTimeStamp = choppedGaze(e).systemTimeStamp+offs(e);
        end
        % make point presentation times
        pointTs     = [pointPos(:,1) double(pointTsUs)/1000/1000];

        % get one (fake) time signal for all gaze samples during
        % val
        ts = {choppedGaze.systemTimeStamp};
        filler = num2cell([int64(mean([pointTsUs(1:end-1,2) pointTsUs(2:end,1)],2)); pointTsUs(end)+1]);
        allts = [ts; filler.'];
        allGaze.systemTimeStamp = [allts{:}];
        allGaze.systemTimeStamp(end) = [];
        % collect all gaze samples during val
        for f={'left','right'}
            f = f{1}; %#ok<FXSET>
            if ~isfield(choppedGaze,f)
                continue
            end
            g = [choppedGaze.(f)];
            gp= [g.gazePoint];
            allGp = [{gp.onDisplayArea}; repmat({nan(2,1)},1,length(gp))];
            allGaze.(f).gazePoint.onDisplayArea = [allGp{:}];
            allGaze.(f).gazePoint.onDisplayArea(:,end) = [];

            gp= [g.pupil];
            allGp = [{gp.diameter}; repmat({nan(1,1)},1,length(gp))];
            allGaze.(f).pupil.diameter = [allGp{:}];
            allGaze.(f).pupil.diameter(:,end) = [];
            if isfield(g,'eyeOpenness')
                ge= [g.eyeOpenness];
                allA = [{ge.available}; repmat({false(1,1)},1,length(ge))];
                allGe = [{ge.diameter}; repmat({  nan(1,1)},1,length(ge))];
                allGaze.(f).eyeOpenness.available = [allA{:}];
                allGaze.(f).eyeOpenness.diameter  = [allGe{:}];
                allGaze.(f).eyeOpenness.available(:,end) = [];
                allGaze.(f).eyeOpenness.diameter(:,end) = [];
            end
        end
    end
    qHasLeft            = isfield(allGaze,'left');
    qHasRight           = isfield(allGaze,'right');
    qHasEyeOpenness     = false;
    nValPoint           = size(pointPos,1);
    % 1
    % 1) get all gaze data and turn into pixels on the screen,
    %    highlight data used for validation calculations
    % 2) get data for each validation point turn gaze data for each
    %    validation point into offsets from validation point
    plotData.all.t = allGaze.systemTimeStamp;
    plotData.all.x = [];
    plotData.all.y = [];
    plotData.all.p = [];
    plotData.all.o = [];
    if qHasLeft
        plotData.all.x = allGaze.left.gazePoint.onDisplayArea(1,:);
        plotData.all.y = allGaze.left.gazePoint.onDisplayArea(2,:);
        plotData.all.p = allGaze.left.pupil.diameter;
        if any(allGaze.left.eyeOpenness.available)
            plotData.all.o = allGaze.left.eyeOpenness.diameter;
            qHasEyeOpenness = true;
        end
    end
    if qHasRight
        plotData.all.x = [plotData.all.x; allGaze.right.gazePoint.onDisplayArea(1,:)];
        plotData.all.y = [plotData.all.y; allGaze.right.gazePoint.onDisplayArea(2,:)];
        plotData.all.p = [plotData.all.p; allGaze.right.pupil.diameter];
        if any(allGaze.right.eyeOpenness.available)
            plotData.all.o = [plotData.all.o; allGaze.right.eyeOpenness.diameter];
            qHasEyeOpenness = true;
        end
    end
    plotData.all.x = plotData.all.x .* obj.scrInfo.resolution{1}(1);
    plotData.all.y = plotData.all.y .* obj.scrInfo.resolution{1}(2);
    % get Ts of validation points, make all time relative to t0, in
    % seconds
    plotData.pointIDs           = pointPos(:,1);
    plotData.points             = bsxfun(@rdivide,pointPos(:,2:3),obj.scrInfo.resolution{1});
    plotData.pointsTrackSpace   = pointPos(:,4:5);
    qHaveTrackerSpacePos        = ~isempty(obj.settings.cal.pointPosTrackerSpace);
    plotData.all.pointTs        = pointTs(:,2:3) - double(plotData.all.t(1))/1000/1000;          % time point on screen
    plotData.all.collectTs      = arrayfun(@(d) d.systemTimeStamp([1 end]),choppedGaze,'uni',false);% time data collected for point
    plotData.all.collectTs      = double(cat(1,plotData.all.collectTs{:})-plotData.all.t(1))/1000/1000;
    plotData.all.t              = double(plotData.all.t-plotData.all.t(1))/1000/1000;
    % cut off last bit of all validation data that lies beyond last
    % bit used for offset computation
    qRem = plotData.all.t>plotData.all.collectTs(end,2);
    plotData.all.t(qRem)    = [];
    plotData.all.x(:,qRem)  = [];
    plotData.all.y(:,qRem)  = [];
    plotData.all.p(:,qRem)  = [];
    if qHasEyeOpenness
        plotData.all.o(:,qRem)  = [];
    end
    plotData.all.pointTs(end,2) = plotData.all.collectTs(end,2);

    % 2
    % get timestamps, make new fake time signal to glue data
    % together with only small gaps in between
    t0s     = arrayfun(@(d) d.systemTimeStamp( 1 )  ,choppedGaze);
    tes     = arrayfun(@(d) d.systemTimeStamp(end)  ,choppedGaze);
    dur     = tes-t0s;
    nSamp   = arrayfun(@(d) numel(d.systemTimeStamp),choppedGaze);
    sampIdx = cumsum([1; nSamp]);
    plotData.off.t = cat(2,choppedGaze.systemTimeStamp);
    plotData.off.collectTs = nan(nValPoint,2);
    gapDur = int64(mean(dur)*gapSize);
    for v=1:nValPoint
        toff = -t0s(v) + sum([0; dur(1:v-1)]) + (v-1)*gapDur;
        plotData.off.t(sampIdx(v):sampIdx(v+1)-1) = plotData.off.t(sampIdx(v):sampIdx(v+1)-1)+toff;
        plotData.off.collectTs(v,:) = plotData.off.t([sampIdx(v) sampIdx(v+1)-1]);
    end
    plotData.off.t          = double(plotData.off.t)/1000/1000;         % time to seconds
    plotData.off.collectTs  = double(plotData.off.collectTs)/1000/1000;
    % get gaze data, turn into offsets from target
    plotData.off.x = [];
    plotData.off.y = [];
    plotData.off.p = [];
    plotData.off.o = [];
    if qHasLeft
        [angs1D,offOnScreenDir] = arrayfun(@(x,y) obj.getOffsetFromPoint(x.left,y{1}), choppedGaze, num2cell(pointPos(:,4:5),2), 'uni',false);
        temp    = cellfun(@(m,a) bsxfun(@times,m,[cos(a); sin(a)]),angs1D,offOnScreenDir,'uni',false);
        temp    = cat(2,temp{:});
        plotData.off.x = temp(1,:);
        plotData.off.y = temp(2,:);
        temp    = arrayfun(@(x) x.left.pupil.diameter, choppedGaze, 'uni',false);
        plotData.off.p = cat(2,temp{:});
        if qHasEyeOpenness
            temp    = arrayfun(@(x) x.left.eyeOpenness.diameter, choppedGaze, 'uni',false);
            plotData.off.o = cat(2,temp{:});
        end
    end
    if qHasRight
        [angs1D,offOnScreenDir] = arrayfun(@(x,y) obj.getOffsetFromPoint(x.right,y{1}), choppedGaze, num2cell(pointPos(:,4:5),2), 'uni',false);
        temp    = cellfun(@(m,a) bsxfun(@times,m,[cos(a); sin(a)]),angs1D,offOnScreenDir,'uni',false);
        temp    = cat(2,temp{:});
        plotData.off.x = [plotData.off.x; temp(1,:)];
        plotData.off.y = [plotData.off.y; temp(2,:)];
        temp    = arrayfun(@(x) x.right.pupil.diameter, choppedGaze, 'uni',false);
        plotData.off.p = [plotData.off.p; cat(2,temp{:})];
        if qHasEyeOpenness
            temp    = arrayfun(@(x) x.right.eyeOpenness.diameter, choppedGaze, 'uni',false);
            plotData.off.o = [plotData.off.o; cat(2,temp{:})];
        end
    end
    % add nan in data gaps
    fields = 'xyp';
    fieldsT= 'txyp';
    if qHasEyeOpenness
        fields = [fields  'o'];
        fieldsT= [fieldsT 'o'];
    end
    for f=fieldsT
        for v=nValPoint:-1:2
            plotData.off.(f) = [plotData.off.(f)(:,1:sampIdx(v)-1) nan(size(plotData.off.(f),1),1) plotData.off.(f)(:,sampIdx(v):end)];
        end
    end

    %%% prep plots
    numPanel = 3;
    if qHasEyeOpenness
        numPanel = 4;
    end
    % get axis ticks
    % first get ranges of data
    for t={'all.t','all.x','all.y','all.p','all.o', 'off.t','off.x','off.y','off.p','off.o'; 1,0,0,1,1, 1,2,2,1,1}
        idxBase = structPathToIdx(t{1});
        if t{1}(end)=='o' && ~qHasEyeOpenness
            continue;
        end
        idx     = structPathToIdx([t{1} '.data']);
        plotData= subsasgn(plotData,idxBase,struct('data',subsref(plotData,idxBase)));
        if t{2}==0 % use screen dimensions instead of data range to set plot dimensions
            lim = [0 obj.scrInfo.resolution{1}(idx(2).subs=='xy')];
        else
            dat = subsref(plotData,idx);
            lim = [mynanmin(dat(:),[]) mynanmax(dat(:),[])];
            if t{2}==2
                % ensure 0 is included
                if all(lim>0)
                    lim(1) = 0;
                    % little extra space so range not at edge of
                    % plot and stipple will fit
                    rng = diff(lim);
                    lim(1) = -0.03*rng;
                elseif all(lim<0)
                    lim(2) = 0;
                    % little extra space so range not at edge of
                    % plot and stipple will fit
                    rng = diff(lim);
                    lim(2) = 0.03*rng;
                end
            end
        end
        plotData = subsasgn(plotData,structPathToIdx([t{1} '.lim']), lim);
        if t{1}(end)~='t'
            plotData = subsasgn(plotData,structPathToIdx([t{1} '.clr']), obj.getColorForWindow(plotSettings.eyeColors([qHasLeft qHasRight]),wpnt(end)));
        end
    end
    % for offset x and y, use same axis ranges
    plotData.off.x.lim(1) = min([plotData.off.x.lim(1) plotData.off.y.lim(1)]);
    plotData.off.x.lim(2) = max([plotData.off.x.lim(2) plotData.off.y.lim(2)]);
    plotData.off.y.lim    = plotData.off.x.lim([2 1]);  % negative if upward for y plots, flip lim to indicate
    plotData.all.y.lim    = plotData.all.y.lim([2 1]);  % negative if upward for y plots, flip lim to indicate

    % set text settings to those of the axis tick labels, to reduce
    % unnecessary changing of font properties to a minimum
    Screen('TextFont' ,wpnt(end),plotSettings.ax.tickLbl.font, plotSettings.ax.tickLbl.style);
    Screen('TextColor',wpnt(end),plotSettings.ax.tickLbl.color);
    Screen('TextSize' ,wpnt(end),plotSettings.ax.tickLbl.size);

    % determine tick values, and setup axis labels (draw to cache,
    % determine size)
    for t={'all.t','all.x','all.y','all.p','all.o','off.t','off.x','off.y','off.p','off.o'}
        tt=t{1};
        if tt(end)=='o' && ~qHasEyeOpenness
            continue;
        end
        lim         = subsref(plotData,structPathToIdx([tt '.lim']));
        % make the ticks and store them in lookup table
        [ticks,fmt] = getPlotTicks(lim);
        plotData    = subsasgn(plotData,structPathToIdx([tt '.ticks']), ticks);

        % get text, with formatting
        for q=length(ticks):-1:1
            theText = sprintf(['<font=%s><size=%d>' fmt],plotSettings.ax.tickLbl.font,plotSettings.ax.tickLbl.size,ticks(q));
            % get and store text cache
            textCache = obj.getTextCache(wpnt(end),theText,[],'baseColor',plotSettings.ax.tickLbl.color);
            where   = cat(2,structPathToIdx([tt '.ticksTextCache']), substruct('()',{q}));
            plotData= subsasgn(plotData, where, textCache);
        end
    end
    % get axis labels
    % set text settings to those of the axis labels, to reduce
    % unnecessary changing of font properties to a minimum
    Screen('TextFont' ,wpnt(end),plotSettings.ax.axisLbl.font, plotSettings.ax.axisLbl.style);
    Screen('TextColor',wpnt(end),plotSettings.ax.axisLbl.color);
    Screen('TextSize' ,wpnt(end),plotSettings.ax.axisLbl.size);
    % now get the labels and their size
    for t={'all','off'}
        tt=t{1};
        if strcmp(tt,'all')
            lbl = 'full';
        else
            lbl = 'offset';
        end
        plotData.(tt).lbl.x = obj.getTextCache(wpnt(end),...
            sprintf('<font=%s><size=%d>%s',plotSettings.ax.axisLbl.font,plotSettings.ax.axisLbl.size,plotSettings.ax.axisLbls.x),...
            [],'baseColor',plotSettings.ax.axisLbl.color);
        for l=1:numPanel
            plotData.(tt).lbl.y(l) = obj.getTextCache(wpnt(end),...
                sprintf('<font=%s><size=%d>%s',plotSettings.ax.axisLbl.font,plotSettings.ax.axisLbl.size,plotSettings.ax.axisLbls.(lbl){l}),...
                [],'xlayout','center','baseColor',plotSettings.ax.axisLbl.color, 'transform',{'rotate',-90});
        end
    end
    % get val lbls
    % set text settings to those of the validation ID labels, to
    % reduce unnecessary changing of font properties to a minimum
    Screen('TextFont' ,wpnt(end),plotSettings.ax.valLbl.font, plotSettings.ax.valLbl.style);
    Screen('TextColor',wpnt(end),plotSettings.ax.valLbl.color);
    Screen('TextSize' ,wpnt(end),plotSettings.ax.valLbl.size);
    for t={'all','off'}
        tt=t{1};
        if strcmp(tt,'all') && ~qHaveTrackerSpacePos
            fmt = '%.0f,%0.f';
            fac = obj.scrInfo.resolution{1};
        else
            fmt = '%.2f,%.2f';
            fac = [1 1];
        end
        for q=nValPoint:-1:1
            plotData.(tt).lbl.val(q) = obj.getTextCache(wpnt(end),...
                sprintf(['<font=%s><size=%d>%d @ (' fmt ')'],plotSettings.ax.valLbl.font,plotSettings.ax.valLbl.size,plotData.pointIDs(q),plotData.pointsTrackSpace(q,:).*fac),...
                [],'baseColor',plotSettings.ax.valLbl.color);
        end
    end
    % get info text, if needed
    if qHaveTrackerSpacePos
        plotData.infoText = obj.getTextCache(wpnt(end),...
            sprintf('<font=%s><size=%d>Shown gaze positions are in tracker space',plotSettings.ax.valLbl.font,plotSettings.ax.valLbl.size),...
            [],'baseColor',plotSettings.ax.axisLbl.color);
    else
        plotData.infoText = [];
    end

    %%% layout the screen
    % make toggle button
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,wpnt(end)));
    but(1)  = Titta.ui.PTBButton(plotSettings.but.exit  , true, wpnt(end), funs, obj.settings.UI.button.margins);
    but(2)  = Titta.ui.PTBButton(plotSettings.but.valSel, true, wpnt(end), funs, obj.settings.UI.button.margins);
    % position them
    yPosTop = .02*obj.scrInfo.resolution{end}(2);

    butSz       = but(1).rect(3)-but(1).rect(1);
    but(1).rect = OffsetRect(but(1).rect, -but(1).rect(1)+obj.scrInfo.resolution{end}(1)-5-butSz, yPosTop);
    butSz       = but(2).rect(3)-but(2).rect(1);
    but(2).rect = OffsetRect(but(2).rect, -but(2).rect(1)+but(1).rect(1)-15-butSz, yPosTop);

    butRects = cat(1,but.rect).';

    % position info text, if any, at same height as buttons
    if ~isempty(plotData.infoText)
        plotData.infoText = obj.repositionTextCache(plotData.infoText,[10-plotData.infoText.bbox(1) but(2).rect(2)-plotData.infoText.bbox(2)]);
    end

    % figure out where to put plots
    % total size occupied by panels
    scrUsed = obj.scrInfo.resolution{end} .* (1-sum(reshape(plotSettings.scrMargins,2,[])));
    margins = obj.scrInfo.resolution{end}([1 1 2 2]) .* plotSettings.scrMargins;
    % size of each panel, including y-labels, excluding x-label as
    % only under last panel
    panelPad        = obj.scrInfo.resolution{end}(2) * plotSettings.panelPad;
    panelSz         = [scrUsed(1) (scrUsed(2)-(numPanel-1)*panelPad)/numPanel];
    halfAxLineWidth = plotSettings.ax.lineWidth/2;

    % position axes
    for t={'all','off'}
        tt=t{1};
        % get which part of that is for the axes
        yTickTextRects                  = cat(1,cat(1,plotData.(tt).x.ticksTextCache.bbox),cat(1,plotData.(tt).y.ticksTextCache.bbox),cat(1,plotData.(tt).p.ticksTextCache.bbox));
        if qHasEyeOpenness
            yTickTextRects                  = cat(1,yTickTextRects,cat(1,plotData.(tt).o.ticksTextCache.bbox));
        end
        yTickTextWidth                  = max(yTickTextRects(:,3)-yTickTextRects(:,1));
        yLblTextRects                   = cat(1,plotData.(tt).lbl.y.bbox);
        yLblTextWidths                  = yLblTextRects(:,3)-yLblTextRects(:,1);
        plotData.(tt).lbl.labelSpace(1) = halfAxLineWidth + plotSettings.ax.tickLbl.pad + yTickTextWidth  + plotSettings.ax.axisLbl.pad + max(yLblTextWidths);

        % position axes
        xspaceLeft = (obj.scrInfo.resolution{end}(1)-panelSz(1))/2+plotData.(tt).lbl.labelSpace(1);
        plotData.(tt).ax.rects = [...
            xspaceLeft*ones(1,numPanel);
            margins(3)+(0:numPanel-1)*(panelSz(2)+panelPad);
            xspaceLeft*ones(1,numPanel)+panelSz(1)-plotData.(tt).lbl.labelSpace(1);
            margins(3)+(0:numPanel-1)*(panelSz(2)+panelPad) + panelSz(2)
            ];
    end
    % make sure axes have same position for both screens, so they
    % don't jump
    plotData.all.ax.rects(1:2,:) = max(plotData.all.ax.rects(1:2,:),plotData.off.ax.rects(1:2,:));
    plotData.all.ax.rects(3:4,:) = min(plotData.all.ax.rects(3:4,:),plotData.off.ax.rects(3:4,:));
    plotData.off.ax.rects = plotData.all.ax.rects;

    % position all other stuff
    for t={'all','off'}
        tt=t{1};
        % get which part of that is for the axes
        yTickTextRects                  = cat(1,cat(1,plotData.(tt).x.ticksTextCache.bbox),cat(1,plotData.(tt).y.ticksTextCache.bbox),cat(1,plotData.(tt).p.ticksTextCache.bbox));
        if qHasEyeOpenness
            yTickTextRects                  = cat(1,yTickTextRects,cat(1,plotData.(tt).o.ticksTextCache.bbox));
        end
        yTickTextWidth                  = max(yTickTextRects(:,3)-yTickTextRects(:,1));
        yLblTextRects                   = cat(1,plotData.(tt).lbl.y.bbox);
        yLblTextWidths                  = yLblTextRects(:,3)-yLblTextRects(:,1);

        xTickTextRects                  = cat(1,plotData.(tt).t.ticksTextCache.bbox);
        xTickTextHeight                 = max(xTickTextRects(:,4)-xTickTextRects(:,2));
        plotData.(tt).lbl.labelSpace(2) = halfAxLineWidth + plotSettings.ax.tickLbl.pad + xTickTextHeight + plotSettings.ax.axisLbl.pad + plotData.(tt).lbl.x.bbox(4)-plotData.(tt).lbl.x.bbox(2);

        % prepare axis lines
        idxs = [1 1 1 3; 2 4 4 4];
        plotData.(tt).ax.lines = plotData.(tt).ax.rects([idxs idxs+4 idxs+8]);
        if qHasEyeOpenness
            plotData.(tt).ax.lines = cat(2,plotData.(tt).ax.lines,plotData.(tt).ax.rects(idxs+12));
        end

        % make functions for converting data positions to pixel
        % positions in axis
        plotData.(tt).ax.dat2pix = cell(numPanel,1);
        for f=1:length(fields)
            xLim    = plotData.(tt).     t     .lim;
            yLim    = plotData.(tt).(fields(f)).lim;
            plotData.(tt).ax.dat2pix{f} = @(x,y) dat2pix(x,y,xLim,yLim,plotData.(tt).ax.rects(:,f));
        end

        % prepare tick lines
        plotData.(tt).ax.tickLinesX = cell(numPanel,1);
        plotData.(tt).ax.tickLinesY = cell(numPanel,1);
        tickLength = plotSettings.ax.tickLength*obj.scrInfo.resolution{end}(2);
        for f=1:length(fields)
            xt          = plotData.(tt).     t     .ticks;
            yt          = plotData.(tt).(fields(f)).ticks;
            xLim        = plotData.(tt).     t     .lim;
            yLim        = plotData.(tt).(fields(f)).lim;
            dat2pixfun  = plotData.(tt).ax.dat2pix{f};

            %%% x axis
            % get on-axis part of tick line
            startsX = dat2pixfun(xt,repmat(yLim(1),size(xt)));
            % double up points for other end of each tick line
            idxs = repmat(1:size(startsX,2),2,1);
            startsX = startsX(1:2,idxs(:).');
            % add offset to every second point to create end of tick lines
            startsX(:,2:2:end) = bsxfun(@plus,startsX(:,2:2:end),[0 -tickLength].');
            plotData.(tt).ax.tickLinesX{f} = startsX;

            %%% y axis
            % get on-axis part of tick line
            startsY = dat2pixfun(repmat(xLim(1),size(yt)),yt);
            % double up points for other end of each tick line
            idxs = repmat(1:size(startsY,2),2,1);
            startsY = startsY(1:2,idxs(:).');
            % add offset to every second point to create end of tick lines
            startsY(:,2:2:end) = bsxfun(@plus,startsY(:,2:2:end),[tickLength 0].');
            plotData.(tt).ax.tickLinesY{f} = startsY;
        end

        % position tick labels
        for f=fieldsT
            if f=='t'
                tickLines = plotData.(tt).ax.tickLinesX{end}(:,1:2:end);
                ax = 'x';
            else
                tickLines = plotData.(tt).ax.tickLinesY{f=='xypo'}(:,1:2:end);
                ax = 'y';
            end

            %%% x axis
            for r=1:length(plotData.(tt).(f).ticksTextCache)
                [rx,ry] = RectCenterd(plotData.(tt).(f).ticksTextCache(r).bbox);
                [rw,rh] = RectSize   (plotData.(tt).(f).ticksTextCache(r).bbox);
                if ax=='x'
                    labelCent = [tickLines(1,r) tickLines(2,r)+halfAxLineWidth+plotSettings.ax.tickLbl.pad+rh/2];
                else
                    labelCent = [tickLines(1,r)-halfAxLineWidth-plotSettings.ax.tickLbl.pad-rw/2 tickLines(2,r)];
                end
                off = labelCent-[rx ry];
                plotData.(tt).(f).ticksTextCache(r) = obj.repositionTextCache(plotData.(tt).(f).ticksTextCache(r),off);
            end
        end

        % position axis labels
        yLabelCent = [plotData.(tt).ax.rects(1,1) - halfAxLineWidth - plotSettings.ax.tickLbl.pad - yTickTextWidth - plotSettings.ax.axisLbl.pad - yLblTextWidths.'./2; (plotData.(tt).ax.rects(2,:)+plotData.(tt).ax.rects(4,:))./2];
        for p=1:length(yLblTextWidths)
            [rx,ry] = RectCenterd(plotData.(tt).lbl.y(p).bbox);
            off     = [yLabelCent(1,p)-rx yLabelCent(2,p)-ry];
            plotData.(tt).lbl.y(p) = obj.repositionTextCache(plotData.(tt).lbl.y(p),off);
        end
        [rx,ry]     = RectCenterd(plotData.(tt).lbl.x.bbox);
        xLabelCent  = [(plotData.(tt).ax.rects(1,end)+plotData.(tt).ax.rects(3,end))./2; plotData.(tt).ax.rects(4,end)+plotData.(tt).lbl.labelSpace(2)-RectHeight(plotData.(tt).lbl.x.bbox)/2];
        off         = [xLabelCent(1)-rx xLabelCent(2)-ry];
        plotData.(tt).lbl.x = obj.repositionTextCache(plotData.(tt).lbl.x,off);

        % position validation labels
        for q=1:nValPoint
            x       = mean(plotData.(tt).collectTs(q,:));
            pos     = plotData.(tt).ax.dat2pix{1}(x,0); pos(3)=[];
            pos(2)  = plotData.(tt).ax.rects(2,1)-plotSettings.ax.valLbl.pad-RectHeight(plotData.(tt).lbl.val(q).bbox)/2;
            [rx,ry] = RectCenterd(plotData.(tt).lbl.val(q).bbox);
            plotData.(tt).lbl.val(q) = obj.repositionTextCache(plotData.(tt).lbl.val(q),pos-[rx ry].');
        end
    end

    % prep background highlight indicating when validation data was
    % collected when plotting all
    if ~forAdvanced
        plotData.all.ax.highLightRects = nan(4,nValPoint*numPanel);
        for q=1:nValPoint
            pos = plotData.all.ax.dat2pix{1}(plotData.all.collectTs(q,:),[0 0]);
            plotData.all.ax.highLightRects(1,(1:numPanel)+(q-1)*numPanel) = pos(1,1);
            plotData.all.ax.highLightRects(3,(1:numPanel)+(q-1)*numPanel) = pos(1,2);
        end
        for q=1:numPanel
            plotData.all.ax.highLightRects(2,q:numPanel:nValPoint*numPanel) = plotData.all.ax.rects(2,q);
            plotData.all.ax.highLightRects(4,q:numPanel:nValPoint*numPanel) = plotData.all.ax.rects(4,q);
        end
    end

    % prep line indicating dot position
    plotData.all.ax.dotPosLines = nan(2,nValPoint*2*2);
    for q=1:nValPoint
        for r=1:2
            pos = plotData.all.ax.dat2pix{r}(plotData.all.pointTs(q,:),plotData.pointsTrackSpace(q,r).*[1 1].*obj.scrInfo.resolution{1}(r));
            plotData.all.ax.dotPosLines(:,(q-1)*4+(r-1)*2+(1:2)) = pos(1:2,:);
        end
    end

    % prep stippled line indicating zero offset
    plotData.off.ax.referenceLine = cell(2,1);  % NB: x and y panels only
    for f=1:2   % NB: fields(1:2)=='xy'
        axRect      = plotData.off.ax.rects(:,f);
        axWidth     = axRect(3)-axRect(1);
        xLim        = plotData.off.t.lim;
        rng         = diff(xLim);
        sPerPix     = rng/axWidth;
        dat2pixfun  = plotData.off.ax.dat2pix{f};

        numStipple = axWidth/sum(plotSettings.referenceLine.stipple);
        stippleSec = plotSettings.referenceLine.stipple*sPerPix;
        stippleT = cumsum([0 repmat(stippleSec,1,ceil(numStipple))]) + xLim(1);
        stippleT(stippleT>xLim(2)) = [];
        if mod(length(stippleT),2)==1
            if stippleT(end)==xLim(2)
                stippleT(end) = [];
            else
                stippleT = [stippleT xLim(2)]; %#ok<AGROW>
            end
        end

        stipple = dat2pixfun(stippleT,zeros(size(stippleT)));
        plotData.off.ax.referenceLine{f} = stipple(1:2,:);
    end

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
        bgClrP      = obj.getColorForWindow(obj.settings.UI.val.bgColor, wpnt(1));
        bgClrO      = obj.getColorForWindow(plotSettings.bgColor,wpnt(2));
    else
        bgClrP      = obj.getColorForWindow(plotSettings.bgColor,wpnt(1));
    end
    axBgColor       = obj.getColorForWindow(plotSettings.ax.bgColor,wpnt(end));
    lineColor   	= obj.getColorForWindow(plotSettings.ax.lineColor,wpnt(end));
    dotPosLineColor = obj.getColorForWindow(plotSettings.dotPosLine.color,wpnt(end));
    refLineColor    = obj.getColorForWindow(plotSettings.referenceLine.color,wpnt(end));
    highlightColor  = obj.getColorForWindow(plotSettings.ax.highlightColor,wpnt(end));
    plotWhich = 'off';
    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    [mx,my] = obj.getNewMouseKeyPress(wpnt(end));
    status = 0;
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
        Screen('FillRect',wpnt(end),axBgColor,plotData.(plotWhich).ax.rects);

        if strcmp(plotWhich,'all')
            % draw background highlight indicating when validation
            % data was collected
            if isfield(plotData.all.ax,'highLightRects')
                Screen('FillRect',wpnt(end),highlightColor,plotData.all.ax.highLightRects);
            end

            % draw line indicating dot position
            Screen('DrawLines',wpnt(end),plotData.all.ax.dotPosLines,plotSettings.dotPosLine.width,dotPosLineColor,[],2);
        else
            % draw stipple line indicating zero offset
            for l=1:2   % x and y panels
                Screen('DrawLines',wpnt(end),plotData.off.ax.referenceLine{l},plotSettings.referenceLine.width,refLineColor,[],2);
            end
        end

        % draw data
        drawPlotData(wpnt,plotSettings,plotData,plotWhich,qHasEyeOpenness);

        % draw axes and ticks
        Screen('DrawLines',wpnt(end),plotData.(plotWhich).ax.lines               ,plotSettings.ax.lineWidth,lineColor,[],2);
        Screen('DrawLines',wpnt(end),cat(2,plotData.(plotWhich).ax.tickLinesX{:}),plotSettings.ax.lineWidth,lineColor,[],2);
        Screen('DrawLines',wpnt(end),cat(2,plotData.(plotWhich).ax.tickLinesY{:}),plotSettings.ax.lineWidth,lineColor,[],2);

        % draw labels
        obj.drawCachedText(plotData.(plotWhich).t.ticksTextCache);
        obj.drawCachedText(plotData.(plotWhich).x.ticksTextCache);
        obj.drawCachedText(plotData.(plotWhich).y.ticksTextCache);
        obj.drawCachedText(plotData.(plotWhich).p.ticksTextCache);
        if qHasEyeOpenness
            obj.drawCachedText(plotData.(plotWhich).o.ticksTextCache);
        end
        obj.drawCachedText(plotData.(plotWhich).lbl.x);
        obj.drawCachedText(plotData.(plotWhich).lbl.y);
        obj.drawCachedText(plotData.(plotWhich).lbl.val);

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

function drawPlotData(wpnt,plotSettings,plotData,plotWhich,qHasEyeOpenness)
fields = 'xyp';
if qHasEyeOpenness
    fields = [fields 'o'];
end
for f=1:length(fields)
    % get data on plot
    [xyo,axRect] = plotData.(plotWhich).ax.dat2pix{f}(plotData.(plotWhich).t.data,plotData.(plotWhich).(fields(f)).data);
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
                    xyo(1:2,idxs(l)+[ 0 1],q) = [xyo(1,idxs(l))+[ 0 1]*plotSettings.lineWidth  ; xyo(2,idxs([l l]))];
                elseif idxs(l)==size(xyo,2)
                    % special case: end of data
                    xyo(1:2,idxs(l)+[-1 0],q) = [xyo(1,idxs(l))+[-1 0]*plotSettings.lineWidth  ; xyo(2,idxs([l l]))];
                else
                    xyo(1:2,idxs(l)+[-1 0],q) = [xyo(1,idxs(l))+[-1 1]*plotSettings.lineWidth/2; xyo(2,idxs([l l]))];
                    % remove next line segment
                    xyo(1:2,idxs(l)+1) = nan;
                end
            end
        end

        Screen('DrawLines',wpnt(end),xyo(1:2,:,q),plotSettings.lineWidth,plotData.(plotWhich).(fields(f)).clr{q},[],2);
    end
end
end

function [ticks,fmt] = getPlotTicks(lim)
% This function and below helpers are ported and simplified from
% matplotlib.ticker's MaxNLocator with AutoLocator's default parameters
nbins       = 9;
steps       = [1, 2, 2.5, 5, 10];
threshold   = 100;

% swap input so its increasing, if needed
if lim(2)<lim(1)
    lim = lim([2 1]);
end

range = abs(lim(2) - lim(1));  % > 0 as nonsingular is called before.
meanv = mean(lim);
if (abs(meanv) / range) < threshold
    offset = 0;
else
    offset = (10 ^ floor(log10(abs(meanv)))) * sign(meanv);
end
scale   = 10 ^ floor(log10(range / nbins));

vmin     = lim(1) - offset;
vmax     = lim(2) - offset;
raw_step = (vmax - vmin) / nbins;
steps    = [steps(1:end-1)/10 steps 10*steps(2)] * scale;   % _extended_steps in python code

istep    = find(steps >= raw_step,1);

% This is an upper limit; move to smaller steps if necessary.
for istep=istep:-1:1
    step = steps(istep);
    best_vmin = floor(vmin / step) * step;

    % Find tick locations spanning the vmin-vmax range, taking into
    % account degradation of precision when there is a large offset.
    % The edge ticks beyond vmin and/or vmax are needed for the
    % "round_numbers" autolimit mode.
    low   = edge_le(step, offset, vmin - best_vmin);
    high  = edge_ge(step, offset, vmax - best_vmin);
    ticks = (low:high) * step + best_vmin;
    % Count only the ticks that will be displayed.
    nticks = sum((ticks <= vmax) & (ticks >= vmin));
    if nticks >= 2
        break
    end
end
ticks = ticks + offset;

% added by DN: trim the ticks that are outside the plot range, not needed
% for us
ticks(ticks<lim(1) | ticks>lim(2)) = [];

% get format appropriate for the tick step
% based on matplotlib.ticker.ScalarFormatter._set_format
sigfigs = 2;
while sigfigs>=0
    if abs(step - round(step*sigfigs)/sigfigs) < 1e-6 % 1e-6 is more than sufficient for our value range
        sigfigs=sigfigs-1;
    else
        break
    end
end
fmt = sprintf('%%.%df',sigfigs+1);
end

function v = edge_le(step, offset, x)
% Return the largest n: n*step <= x.
d = floor(x/step);
m = mod(x,step);
if closeto(step, offset, m / step, 1)
    v = d + 1;
else
    v = d;
end
end

function v = edge_ge(step, offset, x)
% Return the smallest n: n*step >= x.
d = floor(x/step);
m = mod(x,step);
if closeto(step, offset, m / step, 0)
    v = d;
else
    v = d + 1;
end
end

function close = closeto(step, offset, ms, edge)
% Allow more slop when the offset is large compared to the step.
if offset > 0
    digits = log10(offset / step);
    tol    = max(1e-10, 10 ^ (digits - 12));
    tol    = min(0.4999, tol);
else
    tol    = 1e-10;
end
close = abs(ms - edge) < tol;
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
