function ui = drawAdvancedUI(obj,wpnt,ui,state,controller,tick)
    % Draw one frame of the advanced calibration interface, except for the
    % point shown to the participant
    pointsO = ui.stagePoints.(state.stage).pos;

    % get eye data if needed
    if ui.gaze.show || ui.head.show || ui.gaze.showToAll || (ui.eyeIm.show && ui.eyeIm.qDrawValidity)
        if ~ui.gaze.show
            eyeData     = obj.buffer.peekN('gaze',1);
        else
            eyeData     = obj.buffer.peekN('gaze',ui.nDataPointLiveView);
        end
    end
    % per frame updates
    eyes = Titta.eyeMask(obj.calibrationEye);
    if strcmp(state.stage,'val'), eyes = eyes & Titta.getEyesToUse(obj); end
    if ui.gaze.showToAll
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
    if ui.head.show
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
        ui.headO.update(inp{:});
        if ui.head.showToAll
            ui.headP.update(inp{:});
        end
    end

    % prep eye image
    if ui.qHasEyeIm && ui.eyeIm.show
        % get eye image
        if ~obj.settings.advcal.doRecordEyeImages
            eyeIm       = obj.buffer.consumeTimeRange('eyeImage',ui.eyeIm.startTime);  % from start time onward (default third argument: now)
        else
            eyeIm       = obj.buffer.peekN('eyeImage',8);    % peek (up to) last eight from end (so we certainly have some for each camera and region), keep them in buffer
        end
        [ui.eyeIm.szs,ui.eyeIm.poss,ui.eyeIm.rectLocal]  = ...
            obj.uploadImages(eyeIm,ui.eyeIm.szs,ui.eyeIm.poss,ui.eyeIm.rectLocal,wpnt(end));

        % update eye image locations if size of returned eye image changed
        if isempty(obj.eyeImageCanvasSize) && (any(ui.eyeIm.szs(:,1).'~=diff(reshape(ui.eyeIm.rect(:,1),2,2))) || any(ui.eyeIm.szs(:,3).'~=diff(reshape(ui.eyeIm.rect(:,3),2,2))))
            ui.eyeIm.rect(:,1) = OffsetRect([0 0 ui.eyeIm.szs(:,1).'],obj.scrInfo.center{end}(1)-ui.eyeIm.szs(1,1)-ui.eyeIm.margin/2,ui.eyeIm.basePos-ui.eyeIm.margin-ui.eyeIm.szs(2,1)).';
            ui.eyeIm.rect(:,3) = OffsetRect([0 0 ui.eyeIm.szs(:,3).'],obj.scrInfo.center{end}(1)            +ui.eyeIm.margin/2,ui.eyeIm.basePos-ui.eyeIm.margin-ui.eyeIm.szs(2,3)).';
        elseif ~isempty(obj.eyeImageCanvasSize)
            % turn canvas-local eye image locations into
            % screen locations
            for p=1:size(ui.eyeIm.rectLocal,2)
                camIdx = abs(ceil(p/2)-3);  % [1 2] -> 1 -> 2, [3 4] -> 2 -> 1: flip 1<->2 at end because cam 1 is right camera, cam 2 left camera
                ui.eyeIm.rect(:,p) = ui.eyeIm.rectLocal(:,p)+ui.eyeIm.canvasPoss([1 2 1 2],camIdx);
            end
        end
    end

    % drawing
    Screen('FillRect', wpnt(1), ui.clr.bgP);
    Screen('FillRect', wpnt(2), ui.clr.bgO);
    % draw text with validation accuracy etc info
    if ~isempty(ui.valInfoTopTextCache)
        obj.drawCachedText(ui.valInfoTopTextCache);
    end
    % draw text with calibration status
    obj.drawCachedText(ui.calTextCache);
    if ~isempty(ui.auto.cache)
        obj.drawCachedText(ui.auto.cache);
    end
    % draw buttons
    ui.but(1).draw(ui.mousePos,strcmp(ui.menu.open,'eye'));
    ui.but(2).draw(ui.mousePos,ui.eyeIm.show);
    ui.but(3).draw(ui.mousePos);
    ui.but(4).draw(ui.mousePos);
    ui.but(5).draw(ui.mousePos,strcmp(ui.menu.open,'snap'));
    ui.but(6).draw(ui.mousePos,state.controllerActive);
    ui.but(7).draw(ui.mousePos,ui.head.show);
    ui.but(8).draw(ui.mousePos,ui.gaze.show);
    ui.but(9).draw(ui.mousePos);
    ui.but(10).draw(ui.mousePos,state.autoCalibrate);
    ui.but(11).draw(ui.mousePos);

    % draw eye images, if any
    if ui.eyeIm.show
        qTex = obj.liveEyeTextures>0;
        if any(qTex)
            if ui.eyeIm.qDrawValidity
                validityRects   = GrowRect(ui.eyeIm.rect.',3,3).';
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
            Screen('DrawTextures', wpnt(end), obj.liveEyeTextures(qTex),[],ui.eyeIm.rect(:,qTex));
        end
    end

    % invoke controller draw action
    if ui.hasAuto.cal || ui.hasAuto.val
        controller.draw(wpnt, tick, obj.scrInfo.sFac, obj.scrInfo.offset.', false);
    end

    % draw calibration/validation points
    % 1. first draw circles behind each point, denoting point state
    status = state.displayStatus();
    for p=1:size(pointsO,1)
        clr = ui.pointClrs(status(p)+2,:);
        Screen('gluDisk', wpnt(end),obj.getColorForWindow(clr,wpnt(end)), pointsO(p,1), pointsO(p,2), obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac*1.5/2);
    end
    % 2. then draw points themselves
    obj.drawFixPoints(wpnt(end),pointsO,obj.settings.UI.advcal.fixBackSize*obj.scrInfo.sFac,obj.settings.UI.advcal.fixFrontSize*obj.scrInfo.sFac,obj.settings.UI.advcal.fixBackColor,obj.settings.UI.advcal.fixFrontColor);
    % 3. draw text annotations
    for p=size(pointsO,1):-1:1
        obj.drawCachedText(ui.stagePoints.(state.stage).cache{p});
    end

    % draw line displays
    for p=1:length(ui.linesForPoints)
        if isempty(ui.linesForPoints{p})
            continue;
        end
        if ~isempty(ui.linesForPoints{p}.left)
            lines  = reshape([repmat(pointsO(p,:).',1,size(ui.linesForPoints{p}.left,2)) ; ui.linesForPoints{p}.left ],2,[]);
            Screen('DrawLines',wpnt(end),lines,1,ui.clr.eyes{1},[],2);
        end
        if ~isempty(ui.linesForPoints{p}.right)
            lines  = reshape([repmat(pointsO(p,:).',1,size(ui.linesForPoints{p}.right,2)); ui.linesForPoints{p}.right],2,[]);
            Screen('DrawLines',wpnt(end),lines,1,ui.clr.eyes{2},[],2);
        end
    end

    % if head shown, draw on top
    if ui.head.show
        Screen('FillRect',wpnt(end),ui.clr.headBgO,ui.head.rect);
        Titta.ui.drawOrientedPoly(wpnt(end),ui.head.circVerts,1,[0 0],[0 1; 1 0],ui.head.refSzO,ui.head.refPosO,[],ui.clr.refO,5*ui.head.facO);
        ui.headO.draw();
        Screen('TextFont', wpnt(end), obj.settings.UI.advcal.instruct.font, obj.settings.UI.advcal.instruct.style);
        Screen('TextSize', wpnt(end), max(round(obj.settings.UI.advcal.instruct.size*ui.head.facO),4));
        str = obj.settings.UI.advcal.instruct.strFun(ui.headO.avgX,ui.headO.avgY,ui.headO.avgDist,obj.settings.UI.advcal.referencePos(1),obj.settings.UI.advcal.referencePos(2),obj.settings.UI.advcal.referencePos(3));
        if ~isempty(str)
            DrawFormattedText2(str,'win',wpnt(2),'sx','center','xalign','center','xlayout','center','sy',.03*RectHeight(ui.head.rect),'yalign','top','baseColor',obj.settings.UI.advcal.instruct.color,'vSpacing',obj.settings.UI.advcal.instruct.vSpacing,'winRect',ui.head.rect);
        end
        if ui.head.showToAll
            Titta.ui.drawOrientedPoly(wpnt(1),ui.head.circVerts,1,[0 0],[0 1; 1 0],ui.head.refSzP,ui.head.refPosP,[],ui.clr.refP,5);
            ui.headP.draw();
        end
    end

    % if showing gaze, draw
    if ui.gaze.show
        clrs = {[],[]};
        if eyes(1)
            clrs{1} = ui.clr.onlineGaze{1,end};
        end
        if eyes(2)
            clrs{2} = ui.clr.onlineGaze{2,end};
        end
        Titta.ui.drawLiveData(wpnt(end),eyeData,obj.settings.UI.advcal.gazeHistoryDuration,clrs{:},4,obj.scrInfo.resolution{1},obj.scrInfo.sFac,obj.scrInfo.offset);    % yes, that is resolution of screen 1 on purpose, sFac and offset transform it to screen 2
        if ui.gaze.showToAll
            if ~isnan(gazePosP(1,1))
                Screen('gluDisk', wpnt(1),ui.clr.onlineGaze{1,1}, gazePosP(1,1), gazePosP(2,1), 10);
            end
            if ~isnan(gazePosP(1,2))
                Screen('gluDisk', wpnt(1),ui.clr.onlineGaze{2,1}, gazePosP(1,2), gazePosP(2,2), 10);
            end
        end
    end

    % if hovering over validation point, show info
    if ~isnan(ui.hover.point)
        rect = OffsetRect(ui.hover.rect,ui.mousePos(1),ui.mousePos(2));
        % make sure does not go offscreen
        if rect(3)>obj.scrInfo.resolution{end}(1)
            rect = OffsetRect(rect,obj.scrInfo.resolution{end}(1)-rect(3),0);
        end
        if rect(4)>obj.scrInfo.resolution{end}(2)
            rect = OffsetRect(rect,0,obj.scrInfo.resolution{end}(2)-rect(4));
        end
        Screen('FillRect',wpnt(end),ui.clr.hoverBg,rect);
        obj.drawCachedText(ui.hover.cache,rect);
    end


    % if selection menu open, draw on top
    if ~isempty(ui.menu.open)
        % menu background
        Screen('FillRect',wpnt(end),ui.clr.menuBg,ui.menu.backRect);
        % menuRects, inactive and currently active
        if any(~ui.menu.activeItem)
            Screen('FillRect',wpnt(end),ui.clr.menuItem      ,ui.menu.rects(~ui.menu.activeItem,:).');
        end
        if any(ui.menu.activeItem)
            Screen('FillRect',wpnt(end),ui.clr.menuItemActive,ui.menu.rects( ui.menu.activeItem,:).');
        end
        % text in each rect
        for c=1:length(ui.menu.cache)
            obj.drawCachedText(ui.menu.cache(c));
        end
        if ~state.can('load')
            % items cannot be chosen now
            Screen('FillRect',wpnt(end),ui.clr.disabled,ui.menu.rects.');
        end
        % arrow
        obj.drawCachedText(ui.menu.arrowCache);
    end
end
