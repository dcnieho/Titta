% Group gaze heatmap videos. Samples require only the session MAT files.
clear variables
root = fileparts(mfilename('fullpath'));
originalPath = path;
addpath(fullfile(root,'function_library'));
opt = heatmapOptions();
opt.source = 'samples';          % 'samples' or 'fixations'
opt.mode = 'window';             % 'window' or 'cumulative'
opt.windowMs = 100;
opt.gridStep = 0;                % 0 = exact, e.g. 4 = approximate on a 4 px grid
opt.fps = 30;
opt.scale = 1;
opt.timecode = true;
exportHeatmaps(root,opt,true);
path(originalPath);
