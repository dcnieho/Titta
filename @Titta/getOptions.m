function out = getOptions(obj)
    % Get active settings
    %
    %    SETTINGS = Titta.getOptions() returns the currently active
    %    settings. Only those settings that can be changed in the
    %    current state are returned (which is a subset of all
    %    settings once Titta.init() has been called)
    %
    %    See also TITTA.SETOPTIONS

    out = obj.settings;
    if ~obj.isInitialized
        % no-op, return all settings
    else
        % return only the subset that can be changed "live"
        remOpts = obj.getDisAllowedOptions();
        for p=1:numel(remOpts)
            out = rmfield(out,remOpts{p});
        end
    end
end
