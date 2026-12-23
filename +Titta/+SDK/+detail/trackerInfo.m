function info = trackerInfo(info,fnc,version)
% Keep each address paired with the SDK that supplied it, even for empty results.
if isempty(info)
    fields = [fieldnames(info); {'SDKVersion';'SDKMajorVersion';'availableSDKs';'availableAddresses'}];
    info = repmat(cell2struct(cell(size(fields)),fields),size(info));
    return
end
fullVersion = fnc('getSDKVersion');
for k = 1:numel(info)
    info(k).SDKVersion = fullVersion;
    info(k).SDKMajorVersion = version;
    info(k).availableSDKs = version;
    info(k).availableAddresses = {info(k).address};
end
end
