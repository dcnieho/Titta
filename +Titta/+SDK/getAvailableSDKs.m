function versions = getAvailableSDKs()
% Return loadable SDK major versions, in preference order.
versions = [];
for version = [2 1]
    try
        Titta.detail.getMexFunction('SDK',version);
        versions(end+1) = version;
    catch
        % A binary may be missing or one of its native dependencies unavailable.
    end
end
end
