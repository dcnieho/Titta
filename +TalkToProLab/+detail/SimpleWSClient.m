classdef SimpleWSClient < WebSocketClient
    properties
        responseTimeout = 30; % seconds
    end
    properties (Constant)
        pingInterval = 20; % seconds
    end
    properties (SetAccess = protected)
        failure = ''
    end
    properties (Access = protected, Hidden)
        clock;                      % returns the local system time (microseconds)
        responses       = cell(0,2)      % queued text responses, Nx2: {message, arrival time}
        binaryResponse  = []
    end
    
    methods
        function this = SimpleWSClient(URI,clock)
            % CLOCK (optional) returns the local system time used to
            % timestamp responses when they arrive.
            if nargin<2 || isempty(clock)
                clock = @Titta.SDK.getSystemTimestamp;
            end
            % Lab runs may use a stable, preconfigured copy of this JAR.
            jarPath = getenv('TITTA_LAB_WEBSOCKET_JAR');
            if isempty(jarPath)
                myDir = fileparts(fileparts(mfilename('fullpath')));
                file = dir(fullfile(myDir,'MatlabWebSocket','jar','matlab-websocket-*.jar'));
                assert(isscalar(file),'Expected one matlab-websocket JAR in the bundled jar folder.')
                jarPath = fullfile(file.folder,file.name);
                mustRestart = TalkToProLab.detail.setupJavaStaticClassPath(jarPath);
            else
                assert(isfile(jarPath),'The configured lab WebSocket JAR does not exist: %s',jarPath)
                staticPath = javaclasspath('-static');
                assert(any(strcmp(staticPath,jarPath)) && ...
                    ~isempty(which('io.github.jebej.matlabwebsocket.MatlabWebSocketClient')), ...
                    'The lab WebSocket Java classpath is not configured. Rerun host setup.')
                mustRestart = false;
            end
            if mustRestart
                error('You need to <a href="matlab:quit;">restart matlab now</a> to finish installing WebSocket''s java backing library')
            end
            
            % Constructor
            this@WebSocketClient(URI);
            this.clock = clock;
        end

        function open(this)
            open@WebSocketClient(this);
            if this.Status
                % Pro Lab drops connections that are not used for 30 s, and
                % by default there is only a ping every 60 s
                this.ClientObj.setConnectionLostTimeout(this.pingInterval);
            end
        end
        
        function [resp,arrivalTime] = popResponse(this)
            % Remove and return the oldest text response and its arrival
            % time. Both are empty if there is none.
            [resp,arrivalTime] = deal([]);
            if isempty(this.responses), return; end
            message             = this.responses{1,1};
            arrivalTime         = this.responses{1,2};
            this.responses(1,:) = [];
            resp = jsondecode(message);
        end
        function resp = popBinaryResponse(this)
            % Remove and return the last binary response, empty if none.
            resp = this.binaryResponse;
            this.binaryResponse = [];
        end
        function send(this,message)
            if isstruct(message)
                message = jsonencode(message);
            end
            send@WebSocketClient(this,message);
        end
    end
    
    methods (Access = protected)
        function onOpen(this,~)
            this.failure = '';
            this.responses = cell(0,2);
        end
        
        function onTextMessage(this,message)
            % Timestamp first, storing and decoding should not add delay
            arrivalTime = this.clock();
            this.responses(end+1,:) = {message,arrivalTime};
        end
        
        function onBinaryMessage(this,bytearray)
            this.binaryResponse = bytearray;
        end
        
        function onError(this,message)
            this.failure = sprintf('%s (%s)',message,this.URI);
        end
        
        function onClose(this,message)
            if isempty(this.failure), this.failure = message; end
        end
    end
end


