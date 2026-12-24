function c_gazeVideo(root)
% Replay a trial at its recorded timing, optionally showing fixation estimates.
%
% c_gazeVideo() uses the demo_analysis folder. c_gazeVideo(ROOT) uses another
% folder with the same layout (data, stimuli, AOIs, results).

here = fileparts(mfilename('fullpath'));
if nargin<1, root = here; end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(genpath(fullfile(here,'function_library')));
opt.fps = 60;
opt.speed = 1;
opt.timecode = true;
opt.separateEyes = true; % red left, blue right, or average valid eyes
opt.trailMs = 0;
opt.showFixations = true;
opt.growFixations = true;
opt.showAOIs = false;
opt.includeBaseline = false;
out = fullfile(root,'results','gazeVideos');
if ~isfolder(out), mkdir(out); end
for trial=analysisTrials(root,opt.showFixations,true,opt.includeBaseline)
    exportGazeVideo(trial,root,out,opt);
end
end
