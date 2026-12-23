function [status,qCalReset] = showHeadPositioning(obj,wpnt,out)
    % status output:
    %  1: continue (setup seems good) (space)
    %  2: skip calibration and continue with task (shift+s)
    % -4: go to validation screen (p) -- only if there are already
    %     completed calibrations
    % -5: Exit completely (shift+escape)
    % (NB: no -1 for this function)

    % logic: if user is at reference viewing distance and at
    % desired position in head box vertically and horizontally, two
    % circles will overlap indicating correct positioning
    % further logic: this display is like a mirror, making it
    % directly intuitive how the head is oriented w.r.t. the eye
    % tracker. Only information missing is pitch, as that cannot be
    % known from only the 3D positions of the two eyes.

    startT                  = obj.sendMessage(sprintf('START SETUP (%s)',getEyeLbl(obj.settings.calibrateEye)));
    obj.buffer.start('gaze');
    obj.buffer.start('positioning');
    qHasEyeIm               = obj.buffer.hasStream('eyeImage');
    % see if we already have valid calibrations
    qHasValidValidations    = isfield(out,'attempt') && ~isempty(getCalsWithValidValidations(out.attempt));
    qHasOperatorScreen      = ~isscalar(wpnt);
    qCanDoMonocularCalib    = obj.hasCap('CanDoMonocularCalibration');

    % setup text for buttons
    Screen('TextFont',  wpnt(end), obj.settings.UI.button.setup.text.font, obj.settings.UI.button.setup.text.style);
    Screen('TextSize',  wpnt(end), obj.settings.UI.button.setup.text.size);

    % setup head displays
    ovalVSz     = .15;
    fac         = 1;
    refSz       = ovalVSz*obj.scrInfo.resolution{1}(2)*fac;
    refClrP     = obj.getColorForWindow(obj.settings.UI.setup.refCircleClr,wpnt(1));
    bgClrP      = obj.getColorForWindow(obj.settings.UI.setup.bgColor,wpnt(1));
    [headP,refPosP] = setupHead(obj,wpnt(1),'setup',refSz,obj.scrInfo.resolution{1},fac,true);
    if qHasOperatorScreen
        refClrO     = obj.getColorForWindow(obj.settings.UI.operator.setup.refCircleClr,wpnt(2));
        bgClrO      = obj.getColorForWindow(obj.settings.UI.operator.setup.bgColor,wpnt(2));
        [headO,refPosO] = setupHead(obj,wpnt(2),'setup',refSz,obj.scrInfo.resolution{2},fac,false);
    end


    % setup buttons
    funs    = struct('textCacheGetter',@obj.getTextCache, 'textCacheDrawer', @obj.drawCachedText, 'cacheOffSetter', @obj.positionButtonText, 'colorGetter', @(clr) obj.getColorForWindow(clr,wpnt(end)));
    but(1)  = Titta.ui.PTBButton(obj.settings.UI.button.setup.changeeye, qCanDoMonocularCalib  , wpnt(end), funs, obj.settings.UI.button.margins);
    but(2)  = Titta.ui.PTBButton(obj.settings.UI.button.setup.toggEyeIm,       qHasEyeIm       , wpnt(end), funs, obj.settings.UI.button.margins);
    but(3)  = Titta.ui.PTBButton(obj.settings.UI.button.setup.cal      ,         true          , wpnt(end), funs, obj.settings.UI.button.margins);
    but(4)  = Titta.ui.PTBButton(obj.settings.UI.button.setup.prevcal  , qHasValidValidations  , wpnt(end), funs, obj.settings.UI.button.margins);

    % arrange them
    butRectsBase= cat(1,but([but.visible]).rect);
    if ~isempty(butRectsBase)
        buttonOff   = obj.scrInfo.resolution{end}(1)*0.04;
        yposBase    = obj.scrInfo.resolution{end}(2)-8;
        % place buttons for go to advanced interface, or calibrate
        buttonWidths= butRectsBase(:,3)-butRectsBase(:,1);
        totWidth    = sum(buttonWidths)+(length(buttonWidths)-1)*buttonOff;
        xpos        = [zeros(size(buttonWidths)).'; buttonWidths.']+[0 ones(1,length(buttonWidths)-1); zeros(1,length(buttonWidths))]*buttonOff;
        xpos        = cumsum(xpos(:))-totWidth/2+obj.scrInfo.resolution{end}(1)/2;
        butRects(:,[1 3]) = [xpos(1:2:end) xpos(2:2:end)];
        butRects(:,2)     = yposBase-butRectsBase(:,4)+butRectsBase(:,2);
        butRects(:,4)     = yposBase;
        idx = find([but.visible]);
        for b=1:length(idx)
            but(idx(b)).rect = butRects(b,:);
        end
    end
    butRects = cat(1,but.rect).';

    % setup fixation points in the corners of the screen
    fixPos = ([-1 -1; -1 1; 1 1; 1 -1]*.9/2+.5) .* repmat(obj.scrInfo.resolution{1},4,1);

    % setup menu, if any
    currentMenuItem = 0;
    qCalReset       = false;
    if qCanDoMonocularCalib
        margin          = 10;
        pad             = 3;
        height          = 45;
        nElem           = 3;
        totHeight       = nElem*(height+pad)-pad;
        width           = 300;
        % menu background
        menuBackRect    = [-.5*width+obj.scrInfo.center{end}(1)-margin -.5*totHeight+obj.scrInfo.center{end}(2)-margin .5*width+obj.scrInfo.center{end}(1)+margin .5*totHeight+obj.scrInfo.center{end}(2)+margin];
        % menuRects
        menuRects       = repmat([-.5*width+obj.scrInfo.center{end}(1) -height/2+obj.scrInfo.center{end}(2) .5*width+obj.scrInfo.center{end}(1) height/2+obj.scrInfo.center{end}(2)],nElem,1);
        menuRects       = menuRects+bsxfun(@times,[height*([0:nElem-1]+.5)+[0:nElem-1]*pad-totHeight/2].',[0 1 0 1]); %#ok<NBRAK>
        % text in each rect
        Screen('TextFont',  wpnt(end), obj.settings.UI.setup.menu.text.font, obj.settings.UI.setup.menu.text.style);
        Screen('TextSize',  wpnt(end), obj.settings.UI.setup.menu.text.size);
        menuTextCache(1)= obj.getTextCache(wpnt(end), '(1) both eyes',menuRects(1,:),'baseColor',obj.settings.UI.val.menu.text.color);
        menuTextCache(2)= obj.getTextCache(wpnt(end), '(2) left eye' ,menuRects(2,:),'baseColor',obj.settings.UI.val.menu.text.color);
        menuTextCache(3)= obj.getTextCache(wpnt(end),'(3) right eye' ,menuRects(3,:),'baseColor',obj.settings.UI.val.menu.text.color);

        % get current state
        currentMenuItem = find(ismember({'both','left','right'},obj.settings.calibrateEye));
    end

    % setup text for positioning message
    Screen('TextFont',  wpnt(1), obj.settings.UI.setup.instruct.font, obj.settings.UI.setup.instruct.style);
    Screen('TextSize',  wpnt(1), obj.settings.UI.setup.instruct.size);
    if qHasOperatorScreen
        Screen('TextFont',  wpnt(2), obj.settings.UI.operator.setup.instruct.font, obj.settings.UI.operator.setup.instruct.style);
        Screen('TextSize',  wpnt(2), obj.settings.UI.operator.setup.instruct.size);
    end

    % setup colors
    menuBgClr           = obj.getColorForWindow(obj.settings.UI.setup.menu.bgColor        ,wpnt(end));
    menuItemClr         = obj.getColorForWindow(obj.settings.UI.setup.menu.itemColor      ,wpnt(end));
    menuItemClrActive   = obj.getColorForWindow(obj.settings.UI.setup.menu.itemColorActive,wpnt(end));

    % get tracking status and visualize
    qToggleSelectMenu   = true;
    qSelectMenuOpen     = true;     % gets set to false on first draw as toggle above is true (hack to make sure we're set up on first entrance of draw loop)
    qChangeMenuArrow    = false;
    qSelectedEyeChanged = false;
    qToggleEyeImage     = qHasOperatorScreen;  % eye images default off if single screen, default on if have operator screen
    qShowEyeImage       = false;
    szs                 = zeros(2,4);
    poss                = zeros(2,4);
    eyeImageRectLocal   = zeros(4,4);
    eyeImageRect        = zeros(4,4);
    canvasPoss          = zeros(4,2);
    circVerts           = genCircle(200);
    % setup canvas positions if needed
    if qHasOperatorScreen
        eyeImageMargin      = obj.settings.UI.operator.setup.eyeImageMargin;
    else
        eyeImageMargin      = obj.settings.UI.setup.eyeImageMargin;
    end
    qDrawEyeValidity    = false;
    if ~isempty(obj.eyeImageCanvasSize)
        visible = [but.visible];
        if ~any(visible)
            basePos = round(obj.scrInfo.resolution{end}(2)*.95);
        else
            basePos = min(butRects(2,[but.visible]));
        end
        canvasPoss(:,1) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)-obj.eyeImageCanvasSize(1)-eyeImageMargin/2,basePos-eyeImageMargin-obj.eyeImageCanvasSize(2)).';
        canvasPoss(:,2) = OffsetRect([0 0 obj.eyeImageCanvasSize],obj.scrInfo.center{end}(1)                          +eyeImageMargin/2,basePos-eyeImageMargin-obj.eyeImageCanvasSize(2)).';
        % NB: we have a canvas only for eye trackers
        qDrawEyeValidity= true;
    end
    % Refresh internal key-/mouseState to make sure we don't
    % trigger on already pressed buttons
    obj.getNewMouseKeyPress();
    headPosLastT        = 0;
    [mx,my]             = deal(0,0);
    while true
        Screen('FillRect', wpnt(1), bgClrP);
        if qHasOperatorScreen
            Screen('FillRect', wpnt(2), bgClrO);
        end
        if qHasEyeIm
            % toggle eye images on or off if requested
            if qToggleEyeImage
                if qShowEyeImage
                    % switch off
                    obj.buffer.stop('eyeImage');
                    obj.buffer.clearTimeRange('eyeImage',eyeStartTime);  % default third argument, clearing from startT until now
                else
                    % switch on
                    eyeStartTime = obj.buffer.systemTimestamp;
                    obj.buffer.start('eyeImage');
                end
                qShowEyeImage   = ~qShowEyeImage;
                qToggleEyeImage = false;
            end

            if qShowEyeImage
                % get eye image
                eyeIm       = obj.buffer.consumeTimeRange('eyeImage',eyeStartTime);  % from start time onward (default third argument: now)
                [szs,poss,eyeImageRectLocal]  = ...
                    obj.uploadImages(eyeIm,szs,poss,eyeImageRectLocal,wpnt(end));

                % if we don't have a canvas to draw eye images on,
                % update eye image locations if size of returned
                % eye image changed. NB: For Titta to function
                % properly, any eye tracker that provides multiple
                % images per camera (e.g. Tobii Pro Fusion), a
                % canvas needs to be set up in the init() function
                % if an eye tracker only provides a single image
                % per camera, these are then found at indices 1 and
                % 3
                if isempty(obj.eyeImageCanvasSize) && (any(szs(:,1).'~=diff(reshape(eyeImageRect(:,1),2,2))) || any(szs(:,3).'~=diff(reshape(eyeImageRect(:,3),2,2))))
                    visible = [but.visible];
                    if ~any(visible)
                        basePos = round(obj.scrInfo.resolution{end}(2)*.95);
                    else
                        basePos = min(butRects(2,[but.visible]));
                    end
                    eyeImageRect(:,1) = OffsetRect([0 0 szs(:,1).'],obj.scrInfo.center{end}(1)-szs(1,1)-eyeImageMargin/2,basePos-eyeImageMargin-szs(2,1)).';
                    eyeImageRect(:,3) = OffsetRect([0 0 szs(:,3).'],obj.scrInfo.center{end}(1)         +eyeImageMargin/2,basePos-eyeImageMargin-szs(2,3)).';
                elseif ~isempty(obj.eyeImageCanvasSize)
                    % turn canvas-local eye image locations into
                    % screen locations
                    for p=1:size(eyeImageRectLocal,2)
                        camIdx = abs(ceil(p/2)-3);  % [1 2] -> 1 -> 2, [3 4] -> 2 -> 1: flip 1<->2 at end because cam 1 is right camera, cam 2 left camera
                        eyeImageRect(:,p) = eyeImageRectLocal(:,p)+canvasPoss([1 2 1 2],camIdx);
                    end
                end
            end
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
            obj.sendMessage(sprintf('CHANGE SETUP to %s',getEyeLbl(obj.settings.calibrateEye)));
            % exit and reenter calibration mode, if needed
            if obj.doLeaveCalibrationMode()     % returns false if we weren't in calibration mode to begin with
                obj.doEnterCalibrationMode();
                qCalReset = true;               % reentering calibration mode clears whatever was already loaded
            end
            % update states of this screen
            currentMenuItem = currentMenuSel;
            headP.crossEye  = (~obj.calibrateLeftEye)*1+(~obj.calibrateRightEye)*2; % will be 0, 1 or 2 (as we must calibrate at least one eye)
            headO.crossEye  = headP.crossEye;
            qSelectedEyeChanged = false;
        end

        % setup cursors
        if qToggleSelectMenu
            qSelectMenuOpen     = ~qSelectMenuOpen;
            qChangeMenuArrow    = qSelectMenuOpen;  % if opening, also set arrow, so this should also be true
            qToggleSelectMenu   = false;
            currentMenuSel      = currentMenuItem;
            if qSelectMenuOpen
                cursors.rect    = menuRects.';
                cursors.cursor  = repmat(obj.settings.UI.cursor.clickable,1,size(menuRects,1));     % clickable items
            else
                cursors.rect    = butRects;
                cursors.cursor  = repmat(obj.settings.UI.cursor.clickable,1,length(cursors.rect));  % clickable items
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

        % get latest data from eye-tracker
        eyeData     = obj.buffer.peekN('gaze',1);
        posGuide    = obj.buffer.peekN('positioning',1);
        headP.update(...
            eyeData. left.gazeOrigin.valid, eyeData. left.gazeOrigin.inUserCoords, posGuide. left.userPosition, eyeData. left.pupil.valid, eyeData. left.pupil.diameter, eyeData. left.eyeOpenness.valid, eyeData. left.eyeOpenness.diameter,...
            eyeData.right.gazeOrigin.valid, eyeData.right.gazeOrigin.inUserCoords, posGuide.right.userPosition, eyeData.right.pupil.valid, eyeData.right.pupil.diameter, eyeData.right.eyeOpenness.valid, eyeData.right.eyeOpenness.diameter);
        if qHasOperatorScreen
            headO.update(...
                eyeData. left.gazeOrigin.valid, eyeData. left.gazeOrigin.inUserCoords, posGuide. left.userPosition, eyeData. left.pupil.valid, eyeData. left.pupil.diameter, eyeData. left.eyeOpenness.valid, eyeData. left.eyeOpenness.diameter,...
                eyeData.right.gazeOrigin.valid, eyeData.right.gazeOrigin.inUserCoords, posGuide.right.userPosition, eyeData.right.pupil.valid, eyeData.right.pupil.diameter, eyeData.right.eyeOpenness.valid, eyeData.right.eyeOpenness.diameter);
        end

        if ~isnan(headP.avgDist)
            headPosLastT = eyeData.systemTimeStamp;
        end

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
        % for distance info and ovals: hide when eye image is shown
        % and data is missing. But only do so after 200 ms of data
        % missing, so that these elements don't flicker all the
        % time when unstable track
        qHideSetup = qShowEyeImage && isempty(headP.headPos) && ~isempty(eyeData.systemTimeStamp) && double(eyeData.systemTimeStamp-headPosLastT)/1000>200;
        % draw distance info
        if obj.settings.UI.setup.showInstruction && ~qHideSetup
            str = obj.settings.UI.setup.instruct.strFun(headP.avgX,headP.avgY,headP.avgDist,obj.settings.UI.setup.referencePos(1),obj.settings.UI.setup.referencePos(2),obj.settings.UI.setup.referencePos(3));
            if ~isempty(str)
                DrawFormattedText(wpnt(1),str,'center',.05*obj.scrInfo.resolution{1}(2),obj.settings.UI.setup.instruct.color,[],[],[],obj.settings.UI.setup.instruct.vSpacing);
            end
        end
        if qHasOperatorScreen && obj.settings.UI.operator.setup.showInstruction
            str = obj.settings.UI.operator.setup.instruct.strFun(headP.avgX,headP.avgY,headP.avgDist,obj.settings.UI.setup.referencePos(1),obj.settings.UI.setup.referencePos(2),obj.settings.UI.setup.referencePos(3));
            if ~isempty(str)
                DrawFormattedText(wpnt(2),str,'center',.05*obj.scrInfo.resolution{2}(2),obj.settings.UI.setup.instruct.color,[],[],[],obj.settings.UI.setup.instruct.vSpacing);
            end
        end
        % draw reference and head indicators
        % reference circle--don't draw if showing eye images and no
        % tracking data available (so head not drawn)
        if obj.settings.UI.setup.showHead && ~qHideSetup
            Titta.ui.drawOrientedPoly(wpnt(1),circVerts,1,[0 0],[0 1; 1 0],refSz,refPosP,[],refClrP ,5);
        end
        if qHasOperatorScreen && obj.settings.UI.operator.setup.showHead
            % no vertical/horizontal offset on operator screen
            Titta.ui.drawOrientedPoly(wpnt(2),circVerts,1,[0 0],[0 1; 1 0],refSz,refPosO,[],refClrO,5);
        end
        % stylized head
        if obj.settings.UI.setup.showHead
            headP.draw();
        end
        if qHasOperatorScreen && obj.settings.UI.operator.setup.showHead
            headO.draw();
        end

        % draw buttons
        but(1).draw([mx my],qSelectMenuOpen);
        but(2).draw([mx my],qShowEyeImage);
        but(3).draw([mx my]);
        but(4).draw([mx my]);

        % draw fixation points
        if obj.settings.UI.setup.showFixPoints
            obj.drawFixPoints(wpnt(1),fixPos,obj.settings.UI.setup.fixBackSize,obj.settings.UI.setup.fixFrontSize,obj.settings.UI.setup.fixBackColor,obj.settings.UI.setup.fixFrontColor);
        end

        % if selection menu open, draw on top
        if qSelectMenuOpen
            % menu background
            Screen('FillRect',wpnt(end),menuBgClr,menuBackRect);
            % menuRects, inactive and currently active
            qActive = [1:3]==currentMenuItem; %#ok<NBRAK>
            Screen('FillRect',wpnt(end),menuItemClr,menuRects(~qActive,:).');
            Screen('FillRect',wpnt(end),menuItemClrActive,menuRects( qActive,:).');
            % text in each rect
            for c=1:3
                obj.drawCachedText(menuTextCache(c));
            end
            obj.drawCachedText(menuActiveCache);
        end

        % drawing done, show
        Screen('Flip',wpnt(1),[]);
        if qHasOperatorScreen
            Screen('Flip',wpnt(2),[],[],2);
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
                if ~isempty(iIn) && iIn<=3
                    currentMenuSel      = iIn;
                    qSelectedEyeChanged = currentMenuItem~=currentMenuSel;
                    qToggleSelectMenu   = true;
                else
                    qToggleSelectMenu   = true;
                end
            end
            if ~qSelectMenuOpen || qToggleSelectMenu     % if menu not open or menu closing because pressed outside the menu, check if pressed any of these menu buttons
                qIn = Titta.ui.inRect([mx my],butRects);
                if qIn(1) && qCanDoMonocularCalib
                    qToggleSelectMenu = true;
                elseif qIn(2) && qHasEyeIm
                    qToggleEyeImage = true;
                elseif qIn(3)
                    status = 1;
                    break;
                elseif qIn(4) && qHasValidValidations
                    status = -4;
                    break;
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
            elseif any(strcmpi(keys,'o')) && shiftIsDown && qHasOperatorScreen
                % take screenshot of operator screen
                takeScreenshot(wpnt(2));
            end

            % user-defined accelerators
            if qSelectMenuOpen
                if any(strcmpi(keys,'escape')) || any(strcmpi(keys,obj.settings.UI.button.setup.changeeye.accelerator))
                    qToggleSelectMenu = true;
                elseif ismember(keys(1),{'1','2','3'})  % key 1 is '1!', for instance, so check if 1 is contained instead if strcmp
                    currentMenuSel      = str2double(keys(1));
                    qSelectedEyeChanged = currentMenuItem~=currentMenuSel;
                    qToggleSelectMenu   = true;
                elseif any(ismember(lower(keys),{'kp_enter','return','enter'})) % lowercase versions of possible return key names (also include numpad's enter)
                    qSelectedEyeChanged = currentMenuItem~=currentMenuSel;
                    qToggleSelectMenu   = true;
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
                        end
                    elseif any(cellfun(@(x) ~isempty(strfind(lower(x(1:min(4,end))),'down')),keys))
                        % down key
                        if currentMenuSel<3
                            currentMenuSel   = currentMenuSel+1;
                            qChangeMenuArrow = true;
                        end
                    end
                end
            else
                if any(strcmpi(keys,obj.settings.UI.button.setup.changeeye.accelerator)) && qCanDoMonocularCalib
                    qToggleSelectMenu = true;
                elseif any(strcmpi(keys,obj.settings.UI.button.setup.toggEyeIm.accelerator)) && qHasEyeIm
                    qToggleEyeImage = true;
                elseif any(strcmpi(keys,obj.settings.UI.button.setup.cal.accelerator))
                    status = 1;
                    break;
                elseif any(strcmpi(keys,obj.settings.UI.button.setup.prevcal.accelerator)) && qHasValidValidations
                    status = -4;
                    break;
                end
            end
        end
    end

    % clean up
    HideCursor;
    obj.buffer.stop('positioning');
    obj.buffer.stop('gaze');
    obj.sendMessage(sprintf('STOP SETUP (%s)',getEyeLbl(obj.settings.calibrateEye)));
    obj.buffer.clearTimeRange('gaze',startT);       % clear buffer from start time until now (now=default third argument)
    obj.buffer.clear('positioning');                % this one is not meant to be kept around (useless as it doesn't have time stamps). So just clear completely.
    if qHasEyeIm
        obj.buffer.stop('eyeImage');
        obj.buffer.clearTimeRange('eyeImage',startT);    % clear buffer from start time until now (now=default third argument)
        obj.closeEyeTextures();
    end
end
