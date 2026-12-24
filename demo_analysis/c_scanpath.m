function c_scanpath(root)
% Save one scanpath per presentation, including repeated stimuli.
%
% c_scanpath() uses the demo_analysis folder. c_scanpath(ROOT) uses another
% folder with the same layout (data, stimuli, AOIs, results).

here = fileparts(mfilename('fullpath'));
if nargin<1, root = here; end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(genpath(fullfile(here,'function_library')));
window = [0 inf];                % ms from stimulus onset
sizeByDuration = true;
radius = 18;                     % image pixels for a 200 ms fixation
opacity = .65;
colors = [0 200 70; 40 130 255; 240 60 40]; % first, intermediate, last
numberFixations = true;
connect = true;
showAOIs = false;
out = fullfile(root,'results','scanpaths');
if ~isfolder(out), mkdir(out); end
for trial=analysisTrials(root,true,false,false)
    [img,scale] = trialImage(trial,root,showAOIs);
    fix = trial.fix;
    duration = min(fix(:,2),min(window(2),trial.duration))-max(fix(:,1),max(0,window(1)));
    keep = duration>0 & all(isfinite(fix(:,3:4)),2);
    xy = (fix(keep,3:4)-trial.rect(1:2)).*scale;
    duration = duration(keep);
    if connect
        for k=2:size(xy,1)
            img = gazeOverlay(img,xy(k-1:k,:),2,[255 255 255],opacity,true);
        end
    end
    for k=1:size(xy,1)
        r = radius;
        if sizeByDuration, r = radius*sqrt(duration(k)/200); end % area proportional to time
        c = 2;
        if k==1, c = 1; elseif k==size(xy,1), c = 3; end
        img = gazeOverlay(img,xy(k,:),r,colors(c,:),opacity,false);
        if numberFixations, img = frameLabel(img,num2str(k),xy(k,:)); end
    end
    imwrite(img,fullfile(out,[trial.id '.png']));
end
end
