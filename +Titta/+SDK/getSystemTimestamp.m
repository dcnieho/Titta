function timestamp = getSystemTimestamp(version)
% Current Tobii system time in microseconds, without a tracker or Psychtoolbox.
persistent defaultMex
if nargin<1 || isempty(version)
    if isempty(defaultMex)
        defaultMex = Titta.detail.getMexFunction('SDK');
    end
    timestamp = defaultMex('getSystemTimestamp');
else
    fnc = Titta.detail.getMexFunction('SDK',version);
    timestamp = fnc('getSystemTimestamp');
end
end
