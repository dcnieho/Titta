% Reconstruct saved validation episodes offline in tracker coordinates.
clear variables
root = fileparts(mfilename('fullpath'));
originalPath = path;
addpath(fileparts(fileparts(mfilename('fullpath')))); % Titta.getValidationSummary
addpath(fullfile(root,'function_library'));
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
path(originalPath);
