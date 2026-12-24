function out = doAdvancedCalib(obj,wpnt,out,currentSelection,controller)
    % init key, mouse state
    [~,~,obj.keyState]      = KbCheck();
    [~,~,obj.mouseState]    = GetMouse();

    % get eye tracker capabilities
    qHasEyeIm               = obj.buffer.hasStream('eyeImage');
    qCanDoMonocularCalib    = obj.hasCap('CanDoMonocularCalibration');
    qHasAutoCal             = ~isempty(controller) && controller.canControl('calibration');
    qHasAutoVal             = ~isempty(controller) && controller.canControl('validation');
    qHasAuto                = qHasAutoCal || qHasAutoVal;

    startT                  = obj.sendMessage('START ADVANCED CALIBRATION ROUTINE');
    obj.buffer.start('gaze');
    obj.buffer.start('positioning');
    if obj.settings.advcal.doRecordEyeImages && qHasEyeIm
        obj.buffer.start('eyeImage');
    end
    if obj.settings.advcal.doRecordExtSignal && obj.buffer.hasStream('externalSignal')
        obj.buffer.start('externalSignal');
    end
    obj.buffer.start('timeSync');

    % setup live data visualization
    nDataPointLiveView  = ceil(obj.settings.UI.advcal.gazeHistoryDuration*obj.settings.freq);

    % setup head position visualization
    ovalVSz     = .15;
    facO        = obj.settings.UI.advcal.headScale;
    refSzP      = ovalVSz*obj.scrInfo.resolution{1}(2);
    refSzO      = ovalVSz*obj.scrInfo.resolution{2}(2)*facO;
    [headP,refPosP] = setupHead(obj,wpnt(1),'advcal',refSzP,obj.scrInfo.resolution{1}, 1  ,true);
    [headO,refPosO] = setupHead(obj,wpnt(2),'advcal',refSzO,obj.scrInfo.resolution{2},facO,false);
    % setup head position screen (centered, can be dragged to move)
    if isempty(obj.settings.UI.advcal.headPos)
        headORect       = CenterRectOnPoint([0 0 obj.scrInfo.resolution{2}*facO],obj.scrInfo.center{end}(1),obj.scrInfo.center{end}(2));
    else
        headORect       = CenterRectOnPoint([0 0 obj.scrInfo.resolution{2}*facO],obj.settings.UI.advcal.headPos(1)*obj.scrInfo.resolution{2}(1),obj.settings.UI.advcal.headPos(2)*obj.scrInfo.resolution{2}(2));
    end
    headO.allPosOff = headORect(1:2);
    refPosO         = refPosO+headORect(1:2);

    % setup text for buttons
    Screen('TextFont',  wpnt(end), obj.settings.UI.button.advcal.text.font, obj.settings.UI.button.advcal.text.style);
    Screen('TextSize',  wpnt(end), obj.settings.UI.button.advcal.text.size);

    % set up buttons
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,wpnt(end)));
    but(1)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.changeEye, qCanDoMonocularCalib  , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(2)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggEyeIm,       qHasEyeIm       , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(3)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.calval   ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(4)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.continue ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(5)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.snapshot ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(6)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggAuto ,       qHasAuto        , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(7)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggHead ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(8)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggGaze ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(9)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggPlot ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(10) = Titta.ui.PTBButton(obj.settings.UI.button.advcal.calibrate,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    but(11) = Titta.ui.PTBButton(obj.settings.UI.button.advcal.discard  ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);

    % position them
    buttonOff   = [obj.scrInfo.resolution{end}(1)*0.04 obj.scrInfo.resolution{end}(2)*0.012];
    % 1. below screen
    butRectsBase= cat(1,but([but(1:6).visible]).rect);
    if ~isempty(butRectsBase)
        yposBase    = obj.scrInfo.resolution{end}(2)-8;
        buttonWidths= butRectsBase(:,3)-butRectsBase(:,1);
        totWidth    = sum(buttonWidths)+(length(buttonWidths)-1)*buttonOff(1);
        xpos        = [zeros(size(buttonWidths)).'; buttonWidths.']+[0 ones(1,length(buttonWidths)-1); zeros(1,length(buttonWidths))]*buttonOff(1);
        xpos        = cumsum(xpos(:))-totWidth/2+obj.scrInfo.resolution{end}(1)/2;
        butRects(:,[1 3]) = [xpos(1:2:end) xpos(2:2:end)];
        butRects(:,2)     = yposBase-butRectsBase(:,4)+butRectsBase(:,2);
        butRects(:,4)     = yposBase;
        idx = find((1:length(but))<=6&[but.visible]);
        for b=1:length(idx)
            but(idx(b)).rect = butRects(b,:);
        end
    end

    % 2. left side
    prevPos = nan;
    for b=10:11
        if but(b).visible
            % position it
            if isnan(prevPos)
                prevPos = OffsetRect(but(b).rect,-but(b).rect(1)+5,-but(b).rect(2)+5);
            else
                yPos    = prevPos(4)-but(b).rect(2)+buttonOff(2);
                prevPos = OffsetRect(but(b).rect,-but(b).rect(1)+5,yPos);
            end
            but(b).rect = prevPos;
        end
    end

    % 3. atop screen
    % first get estimate of size of text in the middle for
    % validation display
    Screen('TextFont', wpnt(end), obj.settings.UI.advcal.avg.text.font, obj.settings.UI.advcal.avg.text.style);
    Screen('TextSize', wpnt(end), obj.settings.UI.advcal.avg.text.size);
    valHeader=getAverageDataQualityText('','','');
    [~,txtbounds] = obj.getTextCache(wpnt(end),valHeader);
    valWidth = RectWidth(txtbounds);
    valLeftEdge = (obj.scrInfo.resolution{end}(1)-valWidth)/2;
    maxButWidth = max(but(10).rect(3)-but(10).rect(1),but(11).rect(3)-but(11).rect(1));
    but7Mid = (valLeftEdge+maxButWidth)/2;
    but8Mid = obj.scrInfo.resolution{end}(1)-but7Mid;

    if but(7).visible
        but7Width = but(7).rect(3)-but(7).rect(1);
        but(7).rect     = OffsetRect(but(7).rect,-but(7).rect(1)+but7Mid-but7Width/2,-but(7).rect(2)+5);
    end
    if but(8).visible
        but8Width = but(8).rect(3)-but(8).rect(1);
        but(8).rect     = OffsetRect(but(8).rect,-but(8).rect(1)+but8Mid-but8Width/2,-but(8).rect(2)+5);
    end
    % position button 9 right of 8, moving 8 inwards if needed to
    % fit on screen
    butWidth  = but(9).rect(3)-but(9).rect(1);
    rightEdge = but(8).rect(3)+buttonOff(1)+butWidth;
    if rightEdge>obj.scrInfo.resolution{end}(1)
        moveLeft = rightEdge-obj.scrInfo.resolution{end}(1);
        but(8).rect = OffsetRect(but(8).rect,-moveLeft,0);
    end
    but(9).rect = OffsetRect(but(9).rect,-but(9).rect(1)+but(8).rect(3)+buttonOff(1),-but(9).rect(2)+5);


    % get all butRects, needed below in script
    allButRects = cat(1,but.rect).';

    % check shiftable button accelerators do not conflict with
    % built in ones
    assert(~ismember(obj.settings.UI.button.advcal.toggHead .accelerator,{'escape','s','d','o'}), 'settings.UI.button.advcal.toggHead.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')
    assert(~ismember(obj.settings.UI.button.advcal.toggGaze .accelerator,{'escape','s','d','o'}), 'settings.UI.button.advcal.toggGaze.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')
    assert(~ismember(obj.settings.UI.button.advcal.calibrate.accelerator,{'escape','s','d','o'}),'settings.UI.button.advcal.calibrate.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')

    % setup menu, if any
    menuMargin      = 10;
    menuPad         = 3;
    menuElemHeight  = 45;
    if qCanDoMonocularCalib
        nElem               = 3;
        totHeight           = nElem*(menuElemHeight+menuPad)-menuPad;
        width               = 300;
        % menu background
        eyeMenuBackRect     = [-.5*width+obj.scrInfo.center{end}(1)-menuMargin -.5*totHeight+obj.scrInfo.center{end}(2)-menuMargin .5*width+obj.scrInfo.center{end}(1)+menuMargin .5*totHeight+obj.scrInfo.center{end}(2)+menuMargin];
        % menuRects
        eyeMenuRects        = repmat([-.5*width+obj.scrInfo.center{end}(1) -menuElemHeight/2+obj.scrInfo.center{end}(2) .5*width+obj.scrInfo.center{end}(1) menuElemHeight/2+obj.scrInfo.center{end}(2)],nElem,1);
        eyeMenuRects        = eyeMenuRects+bsxfun(@times,[menuElemHeight*([0:nElem-1]+.5)+[0:nElem-1]*menuPad-totHeight/2].',[0 1 0 1]); %#ok<NBRAK>
        % text in each rect
        Screen('TextFont', wpnt(end), obj.settings.UI.advcal.menu.text.font, obj.settings.UI.advcal.menu.text.style);
        Screen('TextSize', wpnt(end), obj.settings.UI.advcal.menu.text.size);
        eyeMenuTextCache(1) = obj.getTextCache(wpnt(end), '(1) both eyes',eyeMenuRects(1,:),'baseColor',obj.settings.UI.advcal.menu.text.color);
        eyeMenuTextCache(2) = obj.getTextCache(wpnt(end), '(2) left eye' ,eyeMenuRects(2,:),'baseColor',obj.settings.UI.advcal.menu.text.color);
        eyeMenuTextCache(3) = obj.getTextCache(wpnt(end),'(3) right eye' ,eyeMenuRects(3,:),'baseColor',obj.settings.UI.advcal.menu.text.color);

        % get current state
        currentEyeMenuItem  = find(ismember({'both','left','right'},obj.calibrationEye));
    end

    % prep fixation targets
    cPoints             = obj.settings.advcal.cal.pointPos;
    vPoints             = obj.settings.advcal.val.pointPos;
    % for each point: [x_norm y_norm x_pix y_pix ID_number prev_status status];
    % cal status: 0: not collected; -1: failed; 1: collected;
    % 2: displaying; 3: collecting; 4: enqueued; 5: discarding
    cPointsP            = [cPoints bsxfun(@times,cPoints,obj.scrInfo.resolution{1}) [1:size(cPoints,1)].' zeros(size(cPoints,1),2)]; %#ok<NBRAK>
    % val status: 0: not collected; 1: collected; 2: displaying;
    % 3: collecting; 3: enqueued
    vPointsP            = [vPoints bsxfun(@times,vPoints,obj.scrInfo.resolution{1}) [1:size(vPoints,1)].' zeros(size(vPoints,1),2)]; %#ok<NBRAK>
    cPointsO            = bsxfun(@plus,cPointsP(:,3:4)*obj.scrInfo.sFac,obj.scrInfo.offset);
    vPointsO            = bsxfun(@plus,vPointsP(:,3:4)*obj.scrInfo.sFac,obj.scrInfo.offset);
    % make text caches for numbering points
    off = obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.7/2*[1 1]*sqrt(2)/2;
    Screen('TextFont', wpnt(end), obj.settings.UI.advcal.fixPoint.text.font, obj.settings.UI.advcal.fixPoint.text.style);
    Screen('TextSize', wpnt(end), max(round(obj.settings.UI.advcal.fixPoint.text.size*obj.scrInfo.sFac),4));
    for p=size(cPointsO,1):-1:1
        r = [cPointsO(p,:) cPointsO(p,:)]+[off off];
        cPointTextCache(p) = obj.getTextCache(wpnt(end), num2str(p),r,'baseColor',obj.settings.UI.advcal.fixPoint.text.color,'xalign','left','yalign','top');
    end
    for p=size(vPointsO,1):-1:1
        r = [vPointsO(p,:) vPointsO(p,:)]+[off off];
        vPointTextCache(p) = obj.getTextCache(wpnt(end), num2str(p),r,'baseColor',obj.settings.UI.advcal.fixPoint.text.color,'xalign','left','yalign','top');
    end

    % prep point drawer and data collection logic
    if isa(obj.settings.advcal.drawFunction,'function_handle')
        drawFunction    = obj.settings.advcal.drawFunction;
    else
        drawFunction    = @(wpnt,a,b,pos,c,d) obj.drawFixationPointDefault(wpnt,a,b,pos,c,d,true,true);
    end

    % prep colors
    bgClrP              = obj.getColorForWindow(obj.settings.advcal.bgColor,wpnt(1));
    bgClrO              = obj.getColorForWindow(obj.settings.UI.advcal.bgColor,wpnt(2));
    eyeClrs             = cellfun(@(x) obj.getColorForWindow(x,wpnt(end)),obj.settings.UI.advcal.eyeColors,'uni',false);
    menuBgClr           = obj.getColorForWindow(obj.settings.UI.advcal.menu.bgColor,wpnt(end));
    menuItemClr         = obj.getColorForWindow(obj.settings.UI.advcal.menu.itemColor      ,wpnt(end));
    menuItemClrActive   = obj.getColorForWindow(obj.settings.UI.advcal.menu.itemColorActive,wpnt(end));
    hoverBgClr          = obj.getColorForWindow(obj.settings.UI.advcal.hover.bgColor,wpnt(end));
    refClrP             = obj.getColorForWindow(obj.settings.UI.advcal.participant.refCircleClr,wpnt(1));
    refClrO             = obj.getColorForWindow(obj.settings.UI.advcal.refCircleClr,wpnt(2));
    headBgClrO          = obj.getColorForWindow(obj.settings.UI.advcal.hover.bgColor,wpnt(2));
    for w=length(wpnt):-1:1
        onlineGazeClr(:,w) = cellfun(@(x) obj.getColorForWindow(x,wpnt(w)),obj.settings.UI.advcal.onlineGaze.eyeColors,'uni',false);
    end


    % outer loop, in which less frequent actions are done
    % 1. head display
    qShowHead               = obj.settings.UI.advcal.showHead;
    qShowHeadToAll          = obj.settings.UI.advcal.participant.showHead;
    circVerts               = genCircle(200);
    qDraggingHead           = false;
    dragPos                 = [];
    headResizingGrip        = nan;  % denotes which corner/edge is being dragged for resize action, nan if none currently active
    headOriRect             = [];
    % 2. calibration/validation state
    qToggleStage            = true;
    if ~all(isnan(currentSelection))
        % have a previous loaded calibration, start in validation
        % mode
        stage                   = 'cal';    % will be set to 'val' below because qToggleStage is true
        kCal                    = currentSelection(1);
        awaitingCalChangeType   = 'load';
        calLoadSource           = 'previousCal';
    else
        stage                   = 'val';    % will be set to 'cal' below because qToggleStage is true
        kCal                    = 0;
        awaitingCalChangeType   = '';       % 'compute' or 'load'
        calLoadSource           = '';
    end
    % 3. selection menus
    qToggleSelectEyeMenu    = false;
    qSelectEyeMenuOpen      = false;
    qToggleSelectSnapMenu   = false;
    qSelectSnapMenuOpen     = false;
    qChangeMenuArrow        = false;
    currentMenuRects        = [];
    currentMenuSel          = 0;
    % 4. eye selection
    qSelectedEyeChanged     = false;
    extraInp                = {};
    if ~strcmp(obj.calibrationEye,'both')
        extraInp            = {obj.calibrationEye};
    end
    % 5. eye images
    qToggleEyeImage         = obj.settings.UI.advcal.showEyeImages;     % if wanted, toggles eye images on
    qShowEyeImage           = false;
    eyeImageMargin          = obj.settings.UI.advcal.eyeImageMargin;
    eyeSzs                  = zeros(2,4);
    eyePoss                 = zeros(2,4);
    eyeImageRectLocal       = zeros(4,4);
    eyeImageRect            = zeros(4,4);
    eyeCanvasPoss           = zeros(4,2);
    % 6. online gaze
    qShowGaze               = obj.settings.UI.advcal.showGaze;
    qShowGazeToAll          = false;
    % 7. point selection by mouse and info about validated points
    fixPointRectSzSel       = obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.5;
    fixPointRectSzHover     = 80*obj.scrInfo.sFac;
    openInfoForPoint        = nan;
    pointToShowInfoFor      = nan;
    qUpdatePointHover       = false;
    % 8. snapshot saving and loading
    qSaveSnapShot           = false;
    snapshots               = cell(0,3);    % each row is a snapshot, indices indicating 1: which attempt, 2: which cal, 3: cal history
    % 9. applied calibration status
    qNewCal                 = kCal==0;
    qClearState             = false;
    pointList               = [];
    discardList             = [];
    calibrationStatus       = 0+(kCal~=0);  % 0: not calibrated; -1: failed; 1: calibrated; 2: calibrating; 3: loading. initial state: 0 if new run, 1 if loaded previous
    usedCalibrationPoints   = [];
    pointStateLastCal       = [];
    qUpdateCalStatusText    = true;
    qUpdateLineDisplay      = true;
    % 10. cursor drawer state
    qUpdateCursors          = true;
    % 11. auto mode (controller)
    qAutoActive             = false;
    autoCommands            = {};
    qUpdateAutoStatusText   = false;
    qForceUpdateAutoStatusText = false;
    controllerStatusText    = '';
    autoStatusTextCache     = [];
    % 12. auto calibration mode
    qAutoCalibrate          = obj.settings.advcal.cal.autoCalibrate;
    % 13. plot toggle button
    qCanPlotVal             = false;
    qShowPlotOverlay        = false;

    % setup canvas positions if needed
    qDrawEyeValidity    = false;
    if ~isempty(obj.eyeImageCanvasSize)
        visible = [but.visible];
        if ~any(visible)
            basePos = round(obj.scrInfo.resolution{end}(2)*.95);
        else
            basePos = min(allButRects(2,[but(1:6).visible]));
        end
        eyeCanvasPoss(:,1) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)-obj.eyeImageCanvasSize(1)-eyeImageMargin/2,basePos-eyeImageMargin-obj.eyeImageCanvasSize(2)).';
        eyeCanvasPoss(:,2) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)                          +eyeImageMargin/2,basePos-eyeImageMargin-obj.eyeImageCanvasSize(2)).';
        % NB: we have a canvas only for eye trackers
        qDrawEyeValidity= true;
    end

    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    [mx,my]                 = obj.getNewMouseKeyPress(wpnt(end));

    qDoneWithAdvancedCalib  = false;
    tick                    = 0;
    tick0p                  = nan;
    out.flips               = GetSecs();    % anchor timing
    frameMsg                = '';
    whichPoint              = nan;
    qWaitForAllowAccept     = false;
    whichPointDiscard       = nan;
    cancelOrDiscardPoint    = nan;
    qToggleAuto             = false;
    qProcessDoCal           = false;
    qProcessClearCal        = false;
    qRegenSnapShotMenuListing = false;
    while ~qDoneWithAdvancedCalib
        % draw plot overlay instead of interface if wanted
        if qShowPlotOverlay
            [st,tick] = obj.drawValidationDataPlots(wpnt, out.attempt{kCal}.val{valAction}, true, controller, tick);
            qShowPlotOverlay = false;
            if ~~st
                status = st;
                break;
            end
            if qHasAuto
                qForceUpdateAutoStatusText = true;  % may have missed an update
            end
        end

        % start new calibration, if wanted (e.g. eye changed, last
        % calibration point discarded). New cal also started when a
        % snapshot is loaded, but this is done elsewhere
        if qNewCal
            if ~kCal
                kCal = 1;
            else
                kCal = length(out.attempt)+1;
            end
            out.attempt{kCal}           = newCalRecord('advancedAttempt');
            out.attempt{kCal}.timestamp = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
            out.attempt{kCal}.device    = obj.settings.tracker;
            out.attempt{kCal}.eye       = obj.calibrationEye;
            calAction                   = 0;
            valAction                   = 0;
            qNewCal                     = false;
        end

        % clear point, calibration statuses, etc
        if qClearState
            cPointsP(:,end-[1 0])       = 0;
            vPointsP(:,end-[1 0])       = 0;
            pointsP (:,end-[1 0])       = 0; %#ok<AGROW>
            calibrationStatus           = 0;
            usedCalibrationPoints       = [];
            qUpdateLineDisplay          = true;
            qUpdateCalStatusText        = true;
            qClearState                 = false;
        end

        % toggle stage
        if qToggleStage
            if (isempty(awaitingCalChangeType) || strcmp(calLoadSource,'previousCal')) && isempty(discardList) && isempty(pointList) && isnan(whichPoint) && isnan(whichPointDiscard)
                switch stage
                    case 'val'  % currently 'val', becomes 'cal'
                        % copy over status of val points to storage
                        if exist('pointsP','var')
                            vPointsP(:,end-[1 0]) = pointsP(:,end-[1 0]);
                        end
                        % change to cal
                        stage           = 'cal';
                        pointsP         = cPointsP;
                        pointsO         = cPointsO;
                        pointTextCache  = cPointTextCache;
                        obj.sendMessage(sprintf('ENTER CALIBRATION MODE (%s), calibration no. %d',getEyeLbl(obj.calibrationEye),kCal));
                        % if auto mode is on, check if it should stay
                        % on
                        if qAutoActive && ~qHasAutoCal
                            qAutoActive = false;
                            if isa(obj.settings.advcal.val.pointNotifyFunction,'function_handle') && obj.settings.advcal.val.useExtendedNotify
                                obj.settings.advcal.val.pointNotifyFunction(obj,[],[],[],stage,'val_deactivate',[]);
                            end
                        end
                        % if wanted, notify user callback of mode
                        % change
                        if isa(obj.settings.advcal.val.pointNotifyFunction,'function_handle') && obj.settings.advcal.val.useExtendedNotify
                            obj.settings.advcal.val.pointNotifyFunction(obj,[],[],[],stage,'cal_enter',[]);
                        end
                        qForceUpdateAutoStatusText = true;
                        % hide/show auto mode button if necessary
                        but(6).visible = obj.settings.UI.button.advcal.toggAuto.visible && qHasAutoCal;
                        % make calibration and discard buttons visible, if wanted
                        but(10).visible = obj.settings.UI.button.advcal.calibrate.visible;
                        but(11).visible = obj.settings.UI.button.advcal.discard.visible;
                    case 'cal'  % currently 'cal', becomes 'val'
                        % copy over status of cal points to storage
                        if exist('pointsP','var')
                            cPointsP(:,end-[1 0]) = pointsP(:,end-[1 0]);
                        end
                        % change to val
                        stage           = 'val';
                        pointsP         = vPointsP;
                        pointsO         = vPointsO;
                        pointTextCache  = vPointTextCache;
                        obj.sendMessage(sprintf('ENTER VALIDATION MODE (%s), calibration no. %d',getEyeLbl(obj.calibrationEye),kCal));
                        % if auto mode is on, check if it should stay
                        % on
                        if qAutoActive && ~qHasAutoVal
                            qAutoActive = false;
                            if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                                obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'cal_deactivate',[]);
                            end
                        end
                        % if wanted, notify user callback of mode
                        % change
                        if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                            obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'val_enter',[]);
                        end
                        qForceUpdateAutoStatusText = true;
                        % hide/show auto mode button if necessary
                        but(6).visible = obj.settings.UI.button.advcal.toggAuto.visible && qHasAutoVal;
                        % no calibration and discard buttons when
                        % validating. Make sure they're hidden
                        but(10).visible = false;
                        but(11).visible = false;
                end
                % get point rects on operator screen
                calValRectsSel  = zeros(4,size(pointsO,1));
                calValRectsHover= zeros(4,size(pointsO,1));
                for p=1:size(pointsO,1)
                    calValRectsSel(:,p)     = CenterRectOnPointd([0 0 fixPointRectSzSel   fixPointRectSzSel  ],pointsO(p,1),pointsO(p,2));
                    calValRectsHover(:,p)   = CenterRectOnPointd([0 0 fixPointRectSzHover fixPointRectSzHover],pointsO(p,1),pointsO(p,2));
                end
                qUpdateCursors      = true;
                qUpdateLineDisplay  = true;
                qUpdatePointHover   = true;
                qUpdateCalStatusText= true;
            end
            qToggleStage        = false;
        end

        % setup menu, if any
        if qToggleSelectSnapMenu
            qSelectSnapMenuOpen = ~qSelectSnapMenuOpen;
            if qSelectSnapMenuOpen
                qRegenSnapShotMenuListing = true;
            end
            qToggleSelectSnapMenu   = false;
            qUpdateCursors          = true;
        elseif qToggleSelectEyeMenu
            qSelectEyeMenuOpen  = ~qSelectEyeMenuOpen;
            if qSelectEyeMenuOpen
                currentMenuBackRect = eyeMenuBackRect;
                currentMenuRects    = eyeMenuRects;
                currentMenuTextCache= eyeMenuTextCache;
                currentMenuSel      = currentEyeMenuItem;
                menuActiveItem      = currentEyeMenuItem==[1:3]; %#ok<NBRAK>
                qChangeMenuArrow    = true;
            end
            qToggleSelectEyeMenu= false;
            qUpdateCursors      = true;
        end

        if qSaveSnapShot
            % find last successful cal, thats the one that is
            % active
            toSave                      = [kCal getLastAdvancedCal(out.attempt{kCal})];
            % check if this snapshot already exists
            if isempty(snapshots) || ~any(all([cat(1,snapshots{:,1})==toSave(1) cat(1,snapshots{:,2})==toSave(2)],2))
                % collect cal actions that contributed to current
                % state
                cals = collectCalsForSave(out,toSave,cPointsP);
                snapshots = [snapshots; num2cell(toSave) {cals}]; %#ok<AGROW>
            end
            qRegenSnapShotMenuListing   = true;
            qSaveSnapShot               = false;
        end

        if qRegenSnapShotMenuListing
            % this menu's length may change, have to generate
            % each time it opens
            nElem           = size(snapshots,1)+1;  % always have the "add snapshot" button at the end
            totHeight       = nElem*(menuElemHeight+menuPad)-menuPad;
            width           = 900;
            % menu background
            snapMenuBackRect= [-.5*width+obj.scrInfo.center{end}(1)-menuMargin -.5*totHeight+obj.scrInfo.center{end}(2)-menuMargin .5*width+obj.scrInfo.center{end}(1)+menuMargin .5*totHeight+obj.scrInfo.center{end}(2)+menuMargin];
            % menuRects
            snapMenuRects   = repmat([-.5*width+obj.scrInfo.center{end}(1) -menuElemHeight/2+obj.scrInfo.center{end}(2) .5*width+obj.scrInfo.center{end}(1) menuElemHeight/2+obj.scrInfo.center{end}(2)],nElem,1);
            snapMenuRects   = snapMenuRects+bsxfun(@times,[menuElemHeight*([0:nElem-1]+.5)+[0:nElem-1]*menuPad-totHeight/2].',[0 1 0 1]); %#ok<NBRAK>
            % text in each rect
            Screen('TextFont', wpnt(end), obj.settings.UI.advcal.menu.text.font, obj.settings.UI.advcal.menu.text.style);
            Screen('TextSize', wpnt(end), obj.settings.UI.advcal.menu.text.size);
            currentSnapMenuItem = nan;
            for c=nElem:-1:1
                if c==nElem
                    str = '(+): add snapshot';
                else
                    whichAttempt    = snapshots{c,1};
                    whichCal        = snapshots{c,2};
                    currCal         = getLastAdvancedCal(out.attempt{kCal});
                    if whichAttempt==kCal && whichCal==currCal
                        % currently active calibration is equal to
                        % this snapshot, mark for highlight
                        currentSnapMenuItem = c;
                    end

                    % denote which eye
                    eyeStr = '';
                    snapshotEyes = [];
                    if whichCal>0
                        snapshotEyes = Titta.snapshotEyes(snapshots{c,3}{end});
                    end
                    if isempty(snapshotEyes), snapshotEyes = Titta.eyeMask(out.attempt{whichAttempt}.eye); end
                    if snapshotEyes(1)
                        eyeStr = sprintf('<color=%s>L<color>',clr2hex(obj.settings.UI.advcal.menu.text.eyeColors{1}));
                    end
                    if snapshotEyes(2)
                        if all(snapshotEyes)
                            eyeStr = [eyeStr '+']; %#ok<AGROW>
                        end
                        eyeStr = [eyeStr sprintf('<color=%s>R<color>',clr2hex(obj.settings.UI.advcal.menu.text.eyeColors{2}))]; %#ok<AGROW>
                    end

                    % get which calibration points used for cal
                    if whichCal>0
                        whichCalPoints  = sort(getWhichCalibrationPoints(cPointsP(:,1:2),snapshots{c,3}{end}.computeResult.points));
                        calStr          = sprintf('%d ',whichCalPoints);
                    else
                        calStr          = '';
                    end

                    % find the active/last valid validation for this
                    % calibration, if any
                    valStr = 'no validation available';
                    if hasValue(out.attempt{whichAttempt},'val')
                        idx = nan;
                        for p=length(out.attempt{whichAttempt}.val):-1:1
                            if ~isnan(out.attempt{whichAttempt}.val{p}.point(1)) && out.attempt{whichAttempt}.val{p}.whichCal==whichCal && ~out.attempt{whichAttempt}.val{p}.wasCancelled && ~out.attempt{whichAttempt}.val{p}.wasDiscarded
                                idx = p;
                                break;
                            end
                        end
                        if ~isnan(idx)
                            myVal = out.attempt{whichAttempt}.val{idx}.allPoints;
                            valStr = getValidationMenuText(out.attempt{whichAttempt}.eye, obj.settings.UI.advcal.menu.text.eyeColors, myVal);
                        end
                    end
                    str = sprintf('(%d): %s, cal points: [%s], %s',c,eyeStr,calStr(1:end-1),valStr);
                end
                snapMenuTextCache(c) = obj.getTextCache(wpnt(end),str,snapMenuRects(c,:),'baseColor',obj.settings.UI.advcal.menu.text.color);
            end

            currentMenuBackRect         = snapMenuBackRect;
            currentMenuRects            = snapMenuRects;
            currentMenuTextCache        = snapMenuTextCache;
            currentMenuSel              = currentSnapMenuItem;
            menuActiveItem              = currentSnapMenuItem==[1:size(snapshots,1)+1]; %#ok<NBRAK>
            if isnan(currentMenuSel)
                currentMenuSel          = size(snapshots,1)+1;
            end
            qChangeMenuArrow            = true;
            qRegenSnapShotMenuListing   = false;
            qUpdateCursors              = true;
        end

        % toggle eye images on or off if requested
        if qHasEyeIm && qToggleEyeImage
            if qShowEyeImage && ~obj.settings.advcal.doRecordEyeImages
                % switch off
                obj.buffer.stop('eyeImage');
                obj.buffer.clearTimeRange('eyeImage',eyeStartTime);  % default third argument, clearing from startT until now
            elseif ~obj.settings.advcal.doRecordEyeImages
                % switch on
                eyeStartTime = obj.buffer.systemTimestamp;
                obj.buffer.start('eyeImage');
            end
            qShowEyeImage   = ~qShowEyeImage;
            qToggleEyeImage = false;
        end

        % update calibration mode
        if qSelectedEyeChanged
            switch currentMenuSel
                case 1
                    mode = 'both';
                case 2
                    mode = 'left';
                case 3
                    mode = 'right';
            end
            obj.changeAndCheckCalibEyeMode(mode);
            obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(obj.calibrationEye)));
            % exit and reenter calibration mode, if needed
            if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                obj.doEnterCalibrationMode();
            end
            extraInp = {};
            if ~strcmp(obj.calibrationEye,'both')
                extraInp        = {obj.calibrationEye};
            end
            % update states of this screen
            currentEyeMenuItem  = currentMenuSel;
            headP.crossEye      = getDisabledEyeIndex(obj.calibrationEye);
            headO.crossEye      = headP.crossEye;
            qSelectedEyeChanged = false;
            % reset cal state
            qNewCal             = true;
            qClearState         = true;
            continue;   % execute immediately, restart this update loop from top
        end

        % update line displays of calibration/validation data
        if ~isempty(awaitingCalChangeType)
            switch awaitingCalChangeType
                case 'compute'
                    if calibrationStatus==2
                        % still waiting for computation to complete
                        computeResult = obj.pollCalibration('Compute');
                        if ~isempty(computeResult)
                            % store calibration result
                            out.attempt{kCal}.cal{calAction}.computeResult = fixupTobiiCalResult(computeResult.calibrationResult,Titta.eyeMask(obj.calibrationEye));
                            if ~strncmpi(out.attempt{kCal}.cal{calAction}.computeResult.status,'Success',7) % 1:7 so e.g. SuccessLeftEye is also supported
                                % calibration unsuccessful, we bail now
                                calibrationStatus       = -1;
                                awaitingCalChangeType   = '';
                                obj.sendMessage(sprintf('CALIBRATION FAILED (%s), calibration no. %d',getEyeLbl(obj.calibrationEye),kCal));
                            else
                                % calibration successful
                                calibrationStatus       = 1;
                                % issue command to get calibration
                                % data
                                obj.calibrationClock = tic;
                                obj.buffer.calibrationGetData();
                                % denote all validation points as
                                % not collected
                                vPointsP(:,end-[1 0]) = 0;
                                % calibration output for a
                                % successful calibration may show
                                % that data for some calibration
                                % points was removed, update their
                                % state
                                usedCalibrationPoints = getWhichCalibrationPoints(pointsP(:,1:2),out.attempt{kCal}.cal{calAction}.computeResult.points);
                                qNoData   = ~ismember([1:size(pointsP,1)],usedCalibrationPoints); %#ok<NBRAK>
                                if any(qNoData)
                                    pointsP(qNoData,end-[1 0]) = 0; %#ok<AGROW>
                                    qUpdatePointHover = true;
                                end
                                pointStr = sprintf('%d ',sort(usedCalibrationPoints));
                                obj.sendMessage(sprintf('CALIBRATION SUCCEEDED (%s), calibration no. %d, points [%s]',getEyeLbl(obj.calibrationEye),kCal,pointStr(1:end-1)));
                            end
                            qUpdateLineDisplay  = true;
                            qUpdateCalStatusText= true;

                            % if wanted, notify user callback of
                            % compute and apply result
                            if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                                obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'cal_compute_and_apply',computeResult);
                            end
                        end
                    elseif calibrationStatus==1
                        % computed succesfully, waiting for
                        % calibration data retrieval
                        calData = obj.pollCalibration('GetCalibrationData');
                        if ~isempty(calData) && strcmp(calData.workItem.action,'GetCalibrationData')
                            out.attempt{kCal}.cal{calAction}.computedCal    = calData.calibrationData;
                            out.attempt{kCal}.cal{calAction}.calibratedEyes = obj.calibratedEyes;
                            awaitingCalChangeType                           = '';   % done with calibration/data acquisition sequence
                        end
                    end
                case 'load'
                    if calibrationStatus~=3
                        switch calLoadSource
                            case 'snapshot'
                            whichAttempt    = snapshots{currentMenuSel,1};
                                whichCal        = snapshots{currentMenuSel,2};
                            case 'previousCal'
                                whichAttempt    = kCal;
                                whichCal        = currentSelection(2);
                        end
                        if whichCal>0
                            if strcmp(calLoadSource,'snapshot')
                                requestCal = snapshots{currentMenuSel,3};
                                loadMenuSel = currentMenuSel;
                            else
                                requestCal = collectCalsForSave(out,currentSelection,cPointsP);
                            end
                            % Keep the selection that initiated the asynchronous load. Use it when
                            % the SDK responds, independently of the current menu selection.
                            loadAttempt = whichAttempt;
                            loadCal = whichCal;
                            if isempty(requestCal) || ~hasValue(requestCal{end},'computedCal')
                                error('Titta:CalibrationPayload','No saved calibration data to apply.')
                            end
                            priorEye = obj.calibrationEye;
                            obj.switchCalibrationEye(out.attempt{whichAttempt}.eye);
                            obj.calibrationClock = tic;
                            obj.buffer.calibrationApplyData(requestCal{end}.computedCal);
                            priorStatus = calibrationStatus;
                            calibrationStatus = 3;
                        end
                        callResult = [];
                    else
                        whichAttempt = loadAttempt;
                        whichCal = loadCal;
                        callResult = obj.pollCalibration('ApplyCalibrationData');
                        if ~isempty(callResult) && callResult.status~=0
                            obj.switchCalibrationEye(priorEye);
                            if strcmp(calLoadSource,'previousCal')
                                error('Titta:ApplyFailed','Could not restore previous calibration: %s',callResult.statusString)
                            end
                            warning('Titta:ApplyFailed','Could not load calibration: %s',callResult.statusString)
                            obj.sendMessage(sprintf('CALIBRATION LOAD FAILED: %s',callResult.statusString));
                            calibrationStatus = priorStatus;
                            awaitingCalChangeType = '';
                            calLoadSource = '';
                            qUpdateCalStatusText = true;
                            qUpdateLineDisplay = true;
                            callResult = [];
                        end
                    end
                    % Update the attempt, point lists and display together after the SDK
                    % accepts the load, so a failed load keeps the previous calibration.
                    % A snapshot without calibration data (whichCal == 0) needs no SDK response.
                    if whichCal==0 || ~isempty(callResult)
                        if whichCal>0, obj.setCalibratedEyes(Titta.snapshotEyes(requestCal{end})); end
                        kCal = length(out.attempt)+1;
                        out.attempt{kCal}           = newCalRecord('advancedAttempt');
                        out.attempt{kCal}.timestamp = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
                        out.attempt{kCal}.device    = obj.settings.tracker;
                        out.attempt{kCal}.eye       = out.attempt{whichAttempt}.eye;
                        % copy over old calibration, set state
                        % accordingly
                        % 1. calibration points
                        if whichCal>0
                            out.attempt{kCal}.cal = requestCal;
                            calAction = length(out.attempt{kCal}.cal);
                        else
                            calAction = 0;
                        end
                        % 2. validation points
                        if strcmp(calLoadSource, 'previousCal')
                            % clear old validation, if any, so that
                            % it doesn't get copied over. Do here
                            % as below we set state according to
                            % old val, and deleting after would
                            % thus be too late
                            if hasValue(out.attempt{whichAttempt},'val')
                                out.attempt{whichAttempt}.val = {};
                            end
                        end
                        if hasValue(out.attempt{whichAttempt},'val')
                            qFound  = false(1,size(vPointsP,1));
                            vals    = out.attempt{whichAttempt}.val;
                            oidx    = nan;
                            for p=length(vals):-1:1
                                idx = vals{p}.point(1);
                                if ~isnan(idx) && ~qFound(idx) && vals{p}.whichCal==whichCal && ~vals{p}.wasCancelled && ~vals{p}.wasDiscarded
                                    % we don't yet have validation data for
                                    % this point, and it is for the current
                                    % calibration -> copy it over
                                    qFound(idx) = true;
                                    if isnan(oidx)
                                        oidx = size(vals{p}.allPoints.pointPos,1);
                                        qKeepAll = true;
                                    end
                                    % copy over all fields
                                    out.attempt{kCal}.val{oidx} = vals{p};
                                    out.attempt{kCal}.val{oidx}.whichCal = calAction;
                                    if ~qKeepAll
                                        out.attempt{kCal}.val{oidx}.allPoints = [];
                                    end
                                    oidx = oidx-1;
                                    qKeepAll = false;
                                end
                            end
                        end
                        if hasValue(out.attempt{kCal},'val')
                            valAction = length(out.attempt{kCal}.val);
                        else
                            valAction = 0;
                        end
                        % 3. extra info
                        out.attempt{kCal}.loadedFrom.source         = calLoadSource;
                        out.attempt{kCal}.loadedFrom.whichAttempt   = whichAttempt;
                        out.attempt{kCal}.loadedFrom.whichCal       = whichCal;
                        out.attempt{kCal}.loadedFrom.timestamp      = out.attempt{whichAttempt}.timestamp;
                        % 4. further state updates
                        if calAction>0
                            usedCalibrationPoints = getWhichCalibrationPoints(cPointsP(:,1:2),out.attempt{kCal}.cal{calAction}.computeResult.points);
                        else
                            usedCalibrationPoints = [];
                        end
                        cPointsP(:,end-[1 0]) = 0;
                        cPointsP(usedCalibrationPoints,end) = 1;
                        vPointsP(:,end-[1 0]) = 0;
                        if hasValue(out.attempt{kCal},'val')
                            vPointsP(out.attempt{kCal}.val{end}.allPoints.pointPos(:,1),end) = 1;
                        end
                        if strcmp(stage,'cal')
                            pointsP = cPointsP;
                        else
                            pointsP = vPointsP;
                        end
                        % apply
                        % log message
                        pointStr = sprintf('%d ',sort(usedCalibrationPoints));
                        obj.sendMessage(sprintf('LOAD CALIBRATION (%s), attempt %d, cal %d, points [%s]',getEyeLbl(out.attempt{kCal}.eye),whichAttempt,whichCal,pointStr(1:end-1)));
                        % change eye if needed
                        if whichCal==0
                            obj.switchCalibrationEye(out.attempt{kCal}.eye);
                        end
                        extraInp = {};
                        if ~strcmp(obj.calibrationEye,'both')
                            extraInp        = {obj.calibrationEye};
                        end
                        % update states of this screen
                        currentEyeMenuItem  = find(ismember({'both','left','right'},obj.calibrationEye));
                        headP.crossEye      = getDisabledEyeIndex(obj.calibrationEye);
                        headO.crossEye      = headP.crossEye;
                        if whichCal==0
                            % there was no calibration, so clear
                            % it. We do that by leaving and
                            % reentering calibration mode
                            if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                                obj.doEnterCalibrationMode();
                            end
                            calibrationStatus       = 0;        % status: not calibrated
                            awaitingCalChangeType   = '';       % done with loading calibration
                        end
                        % some final cleanup
                        switch calLoadSource
                            case 'snapshot'
                                % adjust this item in snapshot menu to the
                                % current one (only first two items, cals
                                % still fine)
                                snapshots{loadMenuSel,1} = kCal;
                                snapshots{loadMenuSel,2} = calAction;
                            case 'previousCal'
                                % remove all previous calls, just
                                % keep the loaded one
                                temp        = out.attempt{kCal};
                                out.attempt = {temp};
                                kCal        = 1;
                        end
                        % done
                        qUpdateLineDisplay      = true;
                        qUpdateCalStatusText    = true;
                        if whichCal>0
                            qUpdatePointHover       = true;
                            calibrationStatus       = 1;    % status: calibrated
                            awaitingCalChangeType   = '';   % done with loading calibration
                            if strcmp(calLoadSource,'previousCal')
                                % save this previous calibration as
                                % a snapshot
                                qSaveSnapShot = true;
                            end
                            calLoadSource = '';
                            obj.sendMessage(sprintf('CALIBRATION LOADED (%s), attempt %d, cal %d',getEyeLbl(out.attempt{kCal}.eye),whichAttempt,whichCal));

                            % if wanted, notify user callback of
                            % calibration load result
                            if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                                obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'cal_load',callResult);
                            end
                        end
                    end
            end
        end

        if qUpdateLineDisplay
            % updates calibration/validation line displays
            % if in validation mode, also updates validation data
            % quality info, which is used below for various other
            % things
            linesForPoints = cell(1,size(pointsP,1));
            valInfoTopTextCache = [];
            qCanPlotVal = false;

            % prep to draw captured data in characteristic Tobii
            % plot
            if calibrationStatus~=3  % no lines when loading cal
                if strcmp(stage,'cal')
                    if hasValue(out.attempt{kCal},'cal') && hasValue(out.attempt{kCal}.cal{calAction},'computeResult')
                        myCal       = out.attempt{kCal}.cal{calAction}.computeResult;
                        pointIdxs   = getWhichCalibrationPoints(pointsP(:,1:2),myCal.points);
                        attemptEyes = Titta.eyeMask(out.attempt{kCal}.eye);
                        for p=1:length(myCal.points)
                            point.left = [];
                            point.right= [];
                            % left eye
                            if attemptEyes(1)
                                qVal        = strcmp(myCal.points(p).samples.left.validity,'validAndUsed');
                                point.left  = myCal.points(p).samples.left.position(:,qVal);
                            end
                            % right eye
                            if attemptEyes(2)
                                qVal        = strcmp(myCal.points(p).samples.right.validity,'validAndUsed');
                                point.right = myCal.points(p).samples.right.position(:,qVal);
                            end
                            linesForPoints{pointIdxs(p)} = point;
                        end
                    end
                elseif hasValue(out.attempt{kCal},'val')
                    % collect latest gaze data for each point, if
                    % any
                    strSetup        = fieldnames(obj.buffer.peekN('gaze',0)).';     % get what fields gazeData has
                    [strSetup{2,:}] = deal(cell(1,size(pointsP,1)));                % allocate space for gazeData for all points
                    val.gazeData    = struct(strSetup{:});
                    val.pointPos    = nan(size(pointsP,1),5);
                    qFound          = false(1,size(pointsP,1));
                    whichCal        = getLastAdvancedCal(out.attempt{kCal});
                    for p=length(out.attempt{kCal}.val):-1:1
                        idx = out.attempt{kCal}.val{p}.point(1);
                        if ~isnan(idx) && ~qFound(idx) && hasValue(out.attempt{kCal}.val{p},'gazeData') && out.attempt{kCal}.val{p}.whichCal==whichCal && ~out.attempt{kCal}.val{p}.wasCancelled && ~out.attempt{kCal}.val{p}.wasDiscarded
                            % we don't yet have validation data for
                            % this point, and it is for the current
                            % calibration -> collect
                            qFound(idx) = true;
                            % copy over gaze data
                            val.gazeData(idx) = out.attempt{kCal}.val{p}.gazeData;
                            % also needs point position
                            val.pointPos(idx,:) = out.attempt{kCal}.val{p}.point;
                        end
                    end
                    val.gazeData(~qFound)   = [];                                   % keep points for which we actually have gaze data
                    val.pointPos(~qFound,:) = [];

                    % compute data quality for these
                    if ~isempty(val.pointPos)
                        out.attempt{kCal}.val{valAction}.allPoints = obj.processValData(val,obj.settings.advcal.val.collectDuration);
                        qUpdatePointHover = true;   % may need to update point hover

                        % prep displaying
                        myVal = out.attempt{kCal}.val{valAction}.allPoints;
                        attemptEyes = myVal.validatedEyes;
                        for p=1:length(myVal.gazeData)
                            point.left = [];
                            point.right= [];
                            % left eye
                            if attemptEyes(1)
                                qVal        = myVal.gazeData(p). left.gazePoint.valid;
                                qCanPlotVal = qCanPlotVal||any(qVal);
                                point.left  = myVal.gazeData(p). left.gazePoint.onDisplayArea(:,qVal);
                            end
                            % right eye
                            if attemptEyes(2)
                                qVal        = myVal.gazeData(p).right.gazePoint.valid;
                                qCanPlotVal = qCanPlotVal||any(qVal);
                                point.right = myVal.gazeData(p).right.gazePoint.onDisplayArea(:,qVal);
                            end
                            linesForPoints{myVal.pointPos(p,1)} = point;
                        end

                        % update info text
                        Screen('TextFont', wpnt(end), obj.settings.UI.advcal.avg.text.font, obj.settings.UI.advcal.avg.text.style);
                        Screen('TextSize', wpnt(end), obj.settings.UI.advcal.avg.text.size);
                        valText = getAverageDataQualityText(out.attempt{kCal}.eye, obj.settings.UI.advcal.avg.text.eyeColors, myVal);
                        valInfoTopTextCache = obj.getTextCache(wpnt(end),valText,OffsetRect([-5 0 5 10],obj.scrInfo.resolution{end}(1)/2,.02*obj.scrInfo.resolution{end}(2)),'vSpacing',obj.settings.UI.advcal.avg.text.vSpacing,'yalign','top','xlayout','left','baseColor',obj.settings.UI.advcal.avg.text.color);
                    end
                end
            end
            for p=1:length(linesForPoints)
                if isempty(linesForPoints{p})
                    continue;
                end
                if ~isempty(linesForPoints{p}.left)
                    linesForPoints{p}.left  = bsxfun(@plus,bsxfun(@times,linesForPoints{p}.left,obj.scrInfo.resolution{1}.')*obj.scrInfo.sFac,obj.scrInfo.offset.');
                end
                if ~isempty(linesForPoints{p}.right)
                    linesForPoints{p}.right = bsxfun(@plus,bsxfun(@times,linesForPoints{p}.right,obj.scrInfo.resolution{1}.')*obj.scrInfo.sFac,obj.scrInfo.offset.');
                end
            end
            qUpdateLineDisplay = false;

            % handle plot toggle button
            if qCanPlotVal && ~qAutoActive
                % make plot button visible, if wanted
                but(9).visible = obj.settings.UI.button.advcal.toggPlot.visible;
            else
                % hide plot button
                but(9).visible = false;
            end
            qUpdateCursors = true;
        end

        % update cursors
        if qUpdateCursors
            headRects   = [];
            headCursors = [];
            if qShowHead
                [headRects,headCursors] = getSelectionRects(headORect,3,obj.settings.UI.cursor);
            end
            if qSelectEyeMenuOpen || qSelectSnapMenuOpen
                otherRects  = currentMenuRects.';
            else
                otherRects  = [allButRects(:,[but.visible]) calValRectsSel];
            end
            otherCursors    = repmat(obj.settings.UI.cursor.clickable,1,size(otherRects,2));    % clickable items
            cursors.rect    = [headRects otherRects];
            cursors.cursor  = [headCursors otherCursors];
            cursors.other   = obj.settings.UI.cursor.normal;                                    % default
            cursors.qReset  = false;
            % NB: don't reset cursor to invisible here as it will then flicker every
            % time you click something. default behaviour is good here
            cursor = Titta.ui.cursorUpdater(cursors);
            qUpdateCursors = false;
        end

        if qUpdateCalStatusText
            % get color and text
            switch calibrationStatus
                case -1
                    % failed
                    text = 'calibration failed';
                    clr = [255 0 0];
                case 0
                    % not calibrated
                    text = 'not calibrated';
                    clr = [200 200 200];
                case 1
                    % calibrated
                    text = 'calibration succeeded';
                    clr = [0 255 0];
                case 2
                    % calibrating
                    text = 'calibrating';
                    clr = [0 255 255];
                case 3
                    % calibrating
                    text = 'loading calibration';
                    clr = [0 255 255];
            end
            Screen('TextFont', wpnt(end), obj.settings.UI.advcal.calState.text.font, obj.settings.UI.advcal.calState.text.style);
            Screen('TextSize', wpnt(end), obj.settings.UI.advcal.calState.text.size);
            if strcmp(stage,'cal')
                modetxt = 'calibrating';
            else
                modetxt = 'validating';
            end
            pointStr = sprintf('%d ',sort(usedCalibrationPoints));
            text = sprintf('<u>%s<u>\n<color=%s>%s<color>\nactive cal based on:\npoints [%s]',modetxt,clr2hex(clr),text,pointStr(1:end-1));
            posRect = [5 10 5 10];
            if but(11).visible
                posRect = OffsetRect(posRect,0,but(11).rect(4)+10);
            elseif but(10).visible
                posRect = OffsetRect(posRect,0,but(10).rect(4)+10);
            end
            calTextCache = obj.getTextCache(wpnt(end), text,posRect,'xalign','left','yalign','top');
            qUpdateCalStatusText = false;
        end

        if qUpdateAutoStatusText
            if isempty(controllerStatusText)
                autoStatusTextCache = [];
            else
                Screen('TextFont', wpnt(end), obj.settings.UI.advcal.calState.text.font, obj.settings.UI.advcal.calState.text.style);
                Screen('TextSize', wpnt(end), obj.settings.UI.advcal.calState.text.size);
                text = sprintf('<u>Controller status<u>:\n%s',controllerStatusText);
                posRect = OffsetRect([0 10 0 10],calTextCache.bbox(1),calTextCache.bbox(4)+10);
                autoStatusTextCache = obj.getTextCache(wpnt(end),text,posRect,'xalign','left','yalign','top');
            end
            qUpdateAutoStatusText = false;
            controllerStatusText = '';
        end

        % calibration/validation logic variables
        if isempty(awaitingCalChangeType) && ~isempty(discardList) && isnan(whichPoint) && isnan(whichPointDiscard)
            % point discard logic
            whichPointDiscard               = discardList(1);
            if strcmp(stage,'cal')
                calAction                                   = calAction+1;
                % start discard action
                obj.calibrationClock                        = tic;
                obj.buffer.calibrationDiscardData(pointsP(whichPointDiscard,1:2),extraInp{:});
                pointsP(whichPointDiscard,end)              = 5;    %#ok<AGROW> % status: discarding
                obj.sendMessage(sprintf('POINT DISCARDING %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPointDiscard,pointsP(whichPointDiscard,[3:4 1:2])));
                out.attempt{kCal}.cal{calAction}            = newCalRecord('advancedCal');
                out.attempt{kCal}.cal{calAction}.point      = pointsP(whichPointDiscard,[5 3 4 1 2]);
                out.attempt{kCal}.cal{calAction}.timestamp  = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
                discardList(1)                              = [];
                qUpdatePointHover                           = true;
            elseif hasValue(out.attempt{kCal},'val')
                valAction                                   = valAction+1;
                obj.sendMessage(sprintf('POINT DISCARDING %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPointDiscard,pointsP(whichPointDiscard,[3:4 1:2])));
                % for validation, find the point in question and
                % mark it as discarded, done super quick
                for p=length(out.attempt{kCal}.val):-1:1
                    if out.attempt{kCal}.val{p}.point(1)==whichPointDiscard && ~out.attempt{kCal}.val{p}.wasCancelled && ~out.attempt{kCal}.val{p}.wasDiscarded
                        out.attempt{kCal}.val{p}.wasDiscarded = true;
                        break;
                    end
                end
                pointsP(whichPointDiscard,end-[1 0])        = 0;    %#ok<AGROW> % status: not collected
                obj.sendMessage(sprintf('POINT DISCARDED %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPointDiscard,pointsP(whichPointDiscard,[3:4 1:2])));

                % if wanted, notify user callback that point
                % was discarded
                if isa(obj.settings.advcal.val.pointNotifyFunction,'function_handle') && obj.settings.advcal.val.useExtendedNotify
                    obj.settings.advcal.val.pointNotifyFunction(obj,whichPointDiscard,pointsP(whichPointDiscard,1:2),pointsP(whichPointDiscard,3:4),stage,'val_discard',[]);
                end

                % need to update lines display
                out.attempt{kCal}.val{valAction}            = newCalRecord('advancedVal');    % point stays nan: dummy point
                out.attempt{kCal}.val{valAction}.whichCal   = out.attempt{kCal}.val{valAction-1}.whichCal;
                out.attempt{kCal}.val{valAction}.timestamp  = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
                qUpdateLineDisplay                          = true;
                discardList(1)                              = [];
                whichPointDiscard                           = nan;              % we're done already
                qUpdatePointHover                           = true;
                continue;
            end
        end
        if ~isempty(pointList) && isnan(whichPoint) && isnan(whichPointDiscard) && isempty(awaitingCalChangeType)
            % point collect logic
            whichPoint              = pointList(1);
            drawCmd                 = 'new';
            nCollectionTries        = 0;
            qWaitForAllowAccept     = true;
            tick0p                  = nan;
            tick0v                  = nan;
            frameMsg                = sprintf('POINT ON %d (%.0f %.0f)',whichPoint,pointsP(whichPoint,3:4));
            pointsP(whichPoint,end) = 2;    %#ok<AGROW> % status: displayed
            qUpdatePointHover       = true;
            pointList(1)            = [];
            if obj.settings.advcal.(stage).useExtendedNotify
                obj.settings.advcal.(stage).pointNotifyFunction(obj,whichPoint,pointsP(whichPoint,1:2),pointsP(whichPoint,3:4),stage,[stage '_collect_started'],[]);
            end
            if strcmp(stage,'cal')
                calAction                                   = calAction+1;
                out.attempt{kCal}.cal{calAction}            = newCalRecord('advancedCal');
                out.attempt{kCal}.cal{calAction}.point      = pointsP(whichPoint,[5 3 4 1 2]);
                out.attempt{kCal}.cal{calAction}.timestamp  = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
            else
                valAction                                   = valAction+1;
                out.attempt{kCal}.val{valAction}            = newCalRecord('advancedVal');
                out.attempt{kCal}.val{valAction}.point      = pointsP(whichPoint,[5 3 4 1 2]);
                % store for which calibration this validation is:
                % find last successful calibration (a calibration
                % was successful if it has points in the result
                % field)
                out.attempt{kCal}.val{valAction}.whichCal   = getLastAdvancedCal(out.attempt{kCal});
                out.attempt{kCal}.val{valAction}.timestamp  = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
            end
        end

        % setup overlay with data quality info for specific point
        if ~isnan(openInfoForPoint) || (qUpdatePointHover && ~isnan(pointToShowInfoFor))
            if ~isnan(openInfoForPoint)
                pointToShowInfoFor = openInfoForPoint;
                openInfoForPoint   = nan;
            end
            qUpdatePointHover   = false;
            switch pointsP(pointToShowInfoFor,end)
                case -1
                    % failed
                    clr = [255 0 0];
                    txt = 'collection failed';
                case 0
                    % not collected
                    clr = [200 200 200];
                    txt = 'not collected';
                case 1
                    % collected
                    clr = [0 255 0];
                    txt = 'collected successfully';
                case 2
                    % displaying
                    clr = [131 177 255];
                    txt = 'being shown to subject';
                case 3
                    % collecting
                    clr = [0 0 255];
                    txt = 'data is being collected';
                case 4
                    % enqueued
                    clr = [0 255 255];
                    txt = 'enqueued to be shown to participant';
                case 5
                    % discarding
                    clr = [188 61 18];
                    txt = 'data is being discarded';
            end
            txt = sprintf('status: <color=%s>%s<color>',clr2hex(clr),txt);
            % prepare text
            Screen('TextFont', wpnt(end), obj.settings.UI.advcal.hover.text.font, obj.settings.UI.advcal.hover.text.style);
            Screen('TextSize', wpnt(end), obj.settings.UI.advcal.hover.text.size);
            if strcmp(stage,'val') && hasValue(out.attempt{kCal},'val') && hasValue(out.attempt{kCal}.val{valAction},'allPoints')
                myVal = out.attempt{kCal}.val{valAction}.allPoints;
                % see if we have info for the requested point
                idx = find(myVal.pointPos(:,1)==pointToShowInfoFor,1);
                if ~isempty(idx) && isfield(myVal,'quality')
                    txt = [txt char(10) getDataQualityPointHoverText(out.attempt{kCal}.eye, obj.settings.UI.advcal.hover.text.eyeColors, myVal.quality(idx))]; %#ok<CHARTEN,AGROW>
                end
            end
            [pointInfoTextCache,txtbounds] = obj.getTextCache(wpnt(end),txt,[],'xlayout','left','baseColor',obj.settings.UI.advcal.hover.text.color);
            % get box around text
            margin = 10;
            infoBoxRect = GrowRect(txtbounds,margin,margin);
            infoBoxRect = OffsetRect(infoBoxRect,-infoBoxRect(1),-infoBoxRect(2));  % make sure rect is [0 0 w h]
        end

        % draw loop
        while true
            qBreakOutOfDisplayLoop = false;
            tick        = tick+1;
            nextFlipT   = out.flips(end)+1/1000;

            % calibration logic
            % check for status of discarding point
            if ~isnan(whichPointDiscard)
                % check status
                callResult  = obj.pollCalibration('DiscardData');
                if ~isempty(callResult) && strcmp(callResult.workItem.action,'DiscardData')
                    pointsP(whichPointDiscard,end-[1 0]) = 0;        % status: not collected
                    out.attempt{kCal}.cal{calAction}.discardStatus = callResult;
                    obj.sendMessage(sprintf('POINT DISCARDED %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPointDiscard,pointsP(whichPointDiscard,[3:4 1:2])));

                    % find which point we just discarded, mark it
                    % as such
                    for p=length(out.attempt{kCal}.cal):-1:1
                        if out.attempt{kCal}.cal{p}.point(1)==whichPointDiscard && ~out.attempt{kCal}.cal{p}.wasCancelled && ~out.attempt{kCal}.cal{p}.wasDiscarded && ~hasValue(out.attempt{kCal}.cal{p},'discardStatus')
                            out.attempt{kCal}.cal{p}.wasDiscarded = true;
                            break;
                        end
                    end

                    % if wanted, notify user callback that point
                    % was discarded
                    if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                        obj.settings.advcal.cal.pointNotifyFunction(obj,whichPointDiscard,pointsP(whichPointDiscard,1:2),pointsP(whichPointDiscard,3:4),stage,'cal_discard',out.attempt{kCal}.cal{calAction}.discardStatus);
                    end

                    % if in calibration mode and point states have
                    % changed, and no further calibration points
                    % queued up for collection or discarding ->
                    % kick off a new calibration. But only if auto
                    % calibration is switched on
                    if qAutoCalibrate && ~qAutoActive && strcmp(stage,'cal') && ~isequal(pointsP(:,end),pointStateLastCal) && isempty(pointList) && isempty(discardList)
                        qUpdateCalStatusText    = true;
                        pointStateLastCal       = pointsP(:,end);
                        if all(pointsP(:,end)==0)
                            % if no points left, user intention is
                            % to clear the calibration. We do that
                            % by leaving and reentering calibration
                            % mode
                            if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                                obj.doEnterCalibrationMode();
                            end
                            qNewCal     = true;
                            qClearState = true;
                            % if wanted, notify user callback of
                            % calibration clearing result
                            if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                                obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'cal_cleared',[]);
                            end
                        else
                            % data for some points left: issue
                            % calibration command
                            calibrationStatus       = 2;
                            awaitingCalChangeType   = 'compute';
                            obj.calibrationClock    = tic;
                            obj.buffer.calibrationComputeAndApply();
                        end
                    end

                    whichPointDiscard = nan;
                    qUpdatePointHover = true;
                    qBreakOutOfDisplayLoop = true;
                end
            end
            % accept point
            if out.flips(end)>tick0p+obj.settings.advcal.(stage).paceDuration && ~isnan(whichPoint)
                qPointDone = false;
                if strcmp(stage,'cal')
                    if ~nCollectionTries
                        % start collection
                        obj.calibrationClock = tic;
                        obj.buffer.calibrationCollectData(pointsP(whichPoint,1:2),extraInp{:});
                        pointsP(whichPoint,end-[1 0])   = [0 3];            % status: collecting, and set previous to not collected since it'll now be wiped
                        obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                        pointStateLastCal(whichPoint)   = 0; %#ok<AGROW>    % denote that no calibration data available for this point (either not yet collected so its true, or this recollection discards previous)
                        nCollectionTries                = 1;
                        qUpdatePointHover               = true;
                        qBreakOutOfDisplayLoop = true;
                    else
                        % check status
                        callResult  = obj.pollCalibration('CollectData');
                        if ~isempty(callResult)
                            if strcmp(callResult.workItem.action,'CollectData') && callResult.status==0     % TOBII_RESEARCH_STATUS_OK
                                % success, next point
                                pointsP(whichPoint,end-[1 0]) = 1;        % status: collected
                                qPointDone              = true;
                                out.attempt{kCal}.cal{calAction}.collectStatus = callResult;
                                obj.sendMessage(sprintf('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                            else
                                % failed
                                obj.sendMessage(sprintf('POINT FAILED %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                                if nCollectionTries==1
                                    % if failed first time, immediately try again
                                    obj.calibrationClock = tic;
                                    obj.buffer.calibrationCollectData(pointsP(whichPoint,1:2),extraInp{:});
                                    nCollectionTries = 2;
                                    obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                                else
                                    % failed again, stop trying
                                    pointsP(whichPoint,end-[1 0]) = -1;       % status: failed
                                    qPointDone              = true;
                                    out.attempt{kCal}.cal{calAction}.collectStatus = callResult;
                                end
                            end
                        end
                    end
                else
                    if isnan(tick0v)
                        tick0v = out.flips(end);
                        pointsP(whichPoint,end) = 3;        % status: collecting
                        qUpdatePointHover       = true;
                        obj.sendMessage(sprintf('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                        qBreakOutOfDisplayLoop = true;
                    end
                    if out.flips(end)>=tick0v+obj.settings.advcal.val.collectDuration
                        [dat,ready] = Titta.validationWindow(obj.buffer,Titta.getTimeAsSystemTime(tick0v),obj.settings.advcal.val.collectDuration,obj.settings.freq);
                        if ready
                            out.attempt{kCal}.val{valAction}.gazeData = dat;
                            tick0v              = nan;
                            qPointDone          = true;
                            qUpdateLineDisplay  = true;
                            pointsP(whichPoint,end) = 1;        % status: collected
                            obj.sendMessage(sprintf('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',whichPoint,pointsP(whichPoint,[3:4 1:2])));
                        end
                    end
                end
                % if finished collecting, log, clean up, and if in
                % calibration mode, calibrate if collection was
                % successful
                if qPointDone
                    frameMsg = sprintf('POINT OFF %d (%.0f %.0f)',whichPoint,pointsP(whichPoint,3:4));
                    if strcmp(stage,'cal')
                        if callResult.status==0
                            % success
                            frameMsg = [frameMsg ', status: ok']; %#ok<AGROW>
                        else
                            % failure
                            frameMsg = [frameMsg sprintf(', status: failed (%s)',callResult.statusString)]; %#ok<AGROW>
                        end
                        fun = obj.settings.advcal.cal.pointNotifyFunction;
                        extra = {};
                        if obj.settings.advcal.cal.useExtendedNotify
                            extra = {'cal_collect_done'};
                        end
                        extra = [extra {out.attempt{kCal}.cal{calAction}.collectStatus}]; %#ok<AGROW>
                    else
                        fun = obj.settings.advcal.val.pointNotifyFunction;
                        extra = {};
                        if obj.settings.advcal.val.useExtendedNotify
                            extra = {'val_collect_done',out.attempt{kCal}.val{valAction}};
                        end
                    end
                    if isa(fun,'function_handle')
                        fun(obj,whichPoint,pointsP(whichPoint,1:2),pointsP(whichPoint,3:4),stage,extra{:});
                    end
                    whichPoint = nan;
                    % if no points enqueued, reset calibration
                    % point drawer function (if any)
                    if isempty(pointList) && ~qAutoActive
                        drawFunction(wpnt(1),'sequenceCleanUp',nan,nan,nan,nan);
                    end
                    % if in calibration mode and point states have
                    % changed, and no further calibration points
                    % queued up for collection or discarding ->
                    % kick off a new calibration. But only if auto
                    % calibration is switched on
                    if qAutoCalibrate && ~qAutoActive && strcmp(stage,'cal') && ~isequal(pointsP(:,end),pointStateLastCal) && isempty(pointList) && isempty(discardList)
                        calibrationStatus       = 2;
                        qUpdateCalStatusText    = true;
                        pointStateLastCal       = pointsP(:,end);
                        awaitingCalChangeType   = 'compute';
                        obj.calibrationClock    = tic;
                        obj.buffer.calibrationComputeAndApply();
                    end
                    qUpdatePointHover = true;
                    % done with draw loop
                    qBreakOutOfDisplayLoop = true;
                end
            end

            % update/check controller
            if qHasAuto
                autoCommands = controller.tick();
                controllerStatusText = controller.getStatusText(qForceUpdateAutoStatusText);
                if ~isempty(controllerStatusText)
                    if strcmp(controllerStatusText,'!!clear_status')
                        controllerStatusText = '';
                    end
                    qUpdateAutoStatusText = true;
                end
                qForceUpdateAutoStatusText = false;
            end

            % get eye data if needed
            if qShowGaze || qShowHead || qShowGazeToAll || (qShowEyeImage && qDrawEyeValidity)
                if ~qShowGaze
                    eyeData     = obj.buffer.peekN('gaze',1);
                else
                    eyeData     = obj.buffer.peekN('gaze',nDataPointLiveView);
                end
            end
            % per frame updates
            eyes = Titta.eyeMask(obj.calibrationEye);
            if strcmp(stage,'val'), eyes = eyes & Titta.getEyesToUse(obj); end
            if qShowGazeToAll
                % prep to show gaze data on participant screen
                gazePosP    = nan(2,2);
                if ~isempty(eyeData.systemTimeStamp)
                    if eyes(1)  && eyeData. left.gazePoint.valid(end)
                        gazePosP(:,1) = eyeData. left.gazePoint.onDisplayArea(:,end).*obj.scrInfo.resolution{1}.';
                    end
                    if eyes(2) && eyeData.right.gazePoint.valid(end)
                        gazePosP(:,2) = eyeData.right.gazePoint.onDisplayArea(:,end).*obj.scrInfo.resolution{1}.';
                    end
                end
            end

            % prep head
            if qShowHead
                posGuide    = obj.buffer.peekN('positioning',1);
                if ~isempty(eyeData.systemTimeStamp)
                    inp = {
                         eyeData.left.gazeOrigin.valid(end),  eyeData.left.gazeOrigin.inUserCoords(:,end),  posGuide.left.userPosition,  eyeData.left.pupil.valid(end),  eyeData.left.pupil.diameter(end),  eyeData.left.eyeOpenness.valid(end),  eyeData.left.eyeOpenness.diameter(end),...
                        eyeData.right.gazeOrigin.valid(end), eyeData.right.gazeOrigin.inUserCoords(:,end), posGuide.right.userPosition, eyeData.right.pupil.valid(end), eyeData.right.pupil.diameter(end), eyeData.right.eyeOpenness.valid(end), eyeData.right.eyeOpenness.diameter(end)
                        };
                else
                    inp = {
                        [], [],  posGuide.left.userPosition, [], [], [], [],...
                        [], [], posGuide.right.userPosition, [], [], [], []
                        };
                end
                headO.update(inp{:});
                if qShowHeadToAll
                    headP.update(inp{:});
                end
            end

            % prep eye image
            if qHasEyeIm && qShowEyeImage
                % get eye image
                if ~obj.settings.advcal.doRecordEyeImages
                    eyeIm       = obj.buffer.consumeTimeRange('eyeImage',eyeStartTime);  % from start time onward (default third argument: now)
                else
                    eyeIm       = obj.buffer.peekN('eyeImage',8);    % peek (up to) last eight from end (so we certainly have some for each camera and region), keep them in buffer
                end
                [eyeSzs,eyePoss,eyeImageRectLocal]  = ...
                    obj.uploadImages(eyeIm,eyeSzs,eyePoss,eyeImageRectLocal,wpnt(end));

                % update eye image locations if size of returned eye image changed
                if isempty(obj.eyeImageCanvasSize) && (any(eyeSzs(:,1).'~=diff(reshape(eyeImageRect(:,1),2,2))) || any(eyeSzs(:,3).'~=diff(reshape(eyeImageRect(:,3),2,2))))
                    visible = [but.visible];
                    if ~any(visible)
                        basePos = round(obj.scrInfo.resolution{end}(2)*.95);
                    else
                        basePos = min(allButRects(2,[but(1:6).visible]));
                    end
                    eyeImageRect(:,1) = OffsetRect([0 0 eyeSzs(:,1).'],obj.scrInfo.center{end}(1)-eyeSzs(1,1)-eyeImageMargin/2,basePos-eyeImageMargin-eyeSzs(2,1)).';
                    eyeImageRect(:,3) = OffsetRect([0 0 eyeSzs(:,3).'],obj.scrInfo.center{end}(1)            +eyeImageMargin/2,basePos-eyeImageMargin-eyeSzs(2,3)).';
                elseif ~isempty(obj.eyeImageCanvasSize)
                    % turn canvas-local eye image locations into
                    % screen locations
                    for p=1:size(eyeImageRectLocal,2)
                        camIdx = abs(ceil(p/2)-3);  % [1 2] -> 1 -> 2, [3 4] -> 2 -> 1: flip 1<->2 at end because cam 1 is right camera, cam 2 left camera
                        eyeImageRect(:,p) = eyeImageRectLocal(:,p)+eyeCanvasPoss([1 2 1 2],camIdx);
                    end
                end
            end

            if qChangeMenuArrow
                % setup arrow that can be moved with arrow keys
                rect = currentMenuRects(currentMenuSel,:);
                rect(3) = rect(1)+menuMargin+20;
                menuActiveCache = obj.getTextCache(wpnt(end),' <color=ff0000>-><color>',rect);
                qChangeMenuArrow = false;
            end


            % drawing
            Screen('FillRect', wpnt(1), bgClrP);
            Screen('FillRect', wpnt(2), bgClrO);
            % draw text with validation accuracy etc info
            if ~isempty(valInfoTopTextCache)
                obj.drawCachedText(valInfoTopTextCache);
            end
            % draw text with calibration status
            obj.drawCachedText(calTextCache);
            if ~isempty(autoStatusTextCache)
                obj.drawCachedText(autoStatusTextCache);
            end
            % draw buttons
            mousePos = [mx my];
            but(1).draw(mousePos,qSelectEyeMenuOpen);
            but(2).draw(mousePos,qShowEyeImage);
            but(3).draw(mousePos);
            but(4).draw(mousePos);
            but(5).draw(mousePos,qSelectSnapMenuOpen);
            but(6).draw(mousePos,qAutoActive);
            but(7).draw(mousePos,qShowHead);
            but(8).draw(mousePos,qShowGaze);
            but(9).draw(mousePos);
            but(10).draw(mousePos,qAutoCalibrate);
            but(11).draw(mousePos);

            % draw eye images, if any
            if qShowEyeImage
                qTex = obj.liveEyeTextures>0;
                if any(qTex)
                    if qDrawEyeValidity
                        validityRects   = GrowRect(eyeImageRect.',3,3).';
                        if ~isempty(eyeData.systemTimeStamp)
                            qValid          = [eyeData.left.gazeOrigin.valid(end) eyeData.right.gazeOrigin.valid(end)];
                        else
                            qValid          = [false false];
                        end
                        qValid          = qValid([2 1 2 1]); % first and third are right eye, second and fourth left eye
                        clrs            = zeros(3,4);
                        clrs(:,qValid)  = repmat([0 120 0].',1,sum( qValid));
                        clrs(:,~qValid) = repmat([150 0 0].',1,sum(~qValid));
                        Screen('FillRect', wpnt(end), clrs(:,qTex), validityRects(:,qTex));
                    end
                    Screen('DrawTextures', wpnt(end), obj.liveEyeTextures(qTex),[],eyeImageRect(:,qTex));
                end
            end

            % invoke controller draw action
            if qHasAuto
                controller.draw(wpnt, tick, obj.scrInfo.sFac, obj.scrInfo.offset.', false);
            end

            % draw calibration/validation points
            % 1. first draw circles behind each point, denoting point state
            for p=1:size(pointsO,1)
                switch pointsP(p,end)
                    case -1
                        % failed
                        clr = [255 0 0];
                    case 0
                        % not collected
                        clr = [200 200 200];
                    case 1
                        % collected
                        clr = [0 255 0];
                    case 2
                        % displaying
                        clr = [131 177 255];
                    case 3
                        % collecting
                        clr = [0 0 255];
                    case 4
                        % enqueued
                        clr = [0 255 255];
                    case 5
                        % discarding
                        clr = [188 61 18];
                end
                Screen('gluDisk', wpnt(end),obj.getColorForWindow(clr,wpnt(end)), pointsO(p,1), pointsO(p,2), obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.5/2);
            end
            % 2. then draw points themselves
            obj.drawFixPoints(wpnt(end),pointsO,obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac,obj.settings.UI.advcal.fixFrontSize*obj.scrInfo.sFac,obj.settings.UI.advcal.fixBackColor,obj.settings.UI.advcal.fixFrontColor);
            % 3. draw text annotations
            for p=size(pointsO,1):-1:1
                obj.drawCachedText(pointTextCache(p));
            end

            % draw line displays
            for p=1:length(linesForPoints)
                if isempty(linesForPoints{p})
                    continue;
                end
                if ~isempty(linesForPoints{p}.left)
                    lines  = reshape([repmat(pointsO(p,:).',1,size(linesForPoints{p}.left,2)) ; linesForPoints{p}.left ],2,[]);
                    Screen('DrawLines',wpnt(end),lines,1,eyeClrs{1},[],2);
                end
                if ~isempty(linesForPoints{p}.right)
                    lines  = reshape([repmat(pointsO(p,:).',1,size(linesForPoints{p}.right,2)); linesForPoints{p}.right],2,[]);
                    Screen('DrawLines',wpnt(end),lines,1,eyeClrs{2},[],2);
                end
            end

            % if head shown, draw on top
            if qShowHead
                Screen('FillRect',wpnt(end),headBgClrO,headORect);
                Titta.ui.drawOrientedPoly(wpnt(end),circVerts,1,[0 0],[0 1; 1 0],refSzO,refPosO,[],refClrO,5*facO);
                headO.draw();
                Screen('TextFont', wpnt(end), obj.settings.UI.advcal.instruct.font, obj.settings.UI.advcal.instruct.style);
                Screen('TextSize', wpnt(end), max(round(obj.settings.UI.advcal.instruct.size*facO),4));
                str = obj.settings.UI.advcal.instruct.strFun(headO.avgX,headO.avgY,headO.avgDist,obj.settings.UI.advcal.referencePos(1),obj.settings.UI.advcal.referencePos(2),obj.settings.UI.advcal.referencePos(3));
                if ~isempty(str)
                    DrawFormattedText2(str,'win',wpnt(2),'sx','center','xalign','center','xlayout','center','sy',.03*RectHeight(headORect),'yalign','top','baseColor',obj.settings.UI.advcal.instruct.color,'vSpacing',obj.settings.UI.advcal.instruct.vSpacing,'winRect',headORect);
                end
                if qShowHeadToAll
                    Titta.ui.drawOrientedPoly(wpnt(1),circVerts,1,[0 0],[0 1; 1 0],refSzP,refPosP,[],refClrP,5);
                    headP.draw();
                end
            end

            % if showing gaze, draw
            if qShowGaze
                clrs = {[],[]};
                if eyes(1)
                    clrs{1} = onlineGazeClr{1,end};
                end
                if eyes(2)
                    clrs{2} = onlineGazeClr{2,end};
                end
                Titta.ui.drawLiveData(wpnt(end),eyeData,obj.settings.UI.advcal.gazeHistoryDuration,clrs{:},4,obj.scrInfo.resolution{1},obj.scrInfo.sFac,obj.scrInfo.offset);    % yes, that is resolution of screen 1 on purpose, sFac and offset transform it to screen 2
                if qShowGazeToAll
                    if ~isnan(gazePosP(1,1))
                        Screen('gluDisk', wpnt(1),onlineGazeClr{1,1}, gazePosP(1,1), gazePosP(2,1), 10);
                    end
                    if ~isnan(gazePosP(1,2))
                        Screen('gluDisk', wpnt(1),onlineGazeClr{2,1}, gazePosP(1,2), gazePosP(2,2), 10);
                    end
                end
            end

            % if hovering over validation point, show info
            if ~isnan(pointToShowInfoFor)
                rect = OffsetRect(infoBoxRect,mx,my);
                % make sure does not go offscreen
                if rect(3)>obj.scrInfo.resolution{end}(1)
                    rect = OffsetRect(rect,obj.scrInfo.resolution{end}(1)-rect(3),0);
                end
                if rect(4)>obj.scrInfo.resolution{end}(2)
                    rect = OffsetRect(rect,0,obj.scrInfo.resolution{end}(2)-rect(4));
                end
                Screen('FillRect',wpnt(end),hoverBgClr,rect);
                obj.drawCachedText(pointInfoTextCache,rect);
            end


            % if selection menu open, draw on top
            if qSelectEyeMenuOpen || qSelectSnapMenuOpen
                % menu background
                Screen('FillRect',wpnt(end),menuBgClr,currentMenuBackRect);
                % menuRects, inactive and currently active
                if any(~menuActiveItem)
                    Screen('FillRect',wpnt(end),menuItemClr      ,currentMenuRects(~menuActiveItem,:).');
                end
                if any(menuActiveItem)
                    Screen('FillRect',wpnt(end),menuItemClrActive,currentMenuRects( menuActiveItem,:).');
                end
                % text in each rect
                for c=1:length(currentMenuTextCache)
                    obj.drawCachedText(currentMenuTextCache(c));
                end
                % arrow
                obj.drawCachedText(menuActiveCache);
            end

            % on participant screen, draw fixation point if
            % currently active
            qAllowAccept = false;
            if ~isnan(whichPoint)
                qAllowAccept= drawFunction(wpnt(1),drawCmd,whichPoint,pointsP(whichPoint,3:4),tick,stage);
                drawCmd     = 'draw';
            end

            % drawing done, show
            out.flips(end+1) = Screen('Flip',wpnt(1),nextFlipT);
                               Screen('Flip',wpnt(2),[],[],2);
            if ~isempty(frameMsg)
                obj.sendMessage(frameMsg,out.flips(end));
                frameMsg = '';
            end

            % if drawer indicate ready for calibrate and we were
            % awaiting such message, process it
            if qWaitForAllowAccept && qAllowAccept
                tick0p              = out.flips(end);
                qWaitForAllowAccept = false;
                obj.sendMessage(sprintf('POINT READY %d (%.0f %.0f)',whichPoint,pointsP(whichPoint,3:4)),out.flips(end));
            end

            % get user response
            [mx,my,mousePress,keyPress,shiftIsDown,mouseRelease] = obj.getNewMouseKeyPress(wpnt(end));
            mousePos = [mx my];
            % if any auto commands, process
            if ~isempty(autoCommands)
                for c=1:length(autoCommands)
                    autoCommand = autoCommands{c};
                    if strcmp(autoCommand{1},stage)    % check command is for current stage, else ignore
                        switch autoCommand{2}
                            case 'collect_point'
                                which   = autoCommand{3};
                                whichPos= autoCommand{4};
                                assert(which<=size(pointsP,1),'Point ID provided by calibration controller (%d) is unknown, only points 1--%d are known',which,size(pointsP,1));
                                assert(all(pointsP(which,1:2)==whichPos),'Location of point ID provided by controller did not match expected location. Location for point %d should be %.3f,%.3f, not %.3f,%.3f',which,pointsP(which,1),pointsP(which,2),whichPos(1),whichPos(2));
                                % if point is not enqueued already,
                                % enqueue it
                                if ~ismember(pointsP(which,end),[2 3 4])
                                    % point is not in enqueued,
                                    % displaying or collecting status:
                                    % enqueue
                                    pointList(1,end+1)      = which; %#ok<AGROW>
                                    pointsP(which,end)      = 4; % status: enqueued
                                    qUpdatePointHover       = true;
                                    qBreakOutOfDisplayLoop  = true;
                                end
                            case 'discard_point'
                                which   = autoCommand{3};
                                whichPos= autoCommand{4};
                                assert(which<=size(pointsP,1),'Point ID provided by calibration controller (%d) is unknown, only points 1--%d are known',which,size(pointsP,1));
                                assert(all(pointsP(which,1:2)==whichPos),'Location of point ID provided by controller did not match expected location. Location for point %d should be %.3f,%.3f, not %.3f,%.3f',which,pointsP(which,1:2),whichPos);
                                if isnan(cancelOrDiscardPoint)
                                    cancelOrDiscardPoint = which;
                                else
                                    cancelOrDiscardPoint = [cancelOrDiscardPoint which]; %#ok<AGROW>
                                end
                                if ~ismember(pointsP(which,end),[1 3])
                                    % unless point is in collecting
                                    % or collected state, a discard
                                    % would not actually get
                                    % queued. So fake a response
                                    % here instead when needed
                                    if isa(obj.settings.advcal.(stage).pointNotifyFunction,'function_handle') && obj.settings.advcal.(stage).useExtendedNotify
                                        callResult = [];
                                        if strcmp(stage,'cal')
                                            callResult = struct('status',0);
                                        end
                                        obj.settings.advcal.(stage).pointNotifyFunction(obj,which,pointsP(which,1:2),pointsP(which,3:4),stage,[stage '_discard'],callResult);
                                    end
                                end
                            case 'compute_and_apply'
                                if strcmp(stage,'cal')
                                    qProcessDoCal = true;
                                end
                            case 'clear'
                                if strcmp(stage,'cal')
                                    qProcessClearCal = true;
                                end
                            case 'disable_controller'
                                if qAutoActive
                                    qToggleAuto = true;
                                end
                            otherwise
                                error('Titta: advanced calibration: received command ''%s'' from calibration controller that I do not understand',autoCommand{2});
                        end
                    end
                end
                autoCommands = {};
            elseif qDraggingHead || ~isnan(headResizingGrip)
                % if drag active, change head rect position/size
                % update headORect
                if qDraggingHead
                    vec         = mousePos-dragPos;
                    headORect   = OffsetRect(headOriRect,vec(1),vec(2));
                else
                    % get which to check against
                    switch headResizingGrip
                        case 1
                            % left-upper corner
                            rIdx = [1 2];
                            mIdx = [1 2];
                        case 2
                            % right-upper corner
                            rIdx = [3 2];
                            mIdx = [1 2];
                        case 3
                            % left-lower corner
                            rIdx = [1 4];
                            mIdx = [1 2];
                        case 4
                            % right upper corner
                            rIdx = [3 4];
                            mIdx = [1 2];
                        case 5
                            % upper edge
                            rIdx = 2;
                            mIdx = 2;
                        case 6
                            % lower edge
                            rIdx = 4;
                            mIdx = 2;
                        case 7
                            % left edge
                            rIdx = 1;
                            mIdx = 1;
                        case 8
                            % right edge
                            rIdx = 3;
                            mIdx = 1;
                    end
                    headORect = headOriRect;
                    headORect(rIdx) = mousePos(mIdx);
                    if RectWidth(headORect)~=RectWidth(headOriRect) || RectHeight(headORect)~=RectHeight(headOriRect)
                        % scale changed, do update

                        % first, check rect did not get too small.
                        % arbitrarily decide rect should be at
                        % least 100 px high and wide
                        w = RectWidth(headORect);
                        if w<100
                            add = 100-w;
                            % find at which side to add
                            if any(rIdx==1)
                                % resize involves change of left edge,
                                % so add to that
                                headORect(1) = headORect(1)-add;
                            else
                                % right edge instead
                                headORect(3) = headORect(3)+add;
                            end
                        end
                        h = RectHeight(headORect);
                        if h<100
                            add = 100-h;
                            % find at which side to add
                            if any(rIdx==2)
                                % resize involves change of top edge,
                                % so add to that
                                headORect(2) = headORect(2)-add;
                            else
                                % bottom edge instead
                                headORect(4) = headORect(4)+add;
                            end
                        end

                        % next, check if aspect ratio should be
                        % maintained
                        scaleFacs = [RectWidth(headORect)/RectWidth(headOriRect) RectHeight(headORect)/RectHeight(headOriRect)];
                        if ~isscalar(rIdx) && shiftIsDown
                            % we are dragging a corner, make
                            % non-max dimension consistent with
                            % scaling of max dimension
                            [scaleFac,i] = max(scaleFacs(mIdx));    % get largest scale fac
                            i=mod(i,2)+1;                           % get dimension's scaleFac is smaller
                            aspectr = RectWidth(headOriRect)/RectHeight(headOriRect);
                            switch i
                                case 1
                                    % horizontal should be adjusted
                                    newSize = RectHeight(headOriRect)*scaleFac*aspectr;
                                    if rIdx(i)==1
                                        % left edge needs changing
                                        headORect(1) = headORect(3)-newSize;
                                    else
                                        % right edge needs changing
                                        headORect(3) = headORect(1)+newSize;
                                    end
                                case 2
                                    % vertical
                                    newSize = RectWidth(headOriRect)*scaleFac/aspectr;
                                    if rIdx(i)==2
                                        % top edge needs changing
                                        headORect(2) = headORect(4)-newSize;
                                    else
                                        % bottom edge needs changing
                                        headORect(4) = headORect(2)+newSize;
                                    end
                            end
                        end
                    end

                    % now update scale factor of some of the
                    % visualizations
                    scaleFacs   = [RectWidth(headORect)/obj.scrInfo.resolution{2}(1) RectHeight(headORect)/obj.scrInfo.resolution{2}(2)];
                    facO        = min(scaleFacs);
                    refSzO      = ovalVSz*obj.scrInfo.resolution{2}(2)*facO;
                end
                refPosO     = updateHeadDragResize(headORect,obj.scrInfo.resolution{2},facO,headO,refSzO,obj.settings.UI.advcal.headCircleEdgeWidth);
                % also update cursor rects
                headRects   = getSelectionRects(headORect,3,obj.settings.UI.cursor);
                cursor.cursorRects(1:size(headRects,2)) = num2cell(headRects,1);
            end
            % update cursor look if needed
            cursor.update(mx,my);
            if (qDraggingHead || ~isnan(headResizingGrip)) && any(mouseRelease)
                % drag/resize finished, headORect already reflects
                % correct position/size, just update
                % dragging/resizing state
                qDraggingHead           = false;
                headResizingGrip        = nan;
            elseif any(mousePress)
                % don't care which button for now. determine if clicked on either
                % of the buttons
                if qSelectEyeMenuOpen || qSelectSnapMenuOpen
                    iIn = find(Titta.ui.inRect(mousePos,[currentMenuRects.' currentMenuBackRect.']),1);   % press on button is also in rect of whole menu, so we get multiple returns here in this case. ignore all but first, which is the actual menu button pressed
                    if ~isempty(iIn)
                        if qSelectEyeMenuOpen
                            if iIn<=3
                                currentMenuSel      = iIn;
                                qSelectedEyeChanged = currentEyeMenuItem~=currentMenuSel;
                                qToggleSelectEyeMenu= true;
                                qBreakOutOfDisplayLoop = true;
                            end
                        elseif qSelectSnapMenuOpen
                            if iIn==size(snapshots,1)+1
                                % save current state to new
                                % snapshot, don't close menu when
                                % doing so
                                qSaveSnapShot = true;
                            else
                                % load another snapshot
                                currentMenuSel          = iIn;
                                if currentSnapMenuItem~=currentMenuSel
                                    awaitingCalChangeType   = 'load';
                                    calLoadSource           = 'snapshot';
                                end
                                qToggleSelectSnapMenu   = true;
                            end
                            qBreakOutOfDisplayLoop = true;
                        end
                    else
                        if qSelectEyeMenuOpen
                            qToggleSelectEyeMenu    = true;
                        elseif qSelectSnapMenuOpen
                            qToggleSelectSnapMenu   = true;
                        end
                        qBreakOutOfDisplayLoop = true;
                    end
                end
                if ~(qSelectEyeMenuOpen || qSelectSnapMenuOpen) || qToggleSelectEyeMenu || qToggleSelectSnapMenu    % if menu not open or menu closing because pressed outside the menu, check if pressed any of these menu buttons
                    qInVisibleBut   = Titta.ui.inRect(mousePos,allButRects(:,[but.visible]));
                    qInBut          = false(1,size(allButRects,2));     % unpack to all buttons so we have stable IDs below
                    qInBut([but.visible]) = qInVisibleBut;
                    qOnHead         = Titta.ui.inRect(mousePos,headRects);
                    qOnFixTarget    = Titta.ui.inRect(mousePos,calValRectsSel);
                    if any(qOnHead)
                        % starting drag/resize of head
                        if qOnHead(end)
                            qDraggingHead       = true;
                            dragPos             = mousePos;
                        else
                            headResizingGrip    = find(qOnHead,1);  % sometimes due to rounding, there is slight overlap between corner and edge rects. Corners are first in rects, so this puts preference on corners
                        end
                        headOriRect             = headORect;
                    elseif any(qInBut)
                        if qInBut(1)
                            qToggleSelectEyeMenu= true;
                        elseif qInBut(2)
                            qToggleEyeImage     = true;
                        elseif qInBut(3)
                            qToggleStage        = true;
                        elseif qInBut(4)
                            status              = 1;
                            qDoneWithAdvancedCalib= true;
                        elseif qInBut(5)
                            qToggleSelectSnapMenu= true;
                        elseif qInBut(6)
                            if (strcmp(stage,'cal') && qHasAutoCal) || qHasAutoVal
                                qToggleAuto = true;
                            end
                        elseif qInBut(7)
                            qShowHead           = ~qShowHead;
                            qShowHeadToAll      = shiftIsDown;
                            qUpdateCursors      = true;
                        elseif qInBut(8)
                            qShowGaze           = ~qShowGaze;
                            qShowGazeToAll      = shiftIsDown;
                        elseif qInBut(9)
                            if qCanPlotVal && strcmp(stage,'val') && ~qAutoActive
                                qShowPlotOverlay    = true;
                            end
                        elseif qInBut(10)
                            if shiftIsDown
                                % toggle auto calibration mode
                                qAutoCalibrate = ~qAutoCalibrate;
                            else
                                qProcessDoCal = true;
                            end
                        elseif qInBut(11)
                            qProcessClearCal = true;
                        end
                        qBreakOutOfDisplayLoop = true;
                    elseif any(qOnFixTarget)
                        which                   = find(qOnFixTarget,1);
                        if shiftIsDown
                            cancelOrDiscardPoint = which;
                        elseif ~ismember(pointsP(which,end),[2 3 4])
                            % clicked point is not in enqueued,
                            % displaying or collecting status:
                            % enqueue
                            pointList(1,end+1) = which; %#ok<AGROW>
                            pointsP(which,end) = 4; % status: enqueued
                            qUpdatePointHover  = true;
                            qBreakOutOfDisplayLoop = true;
                        end
                    end
                end
            elseif any(keyPress)
                keys = KbName(keyPress);
                if iscell(keys)
                    % multiple keys pressed at exactly the same
                    % time. We're handling only the first, else
                    % logic below becomes impossible (what if
                    % 'shift' and '+=' pressed at the same time?,
                    % should be processed as {'shift','+','='}, but
                    % i can't write the logic to pull that appart..
                    keys = keys{1};
                end

                % these key combinations should always be
                % available, and override anything the user has set
                % or other logic below
                if any(strcmpi(keys,'escape')) && shiftIsDown
                    status = -5;
                    qDoneWithAdvancedCalib = true;
                    qBreakOutOfDisplayLoop = true;
                elseif any(strcmpi(keys,'s')) && shiftIsDown
                    % skip calibration
                    status = 2;
                    qDoneWithAdvancedCalib = true;
                    qBreakOutOfDisplayLoop = true;
                elseif any(strcmpi(keys,'d')) && shiftIsDown
                    % take screenshot
                    takeScreenshot(wpnt(1));
                elseif any(strcmpi(keys,'o')) && shiftIsDown
                    % take screenshot of operator screen
                    takeScreenshot(wpnt(2));
                end

                % user-defined accelerators and other logic
                if qSelectEyeMenuOpen || qSelectSnapMenuOpen
                    if any(strcmpi(keys,'escape')) || (qSelectEyeMenuOpen && any(strcmpi(keys,obj.settings.UI.button.advcal.changeEye.accelerator))) || (qSelectSnapMenuOpen && any(strcmpi(keys,obj.settings.UI.button.advcal.snapshot.accelerator)))
                        if qSelectEyeMenuOpen
                            qToggleSelectEyeMenu    = true;
                        elseif qSelectSnapMenuOpen
                            qToggleSelectSnapMenu   = true;
                        end
                        qBreakOutOfDisplayLoop = true;
                    elseif any(ismember(keys,'123456789+'))    % key 1 is '1!', for instance, so check if first character is 1 instead of strcmp
                        qWhich      = ismember(keys,'123456789+');
                        requested   = str2double(keys(qWhich));
                        if qSelectEyeMenuOpen
                            if requested<=3
                                currentMenuSel      = requested;
                                qSelectedEyeChanged = currentEyeMenuItem~=currentMenuSel;
                                qToggleSelectEyeMenu= true;
                                qBreakOutOfDisplayLoop = true;
                            end
                        elseif qSelectSnapMenuOpen
                            if isnan(requested) && strcmp(keys(qWhich),'+')
                                % save current state to new
                                % snapshot, don't close menu when
                                % doing so
                                qSaveSnapShot = true;
                            elseif requested<=size(snapshots,1)
                                % load another snapshot
                                currentMenuSel          = requested;
                                if currentSnapMenuItem~=currentMenuSel
                                    awaitingCalChangeType   = 'load';
                                    calLoadSource           = 'snapshot';
                                end
                                qToggleSelectSnapMenu   = true;
                            end
                            qBreakOutOfDisplayLoop = true;
                        end
                    elseif any(ismember(lower(keys),{'kp_enter','return','enter'})) % lowercase versions of possible return key names (also include numpad's enter)
                        if qSelectEyeMenuOpen
                            qSelectedEyeChanged = currentEyeMenuItem~=currentMenuSel;
                            qToggleSelectEyeMenu= true;
                        elseif qSelectSnapMenuOpen
                            if currentMenuSel==size(snapshots,1)+1
                                % save current state to new
                                % snapshot, don't close menu when
                                % doing so
                                qSaveSnapShot = true;
                            else
                                % load another snapshot
                                if currentSnapMenuItem~=currentMenuSel
                                    awaitingCalChangeType   = 'load';
                                    calLoadSource           = 'snapshot';
                                end
                                qToggleSelectSnapMenu   = true;
                            end
                        end
                        qBreakOutOfDisplayLoop = true;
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
                                qBreakOutOfDisplayLoop = true;
                            end
                        elseif any(cellfun(@(x) ~isempty(strfind(lower(x(1:min(4,end))),'down')),keys))
                            % down key
                            if (qSelectEyeMenuOpen && currentMenuSel<3) || (qSelectSnapMenuOpen && currentMenuSel<=size(snapshots,1))   % NB: snapshots menu goes to number of snapshots+1
                                currentMenuSel   = currentMenuSel+1;
                                qChangeMenuArrow = true;
                                qBreakOutOfDisplayLoop = true;
                            end
                        end
                    end
                else
                    if any(strcmpi(keys,'escape'))
                        if qDraggingHead || ~isnan(headResizingGrip)
                            % cancel drag/resize of head display
                            qDraggingHead       = false;
                            headResizingGrip    = nan;
                            headORect           = headOriRect;
                            scaleFacs           = [RectWidth(headORect)/obj.scrInfo.resolution{2}(1) RectHeight(headORect)/obj.scrInfo.resolution{2}(2)];
                            facO                = min(scaleFacs);
                            refSzO              = ovalVSz*obj.scrInfo.resolution{2}(2)*facO;
                            refPosO             = updateHeadDragResize(headORect,obj.scrInfo.resolution{2},facO,headO,refSzO,obj.settings.UI.advcal.headCircleEdgeWidth);
                            qUpdateCursors      = true;
                            qBreakOutOfDisplayLoop = true;
                        elseif ~isempty(pointList) || ~isnan(whichPoint)
                            qDoneSomething = false;
                            % cancel all queued points
                            for p=1:length(pointList)
                                % reset to previous state
                                pointsP(pointList(p),end) = pointsP(pointList(p),end-1);
                                qDoneSomething = true;
                            end
                            % clear list of enqueued points
                            pointList = [];

                            % if currently showing point but not
                            % yet trying to collect, cancel as well
                            if ~isnan(whichPoint) && pointsP(whichPoint,end)==2
                                cancelOrDiscardPoint = whichPoint;
                            end
                            if qDoneSomething
                                qUpdatePointHover = true;
                                qBreakOutOfDisplayLoop = true;
                            end
                        end
                    elseif any(ismember(keys,'123456789'))    % key 1 is '1!', for instance, so check if first character is 1 instead of strcmp
                        % calibration/validation point
                        qWhich      = ismember(keys,'123456789');
                        requested   = str2double(keys(qWhich));
                        if requested<=size(pointsP,1)
                            if shiftIsDown
                                cancelOrDiscardPoint = requested;
                            elseif ~ismember(pointsP(requested,end),[2 3 4])
                                % point is not in enqueued,
                                % displaying or collecting status:
                                % enqueue
                                pointList(1,end+1)      = requested; %#ok<AGROW>
                                pointsP(requested,end)  = 4; % status: enqueued
                                qUpdatePointHover       = true;
                                qBreakOutOfDisplayLoop = true;
                            end
                        end
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.continue.accelerator)) && ~shiftIsDown
                        status = 1;
                        qDoneWithAdvancedCalib= true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.changeEye.accelerator)) && qCanDoMonocularCalib && ~shiftIsDown
                        qToggleSelectEyeMenu= true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.toggEyeIm.accelerator)) && qHasEyeIm && ~shiftIsDown
                        qToggleEyeImage     = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.calval.accelerator)) && ~shiftIsDown
                        qToggleStage        = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.snapshot.accelerator)) && ~shiftIsDown
                        qToggleSelectSnapMenu = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.toggHead.accelerator))
                        qShowHead           = ~qShowHead;
                        qShowHeadToAll      = shiftIsDown;
                        qUpdateCursors      = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.toggGaze.accelerator))
                        qShowGaze           = ~qShowGaze;
                        qShowGazeToAll      = shiftIsDown;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.toggAuto.accelerator)) && ((strcmp(stage,'cal') && qHasAutoCal) || qHasAutoVal)
                        qToggleAuto = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.toggPlot.accelerator)) && ~shiftIsDown && qCanPlotVal && strcmp(stage,'val') && ~qAutoActive
                        qShowPlotOverlay    = true;
                        qBreakOutOfDisplayLoop = true;
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.calibrate.accelerator)) && strcmp(stage,'cal')
                        if shiftIsDown
                            % toggle auto calibration mode
                            qAutoCalibrate = ~qAutoCalibrate;
                        else
                            qProcessDoCal = true;
                        end
                    elseif any(strcmpi(keys,obj.settings.UI.button.advcal.discard.accelerator)) && strcmp(stage,'cal') && ~shiftIsDown
                        qProcessClearCal = true;
                    end
                end
            end
            % toggle auto if wanted
            if qToggleAuto
                qAutoActive         = ~qAutoActive;
                if isa(obj.settings.advcal.(stage).pointNotifyFunction,'function_handle') && obj.settings.advcal.(stage).useExtendedNotify
                    state = 'deactivate';
                    if qAutoActive
                        state = 'activate';
                    end
                    obj.settings.advcal.(stage).pointNotifyFunction(obj,[],[],[],stage,sprintf('%s_%s',stage,state),[]);
                end
                % no plot button when auto is active
                oldState = but(9).visible;
                if qAutoActive
                    but(9).visible = false;
                elseif qCanPlotVal
                    but(9).visible = obj.settings.UI.button.advcal.toggPlot.visible;
                end
                if but(9).visible~=oldState
                    qUpdateCursors = true;
                    qBreakOutOfDisplayLoop = true;
                end
                qToggleAuto = false;
            end
            % process point discard or collection cancel
            if ~isscalar(cancelOrDiscardPoint) || ~isnan(cancelOrDiscardPoint)
                qDoneSomething = false;
                for p=1:length(cancelOrDiscardPoint)
                    cdp = cancelOrDiscardPoint(p);
                    % if point is enqueued, cancel it
                    qInList = pointList==cdp;
                    if any(qInList)
                        % reset to previous state
                        pointsP(pointList(qInList),end) = pointsP(pointList(qInList),end-1);
                        qDoneSomething = true;
                        % clear from list of enqueued points
                        pointList(qInList) = []; %#ok<AGROW>
                    end

                    % if currently showing point but not
                    % yet trying to collect, cancel as well
                    if ~isnan(whichPoint) && whichPoint==cdp && pointsP(whichPoint,end)==2
                        frameMsg = sprintf('POINT OFF %d (%.0f %.0f), cancelled',whichPoint,pointsP(whichPoint,3:4));
                        if strcmp(stage,'cal')
                            out.attempt{kCal}.cal{calAction}.wasCancelled = true;
                        else
                            out.attempt{kCal}.val{valAction}.wasCancelled = true;
                        end
                        % reset to previous state
                        pointsP(whichPoint,end) = pointsP(whichPoint,end-1);
                        whichPoint = nan;
                        % reset calibration point drawer
                        % function
                        if ~qAutoActive
                            drawFunction(wpnt(1),'sequenceCleanUp',nan,nan,nan,nan);
                        end
                        qDoneSomething = true;
                    end

                    % if point already collected or currently being
                    % collected, enqueue a discard for it
                    if ismember(pointsP(cdp,end),[1 3])
                        if ~ismember(cdp,discardList)
                            discardList = [discardList cdp]; %#ok<AGROW>
                            if strcmp(stage,'val')
                                % set whichPoint to nan so its
                                % processed immediately. For cal
                                % this is only possible once the
                                % calibration_collect has returned,
                                % and not setting whichPoint is nan
                                % here means the discard is only
                                % launched when that is the case
                                whichPoint = nan;
                            end
                        end
                        qDoneSomething = true;
                    end
                end

                cancelOrDiscardPoint = nan;
                if qDoneSomething
                    % done, break from draw loop
                    qUpdatePointHover = true;
                    qBreakOutOfDisplayLoop = true;
                end
            end
            % see if we should do a calibration action, if
            % requested
            if qProcessDoCal
                if strcmp(stage,'cal') && isempty(awaitingCalChangeType) && ~any(pointsP(:,end)>1) && isempty(pointList) && ~isequal(pointsP(:,end),pointStateLastCal) && isempty(discardList)
                    % if in calibration mode and no
                    % further calibration points queued
                    % up for collection or discarding
                    % and current point state is
                    % different from the one during the
                    % last calibration -> make a new
                    % calibration.
                    qUpdateCalStatusText    = true;
                    pointStateLastCal       = pointsP(:,end);
                    if all(pointsP(:,end)==0)
                        % no data for any points. Clear
                        % current calibration.
                        qProcessClearCal = true;
                    else
                        % there is data for at least
                        % some points
                        calibrationStatus       = 2;
                        awaitingCalChangeType   = 'compute';
                        obj.calibrationClock    = tic;
                        obj.buffer.calibrationComputeAndApply();
                    end
                end
                qProcessDoCal = false;
            end
            if qProcessClearCal
                % We clear the current calibration by leaving and
                % reentering calibration mode
                if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                    obj.doEnterCalibrationMode();
                end
                qNewCal     = true;
                qClearState = true;
                % if wanted, notify user callback of calibration
                % clearing result
                if isa(obj.settings.advcal.cal.pointNotifyFunction,'function_handle') && obj.settings.advcal.cal.useExtendedNotify
                    obj.settings.advcal.cal.pointNotifyFunction(obj,[],[],[],stage,'cal_cleared',[]);
                end
                qUpdateCalStatusText    = true;
                qProcessClearCal = false;
            end
            % check if hovering over point for which we have info,
            % and no menus open
            iIn = find(Titta.ui.inRect(mousePos,calValRectsHover));
            if ~isempty(iIn) && ~qSelectSnapMenuOpen && ~qSelectEyeMenuOpen
                % see if new point
                if pointToShowInfoFor~=iIn
                    openInfoForPoint = iIn;
                    qBreakOutOfDisplayLoop = true;
                end
            elseif ~isnan(pointToShowInfoFor)
                % stop showing info
                pointToShowInfoFor = nan;
                qBreakOutOfDisplayLoop = true;
            end
            % break out of draw loop if there are texts to update
            if qUpdateCalStatusText || qUpdateAutoStatusText
                qBreakOutOfDisplayLoop = true;
            end
            % if awaiting calibration status change, break out of
            % draw loop to check for state change
            if ~isempty(awaitingCalChangeType)
                qBreakOutOfDisplayLoop = true;
            end
            if qBreakOutOfDisplayLoop
                break;
            end
        end
    end

    % return selected cal
    out.status      = status;
    out.selectedCal = [kCal getLastAdvancedCal(out.attempt{kCal})];

    % if wanted, notify user callback that this routine is being
    % exited
    if isa(obj.settings.advcal.(stage).pointNotifyFunction,'function_handle') && obj.settings.advcal.(stage).useExtendedNotify
        obj.settings.advcal.(stage).pointNotifyFunction(obj,[],[],[],stage,[stage '_finished'],out);
    end

    % clean up
    drawFunction(wpnt(1),'fullCleanUp',nan,nan,nan,nan);    % make sure calibration display gets a change to tear down whatever it has allocated
    HideCursor;
    obj.buffer.stop('positioning');
    obj.buffer.stop('gaze');
    obj.sendMessage('STOP ADVANCED CALIBRATION ROUTINE');
    obj.buffer.clear('positioning');                % this one is not meant to be kept around (useless as it doesn't have time stamps). So just clear completely.
    if qHasEyeIm
        obj.buffer.stop('eyeImage');
        obj.closeEyeTextures();
        % NB: buffer is cleared below by the clearAllBuffers() call
    end
    if obj.buffer.hasStream('externalSignal')
        obj.buffer.stop('externalSignal');
    end

    out.allData   = obj.consumeAllData(startT);
    obj.stopRecordAll();
    obj.clearAllBuffers(startT);                    % clean up data buffers
end

function [headRects,headCursors] = getSelectionRects(headORect,margin,cursors)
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

function refPosO = updateHeadDragResize(headRect,scrRes,fac,headO,refSzO,headCircleEdgeWidth)
scaleFacs   = [RectWidth(headRect)/scrRes(1) RectHeight(headRect)/scrRes(2)];
if scaleFacs(1)<=scaleFacs(2)
    extraOff = (RectHeight(headRect)-scrRes(2)*scaleFacs(1))/2;
    headO.allPosOff = headRect(1:2)+[0 extraOff];
else
    extraOff = (RectWidth(headRect)-scrRes(1)*scaleFacs(2))/2;
    headO.allPosOff = headRect(1:2)+[extraOff 0];
end

refPosO         = scrRes/2*fac;
refPosO         = refPosO+headO.allPosOff;


headO.refSz     = refSzO;
headO.rectWH    = scrRes*fac;
headO.headCircleEdgeWidth = headCircleEdgeWidth*fac;
end

function whichCal = getLastAdvancedCal(attempt)
% no valid calibration: denoted by cal==0. NB: nan (used at start for
% [attempt cal]) means that no attempt was selected at all
whichCal = 0;
if hasValue(attempt,'cal')
    for c=length(attempt.cal):-1:1
        if hasValue(attempt.cal{c},'computeResult') && ~isempty(attempt.cal{c}.computeResult.points)
            whichCal = c;
            break;
        end
    end
end
end

function pointIdxs = getWhichCalibrationPoints(allPointsNormPos,calResultPoints)
pointIdxs = [];
for p=1:length(calResultPoints)
    qPoint      = sum(abs(bsxfun(@minus,allPointsNormPos,calResultPoints(p).position(:).'))<0.0001,2)==2;
    assert(sum(qPoint)==1,'unknown or not unique calibration point: [%s]',num2str(calResultPoints(p).position(:).'));
    pointIdxs   = [pointIdxs find(qPoint)]; %#ok<AGROW>
end
end

function cals = collectCalsForSave(out,toSave,cPointsP)
kCal    = toSave(1);
whichCal= toSave(2);
idxs    = nan(1,size(cPointsP,1));
count   = 0;
% find cal actions for points
for c=whichCal:-1:1
    idx = out.attempt{kCal}.cal{c}.point(1);
    if isnan(idxs(idx)) && ~out.attempt{kCal}.cal{c}.wasCancelled && ~out.attempt{kCal}.cal{c}.wasDiscarded && ((hasValue(out.attempt{kCal}.cal{c},'collectStatus') && out.attempt{kCal}.cal{c}.collectStatus.status==0) || (hasValue(out.attempt{kCal}.cal{c},'discardStatus') && out.attempt{kCal}.cal{c}.discardStatus.status==0))
        idxs(idx)   = c;
        count       = count+1;
    end
end
% copy over in chronological order
fields = {'point','timestamp','wasCancelled','wasDiscarded','collectStatus','discardStatus'};
[~,i] = sort(idxs);
cals = cell(1,count);
for c=1:count
    cals{c} = newCalRecord('advancedCal');
    for f=1:length(fields)
        if isfield(out.attempt{kCal}.cal{idxs(i(c))},fields{f})
            cals{c}.(fields{f}) = out.attempt{kCal}.cal{idxs(i(c))}.(fields{f});
        end
    end
end
% calibration data, etc
if count
    cals{end}.computeResult  = out.attempt{kCal}.cal{whichCal}.computeResult;
    cals{end}.computedCal    = out.attempt{kCal}.cal{whichCal}.computedCal;
    cals{end}.calibratedEyes = Titta.snapshotEyes(out.attempt{kCal}.cal{whichCal});
end
end
