function guard = displayGuard()
% On cleanup, close all PTB windows, show the cursor, restore keyboard
% input and reset priority and the Screen preferences saved below.
% In scripts, clear the guard on success and on error because variables
% survive in the base workspace.
priority = Priority();
prefs = {'Verbosity','SyncTestSettings','TextAlphaBlending','TextAntiAliasing','TextRenderer'};
values = cellfun(@(p) Screen('Preference',p),prefs,'UniformOutput',false);
guard = onCleanup(@() restore(priority,prefs,values));
end

function restore(priority,prefs,values)
sca
ListenChar(0);
Priority(priority);
for k=1:numel(prefs)
    Screen('Preference',prefs{k},values{k});
end
end
