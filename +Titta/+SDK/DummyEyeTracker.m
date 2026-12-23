% Titta.SDK.EyeTracker is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta or this class, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8

classdef DummyEyeTracker < Titta.SDK.EyeTracker
    properties (Access = protected, Hidden = true)
        history
        simulatedRate   = 60;
        isRecordingGaze = false;
        isInCalMode     = false;
    end

    properties
        missingIntervals= zeros(0,2);   % [start end) in ms from recording start
        replayGaze      = [];           % optional saved data.gaze, instead of mouse input
    end

    methods
        % Use the name of your MEX file here
        function this = DummyEyeTracker(version,debugMode)
            if nargin>=2 && ~isempty(debugMode), validateattributes(debugMode,{'logical'},{'scalar'}); end
            % construct default base class, none of its properties are
            % relevant when in dummy mode
            if nargin<1, version = []; end
            assert(~isstruct(version),'DummyEyeTracker expects an SDK version.')
            this = this@Titta.SDK.EyeTracker(version);
            this.history = Titta.SDK.detail.DummyGazeBuffer();

            % check we overwrite all public methods (for developer, to make
            % sure we override all accessible baseclass calls with no-ops)
            if ~ismember(exist('OCTAVE_VERSION', 'builtin'), [102, 5])  % check if we're running on Octave
                thisInfo    = ?Titta.SDK.DummyEyeTracker;
                thisMethods = thisInfo.MethodList;
                superInfo   = ?Titta.SDK.EyeTracker;
                superMethods= superInfo.MethodList;
                % for both, remove their constructors from list and limit
                % to only public methods
                superMethods(~strcmp({superMethods.Access},'public') | (~~[superMethods.Static]) | ismember({superMethods.Name},{'EyeTracker'})) = [];
                thisMethods (~strcmp( {thisMethods.Access},'public') | (~~ [thisMethods.Static]) | ismember( {thisMethods.Name},{'DummyEyeTracker'})) = [];
                % for methods of this dummy mode class, also remove methods
                % defined by superclass. and for both remove all those from
                % handle class
                definingClass = [thisMethods.DefiningClass];
                thisMethods(~strcmp({definingClass.Name},thisInfo.Name)) = [];
                definingClass = [superMethods.DefiningClass];
                superMethods(~strcmp({definingClass.Name},superInfo.Name)) = [];

                % now check for problems:
                % 1. any methods we define here that are not in superclass?
                notInSuper = ~ismember({thisMethods.Name},{superMethods.Name});
                if any(notInSuper)
                    fprintf('methods that are in %s but not in %s:\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(notInSuper).Name);
                end

                % 2. methods from superclass that are not overridden.
                % filter out those methods that we on purpose do not define
                % in this subclass, as the superclass methods work fine
                % (call static functions in the mex)
                qNotOverridden = ~ismember({superMethods.Name},{thisMethods.Name}) & ~ismember({superMethods.Name},{'findAllEyeTrackers','getEyeTrackerFromAddress','startLogging','isLogging','getLog','stopLogging','getAllBufferSidesString','getAllStreamsString'});
                if any(qNotOverridden)
                    fprintf('methods from %s not overridden in %s:\n',superInfo.Name,thisInfo.Name);
                    fprintf('  %s\n',superMethods(qNotOverridden).Name);
                end

                % 3. right number of input arguments?
                qMatchingInput = false(size(thisMethods));
                for p=1:length(thisMethods)
                    superMethod = superMethods(strcmp({superMethods.Name},thisMethods(p).Name));
                    if isscalar(superMethod)
                        qMatchingInput(p) = (length(superMethod.InputNames) == length(thisMethods(p).InputNames)) || (length(superMethod.InputNames) < length(thisMethods(p).InputNames) && strcmp(superMethod.InputNames{end},'varargin'));
                    else
                        qMatchingInput(p) = true;
                    end
                end
                if any(~qMatchingInput)
                    fprintf('methods in %s with wrong number of input arguments (mismatching %s):\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(~qMatchingInput).Name);
                end

                % 4. right number of output arguments?
                qMatchingOutput = false(size(thisMethods));
                for p=1:length(thisMethods)
                    superMethod = superMethods(strcmp({superMethods.Name},thisMethods(p).Name));
                    if isscalar(superMethod)
                        qMatchingOutput(p) = length(superMethod.OutputNames) == length(thisMethods(p).OutputNames);
                    else
                        qMatchingOutput(p) = true;
                    end
                end
                if any(~qMatchingOutput)
                    fprintf('methods in %s with wrong number of output arguments (mismatching %s):\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(~qMatchingOutput).Name);
                end
            end
        end

        %% Matlab interface
        function init(~,~)
        end
        function delete(this)
            if ~isempty(this.history), delete(this.history); end
        end

        %% global SDK functions
        % no need to override any

        %% eye-tracker specific getters and setters
        % getters
        function eyeTracker = getEyeTrackerInfo(this)
            eyeTracker = struct('model','Dummy','SDKVersion',this.SDKVersion,'SDKMajorVersion',this.SDKMajorVersion,...
                'frequency',this.frequency,'capabilities',{{'CanDoMonocularCalibration'}});
        end
        function asGif = eyeImagesAsGif(~)
            asGif = false;
        end
        function box = getTrackBox(~)
            box = [];
        end
        function displayArea = getDisplayArea(~)
            displayArea = [];
        end
        % setters
        function setDisplayArea(~,~)
        end
        % modifiers
        function applyResults = applyLicenses(~,~)
            applyResults = [];
        end
        function clearLicenses(~)
        end

        %% calibration
        function hasEnqueuedEnter = enterCalibrationMode(this,doMonocular)
            validateattributes(doMonocular,{'logical'},{'scalar'})
            this.isInCalMode    = true;
            hasEnqueuedEnter    = true;
        end
        function isInCalibrationMode = isInCalibrationMode(this,issueErrorIfNot)
            if nargin>=2 && ~isempty(issueErrorIfNot), validateattributes(issueErrorIfNot,{'logical'},{'scalar'}); end
            isInCalibrationMode = this.isInCalMode;
        end
        function hasEnqueuedLeave = leaveCalibrationMode(this,force)
            if nargin>=2 && ~isempty(force), validateattributes(force,{'logical'},{'scalar'}); end
            this.isInCalMode    = false;
            hasEnqueuedLeave    = true;
        end
        function calibrationCollectData(~,~,~)
        end
        function calibrationDiscardData(~,~,~)
        end
        function calibrationComputeAndApply(~)
        end
        function calibrationGetData(~)
        end
        function calibrationApplyData(~,~)
        end
        function status = calibrationGetStatus(~)
            status = '';
        end
        function result = calibrationRetrieveResult(~)
            result = struct();
        end

        %% data streams
        function supported = hasStream(this,stream)
            this.cppmethodGlobal('checkStream',char(stream));
            supported = strcmp(stream,'gaze');
        end
        function previous = setIncludeEyeOpennessInGaze(~,include)
            validateattributes(include,{'logical'},{'scalar'})
            previous = false;
        end
        function success = start(this,stream,initialBufferSize,asGif)
            if nargin>=4 && ~isempty(asGif), validateattributes(asGif,{'logical'},{'scalar'}); end
            success = this.hasStream(stream);
            if ~success || this.isRecordingGaze, return; end
            if nargin<3 || isempty(initialBufferSize), initialBufferSize = 4096; end
            this.history.start(this.frequency,initialBufferSize,this.missingIntervals,this.replayGaze,this);
            this.isRecordingGaze = true;
        end
        function status = isRecording(this,stream)
            status = this.hasStream(stream) && this.isRecordingGaze;
        end
        function data = consumeN(this,stream,count,side)
            if nargin<3 || isempty(count), count = inf; end
            if nargin<4 || isempty(side), side = 'start'; end
            data = this.readCount(stream,count,side,true);
        end
        function data = peekN(this,stream,count,side)
            if nargin<3 || isempty(count), count = 1; end
            if nargin<4 || isempty(side), side = 'end'; end
            data = this.readCount(stream,count,side,false);
        end
        function data = consumeTimeRange(this,stream,first,last)
            if nargin<3, first = []; end
            if nargin<4, last = []; end
            data = this.readRange(stream,first,last,true);
        end
        function data = peekTimeRange(this,stream,first,last)
            if nargin<3, first = []; end
            if nargin<4, last = []; end
            data = this.readRange(stream,first,last,false);
        end
        function clear(this,stream)
            if this.hasStream(stream), this.history.clearRange([],[]); end
        end
        function clearTimeRange(this,stream,first,last)
            if nargin<3, first = []; end
            if nargin<4, last = []; end
            if this.hasStream(stream), this.history.clearRange(first,last); end
        end
        function success = stop(this,stream,doClearBuffer)
            if nargin>=3 && ~isempty(doClearBuffer), validateattributes(doClearBuffer,{'logical'},{'scalar'}); end
            success = this.hasStream(stream);
            if ~success, return; end
            if this.isRecordingGaze
                this.isRecordingGaze = false;
                this.history.stop();
            end
            if nargin>2 && doClearBuffer, this.clear(stream); end
        end
    end

    methods (Access=protected)
        function rate = readFrequency(this)
            rate = this.simulatedRate;
        end
        function writeFrequency(this,rate)
            validateattributes(rate,{'numeric'},{'scalar','finite','real','positive'})
            assert(~this.isRecordingGaze,'Stop dummy recording before changing its sample rate.')
            this.simulatedRate = double(rate);
        end
    end

    methods (Access=private)
        function data = readCount(this,stream,count,side,consume)
            data = [];
            this.cppmethodGlobal('checkBufferSide',char(side));
            if this.hasStream(stream)
                data = this.history.readCount(count,side,consume);
            end
        end
        function data = readRange(this,stream,first,last,consume)
            data = [];
            if this.hasStream(stream)
                data = this.history.readRange(first,last,consume);
            end
        end
    end
end
