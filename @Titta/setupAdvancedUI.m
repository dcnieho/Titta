function ui = setupAdvancedUI(obj,wpnt,controller)
    % Set up everything needed for showing the advanced calibration
    % interface: buttons, menus, points, colors, head displays and the state
    % of the interface itself. The state of the calibration is not in here,
    % see Titta.calibration.detail.AdvancedCalState

    % get eye tracker capabilities
    ui.qHasEyeIm            = obj.buffer.hasStream('eyeImage');
    ui.qCanDoMonocularCalib = obj.hasCap('CanDoMonocularCalibration');
    ui.hasAuto.cal          = ~isempty(controller) && controller.canControl('calibration');
    ui.hasAuto.val          = ~isempty(controller) && controller.canControl('validation');

    % setup live data visualization
    ui.nDataPointLiveView   = ceil(obj.settings.UI.advcal.gazeHistoryDuration*obj.settings.freq);

    % setup head position visualization
    ui.head.ovalVSz = .15;
    ui.head.facO    = obj.settings.UI.advcal.headScale;
    ui.head.refSzP  = ui.head.ovalVSz*obj.scrInfo.resolution{1}(2);
    ui.head.refSzO  = ui.head.ovalVSz*obj.scrInfo.resolution{2}(2)*ui.head.facO;
    [ui.headP,ui.head.refPosP] = setupHead(obj,wpnt(1),'advcal',ui.head.refSzP,obj.scrInfo.resolution{1}, 1          ,true);
    [ui.headO,ui.head.refPosO] = setupHead(obj,wpnt(2),'advcal',ui.head.refSzO,obj.scrInfo.resolution{2},ui.head.facO,false);
    % setup head position screen (centered, can be dragged to move)
    if isempty(obj.settings.UI.advcal.headPos)
        headCenter  = obj.scrInfo.center{end};
    else
        headCenter  = obj.settings.UI.advcal.headPos(1:2).*obj.scrInfo.resolution{2};
    end
    ui.head.rect        = CenterRectOnPoint([0 0 obj.scrInfo.resolution{2}*ui.head.facO],headCenter(1),headCenter(2));
    ui.headO.allPosOff  = ui.head.rect(1:2);
    ui.head.refPosO     = ui.head.refPosO+ui.head.rect(1:2);

    % setup text for buttons
    Screen('TextFont',  wpnt(end), obj.settings.UI.button.advcal.text.font, obj.settings.UI.button.advcal.text.style);
    Screen('TextSize',  wpnt(end), obj.settings.UI.button.advcal.text.size);

    % set up buttons
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,wpnt(end)));
    ui.but(1)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.changeEye, ui.qCanDoMonocularCalib  , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(2)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggEyeIm,       ui.qHasEyeIm       , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(3)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.calval   ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(4)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.continue ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(5)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.snapshot ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(6)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggAuto ,       (ui.hasAuto.cal || ui.hasAuto.val)        , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(7)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggHead ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(8)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggGaze ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(9)  = Titta.ui.PTBButton(obj.settings.UI.button.advcal.toggPlot ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(10) = Titta.ui.PTBButton(obj.settings.UI.button.advcal.calibrate,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);
    ui.but(11) = Titta.ui.PTBButton(obj.settings.UI.button.advcal.discard  ,         true          , wpnt(end), funs, obj.settings.UI.button.advcal.margins);

    % position them
    buttonOff   = [obj.scrInfo.resolution{end}(1)*0.04 obj.scrInfo.resolution{end}(2)*0.012];
    % 1. below screen
    butRectsBase= cat(1,ui.but([ui.but(1:6).visible]).rect);
    if ~isempty(butRectsBase)
        yposBase    = obj.scrInfo.resolution{end}(2)-8;
        buttonWidths= butRectsBase(:,3)-butRectsBase(:,1);
        totWidth    = sum(buttonWidths)+(length(buttonWidths)-1)*buttonOff(1);
        xpos        = [zeros(size(buttonWidths)).'; buttonWidths.']+[0 ones(1,length(buttonWidths)-1); zeros(1,length(buttonWidths))]*buttonOff(1);
        xpos        = cumsum(xpos(:))-totWidth/2+obj.scrInfo.resolution{end}(1)/2;
        butRects(:,[1 3]) = [xpos(1:2:end) xpos(2:2:end)];
        butRects(:,2)     = yposBase-butRectsBase(:,4)+butRectsBase(:,2);
        butRects(:,4)     = yposBase;
        idx = find((1:length(ui.but))<=6&[ui.but.visible]);
        for b=1:length(idx)
            ui.but(idx(b)).rect = butRects(b,:);
        end
    end

    % 2. left side
    prevPos = nan;
    for b=10:11
        if ui.but(b).visible
            % position it
            if isnan(prevPos)
                prevPos = OffsetRect(ui.but(b).rect,-ui.but(b).rect(1)+5,-ui.but(b).rect(2)+5);
            else
                yPos    = prevPos(4)-ui.but(b).rect(2)+buttonOff(2);
                prevPos = OffsetRect(ui.but(b).rect,-ui.but(b).rect(1)+5,yPos);
            end
            ui.but(b).rect = prevPos;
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
    maxButWidth = max(ui.but(10).rect(3)-ui.but(10).rect(1),ui.but(11).rect(3)-ui.but(11).rect(1));
    but7Mid = (valLeftEdge+maxButWidth)/2;
    but8Mid = obj.scrInfo.resolution{end}(1)-but7Mid;

    if ui.but(7).visible
        but7Width = ui.but(7).rect(3)-ui.but(7).rect(1);
        ui.but(7).rect     = OffsetRect(ui.but(7).rect,-ui.but(7).rect(1)+but7Mid-but7Width/2,-ui.but(7).rect(2)+5);
    end
    if ui.but(8).visible
        but8Width = ui.but(8).rect(3)-ui.but(8).rect(1);
        ui.but(8).rect     = OffsetRect(ui.but(8).rect,-ui.but(8).rect(1)+but8Mid-but8Width/2,-ui.but(8).rect(2)+5);
    end
    % position button 9 right of 8, moving 8 inwards if needed to
    % fit on screen
    butWidth  = ui.but(9).rect(3)-ui.but(9).rect(1);
    rightEdge = ui.but(8).rect(3)+buttonOff(1)+butWidth;
    if rightEdge>obj.scrInfo.resolution{end}(1)
        moveLeft = rightEdge-obj.scrInfo.resolution{end}(1);
        ui.but(8).rect = OffsetRect(ui.but(8).rect,-moveLeft,0);
    end
    ui.but(9).rect = OffsetRect(ui.but(9).rect,-ui.but(9).rect(1)+ui.but(8).rect(3)+buttonOff(1),-ui.but(9).rect(2)+5);


    % get all butRects, needed below in script
    ui.allButRects = cat(1,ui.but.rect).';

    % check shiftable button accelerators do not conflict with
    % built in ones
    assert(~ismember(obj.settings.UI.button.advcal.toggHead .accelerator,{'escape','s','d','o'}), 'settings.UI.button.advcal.toggHead.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')
    assert(~ismember(obj.settings.UI.button.advcal.toggGaze .accelerator,{'escape','s','d','o'}), 'settings.UI.button.advcal.toggGaze.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')
    assert(~ismember(obj.settings.UI.button.advcal.calibrate.accelerator,{'escape','s','d','o'}),'settings.UI.button.advcal.calibrate.accelerator cannot be one of ''escape'', ''s'', ''d'', or ''o'', that would conflict with built-in accelerators')

    % setup menus
    ui.menu.margin      = 10;
    ui.menu.pad         = 3;
    ui.menu.elemHeight  = 45;
    if ui.qCanDoMonocularCalib
        Screen('TextFont', wpnt(end), obj.settings.UI.advcal.menu.text.font, obj.settings.UI.advcal.menu.text.style);
        Screen('TextSize', wpnt(end), obj.settings.UI.advcal.menu.text.size);
        [ui.eyeMenu.backRect,ui.eyeMenu.rects] = advancedMenuRects(3,300,ui.menu,obj.scrInfo.center{end});
        strs = {'(1) both eyes','(2) left eye','(3) right eye'};
        for c=1:3
            ui.eyeMenu.cache(c) = obj.getTextCache(wpnt(end),strs{c},ui.eyeMenu.rects(c,:),'baseColor',obj.settings.UI.advcal.menu.text.color);
        end
    end
    ui.menu.open        = '';       % 'eye' or 'snap' if a menu is open
    ui.menu.backRect    = [];
    ui.menu.rects       = [];
    ui.menu.cache       = [];
    ui.menu.sel         = 0;        % item with the arrow
    ui.menu.activeItem  = [];       % which item is the current state
    ui.menu.arrowCache  = [];
    ui.menu.qUpdateArrow= false;
    ui.menu.qUpdate     = false;    % contents need updating

    % fixation targets on operator screen, and text caches for numbering them
    off = obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.7/2*[1 1]*sqrt(2)/2;
    Screen('TextFont', wpnt(end), obj.settings.UI.advcal.fixPoint.text.font, obj.settings.UI.advcal.fixPoint.text.style);
    Screen('TextSize', wpnt(end), max(round(obj.settings.UI.advcal.fixPoint.text.size*obj.scrInfo.sFac),4));
    for stage={'cal','val'}
        s       = stage{1};
        pos     = bsxfun(@times,obj.settings.advcal.(s).pointPos,obj.scrInfo.resolution{1});
        pointsO = bsxfun(@plus,pos*obj.scrInfo.sFac,obj.scrInfo.offset);
        cache   = {};
        for p=size(pointsO,1):-1:1
            r           = [pointsO(p,:) pointsO(p,:)]+[off off];
            cache{p}    = obj.getTextCache(wpnt(end), num2str(p),r,'baseColor',obj.settings.UI.advcal.fixPoint.text.color,'xalign','left','yalign','top');
        end
        ui.stagePoints.(s) = struct('pos',pointsO, 'cache',{cache});
    end
    ui.fixPointRectSzSel    = obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.5;
    ui.fixPointRectSzHover  = 80*obj.scrInfo.sFac;

    % prep colors
    ui.clr.bgP              = obj.getColorForWindow(obj.settings.advcal.bgColor,wpnt(1));
    ui.clr.bgO              = obj.getColorForWindow(obj.settings.UI.advcal.bgColor,wpnt(2));
    ui.clr.eyes             = cellfun(@(x) obj.getColorForWindow(x,wpnt(end)),obj.settings.UI.advcal.eyeColors,'uni',false);
    ui.clr.menuBg           = obj.getColorForWindow(obj.settings.UI.advcal.menu.bgColor,wpnt(end));
    ui.clr.menuItem         = obj.getColorForWindow(obj.settings.UI.advcal.menu.itemColor      ,wpnt(end));
    ui.clr.menuItemActive   = obj.getColorForWindow(obj.settings.UI.advcal.menu.itemColorActive,wpnt(end));
    ui.clr.disabled         = obj.getColorForWindow([127 127 127 160],wpnt(end));
    ui.clr.hoverBg          = obj.getColorForWindow(obj.settings.UI.advcal.hover.bgColor,wpnt(end));
    ui.clr.refP             = obj.getColorForWindow(obj.settings.UI.advcal.participant.refCircleClr,wpnt(1));
    ui.clr.refO             = obj.getColorForWindow(obj.settings.UI.advcal.refCircleClr,wpnt(2));
    ui.clr.headBgO          = obj.getColorForWindow(obj.settings.UI.advcal.hover.bgColor,wpnt(2));
    for w=length(wpnt):-1:1
        ui.clr.onlineGaze(:,w) = cellfun(@(x) obj.getColorForWindow(x,wpnt(w)),obj.settings.UI.advcal.onlineGaze.eyeColors,'uni',false);
    end
    % colors denoting point state, for failed (-1), not collected (0),
    % collected (1), displaying (2), collecting (3), enqueued (4) and
    % discarding (5)
    ui.pointClrs            = [255 0 0; 200 200 200; 0 255 0; 131 177 255; 0 0 255; 0 255 255; 188 61 18];

    % state of the interface
    % 1. head display
    ui.head.show            = obj.settings.UI.advcal.showHead;
    ui.head.showToAll       = obj.settings.UI.advcal.participant.showHead;
    ui.head.circVerts       = genCircle(200);
    ui.head.qDragging       = false;
    ui.head.dragPos         = [];
    ui.head.resizingGrip    = nan;  % denotes which corner/edge is being dragged for resize action, nan if none currently active
    ui.head.oriRect         = [];
    ui.head.selRects        = [];
    % 2. eye images
    ui.eyeIm.qToggle        = obj.settings.UI.advcal.showEyeImages;     % if wanted, toggles eye images on
    ui.eyeIm.show           = false;
    ui.eyeIm.startTime      = [];
    ui.eyeIm.margin         = obj.settings.UI.advcal.eyeImageMargin;
    ui.eyeIm.szs            = zeros(2,4);
    ui.eyeIm.poss           = zeros(2,4);
    ui.eyeIm.rectLocal      = zeros(4,4);
    ui.eyeIm.rect           = zeros(4,4);
    ui.eyeIm.canvasPoss     = zeros(4,2);
    ui.eyeIm.basePos        = round(obj.scrInfo.resolution{end}(2)*.95);
    if any([ui.but(1:6).visible])
        ui.eyeIm.basePos    = min(ui.allButRects(2,[ui.but(1:6).visible]));
    end
    % setup canvas positions if needed
    ui.eyeIm.qDrawValidity  = ~isempty(obj.eyeImageCanvasSize);         % NB: we have a canvas only for some eye trackers
    if ui.eyeIm.qDrawValidity
        yPos = ui.eyeIm.basePos-ui.eyeIm.margin-obj.eyeImageCanvasSize(2);
        ui.eyeIm.canvasPoss(:,1) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)-obj.eyeImageCanvasSize(1)-ui.eyeIm.margin/2,yPos).';
        ui.eyeIm.canvasPoss(:,2) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)                          +ui.eyeIm.margin/2,yPos).';
    end
    % 3. online gaze
    ui.gaze.show            = obj.settings.UI.advcal.showGaze;
    ui.gaze.showToAll       = false;
    % 4. info about points
    ui.hover.point          = nan;      % point for which info is shown
    ui.hover.qUpdate        = false;
    ui.hover.cache          = [];
    ui.hover.rect           = [];
    % 5. calibration/validation data
    ui.linesForPoints       = {};
    ui.valInfoTopTextCache  = [];
    ui.calTextCache         = [];
    ui.qCanPlotVal          = false;
    ui.qShowPlot            = false;    % show plot overlay
    % 6. controller status
    ui.auto.statusText      = '';
    ui.auto.qUpdate         = false;
    ui.auto.qForceUpdate    = false;
    ui.auto.cache           = [];
    % 7. what the interface currently displays
    ui.stage                = '';
    ui.eye                  = '';
    ui.selRects             = [];
    ui.hoverRects           = [];
    ui.cursor               = [];
    ui.qUpdateCursors       = true;
    ui.qUpdate              = true;     % something changed, call updateAdvancedUI
    ui.mousePos             = [0 0];
end
