function [texs] = loadStimuliFromFolder(fold,extsOrFileNames,wpnt,scrSize,qDontScaleUp)

if nargin<5 || isempty(qDontScaleUp)
    qDontScaleUp = true;
end

if ~exist(fold,'dir')
    error('stimulus folder does not exist: %s',fold);
end

if nargin<3, wpnt = []; end
if nargin<4, scrSize = []; end
stims = dir(fold);
stims = stims(~[stims.isdir]);
filters = cellstr(extsOrFileNames);
[~,~,exts] = cellfun(@fileparts,filters,'UniformOutput',false);
if all(~cellfun(@isempty,exts))
    % Respect the order of the requested files.
    [present,idx] = ismember(filters,{stims.name});
    if ~all(present)
        error('Missing stimuli in %s: %s',fold,strjoin(filters(~present),', '))
    end
    stims = stims(idx);
else
    [~,~,extensions] = cellfun(@fileparts,{stims.name},'UniformOutput',false);
    stims = stims(ismember(lower(extensions),strcat('.',lower(filters))));
end

texs = [];
for p=1:length(stims)
    stimName = fullfile(fold,stims(p).name);
    
    tex = Titta.ui.loadStimulus(stimName,wpnt,scrSize,qDontScaleUp);
    if p==1
        texs = tex;
    else
        texs = [texs tex]; %#ok<AGROW>
    end
end
