% Titta is a toolbox providing convenient access to eye tracking
% functionality using Tobii eye trackers
%
%    Titta can be found at https://github.com/dcnieho/Titta. Check there
%    for the latest version.
%    When using Titta, please cite the following paper:
%
%    Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A
%    toolbox for creating Psychtoolbox and Psychopy experiments with Tobii
%    eye trackers. Behavior Research Methods.
%    doi: https://doi.org/10.3758/s13428-020-01358-8
%
%    When using the advanced calibration interface
%    (Titta.calibrateAdvanced), please also cite the following paper:
%
%    Niehorster, D.C., Whitham, W., Lake, B.R., Schapiro, S.J., Andolina,
%    I.M. & Yorzinski, J.L. (2024). Enhancing eye tracking for nonhuman
%    primates and other subjects unable to follow instructions: Adaptive
%    calibration and validation of Tobii eye trackers with the Titta
%    toolbox. Behavior Research Methods.
%    doi: https://doi.org/10.3758/s13428-024-02540-y
%
%    For detailed documentation, refer to <a href="https://github.com/dcnieho/Titta/blob/master/readme.md">the readme on GitHub</a>.
%
%    A video demoing the advanced calibration interface and its automatic
%    operation mode where user code controls the calibration logic is
%    available here: https://www.youtube.com/watch?v=THui9tIrM2s
%
%    For help on the constructor method, type:
%      <a href="matlab: help Titta.Titta">help Titta.Titta</a>
%
%    For static methods:
%      <a href="matlab: help Titta.getDefaults">help Titta.getDefaults</a>
%      <a href="matlab: help Titta.getCalValPoints">help Titta.getCalValPoints</a>
%      <a href="matlab: help Titta.getFileName">help Titta.getFileName</a>
%      <a href="matlab: help Titta.getTimeAsSystemTime">help Titta.getTimeAsSystemTime</a>
%      <a href="matlab: help Titta.getValidationQualityMessage">help Titta.getValidationQualityMessage</a>
%      <a href="matlab: help Titta.getValidationSummary">help Titta.getValidationSummary</a>
%      <a href="matlab: help Titta.saveData">help Titta.saveData</a>
%      <a href="matlab: help Titta.saveDataToHDF5">help Titta.saveDataToHDF5</a>
%      <a href="matlab: help Titta.saveGazeDataToTSV">help Titta.saveGazeDataToTSV</a>
%      <a href="matlab: help Titta.loadDataFromHDF5">help Titta.loadDataFromHDF5</a>
%
%    For methods:
%      <a href="matlab: help Titta.setDummyMode">help Titta.setDummyMode</a>
%      <a href="matlab: help Titta.getOptions">help Titta.getOptions</a>
%      <a href="matlab: help Titta.setOptions">help Titta.setOptions</a>
%      <a href="matlab: help Titta.init">help Titta.init</a>
%      <a href="matlab: help Titta.waitFor">help Titta.waitFor</a>
%      <a href="matlab: help Titta.calibrate">help Titta.calibrate</a>
%      <a href="matlab: help Titta.calibrateAdvanced">help Titta.calibrateAdvanced</a>
%      <a href="matlab: help Titta.sendMessage">help Titta.sendMessage</a>
%      <a href="matlab: help Titta.getMessages">help Titta.getMessages</a>
%      <a href="matlab: help Titta.collectSessionData">help Titta.collectSessionData</a>
%      <a href="matlab: help Titta.deInit">help Titta.deInit</a>
%
%    For properties:
%      <a href="matlab: help Titta.geom">help Titta.geom</a>
%      <a href="matlab: help Titta.calibrateHistory">help Titta.calibrateHistory</a>
%      <a href="matlab: help Titta.buffer">help Titta.buffer</a>
%      <a href="matlab: help Titta.deviceName">help Titta.deviceName</a>
%      <a href="matlab: help Titta.serialNumber">help Titta.serialNumber</a>
%      <a href="matlab: help Titta.model">help Titta.model</a>
%      <a href="matlab: help Titta.firmwareVersion">help Titta.firmwareVersion</a>
%      <a href="matlab: help Titta.runtimeVersion">help Titta.runtimeVersion</a>
%      <a href="matlab: help Titta.address">help Titta.address</a>
%      <a href="matlab: help Titta.capabilities">help Titta.capabilities</a>
%      <a href="matlab: help Titta.frequency">help Titta.frequency</a>
%      <a href="matlab: help Titta.trackingMode">help Titta.trackingMode</a>
%      <a href="matlab: help Titta.supportedFrequencies">help Titta.supportedFrequencies</a>
%      <a href="matlab: help Titta.supportedModes">help Titta.supportedModes</a>
%      <a href="matlab: help Titta.systemInfo">help Titta.systemInfo</a>

classdef Titta < handle
    properties (Access = protected, Hidden = true)
        % message buffer
        msgs;

        % state
        isInitialized       = false;
        logStart = [];
        activeSDK = [];
        calibrationClock
        pendingResults = {}
        liveEyeTextures = zeros(1,4)  % two texture handles per camera, zero if unused
        calibrationComplete = false
        keyState;
        mouseState;
        qFloatColorRange;
        eyeHistory = []; % changes during the current calibration call
        wpnts;
        eyeImageCanvasSize  = [];

        % settings and external info
        settings;
        scrInfo;
    end

    properties (SetAccess=protected)
        % Information about eye tracking setup's geometry
        %
        %    Titta.geom is a struct with information about the setup
        %    geometry known to the eye tracker, such as screen width and
        %    height, and the screen's location in the eye tracker's user
        %    coordinate system. Filled when Titta.init() is called.
        geom;

        % Information about all performed calibration attempts
        %
        %    Titta.calibrateHistory is a cell array with information about
        %    all calibration attempts during the current session.
        calibrateHistory;
        % Requested eye in the calibration interface.
        calibrationEye = 'both';
        % Known applied calibration [left right], independent of sample validity.
        calibratedEyes = [false false];

        % Handle to Titta.SDK.EyeTracker instance for interaction with eye tracker
        %
        %    Titta.buffer is a handle to Titta.SDK.EyeTracker instance for interaction
        %    with the eye tracker's data streams, or for directly
        %    interacting with the eye tracker through the Tobii Pro SDK.
        %    Note that this is at your own risk. Titta should have minimal
        %    assumptions about eye-tracker state, but I cannot guarantee
        %    that direct interaction with the eye tracker does not
        %    interfere with later use of Titta in the same session.
        %    Initialized when Titta.init() is called.
        buffer;
    end

    properties (Dependent, SetAccess=private)
        % Get connected eye tracker's device name
        deviceName
        % Get connected eye tracker's serial number
        serialNumber
        % Get connected eye tracker's model name
        model
        % Get connected eye tracker's firmware version
        firmwareVersion
        % Get connected eye tracker's runtime version
        runtimeVersion
        % Get connected eye tracker's address
        address
        % Get connected eye tracker's exposed capabilities
        capabilities
        % Get connected eye tracker's supported sampling frequencies
        supportedFrequencies
        % Get connected eye tracker's supported tracking modes
        supportedModes

        % Get information about connected eye tracker
        %
        %    Titta.systemInfo is a struct that contains information about
        %    the device name, serial number, model name, firmware version,
        %    runtime version, address, sampling frequency, tracking mode,
        %    capabilities, supported sampling frequencies, and supported
        %    tracking modes of the connected eye tracker.
        systemInfo
    end
    properties (Dependent)
        % Get or set connected eye tracker's sampling frequency
        frequency
        % Get or set connected eye tracker's tracking mode
        trackingMode
    end

    methods
        function obj = Titta(settingsOrETName)
            % Construct Titta instance
            %
            %    EThndl = Titta(TRACKERMODEL) constructs a Titta instance
            %    with the default settings for the given TRACKERMODEL eye
            %    tracker.
            %
            %    EThndl = Titta(SETTINGS) constructs a Titta instance
            %    with the settings specified in SETTINGS.

            % deal with inputs
            if ischar(settingsOrETName)
                % only eye-tracker name provided, load defaults for this
                % tracker
                obj.setOptions(obj.getDefaults(settingsOrETName));
            else
                obj.setOptions(settingsOrETName);
            end

            obj.msgs = Titta.utils.simpleVec(cell(1,2),1024);   % (re)initialize with space for 1024 messages
        end

        function delete(obj)
            obj.deInit();
        end

        % getters
        function systemInfo = get.systemInfo(obj)
            systemInfo = [];
            if ~isempty(obj.buffer)
                systemInfo = obj.buffer.getEyeTrackerInfo();
            end
        end
        function deviceName = get.deviceName(obj)
            deviceName = [];
            if ~isempty(obj.buffer)
                deviceName = obj.buffer.deviceName;
            end
        end
        function serialNumber = get.serialNumber(obj)
            serialNumber = [];
            if ~isempty(obj.buffer)
                serialNumber = obj.buffer.serialNumber;
            end
        end
        function model = get.model(obj)
            model = [];
            if ~isempty(obj.buffer)
                model = obj.buffer.model;
            end
        end
        function firmwareVersion = get.firmwareVersion(obj)
            firmwareVersion = [];
            if ~isempty(obj.buffer)
                firmwareVersion = obj.buffer.firmwareVersion;
            end
        end
        function runtimeVersion = get.runtimeVersion(obj)
            runtimeVersion = [];
            if ~isempty(obj.buffer)
                runtimeVersion = obj.buffer.runtimeVersion;
            end
        end
        function address = get.address(obj)
            address = [];
            if ~isempty(obj.buffer)
                address = obj.buffer.address;
            end
        end
        function capabilities = get.capabilities(obj)
            capabilities = [];
            if ~isempty(obj.buffer)
                capabilities = obj.buffer.capabilities;
            end
        end
        function supportedFrequencies = get.supportedFrequencies(obj)
            supportedFrequencies = [];
            if ~isempty(obj.buffer)
                supportedFrequencies = obj.buffer.supportedFrequencies;
            end
        end
        function supportedModes = get.supportedModes(obj)
            supportedModes = [];
            if ~isempty(obj.buffer)
                supportedModes = obj.buffer.supportedModes;
            end
        end
        function frequency = get.frequency(obj)
            frequency = [];
            if ~isempty(obj.buffer)
                frequency = obj.buffer.frequency;
            end
        end
        function trackingMode = get.trackingMode(obj)
            trackingMode = [];
            if ~isempty(obj.buffer)
                trackingMode = obj.buffer.trackingMode;
            end
        end
        % setters
        function set.frequency(obj,frequency)
            assert(nargin>1,'Titta::set.frequency: provide frequency argument.');
            if ~isempty(obj.buffer)
                obj.buffer.frequency = frequency;
                % if successful (would have thrown on previous line if
                % not), update frequency stored in settings as well
                obj.settings.freq = obj.buffer.frequency;
                obj.configureEyeOpenness(obj.settings.includeEyeOpennessInGaze);
            end
        end
        function set.trackingMode(obj,trackingMode)
            assert(nargin>1,'Titta::set.trackingMode: provide tracking mode argument.');
            if ~isempty(obj.buffer)
                obj.buffer.trackingMode = trackingMode;
                % if successful (would have thrown on previous line if
                % not), update tracking mode stored in settings as well
                obj.settings.trackingMode = obj.buffer.trackingMode;
            end
        end
    end

    methods
        % Configuration
        out = getOptions(obj)
        setOptions(obj,settings)
        out = setDummyMode(obj)

        % Connection and recording
        out = init(obj, address)
        out = deInit(obj)
        [success,sample] = waitFor(obj,stream,timeout,requireValid)

        % Calibration
        out = calibrate(obj,wpnt,eye,flag,previousCalibs)
        out = calibrateAdvanced(obj,wpnt,eye,previousCalibs,controller)

        % Session data
        time = sendMessage(obj,str,time)
        msgs = getMessages(obj)
        dat = collectSessionData(obj)
    end

    % helpers
    methods (Static, Hidden)
        eyes = snapshotEyes(cal)
        notAllowed = getDisAllowedOptions()
        [gaze,ready] = validationWindow(buffer,startTime,duration,hz)
        [samples,reset] = latestEyeImages(image)
    end

    methods (Static)
        % Configuration
        version = getVersion()
        settings = getDefaults(tracker)
        points = getCalValPoints(stage,count,marginX,marginY)

        % Timing
        systemTime = getTimeAsSystemTime(PTBtime)

        % Gaze and validation
        [pos,left,right] = gazePixels(gaze,resolution,eyes,method,minFraction)
        out = validationQuality(offsets,invalid,timestamps,expected,hz)
        eyes = eyeMask(mode)
        [eyes,changes] = getEyesToUse(source,timestamps)
        [idx,val] = latestValidation(attempt,whichCal)
        summary = getValidationSummary(history)
        message = getValidationQualityMessage(cal,selectedCal)

        % File I/O
        filename = getFileName(filename, doAppendVersion, ext, ignoreSuffix, addExt)
        filename = saveData(data, filename, doAppendVersion, useV73)
        filename = saveDataToHDF5(data,filename,doAppendVersion,compression)
        data = loadDataFromHDF5(filename,paths)
        filenameBase = saveGazeDataToTSV(data, filenameBase, doAppendVersion, messageTruncateMode)
    end

    %%% helpers
    methods (Access = private, Hidden)
        % Connection and session management
        data = sessionLog(obj)
        out = hasCap(obj,cap)
        previous = configureEyeOpenness(obj,include)
        data = consumeAllData(obj,varargin)
        clearAllBuffers(obj,varargin)
        stopRecordAll(obj)

        % Calibration lifecycle
        changeAndCheckCalibEyeMode(obj,mode)
        guard = calibrationGuard(obj,wpnt,state,mode,controller)
        restoreCalibration(obj,wpnt,state,mode,controller,saved)
        resetCalibrationMode(obj)
        doEnterCalibrationMode(obj)
        issuedLeave = doLeaveCalibrationMode(obj)
        result = waitCalibration(obj,action)
        result = pollCalibration(obj,action)
        cleared = switchCalibrationEye(obj,eye)
        [issuedLoad,clearedPrevious] = loadOtherCal(obj,cal,calNo,skipCheck,alsoSwitchMode)
        out = logCalib(obj,out)
        beginEyeHistory(obj,eye,previous)
        setCalibratedEyes(obj,eyes)

        % Calibration interfaces
        [status,qCalReset] = showHeadPositioning(obj,wpnt,out)
        out = doCalAndVal(obj,wpnt,kCal,out)
        [out,tick,lastFlip] = doCalPointDisplay(obj,wpnt,qCal,tick,lastFlip,qIsFirstCalAttempt)
        [out,tick,flipT] = computeCalibration(obj,wpnt,out,drawFrame,eyeIms,tick,flipT)
        [cal,selection,qCalLost] = showCalValResult(obj,wpnt,cal,selection)
        out = doAdvancedCalib(obj,wpnt,out,currentSelection,controller)
        ui = setupAdvancedUI(obj,wpnt,controller)
        ui = updateAdvancedUI(obj,wpnt,ui,state)
        ui = drawAdvancedUI(obj,wpnt,ui,state,controller,tick)
        ui = handleAdvancedInput(obj,wpnt,ui,state)
        runAdvancedRequests(obj,wpnt,state,drawFunction)
        [status,tick] = drawValidationDataPlots(obj,wpnt,valData,forAdvanced,controller,tick)
        data = prepareValidationPlotData(obj,valData,forAdvanced)
        plotData = layoutValidationPlots(obj,wpnt,data,axes,plotSettings,forAdvanced)

        % Graphics and interaction
        state = getScreenInfo(obj,wpnt)
        resetScreen(~,wpnt,state)
        [head,refPos] = setupHead(obj,wpnt,objField,refSz,scrRes,fac,isParticipantScreen)
        [cache,txtbounds] = getTextCache(~,wpnt,text,rect,varargin)
        [cache,txtbounds] = repositionTextCache(~,cache,offset)
        cache = positionButtonText(~, cache, rect)
        drawCachedText(~,cache,rect)
        drawFixPoints(obj,wpnt,pos,fixBackSize,fixFrontSize,fixBackColor,fixFrontColor)
        qAllowAcceptKey = drawFixationPointDefault(obj,wpnt,~,~,pos,~,~,isParticipantScreen,isAdvancedCal)
        clr = getColorForWindow(obj,clr,wpnt)
        [mx,my,mouse,key,shiftIsDown,mouseRelease,keyRelease] = getNewMouseKeyPress(obj,win)

        % Eye images
        closeEyeTextures(obj,slots)
        [szs,poss,eyeImageRect] = uploadImages(obj,image,szs,poss,eyeImageRect,wpnt)
        [szs,poss,eyeImageRect,eyeImageRectLocal] = drawOperatorScreen(obj,wpnt,pos,highlight,eyes,qShowEyeImage,eyeStartTime,szs,poss,eyeImageRect,eyeImageRectLocal)

        % Validation processing
        val = processValData(obj,val,duration)
        out = getDataQuality(obj,gazeData,valPointPos,timestamps,expected)
        [angs1D,offOnScreenDir,qInvalid] = getOffsetFromPoint(obj,gazeData,pointOnScreenDA)
        out = adcsToUcs(obj,data)
    end
end
