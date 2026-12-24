function a_showValidation(root)
% Reconstruct saved validation episodes offline in tracker coordinates.
%
% a_showValidation() uses the demo_analysis folder. a_showValidation(ROOT) uses another
% folder with the same layout (data, stimuli, AOIs, results).

here = fileparts(mfilename('fullpath'));
if nargin<1, root = here; end
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fileparts(fileparts(mfilename('fullpath')))); % Titta.getValidationSummary
addpath(fullfile(here,'function_library'));
selectedOnly = true;     % latest usable validation for the selected calibration in each session
drawCalibration = false; % also export the SDK calibration samples
out = fullfile(root,'results','validation');
if ~isfolder(out), mkdir(out); end
files = sessionFiles(fullfile(root,'data','mat'));
for k=1:numel(files)
    [~,subject] = fileparts(files(k).name);
    s = loadRecording(fullfile(files(k).folder,files(k).name),'calibration');
    for j=1:numel(s.calibration)
        prefix = fullfile(out,sprintf('%s_session%02d',subject,j));
        exportValidation(s.calibration{j},prefix,selectedOnly,drawCalibration);
    end
end
end
