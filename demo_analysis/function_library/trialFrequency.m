function hz = trialFrequency(session)
hz = session.settings.freq;
% This model reports 40 Hz for its 30 Hz stream (see b_detFix).
if hz==40 && isfield(session,'systemInfo') && strcmp(session.systemInfo.model,'X2-30_Compact')
    hz = 30;
end
end
