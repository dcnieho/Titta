function resetScreen(~,wpnt,state)
    for w=length(wpnt):-1:1
        Screen('FillRect',      wpnt(w),state.bgClr{w});                            % reset background color
        Screen('BlendFunction', wpnt(w),state.osf{w},state.odf{w},state.ocm{w});    % reset blend function
        Screen('TextFont',      wpnt(w),state.text.font{w},state.text.style(w));
        Screen('TextColor',     wpnt(w),state.text.color{w});
        Screen('TextSize',      wpnt(w),state.text.size(w));
        Screen('Flip',          wpnt(w));                                           % clear screen
    end
end
