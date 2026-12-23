function bufferSides = getAllBufferSidesString(quoteChar,version)
% List buffer sides supported by this SDK version.
if nargin<2, version = []; end
fnc = Titta.detail.getMexFunction('SDK',version);
if nargin>0 && ~isempty(quoteChar)
    bufferSides = fnc('getAllBufferSidesString',Titta.utils.ensureStringIsChar(quoteChar));
else
    bufferSides = fnc('getAllBufferSidesString');
end
end
