function addTittaToPath(persist)
% Use addTittaToPath(false) for the current session only.
% adds titta to path, ignoring at least some of the unneeded folders
mpath           = path;
mpath           = strsplit(mpath, pathsep);
opath           = fileparts(mfilename('fullpath'));

% remove any old path values
opathesc        = regexptranslate('escape',opath);
pattern = ['^' opathesc '(' regexptranslate('escape',filesep) '|$)'];
if ispc, pattern = ['(?i)' pattern]; end
qTittaPath = ~cellfun(@isempty,regexp(mpath,pattern,'once'));
if any(qTittaPath)
    rmpath(mpath{qTittaPath});
end

% MATLAB finds class and namespace folders through their parent.
addpath(opath);
if isfolder(fullfile(opath,'tests')), addpath(fullfile(opath,'tests')); end

ws = fullfile(opath,'+TalkToProLab','MatlabWebSocket');
if isfolder(fullfile(ws,'src')) && isfolder(fullfile(ws,'jar'))
    addpath(fullfile(ws,'src'),fullfile(ws,'jar'));
end

if nargin<1 || persist, savepath; end
disp('--->>> Added Titta to the path...')
