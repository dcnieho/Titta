function success = startLogging(initialBufferSize,version)
% Start logging across all instances of this SDK version.
if nargin<2, version = []; end
fnc = Titta.detail.getMexFunction('SDK',version);
% optional buffer size input
if nargin>0 && ~isempty(initialBufferSize)
    success = fnc('startLogging',uint64(initialBufferSize));
else
    success = fnc('startLogging');
end
end
