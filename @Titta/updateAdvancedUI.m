function ui = updateAdvancedUI(obj,wpnt,ui,state)
    % Update everything in the advanced calibration interface that does not
    % need updating every frame, such as texts, menus and lines
    changes     = state.takeChanges();
    set         = obj.settings.UI.advcal;
    ui.qUpdate  = false;

    % switch between calibration and validation points and buttons
    if ~strcmp(ui.stage,state.stage)
        ui.stage    = state.stage;
        % hide/show auto mode button if necessary
        ui.but(6).visible   = obj.settings.UI.button.advcal.toggAuto.visible && ui.hasAuto.(ui.stage);
        % show calibration and discard buttons only when calibrating, if
        % wanted
        qCal                = strcmp(ui.stage,'cal');
        ui.but(10).visible  = qCal && obj.settings.UI.button.advcal.calibrate.visible;
        ui.but(11).visible  = qCal && obj.settings.UI.button.advcal.discard.visible;
        % get point rects on operator screen
        pos = ui.stagePoints.(ui.stage).pos;
        [ui.selRects,ui.hoverRects] = deal(zeros(4,size(pos,1)));
        for p=1:size(pos,1)
            ui.selRects(:,p)    = CenterRectOnPointd([0 0 ui.fixPointRectSzSel   ui.fixPointRectSzSel  ],pos(p,1),pos(p,2));
            ui.hoverRects(:,p)  = CenterRectOnPointd([0 0 ui.fixPointRectSzHover ui.fixPointRectSzHover],pos(p,1),pos(p,2));
        end
        ui.auto.qForceUpdate= true;
        ui.qUpdateCursors   = true;
    end

    % switch eye
    if ~strcmp(ui.eye,obj.calibrationEye)
        ui.eye              = obj.calibrationEye;
        ui.headP.crossEye   = getDisabledEyeIndex(ui.eye);
        ui.headO.crossEye   = ui.headP.crossEye;
    end

    % toggle eye images on or off if requested
    if ui.qHasEyeIm && ui.eyeIm.qToggle
        if ui.eyeIm.show && ~obj.settings.advcal.doRecordEyeImages
            % switch off
            obj.buffer.stop('eyeImage');
            obj.buffer.clearTimeRange('eyeImage',ui.eyeIm.startTime);  % default third argument, clearing from startT until now
        elseif ~obj.settings.advcal.doRecordEyeImages
            % switch on
            ui.eyeIm.startTime = obj.buffer.systemTimestamp;
            obj.buffer.start('eyeImage');
        end
        ui.eyeIm.show = ~ui.eyeIm.show;
    end
    ui.eyeIm.qToggle = false;

    % setup menu, if any
    if ui.menu.qUpdate
        if strcmp(ui.menu.open,'eye')
            ui.menu.backRect    = ui.eyeMenu.backRect;
            ui.menu.rects       = ui.eyeMenu.rects;
            ui.menu.cache       = ui.eyeMenu.cache;
            ui.menu.activeItem  = strcmp({'both','left','right'},obj.calibrationEye);
            ui.menu.sel         = find(ui.menu.activeItem);
        elseif strcmp(ui.menu.open,'snap')
            ui = setupSnapshotMenu(obj,wpnt,ui,state);
        end
        ui.menu.qUpdate     = false;
        ui.menu.qUpdateArrow= ~isempty(ui.menu.open);
        ui.qUpdateCursors   = true;
    end
    if ui.menu.qUpdateArrow
        % setup arrow that can be moved with arrow keys
        rect    = ui.menu.rects(ui.menu.sel,:);
        rect(3) = rect(1)+ui.menu.margin+20;
        ui.menu.arrowCache  = obj.getTextCache(wpnt(end),' <color=ff0000>-><color>',rect);
        ui.menu.qUpdateArrow= false;
    end

    if changes.lines
        ui = updateLines(obj,wpnt,ui,state);
    end

    % buttons: show plot button only if there is something to plot, and show
    % which actions are possible now
    qWasUsable  = [ui.but.visible] & [ui.but.enabled];
    ui.but( 9).visible = ui.qCanPlotVal && ~state.controllerActive && obj.settings.UI.button.advcal.toggPlot.visible;
    qIdleOrDisplaying  = state.can('continue');
    ui.but( 1).enabled = state.can('changeEye');
    ui.but( 3).enabled = state.can('toggleStage');
    ui.but( 4).enabled = qIdleOrDisplaying;
    ui.but( 5).enabled = state.can('load');
    ui.but( 9).enabled = state.can('plot');
    ui.but(10).enabled = qIdleOrDisplaying;     % also when there are no changes to compute a new calibration for, since it can also toggle auto calibrate
    ui.but(11).enabled = qIdleOrDisplaying;
    if any(qWasUsable~=([ui.but.visible] & [ui.but.enabled]))
        ui.qUpdateCursors = true;
    end

    % update cursors
    if ui.qUpdateCursors
        headCursors      = [];
        ui.head.selRects = [];
        if ui.head.show
            [ui.head.selRects,headCursors] = headSelectionRects(ui.head.rect,3,obj.settings.UI.cursor);
        end
        if ~isempty(ui.menu.open)
            otherRects  = ui.menu.rects.';
        else
            otherRects  = [ui.allButRects(:,[ui.but.visible] & [ui.but.enabled]) ui.selRects];
        end
        otherCursors    = repmat(obj.settings.UI.cursor.clickable,1,size(otherRects,2));    % clickable items
        cursors.rect    = [ui.head.selRects otherRects];
        cursors.cursor  = [headCursors otherCursors];
        cursors.other   = obj.settings.UI.cursor.normal;                                    % default
        cursors.qReset  = false;
        % NB: don't reset cursor to invisible here as it will then flicker every
        % time you click something. default behaviour is good here
        ui.cursor           = Titta.ui.cursorUpdater(cursors);
        ui.qUpdateCursors   = false;
    end

    if changes.status || isempty(ui.calTextCache)
        % get color and text
        switch state.calibrationStatus
            case state.calStatus.failed
                text = 'calibration failed';
                clr = [255 0 0];
            case state.calStatus.none
                text = 'not calibrated';
                clr = [200 200 200];
            case state.calStatus.calibrated
                text = 'calibration succeeded';
                clr = [0 255 0];
            case state.calStatus.calibrating
                text = 'calibrating';
                clr = [0 255 255];
            case state.calStatus.loading
                text = 'loading calibration';
                clr = [0 255 255];
        end
        Screen('TextFont', wpnt(end), set.calState.text.font, set.calState.text.style);
        Screen('TextSize', wpnt(end), set.calState.text.size);
        if strcmp(ui.stage,'cal')
            modetxt = 'calibrating';
        else
            modetxt = 'validating';
        end
        pointStr = sprintf('%d ',sort(state.usedCalibrationPoints));
        text = sprintf('<u>%s<u>\n<color=%s>%s<color>\nactive cal based on:\npoints [%s]',modetxt,clr2hex(clr),text,pointStr(1:end-1));
        posRect = [5 10 5 10];
        if ui.but(11).visible
            posRect = OffsetRect(posRect,0,ui.but(11).rect(4)+10);
        elseif ui.but(10).visible
            posRect = OffsetRect(posRect,0,ui.but(10).rect(4)+10);
        end
        ui.calTextCache = obj.getTextCache(wpnt(end), text,posRect,'xalign','left','yalign','top');
    end

    if ui.auto.qUpdate
        if isempty(ui.auto.statusText)
            ui.auto.cache = [];
        else
            Screen('TextFont', wpnt(end), set.calState.text.font, set.calState.text.style);
            Screen('TextSize', wpnt(end), set.calState.text.size);
            text = sprintf('<u>Controller status<u>:\n%s',ui.auto.statusText);
            posRect = OffsetRect([0 10 0 10],ui.calTextCache.bbox(1),ui.calTextCache.bbox(4)+10);
            ui.auto.cache = obj.getTextCache(wpnt(end),text,posRect,'xalign','left','yalign','top');
        end
        ui.auto.qUpdate     = false;
        ui.auto.statusText  = '';
    end

    % setup overlay with data quality info for specific point
    if ~isnan(ui.hover.point) && (ui.hover.qUpdate || changes.points)
        status  = state.displayStatus(ui.hover.point);
        txts    = {'collection failed','not collected','collected successfully','being shown to subject','data is being collected','enqueued to be shown to participant','data is being discarded'};
        txt     = sprintf('status: <color=%s>%s<color>',clr2hex(ui.pointClrs(status+2,:)),txts{status+2});
        % prepare text
        Screen('TextFont', wpnt(end), set.hover.text.font, set.hover.text.style);
        Screen('TextSize', wpnt(end), set.hover.text.size);
        if strcmp(ui.stage,'val')
            myVal = state.validation();
            if ~isempty(myVal) && isfield(myVal,'quality')
                % see if we have info for the requested point
                idx = find(myVal.pointPos(:,1)==ui.hover.point,1);
                if ~isempty(idx)
                    txt = [txt char(10) getDataQualityPointHoverText(state.eye, set.hover.text.eyeColors, myVal.quality(idx))]; %#ok<CHARTEN>
                end
            end
        end
        [ui.hover.cache,txtbounds] = obj.getTextCache(wpnt(end),txt,[],'xlayout','left','baseColor',set.hover.text.color);
        % get box around text
        margin = 10;
        rect = GrowRect(txtbounds,margin,margin);
        ui.hover.rect = OffsetRect(rect,-rect(1),-rect(2));  % make sure rect is [0 0 w h]
    end
    ui.hover.qUpdate = false;
end


function ui = setupSnapshotMenu(obj,wpnt,ui,state)
    % this menu's length may change, have to generate each time it opens
    set     = obj.settings.UI.advcal.menu;
    nElem   = size(state.snapshots,1)+1;  % always have the "add snapshot" button at the end
    [ui.menu.backRect,ui.menu.rects] = advancedMenuRects(nElem,900,ui.menu,obj.scrInfo.center{end});
    % text in each rect
    Screen('TextFont', wpnt(end), set.text.font, set.text.style);
    Screen('TextSize', wpnt(end), set.text.size);
    ui.menu.cache = [];
    for c=nElem:-1:1
        if c==nElem
            str = '(+): add snapshot';
        else
            [whichAttempt,whichCal,cals] = state.snapshots{c,:};

            % denote which eye
            eyes = [];
            if whichCal>0
                eyes = Titta.snapshotEyes(cals{end});
            end
            if isempty(eyes), eyes = Titta.eyeMask(state.attempts{whichAttempt}.eye); end
            eyeStr = '';
            if eyes(1)
                eyeStr = sprintf('<color=%s>L<color>',clr2hex(set.text.eyeColors{1}));
            end
            if eyes(2)
                if all(eyes)
                    eyeStr = [eyeStr '+']; %#ok<AGROW>
                end
                eyeStr = [eyeStr sprintf('<color=%s>R<color>',clr2hex(set.text.eyeColors{2}))]; %#ok<AGROW>
            end

            % get which calibration points used for cal
            calStr = '';
            if whichCal>0
                calStr = sprintf('%d ',sort(Titta.detail.calibrationPointIds(state.points.cal.pos,cals{end}.computeResult.points)));
            end

            % find the active/last valid validation for this
            % calibration, if any
            valStr  = 'no validation available';
            myVal   = state.validation(whichAttempt,whichCal);
            if ~isempty(myVal)
                valStr = getValidationMenuText(state.attempts{whichAttempt}.eye, set.text.eyeColors, myVal);
            end
            str = sprintf('(%d): %s, cal points: [%s], %s',c,eyeStr,calStr(1:end-1),valStr);
        end
        ui.menu.cache = [obj.getTextCache(wpnt(end),str,ui.menu.rects(c,:),'baseColor',set.text.color) ui.menu.cache];
    end

    % highlight snapshot of the currently active calibration, if any
    ui.menu.sel         = state.currentSnapshot();
    ui.menu.activeItem  = (1:nElem)==ui.menu.sel;
    if isnan(ui.menu.sel)
        ui.menu.sel     = nElem;
    end
end


function ui = updateLines(obj,wpnt,ui,state)
    % updates calibration/validation line displays, in characteristic Tobii
    % plot. If in validation mode, also updates validation data quality info
    ui.linesForPoints       = cell(1,size(ui.selRects,2));
    ui.valInfoTopTextCache  = [];
    ui.qCanPlotVal          = false;
    if state.calibrationStatus==state.calStatus.loading
        return  % no lines when loading cal
    end

    attempt = state.attempts{state.kCal};
    fields  = {'left','right'};
    if strcmp(ui.stage,'cal')
        if state.calAction>0 && Titta.detail.hasValue(attempt.cal{state.calAction},'computeResult')
            myCal   = attempt.cal{state.calAction}.computeResult;
            ids     = Titta.detail.calibrationPointIds(state.points.cal.pos,myCal.points);
            eyes    = Titta.eyeMask(attempt.eye);
            for p=1:length(myCal.points)
                point = struct('left',[],'right',[]);
                for e=find(eyes)
                    samples             = myCal.points(p).samples.(fields{e});
                    point.(fields{e})   = samples.position(:,strcmp(samples.validity,'validAndUsed'));
                end
                ui.linesForPoints{ids(p)} = point;
            end
        end
    else
        myVal = state.validation();
        if ~isempty(myVal)
            for p=1:length(myVal.gazeData)
                point = struct('left',[],'right',[]);
                for e=find(myVal.validatedEyes)
                    gazePoint           = myVal.gazeData(p).(fields{e}).gazePoint;
                    ui.qCanPlotVal      = ui.qCanPlotVal || any(gazePoint.valid);
                    point.(fields{e})   = gazePoint.onDisplayArea(:,gazePoint.valid);
                end
                ui.linesForPoints{myVal.pointPos(p,1)} = point;
            end

            % update info text
            set = obj.settings.UI.advcal.avg.text;
            Screen('TextFont', wpnt(end), set.font, set.style);
            Screen('TextSize', wpnt(end), set.size);
            valText = getAverageDataQualityText(attempt.eye, set.eyeColors, myVal);
            ui.valInfoTopTextCache = obj.getTextCache(wpnt(end),valText,OffsetRect([-5 0 5 10],obj.scrInfo.resolution{end}(1)/2,.02*obj.scrInfo.resolution{end}(2)),'vSpacing',set.vSpacing,'yalign','top','xlayout','left','baseColor',set.color);
        end
    end
    % to operator screen
    for p=1:length(ui.linesForPoints)
        for e=1:2
            if ~isempty(ui.linesForPoints{p}) && ~isempty(ui.linesForPoints{p}.(fields{e}))
                ui.linesForPoints{p}.(fields{e}) = bsxfun(@plus,bsxfun(@times,ui.linesForPoints{p}.(fields{e}),obj.scrInfo.resolution{1}.')*obj.scrInfo.sFac,obj.scrInfo.offset.');
            end
        end
    end
end
