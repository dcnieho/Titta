function a_ophakker(myDir)
% Cut recordings up into trials.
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
% a_ophakker() uses the demo_analysis folder. a_ophakker(MYDIR) uses another
% folder with the same layout (data, stimuli, AOIs, results).

% setup directories
here = fileparts(mfilename('fullpath'));
if nargin<1, myDir = here; end
dirs.funclib    = fullfile(here,'function_library');
% Put the MAT files saved by the readme demos in demo_analysis/data/mat.
dirs.mat        = fullfile(myDir,'data','mat');
dirs.msgsO      = fullfile(myDir,'data','msgs_ophak');
dirs.samplesO   = fullfile(myDir,'data','samples_ophak');
dirs.stims      = fullfile(myDir,'stimuli');
if ~isfolder(dirs.msgsO),       mkdir(dirs.msgsO);      end
if ~isfolder(dirs.samplesO),    mkdir(dirs.samplesO);   end
if ~isfolder(dirs.stims),       mkdir(dirs.stims);      end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(genpath(dirs.funclib));

%%% cut up the data file into tasks
[files,nfiles] = sessionFiles(dirs.mat);

if 0
    % filter so we only get data that matches the filter. uses regexp
    filtstr = '^(?!01|02|03).*$';
    results = regexpi({files.name}.',filtstr,'start');
    files   = files(~cellfun(@isempty,results));
    nfiles  = length(files);
end

for p=1:nfiles
    disp(files(p).name)
    % read msgs and data
    dat     = loadRecording(fullfile(dirs.mat,files(p).name),'expt','messages','data/gaze');
    scrRes  = dat.expt.resolution;
    ts      = dat.data.gaze.systemTimeStamp;
    % the Pro SDK does not guarantee invalid data is nan. Set to nan if
    % invalid
    [~,left,right] = Titta.gazePixels(dat.data.gaze,scrRes,dat);
    dat.data.gaze. left.pupil.diameter(~dat.data.gaze. left.pupil.valid) = nan;
    dat.data.gaze.right.pupil.diameter(~dat.data.gaze.right.pupil.valid) = nan;
    % Pupil measurements do not require a gaze calibration.
    samp    = [left; right; dat.data.gaze.left.pupil.diameter; dat.data.gaze.right.pupil.diameter];
    header  = {'t','gaze_point_LX','gaze_point_LY','gaze_point_RX','gaze_point_RY','pupil_diameter_L','pupil_diameter_R'};
    [timest,what,msgs] = parseMsgs(dat.messages);
    
    % split up per task and write
    for q=1:length(timest.fix)
        fname = sprintf('%s_R%03d.txt',files(p).fname,q);
        fprintf('%s\n',fname);
        
        % msgs
        fid = fopen(fullfile(dirs.msgsO,fname),'wt');
        t = msgs{q}.';
        fprintf(fid,'%d\t%s\n',t{:});
        fclose(fid);
        
        % data
        fid = fopen(fullfile(dirs.samplesO,fname),'wt');
        fmt = repmat('%s\t',1,length(header));
        fmt(end) = 'n';
        % header
        fprintf(fid,fmt,header{:});
        % data
        fmt = ['%ld\t' repmat('%.2f\t',1,length(header)-3) repmat('%.4f\t',1,2)];
        fmt(end) = 'n';
        qSel = ts>=timest.fix(q) & ts<timest.end(q);
        data = [num2cell(ts(qSel)); num2cell(samp(:,qSel))];
        fprintf(fid,fmt,data{:});
        fclose(fid);

        % copy stimuli, if needed
        fInfo = [dat.expt.stim.fInfo];
        qWhich= strcmp({fInfo.name},what{q});
        imgFile     = fullfile(dat.expt.stim(qWhich).fInfo.folder,what{q});
        imgFileOut  = fullfile(dirs.stims,what{q});
        if exist(imgFile,'file') && ~exist(imgFileOut,'file')
            copyfile(imgFile,imgFileOut,'f');
        end
    end
end
end
