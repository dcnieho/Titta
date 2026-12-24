function [cal,selection,qCalLost] = showCalValResult(obj,wpnt,cal,selection)
    % status output:
    %  1: calibration/validation accepted, continue (a)
    %  2: just continue with task (shift+s)
    % -1: restart calibration (escape key)
    % -2: redo validation only (v)
    % -3: go back to setup (s)
    % -5: exit completely (shift+escape)
    %
    % additional buttons
    % c: chose other calibration (if have more than one valid)
    % g: show gaze (and fixation points)
    % t: toggle between seeing validation results and calibration
    %    result
    % shift-d: take screenshot of participant screen
    % shift-o: take screenshot of operator screen
    %
    % qCalLost is true if the eye tracker no longer uses the selected
    % calibration, because another one failed to load and the selected one
    % could not be restored
    qHasOperatorScreen      = ~isscalar(wpnt);

    % find how many valid calibrations we have:
    iValidCals = getCalsWithValidValidations(cal);
    if ~isempty(iValidCals) && ~ismember(selection,iValidCals)  % exception, when we have no valid calibrations at all (happens when using zero-point calibration)
        % this happens if setup cancelled to go directly to this
        % validation viewer
        % select and load last successful calibration
        selection = iValidCals(end);
        obj.loadOtherCal(cal{selection},selection,false,true);
    end
    qHasCal                 = ~isempty(cal{selection}.cal.result);
    qHasMultipleValidCals   = ~isempty(iValidCals) && ~isscalar(iValidCals);
    [iVal,qHasValData,selectedEyes] = validationInfo(cal{selection});
    qHasTrackerSpacePos     = ~isempty(obj.settings.cal.pointPosTrackerSpace);

    % setup text for buttons
    Screen('TextFont',  wpnt(end), obj.settings.UI.button.val.text.font, obj.settings.UI.button.val.text.style);
    Screen('TextSize',  wpnt(end), obj.settings.UI.button.val.text.size);

    % set up buttons
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,wpnt(end)));
    but(1)  = Titta.ui.PTBButton(obj.settings.UI.button.val.recal    ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(2)  = Titta.ui.PTBButton(obj.settings.UI.button.val.reval    ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(3)  = Titta.ui.PTBButton(obj.settings.UI.button.val.continue ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(4)  = Titta.ui.PTBButton(obj.settings.UI.button.val.selcal   , qHasMultipleValidCals , wpnt(end), funs, obj.settings.UI.button.margins);
    but(5)  = Titta.ui.PTBButton(obj.settings.UI.button.val.setup    ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(6)  = Titta.ui.PTBButton(obj.settings.UI.button.val.toggGaze ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(7)  = Titta.ui.PTBButton(obj.settings.UI.button.val.toggSpace, qHasTrackerSpacePos   , wpnt(end), funs, obj.settings.UI.button.margins);
    but(8)  = Titta.ui.PTBButton(obj.settings.UI.button.val.toggCal  ,        qHasCal        , wpnt(end), funs, obj.settings.UI.button.margins);
    but(9)  = Titta.ui.PTBButton(obj.settings.UI.button.val.toggPlot ,      qHasValData      , wpnt(end), funs, obj.settings.UI.button.margins);

    % position them
    layoutButtons(but,obj.scrInfo.resolution{end});

    % check shiftable button accelerators do not conflict with
    % built in ones
    assert(~qHasOperatorScreen || ~ismember(obj.settings.UI.button.val.toggGaze.accelerator,{'escape','s','d','o'}),'settings.UI.button.val.toggGaze.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')


    % setup menu, if any
    if qHasMultipleValidCals
        margin          = 10;
        pad             = 3;
        height          = 45;
        nElem           = length(iValidCals);
        totHeight       = nElem*(height+pad)-pad;
        width           = 900;
        % menu background
        menuBackRect    = [-.5*width+obj.scrInfo.center{end}(1)-margin -.5*totHeight+obj.scrInfo.center{end}(2)-margin .5*width+obj.scrInfo.center{end}(1)+margin .5*totHeight+obj.scrInfo.center{end}(2)+margin];
        % menuRects
        menuRects       = repmat([-.5*width+obj.scrInfo.center{end}(1) -height/2+obj.scrInfo.center{end}(2) .5*width+obj.scrInfo.center{end}(1) height/2+obj.scrInfo.center{end}(2)],nElem,1);
        menuRects       = menuRects+bsxfun(@times,[height*([0:nElem-1]+.5)+[0:nElem-1]*pad-totHeight/2].',[0 1 0 1]); %#ok<NBRAK>
        % text in each rect
        Screen('TextFont',  wpnt(end), obj.settings.UI.val.menu.text.font, obj.settings.UI.val.menu.text.style);
        Screen('TextSize',  wpnt(end), obj.settings.UI.val.menu.text.size);
        for c=nElem:-1:1
            % find the active/last valid validation for this
            % calibration
            aVal = Titta.latestValidation(cal{iValidCals(c)});
            if isfield(cal{iValidCals(c)}.val{aVal},'acc1D')
                str = sprintf('(%d): %s',c,getValidationMenuText(cal{iValidCals(c)}.eye, obj.settings.UI.val.menu.text.eyeColors, cal{iValidCals(c)}.val{aVal}));
            else
                str = sprintf('(%d): no validation was performed',c);
            end
            menuTextCache(c) = obj.getTextCache(wpnt(end),str,menuRects(c,:),'baseColor',obj.settings.UI.val.menu.text.color);
        end
    end

    % setup message for participant if we have an operator screen
    if qHasOperatorScreen && ~isempty(obj.settings.UI.val.waitMsg.string)
        Screen('TextFont',  wpnt(1), obj.settings.UI.val.waitMsg.font, obj.settings.UI.val.waitMsg.style);
        Screen('TextSize',  wpnt(1), obj.settings.UI.val.waitMsg.size);
        waitTextCache = obj.getTextCache(wpnt(1),obj.settings.UI.val.waitMsg.string,[0 0 obj.scrInfo.resolution{1}],'baseColor',obj.settings.UI.val.waitMsg.color);
    end

    % setup fixation points in the corners of the screen
    fixPos  = ([-1 -1; -1 1; 1 1; 1 -1]*.9/2+.5) .* repmat(obj.scrInfo.resolution{1},4,1);
    fixPosO = bsxfun(@plus,fixPos*obj.scrInfo.sFac,obj.scrInfo.offset);

    % prep colors
    if qHasOperatorScreen
        eyeClrs         = obj.settings.UI.operator.val.eyeColors;
    else
        eyeClrs         = obj.settings.UI.val.eyeColors;
    end
    eyeClrs             = cellfun(@(x) obj.getColorForWindow(x,wpnt(end)),eyeClrs,'uni',false);
    menuBgClr           = obj.getColorForWindow(obj.settings.UI.val.menu.bgColor,wpnt(end));
    menuItemClr         = obj.getColorForWindow(obj.settings.UI.val.menu.itemColor      ,wpnt(end));
    menuItemClrActive   = obj.getColorForWindow(obj.settings.UI.val.menu.itemColorActive,wpnt(end));
    hoverBgClr          = obj.getColorForWindow(obj.settings.UI.val.hover.bgColor,wpnt(end));
    onlineGazeClr(:,1)  = cellfun(@(x) obj.getColorForWindow(x,wpnt(1)),obj.settings.UI.val.onlineGaze.eyeColors,'uni',false);
    bgClrP              = obj.getColorForWindow(obj.settings.UI.val.bgColor,wpnt(1));
    if qHasOperatorScreen
        onlineGazeClr(:,2)  = cellfun(@(x) obj.getColorForWindow(x,wpnt(2)),obj.settings.UI.operator.val.onlineGaze.eyeColors,'uni',false);
        bgClrO              = obj.getColorForWindow(obj.settings.UI.operator.val.bgColor,wpnt(2));
    end

    qDoneCalibSelection = false;
    qToggleSelectMenu   = true;
    qSelectMenuOpen     = true;     % gets set to false on first draw as toggle above is true (hack to make sure we're set up on first entrance of draw loop)
    qChangeMenuArrow    = false;
    qToggleGaze         = false;
    qShowGazeToAll      = false;
    qShowGaze           = false;
    qUpdateCalDisplay   = true;
    qSelectedCalChanged = false;
    qAwaitingCalChange  = false;
    qRestoringCal       = false;
    qCalLost            = false;
    qShowCal            = false;
    qShowInTrackerSpace = false;
    fixPointRectSz      = 80*obj.scrInfo.sFac;
    openInfoForPoint    = nan;
    qShowPlotOverlay    = false;
    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    [mx,my] = obj.getNewMouseKeyPress(wpnt(end));
    while ~qDoneCalibSelection
        % draw plot overlay instead of interface if wanted
        if qShowPlotOverlay
            st = obj.drawValidationDataPlots(wpnt, cal{selection}.val{iVal}, false, [], 0);
            qShowPlotOverlay = false;
            if ~~st
                status = st;
                break;
            end
        end
        % toggle gaze on or off if requested
        if qToggleGaze
            if qShowGaze
                % switch off
                obj.buffer.stop('gaze');
                obj.buffer.clearTimeRange('gaze',gazeStartT);
            else
                % switch on
                gazeStartT = obj.buffer.systemTimestamp;
                obj.buffer.start('gaze');
            end
            qShowGaze   = ~qShowGaze;
            qToggleGaze = false;
        end

        % setup fixation point positions for cal or val
        if qUpdateCalDisplay || qSelectedCalChanged || qAwaitingCalChange
            qUpdateNow = false;
            if qSelectedCalChanged && ~qAwaitingCalChange
                % load requested cal
                priorEye = obj.calibrationEye;
                qIssuedLoad = obj.loadOtherCal(cal{newSelection},newSelection,true,true);
                qSelectedCalChanged = false;
                qAwaitingCalChange = true;
            else
                qUpdateNow = ~qAwaitingCalChange;
            end
            if qAwaitingCalChange || qUpdateNow
                if qAwaitingCalChange
                    if qIssuedLoad
                        result = obj.pollCalibration('ApplyCalibrationData');
                    else
                        % already active, there was nothing to load
                        result = struct('workItem',struct('action','ApplyCalibrationData'),'status',0);
                    end
                end
                if qUpdateNow || (~isempty(result) && strcmp(result.workItem.action,'ApplyCalibrationData'))
                    if ~qUpdateNow && result.status~=0      % TOBII_RESEARCH_STATUS_OK
                        warning('Titta:ApplyFailed','Error loading calibration: %s',result.statusString)
                        obj.sendMessage(sprintf('CALIBRATION LOAD FAILED: %s',result.statusString));
                        if qRestoringCal
                            % eye tracker has no calibration, back to setup
                            qCalLost = true;
                            status   = -3;
                            break;
                        end
                        newSelection = selection;
                        if ~strcmp(obj.calibrationEye,priorEye)
                            % the calibration we had was lost when changing
                            % eye, load it again (this also switches back to
                            % its eye)
                            qRestoringCal = true;
                            qIssuedLoad   = obj.loadOtherCal(cal{selection},selection,true,true);
                            continue;
                        end
                        % else, eye tracker still has the previous calibration
                        qAwaitingCalChange = false;
                    end
                    if qAwaitingCalChange
                        % calibration change has come through, make
                        % needed updates
                        selection           = newSelection;
                        obj.setCalibratedEyes(Titta.snapshotEyes(cal{selection}.cal));
                        qAwaitingCalChange  = false;
                        qRestoringCal       = false;
                        qHasCal             = ~isempty(cal{selection}.cal.result);
                        [iVal,qHasValData,selectedEyes] = validationInfo(cal{selection});
                        if ~qHasCal && qShowCal
                            qShowCal            = false;
                        end
                        if ~qHasTrackerSpacePos
                            but(7).visible    = false;
                        else
                            but(7).visible    = obj.settings.UI.button.val.toggSpace.visible;
                        end
                        if ~qHasCal
                            but(8).visible    = false;
                        else
                            but(8).visible    = obj.settings.UI.button.val.toggCal.visible;
                        end
                        if ~qHasValData
                            but(9).visible    = false;
                        else
                            but(9).visible    = obj.settings.UI.button.val.toggPlot.visible;
                        end
                        layoutButtons(but,obj.scrInfo.resolution{end});
                        % toggle selection menu to trigger updating of
                        % button rects and cursors, but make sure menu
                        % doesn't actually change by temporarily changing
                        % its state
                        qToggleSelectMenu   = true;
                        qSelectMenuOpen     = ~qSelectMenuOpen;
                    end
                    % update info text
                    % text only changes when calibration selection changes,
                    % but putting these lines in the above if makes logic
                    % more complicated. Now we regenerate the same text
                    % when switching between viewing calibration and
                    % validation output, thats an unimportant price to pay
                    % for simpler logic
                    Screen('TextFont', wpnt(end), obj.settings.UI.val.avg.text.font, obj.settings.UI.val.avg.text.style);
                    Screen('TextSize', wpnt(end), obj.settings.UI.val.avg.text.size);
                    if ~isempty(iVal) && isfield(cal{selection}.val{iVal},'acc1D')
                        valText = getAverageDataQualityText(cal{selection}.eye, obj.settings.UI.val.avg.text.eyeColors, cal{selection}.val{iVal});
                    else
                        valText = sprintf('no validation was performed');
                        qShowCal = true;
                    end
                    valInfoTopTextCache = obj.getTextCache(wpnt(end),valText,OffsetRect([-5 0 5 10],obj.scrInfo.resolution{end}(1)/2,.02*obj.scrInfo.resolution{end}(2)),'vSpacing',obj.settings.UI.val.avg.text.vSpacing,'yalign','top','xlayout','left','baseColor',obj.settings.UI.val.avg.text.color);

                    % get info about where points were on screen
                    if qShowCal
                        pointPosTemp    = cal{selection}.cal.pointPos;
                        tobiiPoints     = cat(2,cal{selection}.cal.result.points.position).'; % these are in some order different from presentation, we need to reorder pointPos to match
                        pointPos        = zeros(size(tobiiPoints,1),5);
                        for p=1:size(tobiiPoints,1)
                            [~,i] = min(hypot(pointPosTemp(:,4)-tobiiPoints(p,1),pointPosTemp(:,5)-tobiiPoints(p,2)));
                            pointPos(p,:) = pointPosTemp(i,:);
                        end
                    else
                        pointPos = cal{selection}.val{iVal}.pointPos;
                    end
                    % pointPos now contains: [ID pos_screen_pix_x pos_screen_pix_y pos_tracker_norm_x pos_tracker_norm_y]
                    % convert all to norm to work with
                    pointPos    = [pointPos(:,1) bsxfun(@rdivide,pointPos(:,2:3),obj.scrInfo.resolution{1}) pointPos(:,4:5)];
                    nPoints     = size(pointPos,1);
                    if qShowInTrackerSpace
                        pointPosPix = bsxfun(@times,pointPos(:,4:5),obj.scrInfo.resolution{1});
                    else
                        pointPosPix = bsxfun(@times,pointPos(:,2:3),obj.scrInfo.resolution{1});
                    end
                    calValPos   = bsxfun(@plus,pointPosPix*obj.scrInfo.sFac,obj.scrInfo.offset);

                    if qHasTrackerSpacePos || (~qShowCal && qHasValData)
                        % get rects around validation points
                        calValRects = zeros(nPoints,4);
                        for p=1:nPoints
                            calValRects(p,:)= CenterRectOnPointd([0 0 fixPointRectSz fixPointRectSz],calValPos(p,1),calValPos(p,2));
                        end

                        % update info displays
                        infoBoxRects        = nan(  nPoints,4);
                        infoShowRects       = nan(  nPoints,4);
                        qStickyShowPointInfo= false(nPoints,1);
                        pointTextCache      = cell( nPoints,1);
                    else
                        calValRects   = [];
                        infoShowRects = [];
                    end

                    qUpdateCalDisplay   = false;
                end
            end
        end

        % setup cursors
        if qToggleSelectMenu
            butRects            = cat(1,but.rect);
            currentMenuSel      = find(selection==iValidCals);
            qSelectMenuOpen     = ~qSelectMenuOpen;
            qChangeMenuArrow    = qSelectMenuOpen;  % if opening, also set arrow, so this should also be true
            qToggleSelectMenu   = false;
            if qSelectMenuOpen
                cursors.rect    = [menuRects.' butRects(1:3,:).'];
                cursors.cursor  = repmat(obj.settings.UI.cursor.clickable,1,size(menuRects,1)+3); % clickable items
            else
                cursors.rect    = butRects.';
                cursors.cursor  = repmat(obj.settings.UI.cursor.clickable,1,length(cursors.rect));      % clickable items
            end

            cursors.other   = obj.settings.UI.cursor.normal;                                % default
            cursors.qReset  = false;
            % NB: don't reset cursor to invisible here as it will then flicker every
            % time you click something. default behaviour is good here
            cursor = Titta.ui.cursorUpdater(cursors);
        end
        if qChangeMenuArrow
            % setup arrow that can be moved with arrow keys
            rect = menuRects(currentMenuSel,:);
            rect(3) = rect(1)+RectWidth(rect)*.07;
            menuActiveCache = obj.getTextCache(wpnt(end),' <color=ff0000>-><color>',rect);
            qChangeMenuArrow = false;
        end

        % setup overlay with data quality info for specific point
        if ~isnan(openInfoForPoint)
            ip                  = openInfoForPoint;
            infoShowRects(ip,:) = -999;
            openInfoForPoint    = nan;
            % 1. prepare text
            Screen('TextFont', wpnt(end), obj.settings.UI.val.hover.text.font, obj.settings.UI.val.hover.text.style);
            Screen('TextSize', wpnt(end), obj.settings.UI.val.hover.text.size);
            if qShowCal
                str = sprintf('Position shown to participant: %.0f,%.0f px (norm: %.3f,%.3f)\nPosition in tracker space: %.3f,%.3f',pointPos(ip,2:3).*obj.scrInfo.resolution{1},pointPos(ip,2:3),pointPos(ip,4:5));
            elseif ~isfield(cal{selection}.val{iVal},'quality')
                str = 'No validation data available';
            else
                str = getDataQualityPointHoverText(cal{selection}.eye, obj.settings.UI.val.hover.text.eyeColors, cal{selection}.val{iVal}.quality(ip));
                if qHasTrackerSpacePos
                    str = [sprintf('Position shown to participant: %.0f,%.0f px (norm: %.3f,%.3f)\nPosition in tracker space: %.3f,%.3f\n',pointPos(ip,2:3).*obj.scrInfo.resolution{1},pointPos(ip,2:3),pointPos(ip,4:5)) str]; %#ok<AGROW>
                end
            end
            [pointTextCache{ip},txtbounds] = obj.getTextCache(wpnt(end),str,[],'xlayout','left','baseColor',obj.settings.UI.val.hover.text.color);
            % get box around text
            margin = 10;
            infoBoxRects(ip,:) = GrowRect(txtbounds,margin,margin);
            infoBoxRects(ip,:) = OffsetRect(infoBoxRects(ip,:),-infoBoxRects(ip,1),-infoBoxRects(ip,2));    % make sure rect is [0 0 w h]
        end

        while true % draw loop
            Screen('FillRect', wpnt(1), bgClrP);
            if qHasOperatorScreen
                Screen('FillRect', wpnt(2), bgClrO);
            end
            % draw validation screen image
            % draw calibration/validation points
            if qHasOperatorScreen
                obj.drawFixPoints(wpnt(end),calValPos,obj.settings.UI.operator.val.fixBackSize,obj.settings.UI.operator.val.fixFrontSize,obj.settings.UI.operator.val.fixBackColor,obj.settings.UI.operator.val.fixFrontColor);
            else
                obj.drawFixPoints(wpnt(end),calValPos,obj.settings.UI         .val.fixBackSize,obj.settings.UI         .val.fixFrontSize,obj.settings.UI.         val.fixBackColor,obj.settings.UI.         val.fixFrontColor);
            end
            % draw captured data in characteristic tobii plot
            for p=1:nPoints
                if qShowCal
                    myCal = cal{selection}.cal.result;
                    bpos = calValPos(p,:).';
                    % left eye
                    if selectedEyes(1)
                        qVal = strcmp(myCal.points(p).samples.left.validity,'validAndUsed');
                        lEpos= myCal.points(p).samples.left.position(:,qVal);
                    end
                    % right eye
                    if selectedEyes(2)
                        qVal = strcmp(myCal.points(p).samples.right.validity,'validAndUsed');
                        rEpos= myCal.points(p).samples.right.position(:,qVal);
                    end
                else
                    myVal = cal{selection}.val{iVal};
                    bpos = calValPos(p,:).';
                    % left eye
                    if selectedEyes(1)
                        qVal = myVal.gazeData(p). left.gazePoint.valid;
                        lEpos= myVal.gazeData(p). left.gazePoint.onDisplayArea(:,qVal);
                    end
                    % right eye
                    if selectedEyes(2)
                        qVal = myVal.gazeData(p).right.gazePoint.valid;
                        rEpos= myVal.gazeData(p).right.gazePoint.onDisplayArea(:,qVal);
                    end
                end
                if selectedEyes(1) && ~isempty(lEpos)
                    if qHasTrackerSpacePos && ~qShowInTrackerSpace
                        % make data relative to point in screen space
                        lEpos = bsxfun(@plus,bsxfun(@minus,lEpos,pointPos(p,4:5).'),pointPos(p,2:3).');
                    end
                    lEpos = bsxfun(@plus,bsxfun(@times,lEpos,obj.scrInfo.resolution{1}.')*obj.scrInfo.sFac,obj.scrInfo.offset.');
                    Screen('DrawLines',wpnt(end),reshape([repmat(bpos,1,size(lEpos,2)); lEpos],2,[]),1,eyeClrs{1},[],2);
                end
                if selectedEyes(2) && ~isempty(rEpos)
                    if qHasTrackerSpacePos && ~qShowInTrackerSpace
                        % make data relative to point in screen space
                        rEpos = bsxfun(@plus,bsxfun(@minus,rEpos,pointPos(p,4:5).'),pointPos(p,2:3).');
                    end
                    rEpos = bsxfun(@plus,bsxfun(@times,rEpos,obj.scrInfo.resolution{1}.')*obj.scrInfo.sFac,obj.scrInfo.offset.');
                    Screen('DrawLines',wpnt(end),reshape([repmat(bpos,1,size(rEpos,2)); rEpos],2,[]),1,eyeClrs{2},[],2);
                end
            end

            % draw text with validation accuracy etc info
            obj.drawCachedText(valInfoTopTextCache);
            % draw buttons
            mousePos = [mx my];
            but(1).draw(mousePos);
            but(2).draw(mousePos);
            but(3).draw(mousePos);
            but(4).draw(mousePos,qSelectMenuOpen);
            but(5).draw(mousePos);
            but(6).draw(mousePos,qShowGaze);
            but(7).draw(mousePos,qShowInTrackerSpace);
            but(8).draw(mousePos,qShowCal);
            but(9).draw(mousePos);
            % if selection menu open, draw on top
            if qSelectMenuOpen
                % menu background
                Screen('FillRect',wpnt(end),menuBgClr,menuBackRect);
                % menuRects, inactive and currently active
                qActive = iValidCals==selection;
                Screen('FillRect',wpnt(end),menuItemClr      ,menuRects(~qActive,:).');
                Screen('FillRect',wpnt(end),menuItemClrActive,menuRects( qActive,:).');
                % text in each rect
                for c=1:length(iValidCals)
                    obj.drawCachedText(menuTextCache(c));
                end
                obj.drawCachedText(menuActiveCache);
            end
            % show info for validation point, if wanted
            if ~isempty(infoShowRects) && any(~isnan(infoShowRects(:,1)))
                for ip = 1:size(infoShowRects,1)
                    if ~isnan(infoShowRects(ip,1)) && ~qStickyShowPointInfo(ip) && ismember(ip,find(Titta.ui.inRect([mx my],calValRects.')))
                        infoShowRects(ip,:) = OffsetRect(infoBoxRects(ip,:),mx,my);
                        % make sure does not go offscreen
                        if infoShowRects(ip,3)>obj.scrInfo.resolution{end}(1)
                            infoShowRects(ip,:) = OffsetRect(infoShowRects(ip,:),obj.scrInfo.resolution{end}(1)-infoShowRects(ip,3),0);
                        end
                        if infoShowRects(ip,4)>obj.scrInfo.resolution{end}(2)
                            infoShowRects(ip,:) = OffsetRect(infoShowRects(ip,:),0,obj.scrInfo.resolution{end}(2)-infoShowRects(ip,4));
                        end
                    end
                    Screen('FillRect',wpnt(end),hoverBgClr,infoShowRects(ip,:));
                    obj.drawCachedText(pointTextCache{ip},infoShowRects(ip,:));
                end
            end
            % if have operator screen, show message to wait to
            % participant (if any)
            if qHasOperatorScreen && ~qShowGaze && ~isempty(obj.settings.UI.val.waitMsg.string)
                obj.drawCachedText(waitTextCache);
            end
            % if showing gaze, draw
            if qShowGaze
                % draw fixation points on operator screen and on
                % participant screen
                if qHasOperatorScreen
                    obj.drawFixPoints(wpnt(end),fixPosO,obj.settings.UI.operator.val.onlineGaze.fixBackSize,obj.settings.UI.operator.val.onlineGaze.fixFrontSize,obj.settings.UI.operator.val.onlineGaze.fixBackColor,obj.settings.UI.operator.val.onlineGaze.fixFrontColor);
                end
                obj.drawFixPoints(wpnt(1),fixPos,obj.settings.UI.val.onlineGaze.fixBackSize,obj.settings.UI.val.onlineGaze.fixFrontSize,obj.settings.UI.val.onlineGaze.fixBackColor,obj.settings.UI.val.onlineGaze.fixFrontColor);
                % draw gaze data
                eyeData = obj.buffer.peekN('gaze');
                if ~isempty(eyeData.systemTimeStamp)
                    lE = eyeData. left.gazePoint.onDisplayArea(:,end).*obj.scrInfo.resolution{1}.';
                    rE = eyeData.right.gazePoint.onDisplayArea(:,end).*obj.scrInfo.resolution{1}.';
                    if selectedEyes(1)  && eyeData. left.gazePoint.valid(end)
                        Screen('gluDisk', wpnt(end),onlineGazeClr{1,end}, lE(1)*obj.scrInfo.sFac+obj.scrInfo.offset(1), lE(2)*obj.scrInfo.sFac+obj.scrInfo.offset(2), 10);
                        if qHasOperatorScreen && qShowGazeToAll
                            Screen('gluDisk', wpnt(1),onlineGazeClr{1,1}, lE(1), lE(2), 10);
                        end
                    end
                    if selectedEyes(2) && eyeData.right.gazePoint.valid(end)
                        Screen('gluDisk', wpnt(end),onlineGazeClr{2,end}, rE(1)*obj.scrInfo.sFac+obj.scrInfo.offset(1), rE(2)*obj.scrInfo.sFac+obj.scrInfo.offset(2), 10);
                        if qHasOperatorScreen && qShowGazeToAll
                            Screen('gluDisk', wpnt(1),onlineGazeClr{2,1}, rE(1), rE(2), 10);
                        end
                    end
                end
            end
            % drawing done, show
            Screen('Flip',wpnt(1),[]);
            if qHasOperatorScreen
                Screen('Flip',wpnt(2),[],[],2);
            end
            if qAwaitingCalChange
                % break out of draw loop
                break;
            end

            % get user response
            [mx,my,buttons,keyCode,shiftIsDown] = obj.getNewMouseKeyPress(wpnt(end));
            % update cursor look if needed
            cursor.update(mx,my);
            if any(buttons)
                % don't care which button for now. determine if clicked on either
                % of the buttons
                if qSelectMenuOpen
                    iIn = find(Titta.ui.inRect([mx my],[menuRects.' menuBackRect.']),1);   % press on button is also in rect of whole menu, so we get multiple returns here in this case. ignore all but first, which is the actual menu button pressed
                    if ~isempty(iIn) && iIn<=length(iValidCals)
                        newSelection        = iValidCals(iIn);
                        qSelectedCalChanged = selection~=newSelection;
                        qToggleSelectMenu   = true;
                        break;
                    else
                        qToggleSelectMenu   = true;
                        break;
                    end
                end
                if ~qSelectMenuOpen || qToggleSelectMenu     % if menu not open or menu closing because pressed outside the menu, check if pressed any of these menu buttons
                    qIn = Titta.ui.inRect([mx my],butRects.');
                    if any(qIn)
                        if qIn(1)
                            status = -1;
                            qDoneCalibSelection = true;
                        elseif qIn(2)
                            status = -2;
                            qDoneCalibSelection = true;
                        elseif qIn(3)
                            status = 1;
                            qDoneCalibSelection = true;
                        elseif qIn(4)
                            qToggleSelectMenu   = true;
                        elseif qIn(5)
                            status = -3;
                            qDoneCalibSelection = true;
                        elseif qIn(6)
                            qToggleGaze         = true;
                            qShowGazeToAll      = shiftIsDown;
                        elseif qIn(7)
                            qUpdateCalDisplay   = true;
                            qShowInTrackerSpace = ~qShowInTrackerSpace;
                        elseif qIn(8)
                            qUpdateCalDisplay   = true;
                            qShowCal            = ~qShowCal;
                        elseif qIn(9)
                            qShowPlotOverlay    = true;
                        end
                        qStickyShowPointInfo(:) = false;
                        break;
                    end
                end
            elseif any(keyCode)
                keys = KbName(keyCode);

                % these key combinations should always be
                % available, and override anything the user has set
                if any(strcmpi(keys,'escape')) && shiftIsDown
                    status = -5;
                    qDoneCalibSelection = true;
                    break;
                elseif any(strcmpi(keys,'s')) && shiftIsDown
                    % skip calibration
                    status = 2;
                    qDoneCalibSelection = true;
                    break;
                elseif any(strcmpi(keys,'d')) && shiftIsDown
                    % take screenshot
                    takeScreenshot(wpnt(1));
                    qStickyShowPointInfo(:) = false;
                elseif any(strcmpi(keys,'o')) && shiftIsDown && qHasOperatorScreen
                    % take screenshot of operator screen
                    takeScreenshot(wpnt(2));
                    qStickyShowPointInfo(:) = false;
                end

                % user-defined accelerators
                if qSelectMenuOpen
                    if any(strcmpi(keys,'escape')) || any(strcmpi(keys,obj.settings.UI.button.val.selcal.accelerator))
                        qToggleSelectMenu = true;
                        break;
                    elseif ismember(keys(1),{'1','2','3','4','5','6','7','8','9'})  % key 1 is '1!', for instance, so check if 1 is contained instead if strcmp
                        requested           = str2double(keys(1));
                        if requested<=length(iValidCals)
                            newSelection        = iValidCals(requested);
                            qSelectedCalChanged = selection~=newSelection;
                            qToggleSelectMenu   = true;
                        end
                        break;
                    elseif any(ismember(lower(keys),{'kp_enter','return','enter'})) % lowercase versions of possible return key names (also include numpad's enter)
                        newSelection        = iValidCals(currentMenuSel);
                        qSelectedCalChanged = selection~=newSelection;
                        qToggleSelectMenu   = true;
                        break;
                    else
                        if ~iscell(keys), keys = {keys}; end
                        if any(cellfun(@(x) ~isempty(strfind(lower(x(1:min(2,end))),'up')),keys))
                            % up arrow key (test so round-about
                            % because KbName could return both 'up'
                            % and 'UpArrow', depending on platform
                            % and mode)
                            if currentMenuSel>1
                                currentMenuSel   = currentMenuSel-1;
                                qChangeMenuArrow = true;
                                break;
                            end
                        elseif any(cellfun(@(x) ~isempty(strfind(lower(x(1:min(4,end))),'down')),keys))
                            % down key
                            if currentMenuSel<length(iValidCals)
                                currentMenuSel   = currentMenuSel+1;
                                qChangeMenuArrow = true;
                                break;
                            end
                        end
                    end
                else
                    if any(strcmpi(keys,obj.settings.UI.button.val.continue.accelerator)) && ~shiftIsDown
                        status = 1;
                        qDoneCalibSelection = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.recal.accelerator)) && ~shiftIsDown
                        status = -1;
                        qDoneCalibSelection = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.reval.accelerator)) && ~shiftIsDown
                        status = -2;
                        qDoneCalibSelection = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.setup.accelerator)) && ~shiftIsDown
                        status = -3;
                        qDoneCalibSelection = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.selcal.accelerator)) && ~shiftIsDown && qHasMultipleValidCals
                        qToggleSelectMenu   = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.toggGaze.accelerator))
                        qToggleGaze         = true;
                        qShowGazeToAll      = shiftIsDown;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.toggSpace.accelerator)) && ~shiftIsDown
                        qUpdateCalDisplay   = true;
                        qShowInTrackerSpace = ~qShowInTrackerSpace;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.toggCal.accelerator)) && ~shiftIsDown && qHasCal
                        qUpdateCalDisplay   = true;
                        qShowCal            = ~qShowCal;
                        qStickyShowPointInfo(:) = false;
                        break;
                    elseif any(strcmpi(keys,obj.settings.UI.button.val.toggPlot.accelerator)) && ~shiftIsDown && qHasValData
                        qShowPlotOverlay    = true;
                        qStickyShowPointInfo(:) = false;
                        break;
                    end
                end
            end
            % check if hovering over point for which we have info
            if ~isempty(calValRects)
                iIn = find(Titta.ui.inRect([mx my],calValRects.'));
                if ~isempty(iIn) && ~qSelectMenuOpen
                    % see if new point
                    if isnan(infoShowRects(iIn,1))
                        openInfoForPoint = iIn;
                        break;
                    end
                    if any(buttons)
                        qStickyShowPointInfo(iIn) = true;
                    end
                else
                    if any(buttons)
                        qStickyShowPointInfo(:) = false;
                    end
                    q = ~isnan(infoShowRects(:,1)) & ~qStickyShowPointInfo;
                    if any(q)
                        % stop showing info
                        infoShowRects(q,:) = nan;
                        break;
                    end
                end
            end
        end
    end
    % done, clean up
    cursor.reset();
    cal{selection}.valReviewStatus = status;
    if qShowGaze
        % if showing gaze, switch off gaze data stream
        obj.buffer.stop('gaze');
        obj.buffer.clearTimeRange('gaze',gazeStartT);
    end
    HideCursor;
end

function layoutButtons(but,res)
    % 1. below screen
    butRectsBase= cat(1,but([but(1:4).visible]).rect);
    if ~isempty(butRectsBase)
        buttonOff   = res(1)*0.04;
        yposBase    = res(2)-8;
        buttonWidths= butRectsBase(:,3)-butRectsBase(:,1);
        totWidth    = sum(buttonWidths)+(length(buttonWidths)-1)*buttonOff;
        xpos        = [zeros(size(buttonWidths)).'; buttonWidths.']+[0 ones(1,length(buttonWidths)-1); zeros(1,length(buttonWidths))]*buttonOff;
        xpos        = cumsum(xpos(:))-totWidth/2+res(1)/2;
        butRects(:,[1 3]) = [xpos(1:2:end) xpos(2:2:end)];
        butRects(:,2)     = yposBase-butRectsBase(:,4)+butRectsBase(:,2);
        butRects(:,4)     = yposBase;
        idx = find((1:length(but))<=4&[but.visible]);
        for b=1:length(idx)
            but(idx(b)).rect = butRects(b,:);
        end
    end

    % 2. left side
    prevPos = nan;
    for b=7:9
        if but(b).visible
            % position it
            if isnan(prevPos)
                prevPos = OffsetRect(but(b).rect,-but(b).rect(1)+5,-but(b).rect(2)+5);
            else
                yPos    = prevPos(4)-but(b).rect(2)+15;
                prevPos = OffsetRect(but(b).rect,-but(b).rect(1)+5,yPos);
            end
            but(b).rect = prevPos;
        end
    end

    % 3. atop screen
    but5LPos = max([but(7).rect(3)-but(7).rect(1),but(8).rect(3)-but(8).rect(1),but(9).rect(3)-but(9).rect(1)])+30;
    if but(5).visible
        but(5).rect     = OffsetRect(but(5).rect,-but(5).rect(1)+but5LPos,-but(5).rect(2)+5);
    end
    but5RPos = but(5).rect(3)-but(5).rect(1)+but5LPos;
    but6LPos = min(res(1)-[but5RPos, but(6).rect(3)-but(6).rect(1)+30]);
    if but(6).visible
        but(6).rect     = OffsetRect(but(6).rect,-but(6).rect(1)+but6LPos,-but(6).rect(2)+5);
    end
end

function [idx,hasData,eyes] = validationInfo(attempt)
[idx,val] = Titta.latestValidation(attempt);
hasData = isfield(val,'pointPos') && isfield(val,'dataLoss') && any(val.dataLoss<100);
eyes = Titta.eyeMask(attempt.eye);
if isfield(val,'validatedEyes'), eyes = val.validatedEyes; end
end
