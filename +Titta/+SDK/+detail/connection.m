function [address,version] = connection(tracker,version)
% Select a matching address and SDK from one discovery result.
assert(isscalar(tracker) && isfield(tracker,'address') && isfield(tracker,'SDKMajorVersion'),...
    'Titta:InvalidTracker','Expected one tracker with address and SDKMajorVersion.')
if nargin<2 || isempty(version), version = tracker.SDKMajorVersion; end
validateattributes(version,{'numeric'},{'scalar','integer','>=',1,'<=',2})
address = tracker.address;
if version~=tracker.SDKMajorVersion
    assert(isfield(tracker,'availableSDKs') && isfield(tracker,'availableAddresses'),...
        'Titta:SDKMismatch','The tracker has no alternate SDK addresses.')
    idx = find(tracker.availableSDKs==version,1);
    assert(~isempty(idx),'Titta:SDKMismatch','No address available for SDK v%d.',version)
    address = tracker.availableAddresses{idx};
end
address = Titta.utils.ensureStringIsChar(address);
validateattributes(address,{'char'},{'row','nonempty'})
end
