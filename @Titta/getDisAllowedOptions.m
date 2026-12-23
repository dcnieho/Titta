function notAllowed = getDisAllowedOptions()
    % blacklist of options that cannot be set once Titta.init() has
    % run
    notAllowed = {...
        'tracker'
        'serialNumber'
        'licenseFile'
        'numTries'
        'allowSDKFallback'
        'tittaMexVersion'
        'connectRetryWait'
        'debugMode'
        };
end
