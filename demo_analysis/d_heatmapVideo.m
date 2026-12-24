function d_heatmapVideo(root)
% Group gaze heatmap videos. Samples require only the session MAT files.
%
% d_heatmapVideo() uses the demo_analysis folder. d_heatmapVideo(ROOT) uses another
% folder with the same layout (data, stimuli, AOIs, results).

here = fileparts(mfilename('fullpath'));
if nargin<1, root = here; end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(here,'function_library'));
opt = heatmapOptions();
opt.source = 'samples';          % 'samples' or 'fixations'
opt.mode = 'window';             % 'window' or 'cumulative'
opt.windowMs = 100;
opt.gridStep = 0;                % 0 = exact, e.g. 4 = approximate on a 4 px grid
opt.fps = 30;
opt.scale = 1;
opt.timecode = true;
exportHeatmaps(root,opt,true);
end
