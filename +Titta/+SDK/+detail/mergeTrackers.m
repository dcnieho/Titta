function trackers = mergeTrackers(trackers,others)
% Prefer the first SDK's metadata. A device may use a different protocol
% and address with each SDK, so retain both for explicit SDK selection.
% If one SDK found a device at more than one address, only the first is kept.
trackers = trackers(:);
for k = 1:numel(others)
    other = others(k);
    match = false(size(trackers));
    for j = 1:numel(trackers)
        if ~isempty(other.serialNumber) && ~isempty(trackers(j).serialNumber)
            match(j) = strcmp(other.serialNumber,trackers(j).serialNumber);
        elseif ~isempty(other.address)
            match(j) = any(strcmp(other.address,trackers(j).availableAddresses));
        end
    end
    idx = find(match,1);
    if isempty(idx)
        trackers(end+1,1) = other;
    elseif ~ismember(other.SDKMajorVersion,trackers(idx).availableSDKs)
        trackers(idx).availableSDKs(end+1) = other.SDKMajorVersion;
        trackers(idx).availableAddresses{end+1} = other.address;
    end
end
end
