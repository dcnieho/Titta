function trackers = findAllEyeTrackers(version)
% Discover with both available SDKs (v2 first), or only the specified version.
% Pass one returned struct to Titta.init or Titta.SDK.EyeTracker to connect.
if nargin<1 || isempty(version)
    versions = Titta.SDK.getAvailableSDKs();
    if isempty(versions)
        error('Titta:NoSDK','No Tobii SDK MEX file could be loaded.')
    end
else
    validateattributes(version,{'numeric'},{'scalar'})
    versions = version;
end
for k = 1:numel(versions)
    fnc = Titta.detail.getMexFunction('SDK',versions(k));
    found = Titta.SDK.detail.trackerInfo(fnc('findAllEyeTrackers'),fnc,versions(k));
    if k==1, trackers = found(1:0); end
    % also for one SDK, which may list an eye tracker once per network interface
    trackers = Titta.SDK.detail.mergeTrackers(trackers,found);
end
end
