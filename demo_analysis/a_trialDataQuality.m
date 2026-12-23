% Trial data quality from the original recording, including empty trials.
clear variables
root = fileparts(mfilename('fullpath'));
originalPath = path;
addpath(fullfile(root,'function_library'));
out = fullfile(root,'results');
if ~isfolder(out), mkdir(out); end
files = sessionFiles(fullfile(root,'data','mat'));
rows = cell(0,13);
for k=1:numel(files)
    [~,subject] = fileparts(files(k).name);
    s = loadRecording(fullfile(files(k).folder,files(k).name),'messages','settings','data/gaze','systemInfo');
    [times,stim] = parseMsgs(s.messages);
    hz = trialFrequency(s);
    for r=1:numel(stim)
        stats = trialQuality(s.data.gaze,times.start(r),times.end(r),hz,s.settings.calibrateEye);
        for j=1:size(stats,1)
            rows(end+1,:) = [{subject,r,stim{r}} stats(j,:)]; %#ok<SAGROW>
        end
    end
end
result = cell2table(rows,'VariableNames',{'Subject','RunNr','Stimulus','Eye','DurationMs',...
    'Frequency','ExpectedSamples','ReceivedSamples','ValidSamples','MissingPct','InvalidPct','DataLossPct','LongestLossMs'});
writetable(result,fullfile(out,'trialDataQuality.tsv'),'FileType','text','Delimiter','tab');
path(originalPath);
