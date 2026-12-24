function ui = handleAdvancedInput(obj,wpnt,ui,state)
    % Handle mouse and keyboard input for the advanced calibration interface.
    % Actions concerning the calibration go to state.perform(), which refuses
    % those that are currently not possible
    [mx,my,mousePress,keyPress,shiftIsDown,mouseRelease] = obj.getNewMouseKeyPress(wpnt(end));
    ui.mousePos = [mx my];

    isMovingHead = ui.head.qDragging || ~isnan(ui.head.resizingGrip);
    if isMovingHead
        ui = moveHead(obj,ui,shiftIsDown);
    end
    % update cursor look if needed
    ui.cursor.update(mx,my);

    if isMovingHead && any(mouseRelease)
        % drag/resize finished, head rect already reflects correct
        % position/size, just update dragging/resizing state
        ui.head.qDragging    = false;
        ui.head.resizingGrip = nan;
    elseif any(mousePress)
        % don't care which button for now
        ui = handleClick(ui,state,shiftIsDown);
    elseif any(keyPress)
        keys = KbName(keyPress);
        if iscell(keys)
            % multiple keys pressed at exactly the same time. We're handling
            % only the first, else logic below becomes impossible (what if
            % 'shift' and '+=' pressed at the same time?, should be processed
            % as {'shift','+','='}, but i can't write the logic to pull that
            % appart..
            keys = keys{1};
        end
        ui = handleKey(obj,wpnt,ui,state,keys,shiftIsDown);
    end

    % check if hovering over point for which we have info, and no menus open
    which = find(Titta.ui.inRect(ui.mousePos,ui.hoverRects),1);
    if isempty(which) || ~isempty(ui.menu.open)
        which = nan;
    end
    if ~isequaln(ui.hover.point,which)
        ui.hover.point   = which;
        ui.hover.qUpdate = true;
        ui.qUpdate       = true;
    end
end


function ui = handleClick(ui,state,shiftIsDown)
    ui.qUpdate = true;
    wasOpen = ui.menu.open;
    if ~isempty(ui.menu.open)
        if any(Titta.ui.inRect(ui.mousePos,[ui.menu.rects.' ui.menu.backRect.']))
            item = find(Titta.ui.inRect(ui.mousePos,ui.menu.rects.'),1);
            if ~isempty(item)
                ui = chooseMenuItem(ui,state,item);
            end
            return
        end
        % pressed outside the menu: close it, and check below if one of the
        % buttons was pressed
        ui = toggleMenu(ui,ui.menu.open);
    end

    qOnHead     = Titta.ui.inRect(ui.mousePos,ui.head.selRects);
    button      = find(Titta.ui.inRect(ui.mousePos,ui.allButRects) & [ui.but.visible],1);
    point       = find(Titta.ui.inRect(ui.mousePos,ui.selRects),1);
    if any(qOnHead)
        % starting drag/resize of head
        if qOnHead(end)
            ui.head.qDragging    = true;
            ui.head.dragPos      = ui.mousePos;
        else
            ui.head.resizingGrip = find(qOnHead,1);  % sometimes due to rounding, there is slight overlap between corner and edge rects. Corners are first in rects, so this puts preference on corners
        end
        ui.head.oriRect = ui.head.rect;
    elseif ~isempty(button)
        switch button
            case 1
                if ~strcmp(wasOpen,'eye') && state.can('changeEye')     % if was open, we just closed it
                    ui = toggleMenu(ui,'eye');
                end
            case 2
                ui.eyeIm.qToggle = true;
            case 3
                state.perform(struct('type','toggleStage'));
            case 4
                state.perform(struct('type','finish','status',1));
            case 5
                if ~strcmp(wasOpen,'snap') && state.can('load')
                    ui = toggleMenu(ui,'snap');
                end
            case 6
                state.perform(struct('type','toggleController'));
            case 7
                ui = toggleHead(ui,shiftIsDown);
            case 8
                ui = toggleGaze(ui,shiftIsDown);
            case 9
                ui = togglePlot(ui,state);
            case 10
                pressCalibrate(state,shiftIsDown);
            case 11
                state.perform(struct('type','clear'));
        end
    elseif ~isempty(point)
        pressPoint(state,point,shiftIsDown);
    end
end


function ui = handleKey(obj,wpnt,ui,state,keys,shiftIsDown)
    is      = @(name) any(strcmpi(keys,name));
    acc     = obj.settings.UI.button.advcal;
    isAcc   = @(but) any(strcmpi(keys,acc.(but).accelerator));
    digit   = keys(ismember(keys,'123456789'));    % key 1 is '1!', for instance, so check if it contains 1 instead of strcmp
    ui.qUpdate = true;

    % these key combinations should always be available, and override
    % anything the user has set or other logic below
    if shiftIsDown && is('escape')
        state.perform(struct('type','finish','status',-5));
    elseif shiftIsDown && is('s')
        % skip calibration
        state.perform(struct('type','finish','status',2));
    elseif shiftIsDown && is('d')
        % take screenshot
        takeScreenshot(wpnt(1));
    elseif shiftIsDown && is('o')
        % take screenshot of operator screen
        takeScreenshot(wpnt(2));

    % a menu is open
    elseif ~isempty(ui.menu.open)
        if is('escape') || (strcmp(ui.menu.open,'eye') && isAcc('changeEye')) || (strcmp(ui.menu.open,'snap') && isAcc('snapshot'))
            ui = toggleMenu(ui,ui.menu.open);
        elseif ~isempty(digit)
            item = str2double(digit(1));
            if item<=size(ui.menu.rects,1)-strcmp(ui.menu.open,'snap')      % last item in snapshot menu is chosen with +
                ui = chooseMenuItem(ui,state,item);
            end
        elseif any(keys=='+') && strcmp(ui.menu.open,'snap')
            ui = chooseMenuItem(ui,state,size(ui.menu.rects,1));
        elseif any(strcmpi(keys,{'kp_enter','return','enter'})) % possible return key names (also include numpad's enter)
            ui = chooseMenuItem(ui,state,ui.menu.sel);
        elseif strncmpi(keys,'up',2)
            % up arrow key (test so round-about because KbName could return
            % both 'up' and 'UpArrow', depending on platform and mode)
            ui.menu.sel = max(ui.menu.sel-1,1);
            ui.menu.qUpdateArrow = true;
        elseif strncmpi(keys,'down',4)
            % down key
            ui.menu.sel = min(ui.menu.sel+1,size(ui.menu.rects,1));
            ui.menu.qUpdateArrow = true;
        end

    % user-defined accelerators and other logic
    elseif is('escape')
        if ui.head.qDragging || ~isnan(ui.head.resizingGrip)
            % cancel drag/resize of head display
            ui.head.qDragging       = false;
            ui.head.resizingGrip    = nan;
            ui.head.rect            = ui.head.oriRect;
            ui                      = positionHead(obj,ui);
            ui.qUpdateCursors       = true;
        else
            state.perform(struct('type','cancelCollect'));
        end
    elseif ~isempty(digit)
        % calibration/validation point
        point = str2double(digit(1));
        if point<=size(ui.selRects,2)
            pressPoint(state,point,shiftIsDown);
        end
    elseif isAcc('continue') && ~shiftIsDown
        state.perform(struct('type','finish','status',1));
    elseif isAcc('changeEye') && ui.qCanDoMonocularCalib && ~shiftIsDown
        if state.can('changeEye')
            ui = toggleMenu(ui,'eye');
        end
    elseif isAcc('toggEyeIm') && ui.qHasEyeIm && ~shiftIsDown
        ui.eyeIm.qToggle = true;
    elseif isAcc('calval') && ~shiftIsDown
        state.perform(struct('type','toggleStage'));
    elseif isAcc('snapshot') && ~shiftIsDown
        if state.can('load')
            ui = toggleMenu(ui,'snap');
        end
    elseif isAcc('toggHead')
        ui = toggleHead(ui,shiftIsDown);
    elseif isAcc('toggGaze')
        ui = toggleGaze(ui,shiftIsDown);
    elseif isAcc('toggAuto') && ui.hasAuto.(state.stage)
        state.perform(struct('type','toggleController'));
    elseif isAcc('toggPlot') && ~shiftIsDown && ui.qCanPlotVal && state.can('plot')
        ui = togglePlot(ui,state);
    elseif isAcc('calibrate') && strcmp(state.stage,'cal')
        pressCalibrate(state,shiftIsDown);
    elseif isAcc('discard') && strcmp(state.stage,'cal') && ~shiftIsDown
        state.perform(struct('type','clear'));
    end
end


%% actions shared by mouse and keyboard
function pressPoint(state,point,shiftIsDown)
    if shiftIsDown
        state.perform(struct('type','discard','point',point));
    else
        state.perform(struct('type','collect','point',point));
    end
end

function pressCalibrate(state,shiftIsDown)
    if shiftIsDown
        state.perform(struct('type','toggleAutoCalibrate'));
    else
        state.perform(struct('type','compute'));
    end
end

function ui = toggleMenu(ui,which)
    if strcmp(ui.menu.open,which)
        which = '';
    end
    ui.menu.open    = which;
    ui.menu.qUpdate = true;
end

function ui = chooseMenuItem(ui,state,item)
    % choose item in menu, and close the menu. If the action is not possible
    % now, the menu stays open
    if strcmp(ui.menu.open,'eye')
        eyes    = {'both','left','right'};
        isDone  = strcmp(eyes{item},state.eye) || state.perform(struct('type','changeEye','eye',eyes{item}));
    elseif item==size(state.snapshots,1)+1
        % save current state to new snapshot, don't close menu when doing so
        state.perform(struct('type','saveSnapshot'));
        ui.menu.qUpdate = true;
        return
    else
        % load another snapshot
        isDone  = item==state.currentSnapshot() || state.perform(struct('type','load','row',item));
    end
    if isDone
        ui = toggleMenu(ui,ui.menu.open);
    end
end

function ui = toggleHead(ui,shiftIsDown)
    ui.head.show        = ~ui.head.show;
    ui.head.showToAll   = shiftIsDown;
    ui.qUpdateCursors   = true;
end

function ui = toggleGaze(ui,shiftIsDown)
    ui.gaze.show        = ~ui.gaze.show;
    ui.gaze.showToAll   = shiftIsDown;
end

function ui = togglePlot(ui,state)
    ui.qShowPlot        = ui.qCanPlotVal && state.can('plot');
end


%% head display
function ui = moveHead(obj,ui,shiftIsDown)
    % head display is being dragged or resized, change its position/size
    if ui.head.qDragging
        vec         = ui.mousePos-ui.head.dragPos;
        ui.head.rect   = OffsetRect(ui.head.oriRect,vec(1),vec(2));
    else
        % get which to check against
        switch ui.head.resizingGrip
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
        ui.head.rect = ui.head.oriRect;
        ui.head.rect(rIdx) = ui.mousePos(mIdx);
        if RectWidth(ui.head.rect)~=RectWidth(ui.head.oriRect) || RectHeight(ui.head.rect)~=RectHeight(ui.head.oriRect)
            % scale changed, do update

            % first, check rect did not get too small.
            % arbitrarily decide rect should be at
            % least 100 px high and wide
            w = RectWidth(ui.head.rect);
            if w<100
                add = 100-w;
                % find at which side to add
                if any(rIdx==1)
                    % resize involves change of left edge,
                    % so add to that
                    ui.head.rect(1) = ui.head.rect(1)-add;
                else
                    % right edge instead
                    ui.head.rect(3) = ui.head.rect(3)+add;
                end
            end
            h = RectHeight(ui.head.rect);
            if h<100
                add = 100-h;
                % find at which side to add
                if any(rIdx==2)
                    % resize involves change of top edge,
                    % so add to that
                    ui.head.rect(2) = ui.head.rect(2)-add;
                else
                    % bottom edge instead
                    ui.head.rect(4) = ui.head.rect(4)+add;
                end
            end

            % next, check if aspect ratio should be
            % maintained
            scaleFacs = [RectWidth(ui.head.rect)/RectWidth(ui.head.oriRect) RectHeight(ui.head.rect)/RectHeight(ui.head.oriRect)];
            if ~isscalar(rIdx) && shiftIsDown
                % we are dragging a corner, make
                % non-max dimension consistent with
                % scaling of max dimension
                [scaleFac,i] = max(scaleFacs(mIdx));    % get largest scale fac
                i=mod(i,2)+1;                           % get dimension's scaleFac is smaller
                aspectr = RectWidth(ui.head.oriRect)/RectHeight(ui.head.oriRect);
                switch i
                    case 1
                        % horizontal should be adjusted
                        newSize = RectHeight(ui.head.oriRect)*scaleFac*aspectr;
                        if rIdx(i)==1
                            % left edge needs changing
                            ui.head.rect(1) = ui.head.rect(3)-newSize;
                        else
                            % right edge needs changing
                            ui.head.rect(3) = ui.head.rect(1)+newSize;
                        end
                    case 2
                        % vertical
                        newSize = RectWidth(ui.head.oriRect)*scaleFac/aspectr;
                        if rIdx(i)==2
                            % top edge needs changing
                            ui.head.rect(2) = ui.head.rect(4)-newSize;
                        else
                            % bottom edge needs changing
                            ui.head.rect(4) = ui.head.rect(2)+newSize;
                        end
                end
            end
        end
    end
    ui = positionHead(obj,ui);
    % also update cursor rects
    ui.head.selRects = headSelectionRects(ui.head.rect,3,obj.settings.UI.cursor);
    ui.cursor.cursorRects(1:size(ui.head.selRects,2)) = num2cell(ui.head.selRects,1);
end

function ui = positionHead(obj,ui)
    % update head display for its current rect
    scrRes      = obj.scrInfo.resolution{2};
    scaleFacs   = [RectWidth(ui.head.rect)/scrRes(1) RectHeight(ui.head.rect)/scrRes(2)];
    fac         = min(scaleFacs);
    if scaleFacs(1)<=scaleFacs(2)
        extraOff = [0 (RectHeight(ui.head.rect)-scrRes(2)*scaleFacs(1))/2];
    else
        extraOff = [(RectWidth(ui.head.rect)-scrRes(1)*scaleFacs(2))/2 0];
    end
    ui.head.facO                = fac;
    ui.head.refSzO              = ui.head.ovalVSz*scrRes(2)*fac;
    ui.headO.allPosOff          = ui.head.rect(1:2)+extraOff;
    ui.head.refPosO             = scrRes/2*fac+ui.headO.allPosOff;
    ui.headO.refSz              = ui.head.refSzO;
    ui.headO.rectWH             = scrRes*fac;
    ui.headO.headCircleEdgeWidth= obj.settings.UI.advcal.headCircleEdgeWidth*fac;
end
