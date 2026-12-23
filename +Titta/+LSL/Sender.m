% TittaLSL can be found at https://github.com/dcnieho/Titta. Check there
% for the latest version.
% When using TittaLSL, please cite the following paper:
% 
% Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating
% networked eye-tracking experiments in Python and MATLAB with Tobii eye
% trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2
classdef Sender < Titta.LSL.detail.Base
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
            % Accept an address, a discovery result, or a connected Titta
            % or Titta.SDK.EyeTracker instance. Keep the SDK and address paired.
            if nargin<2, SDKVersion = []; end
            if isa(addressOrInstance,'Titta')
                assert(~isempty(addressOrInstance.buffer),'The Titta instance is not connected.')
                addressOrInstance = addressOrInstance.buffer;
            end
            if isa(addressOrInstance,'Titta.SDK.EyeTracker')
                if isempty(SDKVersion), SDKVersion = addressOrInstance.SDKMajorVersion; end
                assert(SDKVersion==addressOrInstance.SDKMajorVersion,'The SDK version differs from the connected tracker.')
                addressOrInstance = addressOrInstance.address;
            elseif isstruct(addressOrInstance)
                [addressOrInstance,SDKVersion] = Titta.SDK.detail.connection(addressOrInstance,SDKVersion);
            end
            addressOrInstance = Titta.utils.ensureStringIsChar(addressOrInstance);
            if ~isempty(SDKVersion)
                validateattributes(SDKVersion,{'numeric'},{'scalar','integer','>=',1,'<=',2})
                protocols = {'tet-tcp://','tobii-prp://'};
                proto = protocols{SDKVersion};
                assert(startsWith(addressOrInstance,proto),'Inappropriate (or no) protocol found in address. For SDK version %d, the address should start with "%s", but the address you provided was "%s"',SDKVersion,proto,addressOrInstance)
            end
            this@Titta.LSL.detail.Base(SDKVersion);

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
            name = this.cppmethod('getStreamSourceID',Titta.utils.ensureStringIsChar(stream));
        end
        function success = create(this,stream,doStartSending,asGif)
            if nargin<2
                error('TittaLSL::Sender::create: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            if nargin>3 && ~isempty(asGif)
                success = this.cppmethod('create',Titta.utils.ensureStringIsChar(stream),logical(doStartSending),logical(asGif));
            elseif nargin>2 && ~isempty(doStartSending)
                success = this.cppmethod('create',Titta.utils.ensureStringIsChar(stream),logical(doStartSending));
            else
                success = this.cppmethod('create',Titta.utils.ensureStringIsChar(stream));
            end
        end
        function status = hasStream(this,stream)
            if nargin<2
                error('TittaLSL::Sender::hasStream: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            status = this.cppmethod('hasStream',Titta.utils.ensureStringIsChar(stream));
        end
        function start(this,stream)
            if nargin<2
                error('TittaLSL::Sender::start: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('start',Titta.utils.ensureStringIsChar(stream));
        end
        function setIncludeEyeOpennessInGaze(this,include)
            this.cppmethod('setIncludeEyeOpennessInGaze',include);
        end
        function status = isStreaming(this,stream)
            if nargin<2
                error('TittaLSL::Sender::isStreaming: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            status = this.cppmethod('isStreaming',Titta.utils.ensureStringIsChar(stream));
        end
        function stop(this,stream)
            if nargin<2
                error('TittaLSL::Sender::stop: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('stop',Titta.utils.ensureStringIsChar(stream));
        end
        function destroy(this,stream)
            if nargin<2
                error('TittaLSL::Sender::destroy: provide stream argument. \nSupported streams are: %s.',this.GetAllStreamsString());
            end
            this.cppmethod('destroy',Titta.utils.ensureStringIsChar(stream));
        end
    end
end
