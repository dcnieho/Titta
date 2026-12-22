% Replay a trial at its recorded timing, optionally showing fixation estimates.
clear variables
root = fileparts(mfilename('fullpath'));
originalPath = path;
addpath(genpath(fullfile(root,'function_library')));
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
path(originalPath);
