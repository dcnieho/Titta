% TittaLSL can be found at https://github.com/dcnieho/Titta. Check there
% for the latest version.
% When using TittaLSL, please cite the following paper:
% 
% Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating
% networked eye-tracking experiments in Python and MATLAB with Tobii eye
% trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2
classdef Sender < TittaLSL.detail.Base
    properties (GetAccess = private, SetAccess = private, Hidden = true, Transient = true)
        initialized = false;
    end
    properties (Dependent, SetAccess=private)
        eyeTracker
        eyeTrackerDescription

        hasGazeStream
        hasEyeOpennessStream
        hasNotificationStream
        hasEyeImageStream
        hasExternalSignalStream
        hasTimeSyncStream
        hasPositioningStream

        streamingGaze
        streamingEyeOpenness
        streamingNotification
        streamingEyeImage
        streamingExternalSignal
        streamingTimeSync
        streamingPositioning
    end
    
    methods
        %% wrapper functions
        function this = Sender(addressOrInstance, SDKVersion)
            % only needed when you want to stream _from_ an eye tracker,
            % not when you want to receive remote streams.
            %
            % addressOrInstance can be an address of a Tobii eye tracker to
            % connect to or a Titta or TittaMex instance that is connected
            % to the eye tracker you want to stream from
            %
            % SDKVersion should be the version of the SDK used to connect
            % to this eye tracker. Should be 2, unless connecting to an
            % older eye tracker, or you specifically want SDK version 1 for
            % some reason.
            % Available from Titta.buffer.SDKVersion / TittaMex.SDKVersion
            if isa(addressOrInstance,'Titta')
                assert(~isempty(addressOrInstance.buffer),'Can''t get the connected eye tracker: you passed a Titta instance, but this instance was not yet initialized and is thus not connected to an eye tracker.')
                addressOrInstance = addressOrInstance.buffer.address;
            elseif isa(addressOrInstance,'TittaMex')
                addressOrInstance = addressOrInstance.address;
            end
            addressOrInstance = ensureStringIsChar(addressOrInstance);

            % Call superclass constructor
            if nargin<2
                SDKVersion = [];
            else
                % check we have the appropriate protocol for this SDK
                % version. Should be tet-tcp:// for v1 and tobii-prp:// for
                % v2
                if SDKVersion==1
                    proto = 'tet-tcp://';
                elseif SDKVersion==2
                    proto = 'tobii-prp://';
                end
                assert(startsWith(addressOrInstance,proto),'Inappropriate (or no) protocol found in address. For SDK version %d, the address should start with "%s", but the address you provided was "%s"',SDKVersion,proto,addressOrInstance)
            end
            this@TittaLSL.detail.Base(SDKVersion);

            % create instance
            this.newInstance('Sender', addressOrInstance);
            this.initialized = true;
        end

        function delete(this)
            if this.initialized
                this.destroy('gaze');
                this.destroy('eyeOpenness');
                this.destroy('notification');
                this.destroy('eyeImage');
                this.destroy('externalSignal');
                this.destroy('timeSync');
                this.destroy('positioning');
            end
        end
        
        
        %% property getters
        function et = get.eyeTracker(this)
            et = this.getEyeTracker();
        end
        function str = get.eyeTrackerDescription(this)
            et = this.getEyeTracker();
            str = sprintf('%s (%s) @ %.0f', et.model, et.serialNumber, et.frequency);
        end
        function state = get.hasGazeStream(this)
            state = this.hasStream('gaze');
        end
        function state = get.hasEyeOpennessStream(this)
            state = this.hasStream('eyeOpenness');
        end
        function state = get.hasNotificationStream(this)
            state = this.hasStream('notification');
        end
        function state = get.hasEyeImageStream(this)
            state = this.hasStream('eyeImage');
        end
        function state = get.hasExternalSignalStream(this)
            state = this.hasStream('externalSignal');
        end
        function state = get.hasTimeSyncStream(this)
            state = this.hasStream('timeSync');
        end
        function state = get.hasPositioningStream(this)
            state = this.hasStream('positioning');
        end
        function state = get.streamingGaze(this)
            state = this.isStreaming('gaze');
        end
        function state = get.streamingEyeOpenness(this)
            state = this.isStreaming('eyeOpenness');
        end
        function state = get.streamingNotification(this)
            state = this.isStreaming('notification');
        end
        function state = get.streamingEyeImage(this)
            state = this.isStreaming('eyeImage');
        end
        function state = get.streamingExternalSignal(this)
            state = this.isStreaming('externalSignal');
        end
        function state = get.streamingTimeSync(this)
            state = this.isStreaming('timeSync');
        end
        function state = get.streamingPositioning(this)
            state = this.isStreaming('positioning');
        end
        
        
        %% member functions
        function eyeTracker = getEyeTracker(this)
            eyeTracker = this.cppmethod('getEyeTracker');
        end
        function name = getStreamSourceID(this,stream)
            if nargin<2
                error('TittaLSL::Sender::getStreamSourceID: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            name = this.cppmethod('getStreamSourceID',ensureStringIsChar(stream));
        end
        function success = create(this,stream,doStartSending,asGif)
            if nargin<2
                error('TittaLSL::Sender::create: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            if nargin>3 && ~isempty(asGif)
                success = this.cppmethod('create',ensureStringIsChar(stream),logical(doStartSending),logical(asGif));
            elseif nargin>2 && ~isempty(doStartSending)
                success = this.cppmethod('create',ensureStringIsChar(stream),logical(doStartSending));
            else
                success = this.cppmethod('create',ensureStringIsChar(stream));
            end
        end
        function status = hasStream(this,stream)
            if nargin<2
                error('TittaLSL::Sender::hasStream: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            status = this.cppmethod('hasStream',ensureStringIsChar(stream));
        end
        function start(this,stream)
            if nargin<2
                error('TittaLSL::Sender::start: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('start',ensureStringIsChar(stream));
        end
        function setIncludeEyeOpennessInGaze(this,include)
            this.cppmethod('setIncludeEyeOpennessInGaze',include);
        end
        function status = isStreaming(this,stream)
            if nargin<2
                error('TittaLSL::Sender::isStreaming: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            status = this.cppmethod('isStreaming',ensureStringIsChar(stream));
        end
        function stop(this,stream)
            if nargin<2
                error('TittaLSL::Sender::stop: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('stop',ensureStringIsChar(stream));
        end
        function destroy(this,stream)
            if nargin<2
                error('TittaLSL::Sender::destroy: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('destroy',ensureStringIsChar(stream));
        end
    end
end
