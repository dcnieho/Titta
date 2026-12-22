function guard = demoDisplayGuard()
% The demos own the PTB windows. Clear the guard on both success and
% failure, as a script's variables survive errors in the base workspace.
priority = Priority();
prefs = {'Verbosity','SyncTestSettings','TextAlphaBlending','TextAntiAliasing','TextRenderer'};
values = cellfun(@(p) Screen('Preference',p),prefs,'UniformOutput',false);
guard = onCleanup(@restore);
    function restore()
        sca
        ListenChar(0);
        Priority(priority);
        for k=1:numel(prefs)
            Screen('Preference',prefs{k},values{k});
        end
    end
end
