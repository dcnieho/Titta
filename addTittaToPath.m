function addTittaToPath(persist)
% Use addTittaToPath(false) for the current session only.
% adds titta to path, ignoring at least some of the unneeded folders
mpath           = path;
mpath           = strsplit(mpath, pathsep);
opath           = fileparts(mfilename('fullpath'));

% remove any old path values
opathesc        = regexptranslate('escape',opath);
qTittaPath      = ~cellfun(@isempty,regexpi(mpath,opathesc));
if any(qTittaPath)
    rmpath(mpath{qTittaPath});
end

% add new paths
opaths          = genpath(opath);
opaths          = strsplit(opaths,pathsep);
sep             = regexptranslate('escape',filesep);
pathExceptions  = [sep '\.git|' sep '\.github|' sep '\.venv|' sep 'deps|' sep 'demos|' sep '\.vs|' sep 'build|' sep 'tools|' sep 'dist|' sep 'python|' sep 'SDK_wrapper|' sep 'LSL_streamer|' sep 'demo_analysis|' sep 'demo_experiments'];

% Only filter subdirectories of this installation, not its parent folders.
relativePaths   = regexprep(opaths,['^' opathesc],'');
qAdd            = ~cellfun(@isempty,opaths) & cellfun(@isempty,regexpi(relativePaths,pathExceptions)); % true where regexp _didn't_ match
addpath(opaths{qAdd});

% genpath skips namespaces. MatlabWebSocket uses ordinary classes and a JAR.
ws = fullfile(opath,'+TalkToProLab','MatlabWebSocket');
if isfolder(fullfile(ws,'src')) && isfolder(fullfile(ws,'jar'))
    addpath(fullfile(ws,'src'),fullfile(ws,'jar'));
end

if nargin<1 || persist, savepath; end
disp('--->>> Added Titta to the path...')
