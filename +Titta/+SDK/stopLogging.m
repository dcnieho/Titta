function stopLogging(version)
% Stop logging across all instances of this SDK version.
if nargin<1, version = []; end
fnc = Titta.detail.getMexFunction('SDK',version);
fnc('stopLogging');
end
