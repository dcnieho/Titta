function c_showFix(myDir)
% Show gaze data and fixations for each trial.
%
% this demo code is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8
%
% c_showFix() uses the demo_analysis folder. c_showFix(MYDIR) uses another
% folder with the same layout (data, stimuli, AOIs, results).

% setup directories
here = fileparts(mfilename('fullpath'));
if nargin<1, myDir = here; end
dirs.funclib    = fullfile(here,'function_library');
dirs.mat        = fullfile(myDir,'data','mat');
dirs.fix        = fullfile(myDir,'data','fixDet');
dirs.msgsO      = fullfile(myDir,'data','msgs_ophak');
dirs.stims      = fullfile(myDir,'stimuli');
dirs.AOImasks   = fullfile(myDir,'results','AOImasks');
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(genpath(dirs.funclib));


% For unattended PNG export set doShow=false and doSave=true.
doShow = true;
doSave = false;
doPause = true;
dirs.plots = fullfile(myDir,'results','diagnostics');
if doSave && ~isfolder(dirs.plots), mkdir(dirs.plots); end

%%% get all trials, parse into subject and stimulus
[files,nfiles]  = FileFromFolder(dirs.fix,[],'mat');
files           = parseFileNames(files);

if 0
    % filter so we only get data that matches the filter. uses regexp
    filtstr = '^(?!01|02|03).*$';
    results = regexpi({files.name}.',filtstr,'start');
    files   = files(~cellfun(@isempty,results));
    nfiles  = length(files);
end

fhndl   = -1;
lastRead= '';
for p=1:nfiles
    % load fix data
    dat  = load(fullfile(dirs.fix,[files(p).fname '.mat'])); dat = dat.dat;
    if isempty(dat.time)
        warning('no data for %s, empty file',files(p).fname);
        continue;
    end
    
    % get msgs
    msgs    = loadMsgs(fullfile(dirs.msgsO,[files(p).fname '.txt']));
    [times,what,msgs] = parseMsgs(msgs);

    sessionFileName = files(p).subj;
    if ~strcmp(lastRead,sessionFileName)
        sess = loadRecording(fullfile(dirs.mat,sessionFileName),'expt');
        lastRead = sessionFileName;
        fInfo = [sess.expt.stim.fInfo];
    end
    qWhich= strcmp({fInfo.name},what{1});
    
    % load img, if only one
    img = struct();
    if ~~exist(fullfile(dirs.AOImasks,what{1}),'file')
        img.data = imread(fullfile(dirs.AOImasks,what{1}));
    elseif isfile(fullfile(dirs.stims,what{1}))
        img.data = imread(fullfile(dirs.stims,what{1}));
    elseif ~~exist(fullfile(sess.expt.stim(qWhich).fInfo.folder,what{1}),'file')
        img.data = imread(fullfile(sess.expt.stim(qWhich).fInfo.folder,what{1}));
    else
        img      = [];
    end
    if ~isempty(img)
        % get position on screen
        stimRect = sess.expt.stim(qWhich).scrRect;
        img.x    = linspace(stimRect(1),stimRect(3),size(img.data,2));
        img.y    = linspace(stimRect(2),stimRect(4),size(img.data,1));
    end
    
    % plot
    if ~ishghandle(fhndl)
        fhndl = figure('Visible','off','Units','normalized','Position',[0 0 1 1]);  % make fullscreen figure
    else
        set(groot,'CurrentFigure',fhndl);
        clf;
    end
    if doShow, figure(fhndl); end  % assert visibility to bring window to front again after keypress
    drawFix(dat,dat.fix,[dat.I2MCopt.xres dat.I2MCopt.yres],img,[dat.I2MCopt.missingx dat.I2MCopt.missingy],sprintf('subj %s, trial %03d, stim: %s',files(p).subj,files(p).runnr,what{1}));
    if doSave
        print(fhndl,fullfile(dirs.plots,[files(p).fname '.png']),'-dpng','-r120','-noui');
    end
    if doShow && doPause, pause; end
    if ~ishghandle(fhndl)
        break;
    end
end
if ishghandle(fhndl)
    close(fhndl);
end
end
