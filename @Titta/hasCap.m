function out = hasCap(obj,cap)
    out = ismember(cap,obj.systemInfo.capabilities);
end
