function tracker = getEyeTrackerFromAddress(address,version)
% Resolve one address. An explicit SDK version disables fallback.
address = Titta.utils.ensureStringIsChar(address);
if nargin<2, version = []; end
automatic = isempty(version);
[fnc,~,version] = Titta.detail.getMexFunction('SDK',version);
try
    info = fnc('getEyeTrackerFromAddress',address);
catch err
    % Older tet-tcp addresses may be rejected as invalid by SDK v2.
    unavailable = ~isempty(regexp(err.message,'TOBII_RESEARCH_STATUS_SE_(NOT_AVAILABLE|CONNECTION_FAILED|NOT_SUPPORTED)','once'));
    if ~automatic || version~=2 || ~(unavailable || strncmp(address,'tet-tcp://',10))
        rethrow(err)
    end
    try
        fnc = Titta.detail.getMexFunction('SDK',1);
    catch
        rethrow(err)
    end
    version = 1;
    info = fnc('getEyeTrackerFromAddress',address);
end
tracker = Titta.SDK.detail.trackerInfo(info,fnc,version);
end
