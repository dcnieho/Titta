function out = init(obj, address)
    % Initialize Titta instance
    %
    %    INSTANCE = Titta.init() uses the currently active settings to
    %    search and connect to the indicated Tobii eye tracker and
    %    initializes it.
    %
    %    INSTANCE = Titta.init(ADDRESS) bypasses the search for all
    %    connected eyetrackers and opens the tracker at the
    %    specified ADDRESS.
    %
    %    INSTANCE = Titta.init(TRACKER) uses a discovery result
    %    with its own address and SDK version for this connection.
    %
    %    See also TITTA.TITTA, TITTA.GETOPTIONS, TITTA.SETOPTIONS

    assert(~obj.isInitialized,'Titta is already initialized')
    if nargin<2, address = []; end
    [candidate,theTracker,sdk] = discoverTracker(obj.settings,address);
    obj.logStart = candidate.systemTimestamp;
    sessionLogging(candidate,sdk,true);
    obj.activeSDK = sdk;
    try
        candidate.init(theTracker.address);

        % apply license(s) if needed
        if ~isempty(obj.settings.licenseFile)
            if ~iscell(obj.settings.licenseFile)
                obj.settings.licenseFile = {obj.settings.licenseFile};
            end

            % load license files
            nLicenses   = length(obj.settings.licenseFile);
            licenses    = cell(1,nLicenses);
            for l = 1:nLicenses
            % Use absolute paths or paths relative to MATLAB's current working directory.
            licenses{l} = readLicense(obj.settings.licenseFile{l});
            end

            % apply to selected eye tracker.
            applyResults = candidate.applyLicenses(licenses);
            qFailed = ~strcmp(applyResults,'TOBII_RESEARCH_LICENSE_VALIDATION_RESULT_OK');
            if any(qFailed)
                info = cell(2,nnz(qFailed));
                info(1,:) = applyResults(qFailed);
                info(2,:) = obj.settings.licenseFile(qFailed);
                info = sprintf('  %s (%s)\n',info{:}); info(end) = [];
                error('Titta: the following provided license(s) couldn''t be applied:\n%s',info);
            end

            % applying license may have changed eye tracker's
            % capabilities or other info. get a fresh copy
            theTracker = candidate.getEyeTrackerInfo();
        end

        % set tracker-specific internal paramters
        switch obj.settings.tracker
            case 'Tobii Pro Fusion'
                obj.eyeImageCanvasSize = [600 300];    % width x height
        end

        % set tracker to operate at requested tracking frequency
        try
            candidate.frequency = obj.settings.freq;
        catch ME
            % provide nice error message
            allFs = ['[' sprintf('%d, ',theTracker.supportedFrequencies) ']']; allFs(end-2:end-1) = [];
            error('Titta: Error setting tracker sampling frequency to %d. Possible tracking frequencies for this %s are %s.\nRaw error info:\n%s',obj.settings.freq,obj.settings.tracker,allFs,ME.getReport('extended'))
        end

        % set eye tracking mode.
        if ~isempty(obj.settings.trackingMode)
            try
                candidate.trackingMode = obj.settings.trackingMode;
            catch ME
                % add info about possible tracking modes.
                allModes = ['[' sprintf('''%s'', ',theTracker.supportedModes{:}) ']']; allModes(end-2:end-1) = [];
                error('Titta: Error setting tracker mode to ''%s''. Possible tracking modes for this %s are %s. If a mode you expect is missing, check whether the eye tracker firmware is up to date.\nRaw error info:\n%s',obj.settings.trackingMode,obj.settings.tracker,allModes,ME.getReport('extended'))
            end
        end

        % if monocular tracking is requested, check that it is
        % supported
        obj.buffer = candidate;
        obj.changeAndCheckCalibEyeMode();

        % get info about the system
        assert(obj.systemInfo.frequency==obj.settings.freq,'Titta: Tracker not running at requested sampling rate (%d Hz), but at %d Hz',obj.settings.freq,obj.systemInfo.frequency);
        obj.configureEyeOpenness(obj.settings.includeEyeOpennessInGaze);
        out.systemInfo = obj.systemInfo;

        % get information about display geometry and trackbox
        obj.geom = struct('displayArea',candidate.getDisplayArea());
        if sdk==1
            try
                box = candidate.getTrackBox();
            catch
                % Not all v1 trackers report track box coordinates.
                box = [];
            end
            if ~isempty(box)
                % get width and height of trackbox at middle depth
                box.halfWidth  = mean([box.frontUpperRight(1) box.backUpperRight(1)])/10;
                box.halfHeight = mean([box.frontUpperRight(2) box.backUpperRight(2)])/10;
                obj.geom.trackBox = box;
            end
        end
        out.geom = obj.geom;

        % mark as inited
        obj.isInitialized = true;
    catch ME
        obj.buffer = [];
        obj.geom = [];
        obj.activeSDK = [];
        obj.logStart = [];
        sessionLogging(candidate,sdk,false);
        rethrow(ME)
    end
    if isempty(address) && sdk~=obj.settings.tittaMexVersion
        warning('Titta:SDKFallback', ...
            ['SDK v2 was expected to find %s (%s) but did not. Titta found and connected to the tracker using SDK v1. ' ...
             'Update Tobii Eye Tracker Manager to the latest version and install the driver for your eye tracker if available.'], ...
            theTracker.model,theTracker.serialNumber);
    end
end

function [buffer,tracker,sdk] = discoverTracker(settings,address)
validateattributes(settings.numTries,{'numeric'},{'scalar','finite','integer','positive'})
% Retry discovery only. An explicit address bypasses discovery and SDK
% fallback, but the tracker must still match the requested model and serial policy.
versions = settings.tittaMexVersion;
if isstruct(address)
    [address,versions] = Titta.SDK.detail.connection(address);
elseif versions==2 && settings.allowSDKFallback && isempty(address) && ~isempty(which('Titta.mex.sdk_v1'))
    versions = [2 1];
end
seen = {};
for sdk = versions
    try
        buffer = Titta.SDK.EyeTracker(sdk);
    catch ME
        if sdk==versions(1), rethrow(ME); end
        seen{end+1} = sprintf('SDK v%d unavailable (%s)',sdk,ME.message);
        continue
    end
    attempts = settings.numTries;
    if sdk==2, attempts = min(attempts,2); end
    if ~isempty(address), attempts = 1; end
    for attempt = 1:attempts
        if attempt>1
            pause(settings.connectRetryWait(min(attempt-1,end)));
        end
        if isempty(address)
            try
                found = buffer.findAllEyeTrackers();
            catch ME
                if sdk==versions(1), rethrow(ME); end
                seen{end+1} = sprintf('SDK v%d discovery failed (%s)',sdk,ME.message);
                break
            end
        else
            found = buffer.getEyeTrackerFromAddress(address);
        end
        if isempty(found), continue; end
        seen = [seen arrayfun(@(x) sprintf('SDK v%d: %s (%s)',sdk,x.model,x.serialNumber),found(:).','UniformOutput',false)];
        % Filter by model first. A leading * makes the serial number optional
        % when exactly one tracker matches the model. With multiple matches,
        % the serial number after the * selects the tracker.
        matches = found(strcmp({found.model},settings.tracker));
        serial = settings.serialNumber;
        assert(numel(matches)<=1 || ~isempty(serial),'Multiple %s trackers found. Specify a serial number.',settings.tracker)
        if ~isempty(serial) && (serial(1)~='*' || numel(matches)>1)
            if serial(1)=='*', serial(1)=[]; end
            matches = matches(strcmp({matches.serialNumber},serial));
        end
        if isscalar(matches)
            tracker = matches;
            return
        end
        assert(isempty(matches),'Multiple trackers match the requested model and serial number.')
    end
end
detail = 'No eye trackers found.';
if ~isempty(seen)
    detail = strjoin(unique(seen,'stable'),', ');
end
if ~isempty(address), detail = sprintf('At %s. %s',address,detail); end
if ~isempty(settings.serialNumber), detail = sprintf('Requested serial %s. %s',settings.serialNumber,detail); end
error('Titta:NotFound','Could not find %s. %s',settings.tracker,detail)
end

function bytes = readLicense(path)
% Licenses are binary. fileread can decode or replace non-text bytes.
[fid,msg] = fopen(path,'rb');
assert(fid~=-1,'Cannot open license %s: %s',path,msg)
cleanup = onCleanup(@() fclose(fid));
bytes = fread(fid,inf,'*uint8');
end
