% Static fixation heatmaps. Requires b_detFix, independent of AOI analysis.
clear variables
root = fileparts(mfilename('fullpath'));
originalPath = path;
addpath(fullfile(root,'function_library'));
opt = heatmapOptions();
opt.window = [0 inf];           % ms from stimulus onset
opt.perParticipant = false;     % true for separate maps
opt.weightDuration = true;
opt.normalize = true;           % equal total weight per participant
opt.saveValues = false;         % also save the numeric map
exportHeatmaps(root,opt,false);
path(originalPath);
