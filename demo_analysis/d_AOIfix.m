function d_AOIfix(myDir)
% Determine which AOIs the fixations are in.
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
% d_AOIfix() uses the demo_analysis folder. d_AOIfix(MYDIR) uses another
% folder with the same layout (data, stimuli, AOIs, results).

% setup directories
here = fileparts(mfilename('fullpath'));
if nargin<1, myDir = here; end
dirs.funclib    = fullfile(here,'function_library');
dirs.mat        = fullfile(myDir,'data','mat');
dirs.fix        = fullfile(myDir,'data','fixDet');
dirs.msgsO      = fullfile(myDir,'data','msgs_ophak');
dirs.AOIfix     = fullfile(myDir,'data','AOIfix');
dirs.AOIs       = fullfile(myDir,'AOIs');
if ~isfolder(dirs.AOIfix), mkdir(dirs.AOIfix); end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(genpath(dirs.funclib));

%*****************************************************************
%*****************************************************************

%%% get all trials, parse into subject and stimulus
[files,nfiles] = FileFromFolder(dirs.fix,[],'mat');
files           = parseFileNames(files);

if 0
    % filter so we only get data that matches the filter. uses regexp
    filtstr = '^(?!01|02|03).*$';
    results = regexpi({files.name}.',filtstr,'start');
    files   = files(~cellfun(@isempty,results));
    nfiles  = length(files);
end

% load all AOIs
maskThreshold = .8; % normalized intensity, strictly greater is inside
AOI     = loadAllAOIFolders(dirs.AOIs,'png',[],[],maskThreshold);    % AOI is struct met alle gegevens van de AOI masks
AOInms  = {AOI.name};

% per subject, per trial, read data and see which AOIs fixations are in, if
% any. 0 is other (no AOI), -1 is not on stimulus, -2 is out of screen
lastRead= '';
for p=1:nfiles
    disp(files(p).fname)
    
    % load fix data
    dat     = load(fullfile(dirs.fix,[files(p).fname '.mat'])); dat = dat.dat;
    
    if isempty(dat.time)
        warning('no data for %s, empty file',files(p).fname);
        continue;
    end
    
    % get msgs
    msgs    = loadMsgs(fullfile(dirs.msgsO,[files(p).fname '.txt']));
    [times,what,~] = parseMsgs(msgs);

    sessionFileName = files(p).subj;
    if ~strcmp(lastRead,sessionFileName)
        sess = loadRecording(fullfile(dirs.mat,sessionFileName),'expt');
        lastRead = sessionFileName;
        fInfo = [sess.expt.stim.fInfo];
    end
    qWhich= strcmp({fInfo.name},what{1});
    assert(sum(qWhich)==1,'No or too many presentation info (texs field) found for this stimulus')
    
    % get more info about stimulus shown etc
    tex     = sess.expt.stim(qWhich);
    qAOI    = strcmp(what{1},AOInms);
    assert(nnz(qAOI)<=1,'Duplicate AOI list for %s',what{1})
    
    % throw out fixations that onset before first stimulus shown
    % Count fixations starting at or after onset, excluding baseline carryover.
    originalIDs = find(dat.fix.startT>=0);
    masks = [];
    if any(qAOI)
        masks = AOI(qAOI).AOIs;
        % Fixations are mapped to stimulus pixels, so each AOI mask must
        % have the same pixel dimensions as the stimulus.
        assert(all(arrayfun(@(m) isequal(tex.size,size(m.bool)),masks)),'AOI and stimulus sizes differ')
    end
    temp = detAOIfix(masks,dat.fix.xpos(originalIDs),dat.fix.ypos(originalIDs),sess.expt.resolution,tex.scrRect,1./tex.scaleFac);
    
    % use fixation ID to find corresponding info about the fixations.
    % This as one fixation can be in multiple AOIs
    fixAOI          = cell(size(temp,1),11);
    fixAOI(:,2)     = temp(:,1);    % fixation sequence number
    fixAOI(:,10:11) = temp(:,2:3);  % AOI sequence number and name
    for r=1:size(fixAOI,1)
        fnr = originalIDs(fixAOI{r,2});
        fixAOI{r,2} = fnr;
        fixAOI(r,[1 3:9]) = {what{1},dat.fix.startT(fnr)/1000,dat.fix.dur(fnr)/1000,dat.fix.xpos(fnr),dat.fix.ypos(fnr),dat.fix.RMSxy(fnr),dat.fix.BCEA(fnr),dat.fix.fracinterped(fnr)*100};
    end
    
    % open file, write data
    fid = fopen(fullfile(dirs.AOIfix,[files(p).fname '.tsv']),'wt');
    fprintf(fid,'stimulus name\tfixNr\tstartT\tduration\tX (pix)\tY (pix)\tRMS\tBCEA\tdata loss (%%)\tAOI nr\tAOI name\n');
    schrijfdata = fixAOI.';
    if ~isempty(schrijfdata)
        fprintf(fid,'%s\t%d\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.1f\t%d\t%s\n',schrijfdata{:});
    end
    fclose(fid);
end
end
