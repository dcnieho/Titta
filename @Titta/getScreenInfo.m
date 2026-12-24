function state = getScreenInfo(obj,wpnt)
    obj.wpnts = wpnt;
    for w=length(wpnt):-1:1
        obj.scrInfo.resolution{w}  = Screen('Rect',wpnt(w)); obj.scrInfo.resolution{w}(1:2) = [];
        obj.scrInfo.center{w}      = obj.scrInfo.resolution{w}/2;
        obj.qFloatColorRange(w)    = Screen('ColorRange',wpnt(w))==1;
        % get current PTB state so we can restore when returning
        % 1. alpha blending (switch it on in the process)
        [state.osf{w},state.odf{w},state.ocm{w}] = Screen('BlendFunction', wpnt(w), GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
        % 2. screen clear color so we can reset that too. There is only
        % one way to do that annoyingly:
        % 2.1. clear back buffer by flipping
        Screen('Flip',wpnt(w));
        % 2.2. read a pixel, this gets us the background color
        state.bgClr{w} = double(reshape(Screen('GetImage',wpnt(w),[1 1 2 2],'backBuffer',obj.qFloatColorRange(w),4),1,4));
        % 3. text
        state.text.style(w)  = Screen('TextStyle', wpnt(w));
        state.text.size(w)   = Screen('TextSize' , wpnt(w));
        state.text.font{w}   = Screen('TextFont' , wpnt(w));
        state.text.color{w}  = Screen('TextColor', wpnt(w));
    end
    % if we have multiple screens, figure out scaling factor, in
    % case operator screen is smaller than experiment screen
    if length(obj.wpnts)==2
        obj.scrInfo.sFac    = min(obj.scrInfo.resolution{end}./obj.scrInfo.resolution{1});
        obj.scrInfo.offset  = (obj.scrInfo.resolution{end}-obj.scrInfo.resolution{1}*obj.scrInfo.sFac)/2;
    else
        obj.scrInfo.sFac    = 1;
        obj.scrInfo.offset  = [0 0];
    end

    % the interface is laid out and drawn with PTB's high quality text renderer
    assert((~ispc || ~~exist('libptbdrawtext_ftgl64.dll','file')) && Screen('Preference','TextRenderer')==1,...
        'Titta: Psychtoolbox''s high quality text renderer is required. Make sure its text plugin is installed and working (see ''help DrawTextPlugin'') and do not select another renderer with Screen(''Preference'',''TextRenderer'').')
end
