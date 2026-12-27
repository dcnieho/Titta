function hz = effectiveFrequency(settings,model)
% effectiveFrequency  Expected gaze sampling rate in Hz.
%
%   hz = Titta.detail.effectiveFrequency(settings) uses settings.tracker
%   to identify the eye tracker. If that field is absent, it returns
%   settings.freq unchanged.
%
%   hz = Titta.detail.effectiveFrequency(settings,model) uses model in
%   place of settings.tracker. For a saved recording, pass
%   session.systemInfo.model to use the model that recorded the data.
%
%   The X2-30_Compact reports 40 Hz through the SDK but delivers 30 gaze
%   samples per second. For this model, a settings.freq of 40 gives 30 Hz.
%   All other model and frequency combinations return settings.freq.

hz = settings.freq;
if hz~=40, return; end
if nargin<2
    if ~isfield(settings,'tracker'), return; end
    model = settings.tracker;
end
if strcmp(model,'X2-30_Compact')
    hz = 30;
end
end
