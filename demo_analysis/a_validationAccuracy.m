function a_validationAccuracy(myDir)
% Write the validation results of each recording to results/validation_metrics.xls.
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
% a_validationAccuracy() uses the demo_analysis folder. a_validationAccuracy(MYDIR) uses another
% folder with the same layout (data, stimuli, AOIs, results).

% setup directories
here = fileparts(mfilename('fullpath'));
if nargin<1, myDir = here; end
dirs.funclib    = fullfile(here,'function_library');
dirs.mat        = fullfile(myDir,'data','mat');
dirs.out        = fullfile(myDir,'results');
if ~isfolder(dirs.out), mkdir(dirs.out); end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fileparts(fileparts(mfilename('fullpath')))); % Titta.getValidationSummary
addpath(genpath(dirs.funclib));


%%% get all trials, parse into subject and stimulus
[files,nfiles]  = sessionFiles(dirs.mat);


fid = fopen(fullfile(dirs.out,'validation_metrics.xls'),'wt');
fprintf(fid,'subject\tacc L (%1$s)\tacc R (%1$s)\trms L (%1$s)\trms R (%1$s)\tstd L (%1$s)\tstd R (%1$s)\tdata loss L (%%)\tdata loss R(%%)\n',char(176));

for p=1:nfiles
    fprintf('%s\n',files(p).fname);
    
    % load data file
    C = loadRecording(fullfile(dirs.mat,files(p).name),'calibration');
    acc = recordingMetrics(C.calibration);
    fprintf(fid,'%s\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\n',files(p).fname,acc);
end
fclose(fid);
end
