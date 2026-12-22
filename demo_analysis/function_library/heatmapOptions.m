function opt = heatmapOptions()
% Shared rendering defaults. Set distance to match the experiment.
opt.distanceCm = 65;
opt.sigmaDeg = 1;
opt.colors = turbo(256);
opt.opacity = .75;
opt.threshold = .05; % fraction of peak below which the stimulus is unaltered
opt.source = 'fixations';
opt.perParticipant = false;
opt.gridStep = 0;
opt.scale = 1;
end
