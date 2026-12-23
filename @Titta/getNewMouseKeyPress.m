function [mx,my,mouse,key,shiftIsDown,mouseRelease,keyRelease] = getNewMouseKeyPress(obj,win)
    % function that only returns key depress state changes in the
    % down and up directions, not keys that are held down or
    % anything else
    % NB: before using this, make sure internal state is up to
    % date!
    if nargin<2
        win = [];
    end

    [~,~,keyCode]   = KbCheck();
    [mx,my,buttons] = GetMouse(win);
    if ~isempty(win)
        % check if panel fitter active, if so, map mouse position
        % to original stimulus image. Can't use RemapMouse and the
        % mod() operation in there doesn't play nice with multiple
        % screens
        p = Screen('PanelFitter', win);

        % Panelfitter active aka p non-zero?
        if any(p)
            % Non-Zero rotation angle?
            if p(9) ~= 0
                % Yes, need some extra rotation inversion transforms:
                xoff = p(5); yoff = p(6);
                cx = p(10); cy = p(11);
                angle = p(9);

                mx = mx - (xoff + cx);
                my = my - (yoff + cy);
                rot = atan2(my, mx) - (angle * pi / 180);
                rad = norm([my, mx]);
                mx = rad * cos(rot);
                my = rad * sin(rot);
                mx = mx + (xoff + cx);
                my = my + (yoff + cy);
            end

            % Invert scaling and offsets:
            mx = ((mx - p(5)) / (p(7) - p(5)) * (p(3) - p(1))) + p(1);
            my = ((my - p(6)) / (p(8) - p(6)) * (p(4) - p(2))) + p(2);
        end
    end

    % get only fresh mouse and key presses (so change from state
    % "up" to state "down")
    key         = keyCode & ~obj.keyState;
    mouse       = buttons & ~obj.mouseState;
    % check also for key or mouse button releases
    mouseRelease= ~buttons & obj.mouseState;
    keyRelease  = ~keyCode & obj.keyState;

    % get if shift key is currently down
    if any(keyCode)
        shiftIsDown = any(ismember(lower(KbName(keyCode)),{'shift','leftshift','rightshift'}));
    else
        shiftIsDown = false;
    end

    % store to state
    obj.keyState    = keyCode;
    obj.mouseState  = buttons;
end
