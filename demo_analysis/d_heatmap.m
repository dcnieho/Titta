function d_heatmap(root)
% Static fixation heatmaps. Requires b_detFix, independent of AOI analysis.
%
% d_heatmap() uses the demo_analysis folder. d_heatmap(ROOT) uses another
% folder with the same layout (data, stimuli, AOIs, results).

here = fileparts(mfilename('fullpath'));
if nargin<1, root = here; end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(here,'function_library'));
opt = heatmapOptions();
opt.window = [0 inf];           % ms from stimulus onset
opt.perParticipant = false;     % true for separate maps
opt.weightDuration = true;
opt.normalize = true;           % equal total weight per participant
opt.saveValues = false;         % also save the numeric map
exportHeatmaps(root,opt,false);
end
