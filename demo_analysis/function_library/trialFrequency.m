function hz = trialFrequency(session)
if isfield(session,'systemInfo') && isfield(session.systemInfo,'model')
    hz = Titta.detail.effectiveFrequency(session.settings,session.systemInfo.model);
else
    hz = Titta.detail.effectiveFrequency(session.settings);
end
end
