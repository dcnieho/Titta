function data = getLog(clearLogBuffer,version)
% Read the shared SDK log, optionally clearing it.
if nargin<2, version = []; end
fnc = Titta.detail.getMexFunction('SDK',version);
% optional clear buffer input
if nargin>0 && ~isempty(clearLogBuffer)
    data = fnc('getLog',clearLogBuffer);
else
    data = fnc('getLog');
end
data = [data{:}];
end
