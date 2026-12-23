function [fnc,file,version] = getMexFunction(kind,version,debugMode)
% Resolve and load each native interface once per SDK and build variant.
% Only an omitted SDK version permits fallback.
persistent handles files defaults
if isempty(handles)
    handles = cell(2,2,2);
    files = cell(2,2,2);
    defaults = zeros(2,2);
end
if nargin<3 || isempty(debugMode), debugMode = false; end
validateattributes(debugMode,{'logical'},{'scalar'})
build = 1+debugMode;
switch kind
    case 'SDK'
        api = 1;
        prefix = 'sdk';
    case 'LSL'
        api = 2;
        prefix = 'lsl_sdk';
    otherwise
        error('Titta:UnknownInterface','Unknown MEX interface "%s".',kind)
end
if nargin<2 || isempty(version)
    version = defaults(api,build);
    if ~version
        try
            [fnc,file,version] = Titta.detail.getMexFunction(kind,2,debugMode);
        catch v2
            try
                [fnc,file,version] = Titta.detail.getMexFunction(kind,1,debugMode);
            catch v1
                error('Titta:NoSDK','Could not load either %s MEX file.\n%s\n%s',kind,v2.message,v1.message)
            end
        end
        defaults(api,build) = version;
        return
    end
elseif ~isnumeric(version) || ~isscalar(version) || ~ismember(version,[1 2])
    error('Titta:SDKVersion','The SDK major version must be 1 or 2.')
end
fnc = handles{api,version,build};
if isempty(fnc)
    name = sprintf('Titta.mex.%s_v%d',prefix,version);
    if debugMode, name = [name '_d']; end
    file = which(name);
    [~,~,extension] = fileparts(file);
    if ~strcmpi(extension,['.' mexext])
        error('Titta:MissingMex','Cannot find the MEX file "%s" on the MATLAB path.',name)
    end
    fnc = str2func(name);
    fnc('touch');
    handles{api,version,build} = fnc;
    files{api,version,build} = file;
else
    file = files{api,version,build};
end
end
