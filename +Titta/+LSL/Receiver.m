% TittaLSL can be found at https://github.com/dcnieho/Titta. Check there
% for the latest version.
% When using TittaLSL, please cite the following paper:
% 
% Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating
% networked eye-tracking experiments in Python and MATLAB with Tobii eye
% trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2
classdef Receiver < Titta.LSL.detail.Base
    properties (GetAccess = private, SetAccess = private, Hidden = true, Transient = true)
        initialized = false;
    end
    properties (Dependent, SetAccess=private)
        stream
        isRecording
    end

    methods (Static)
        function streamInfos = GetStreams(streamType, timeout)
            fnc = Titta.LSL.detail.Base.getMexFnc();
            if nargin>1 && ~isempty(timeout)
                streamType = Titta.utils.ensureStringIsChar(streamType);
                streamInfos = fnc('GetStreams',streamType,double(timeout));
            elseif nargin>0 && ~isempty(streamType)
                streamType = Titta.utils.ensureStringIsChar(streamType);
                streamInfos = fnc('GetStreams',streamType);
            else
                streamInfos = fnc('GetStreams');
            end
        end
    end
    
    methods
        %% wrapper functions
        function this = Receiver(streamSourceID,initialBufferSize,doStartRecording,SDKVersion)
            % optional buffer size input, and optional input to request
            % immediately starting listening on the inlet (so you do not
            % have to call startListening(id) yourself)
            %
            % SDKVersion should be the version of the SDK used to connect
            % to this eye tracker. Should be 2, unless connecting to an
            % older eye tracker, or you specifically want SDK version 1 for
            % some reason.
            % Available from Titta.buffer.SDKMajorVersion / Titta.SDK.EyeTracker.SDKMajorVersion
            if nargin<1
                error('TittaLSL::Receiver::constructor: must provide an LSL stream source identifier string.');
            end
            % Call superclass constructor
            if nargin<4
                SDKVersion = [];
            end
            this@Titta.LSL.detail.Base(SDKVersion);

            streamSourceID = Titta.utils.ensureStringIsChar(streamSourceID);
            if nargin>2 && ~isempty(doStartRecording)
                this.newInstance('Receiver', streamSourceID,uint64(initialBufferSize),logical(doStartRecording));
            elseif nargin>1 && ~isempty(initialBufferSize)
                this.newInstance('Receiver', streamSourceID,uint64(initialBufferSize));
            else
                this.newInstance('Receiver', streamSourceID);
            end
            this.initialized = true;
        end

        function delete(this)
            if this.initialized
                this.stop(true);
            end
        end
        
        
        %% property getters
        function stream = get.stream(this)
            stream = this.cppmethod('getType');
        end
        function status = get.isRecording(this)
            status = this.cppmethod('isRecording');
        end
        
        
        %% member functions
        function streamInfo = getInfo(this)
            streamInfo = this.cppmethod('getInfo');
        end

        function start(this)
            this.cppmethod('start');
        end
        
        function data = consumeN(this,NSamp,side)
            % optional input arguments:
            % - NSamp: how many samples to consume. Default: all
            % -  side: Which side of buffer to consume samples from.
            %          Values: 'start' or 'end'
            %          Default: 'start'
            if nargin>2 && ~isempty(side)
                data = this.cppmethod('consumeN',uint64(NSamp),Titta.utils.ensureStringIsChar(side));
            elseif nargin>1 && ~isempty(NSamp)
                data = this.cppmethod('consumeN',uint64(NSamp));
            else
                data = this.cppmethod('consumeN');
            end
        end
        function data = consumeTimeRange(this,startT,endT,timeIsLocalTime)
            % optional inputs startT and endT. Default: whole buffer
            if nargin>3 && ~isempty(timeIsLocalTime)
                data = this.cppmethod('consumeTimeRange',int64(startT),int64(endT),logical(timeIsLocalTime));
            elseif nargin>2 && ~isempty(endT)
                data = this.cppmethod('consumeTimeRange',int64(startT),int64(endT));
            elseif nargin>1 && ~isempty(startT)
                data = this.cppmethod('consumeTimeRange',int64(startT));
            else
                data = this.cppmethod('consumeTimeRange');
            end
        end
        function data = peekN(this,NSamp,side)
            % optional input arguments:
            % - NSamp: how many samples to consume. Default: 1. To get all,
            %          ask for inf samples
            % -  side: Which side of buffer to consume samples from.
            %          Values: 'start' or 'end'
            %          Default: 'end'
            if nargin>2 && ~isempty(side)
                data = this.cppmethod('peekN',uint64(NSamp),Titta.utils.ensureStringIsChar(side));
            elseif nargin>1 && ~isempty(NSamp)
                data = this.cppmethod('peekN',uint64(NSamp));
            else
                data = this.cppmethod('peekN');
            end
        end
        function data = peekTimeRange(this,startT,endT,timeIsLocalTime)
            % optional inputs startT and endT. Default: whole buffer
            if nargin>3 && ~isempty(timeIsLocalTime)
                data = this.cppmethod('peekTimeRange',int64(startT),int64(endT),logical(timeIsLocalTime));
            elseif nargin>2 && ~isempty(endT)
                data = this.cppmethod('peekTimeRange',int64(startT),int64(endT));
            elseif nargin>1 && ~isempty(startT)
                data = this.cppmethod('peekTimeRange',int64(startT));
            else
                data = this.cppmethod('peekTimeRange');
            end
        end

        function clear(this)
            this.cppmethod('clear');
        end
        function clearTimeRange(this,startT,endT,timeIsLocalTime)
            % optional start and end time inputs. Default: whole buffer
            if nargin>3 && ~isempty(timeIsLocalTime)
                this.cppmethod('clearTimeRange',int64(startT),int64(endT),logical(timeIsLocalTime));
            elseif nargin>2 && ~isempty(endT)
                this.cppmethod('clearTimeRange',int64(startT),int64(endT));
            elseif nargin>1 && ~isempty(startT)
                this.cppmethod('clearTimeRange',int64(startT));
            else
                this.cppmethod('clearTimeRange');
            end
        end

        function stop(this,doClearBuffer)
            % optional boolean input indicating whether buffer should be
            % cleared out
            if nargin>1 && ~isempty(doClearBuffer)
                this.cppmethod('stop',logical(doClearBuffer));
            else
                this.cppmethod('stop');
            end
        end
    end
end
