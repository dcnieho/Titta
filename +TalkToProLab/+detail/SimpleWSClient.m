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
            % get name of websocket jar file
            myDir = fileparts(fileparts(mfilename('fullpath')));
            file  = dir(fullfile(myDir,'MatlabWebSocket','jar','matlab-websocket-*.jar'));
            % add jar to static class path if needed, so the websocket java
            % library can be found
            assert(isscalar(file),'Expected one matlab-websocket JAR in the bundled jar folder.')
            mustRestart = setupJavaStaticClassPath(fullfile(file.folder,file.name));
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


function mustRestart = setupJavaStaticClassPath(jarPath)

% this setup code is taken from PsychJavaTrouble.m
try
    % Matlab version 8.1 (R2013a) or later. classpath.txt can't be
    % used anymore. Now they want us to store static classpath
    % definitions in a file called javaclasspath.txt inside the
    % Matlab preference folder:
    
    % Try to find the file, if it already exists, e.g., inside the
    % Matlab startup folder:
    classpathFile = which('javaclasspath.txt');
    
    % Found it?
    if isempty(classpathFile)
        % Nope. So we try the preference folder.
        % Retrieve path to preference folder. Create the folder if it
        % doesn't already exist:
        prefFolder = prefdir(1);
        classpathFile = [prefFolder filesep 'javaclasspath.txt'];
    end

    % Define name of backup file:
    bakclasspathFile = [classpathFile '.bak'];
    
    % read each line into separate cell
    txt = '';
    if isfile(classpathFile), txt = fileread(classpathFile); end
    fileContents = regexp(txt,'\r\n|\n|\r','split');
    fileContents = fileContents(:); % ensure column vector
    if isempty(fileContents{end}), fileContents(end) = []; end
    
    j = 1;
    newFileContents = {};
    pathInserted = 0;
    for i = 1:length(fileContents)
        % Look for the first instance of matlab-websocket in the classpath
        % and replace it with the new one.  All other instances will be
        % removed.
        if isempty(regexpi(strtrim(fileContents{i}),'^(?![#%])(?:.*[\\/])?matlab-websocket-[^\\/]+\.jar$','once'))
            newFileContents{j, 1} = fileContents{i}; %#ok<AGROW>
            j = j + 1;
        else
            if ~pathInserted
                newFileContents{j, 1} = jarPath; %#ok<AGROW>
                pathInserted = 1;
                j = j + 1;
            else
                % don't copy over
            end
        end
    end
    
    % If the matlab-websocket path wasn't inserted, then this must be a new
    % installation, so we append it to the classpath.
    if ~pathInserted
        newFileContents{end + 1, 1} = jarPath;
    end
    
    % Now compare to see if the new and old classpath are the same.  If
    % they are, then there's no need to do anything.
    updateClasspath = 1;
    if length(fileContents) == length(newFileContents)
        if all(strcmp(fileContents, newFileContents))
            updateClasspath = 0;
        end
    end
    
    if updateClasspath
        % Make a backup of the old classpath.
        if isfile(classpathFile)
            copyfile(classpathFile,bakclasspathFile,'f');
        end

        % Write out the new contents. Replace only after a successful close.
        tmp = tempname(fileparts(classpathFile));
        cleanup = onCleanup(@() removeTemporaryFile(tmp));
        [fid,msg] = fopen(tmp,'wt');
        assert(fid~=-1,'Cannot open temporary classpath file: %s',msg)
        try
            fprintf(fid,'%s\n',newFileContents{:});
            [msg,err] = ferror(fid);
        catch ME
            fclose(fid);
            rethrow(ME)
        end
        status = fclose(fid);
        assert(~err && status==0,'Error writing Java classpath file: %s',msg)
        movefile(tmp,classpathFile,'f');

        fprintf('\n\n');
        disp('*** Matlab''s Static Java classpath definition file modified. You will have to restart Matlab to enable use of the new Java components. ***');
        mustRestart = true;
    else
        mustRestart = isempty(which('io.github.jebej.matlabwebsocket.MatlabWebSocketClient'));
    end
catch ME
    fprintf('Could not update the Matlab Java classpath file due to the following error:\n');
    fprintf('%s\n\n', ME.message);
    fprintf('You likely do not have sufficient access permissions for the Matlab application\n');
    fprintf('folder or file itself to change the file %s .\n', classpathFile);
    fprintf('Please ask the system administrator to enable write-access to that file and its\n');
    fprintf('containing folder and then repeat the update procedure.\n');
    fprintf('Alternatively, ask the administrator to add the following line:\n');
    fprintf('%s\n', jarPath);
    fprintf('to the file: %s\n\n', classpathFile);
    fprintf('TalkToProLab will <b><u>not work</b></u> if you skip this step, Titta will still\n');
    fprintf('be functional. \n');
    
    rethrow(ME)
end
end

function removeTemporaryFile(file)
if isfile(file), delete(file); end
end
