function streams = getAllStreamsString(quoteChar,snakeCase,version)
% List stream names supported by this SDK version.
if nargin<3, version = []; end
fnc = Titta.detail.getMexFunction('SDK',version);
if nargin>1 && ~isempty(snakeCase)
    if isempty(quoteChar), quoteChar = ''; end
    streams = fnc('getAllStreamsString',Titta.utils.ensureStringIsChar(quoteChar),logical(snakeCase));
elseif nargin>0 && ~isempty(quoteChar)
    streams = fnc('getAllStreamsString',Titta.utils.ensureStringIsChar(quoteChar));
else
    streams = fnc('getAllStreamsString');
end
end
