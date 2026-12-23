% TalkToProLab is part of Titta, a toolbox providing convenient access to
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

classdef TalkToProLab < handle
    properties (Access = protected, Hidden = true)
        stimTimeStamps
        boundaries
        queuedEvents = {}
        nextEvent = 1
        localBoundaries
        synchronizer;
    end
    
    properties
        bufferEvents = false; % defer network work until flushEvents or finalization
    end

    properties (SetAccess=protected)
        isTwoComputerSetup;
        % websocket connections we need
        clientClock;
        clientProject;
        clientEP;
        
        projectID;
        participantID;
        recordingID;
    end
    
    methods
        function this = TalkToProLab(expectedProject,IPorFQDN,tittaMexInstance)
            % IPorFQDN: By default, TalkToProLab will connect to a Pro Lab
            % instance on the local computer. If you want to connect to Pro
            % Lab on another computer, specify that computer's IP as this
            % parameter.
            %
            % When connected to Pro Lab on a remote computer, timestamps
            % provided to sendStimulusEvent and sendCustomEvent will be
            % automatically converted from the local computer's clock to
            % the Pro Lab computer's clock. This conversation requires the 
            % clocks of the two computers to be synced, which will be done
            % automatically whenever needed (automatically determined by
            % the sync code). Depending on network performance, such a sync
            % will take about 60 ms or more. Be aware of these possible
            % slowdowns when calling sendStimulusEvent and sendCustomEvent.
            if nargin<2 || isempty(IPorFQDN)
                IPorFQDN = 'localhost';
            end
            if nargin<3 || isempty(tittaMexInstance)
                localClock = @Titta.SDK.getSystemTimestamp;
            else
                localClock = @() tittaMexInstance.systemTimestamp;
            end
            this.isTwoComputerSetup = ~strcmp(IPorFQDN,'localhost');
            
            % check WebSocketClient java class required for SimpleWSClient
            % is available
            p   = fileparts(mfilename('fullpath'));
            file= dir(fullfile(p,'**','matlab-websocket-*.jar'));
            if isempty(file)
                error('The WebSocketClient required for TalkToProLab to function cannot be found. The folder ''%s'' is likely empty. If so, follow the install instructions provided here: https://github.com/dcnieho/Titta/#how-to-acquire to ensure that the right files are in the right place.',fullfile(p,'MatlabWebSocket'))
            end
            
            % connect to needed Lab services
            this.clientClock    = SimpleWSClient(['ws://' IPorFQDN ':8080/clock?client_id=TittaMATLAB']);
            assert(this.clientClock.Status==1,'TalkToProLab: Could not connect to clock service, did you start Tobii Pro Lab and open a project?');
            this.clientProject  = SimpleWSClient(['ws://' IPorFQDN ':8080/project?client_id=TittaMATLAB']);
            assert(this.clientProject.Status==1,'TalkToProLab: Could not connect to project service, did you start Tobii Pro Lab and open an external presenter project?');
            this.clientEP       = SimpleWSClient(['ws://' IPorFQDN ':8080/record/externalpresenter?client_id=TittaMATLAB']);
            assert(this.clientEP.Status==1,'TalkToProLab: Could not connect to external presenter service, did you start Tobii Pro Lab and open an external presenter project?');
            
            % for each, check API semver major version
            % 1. clock service
            apiVersion = this.getApiVersion('clock');
            fprintf('TalkToProLab: using clock API version %s\n',apiVersion);
            vers    = sscanf(apiVersion,'%d.%d').';
            expected= 1;
            if vers(1)~=expected
                warning('TalkToProLab is compatible with Tobii Pro Lab''s clock API version 1.0, your Lab software provides version %s. If the code does not crash, check carefully that it works correctly',apiVersion);
            end
            % 2. project service
            apiVersion = this.getApiVersion('project');
            fprintf('TalkToProLab: using project API version %s\n',apiVersion);
            vers    = sscanf(apiVersion,'%d.%d').';
            expected= 1;
            if vers(1)~=expected
                warning('TalkToProLab is compatible with Tobii Pro Lab''s project API version 1.0, your Lab software provides version %s. If the code does not crash, check carefully that it works correctly',apiVersion);
            end
            % 3. external presenter service
            apiVersion = this.getApiVersion('externalPresenter');
            fprintf('TalkToProLab: using external presenter API version %s\n',apiVersion);
            vers    = sscanf(apiVersion,'%d.%d').';
            expected= 1;
            if vers(1)~=expected
                warning('TalkToProLab is compatible with Tobii Pro Lab''s external presenter API version 1.0, your Lab software provides version %s. If the code does not crash, check carefully that it works correctly',apiVersion);
            end
            
            % check sync between local clock and the Pro Lab clock
            nTimeStamp = 40;
            request = matlab.internal.webservices.toJSON(struct('operation','GetTimestamp'));   % save conversion-to-JSON overhead so below requests are fired asap
            % ensure response is cleared
            if this.isTwoComputerSetup
                % we need a synchronizer
                this.synchronizer = Synchronizer(localClock, @()getRemoteTime(this.clientClock, request));
                % warm it up
                this.synchronizer.doSync();
                pause(0.2)  % not too little time between the two syncs, so we don't get singular matrix warning troubles
                this.synchronizer.doSync();

                % check it works ok
                [timesRemote, timesLocalAsRemote] = deal(zeros(nTimeStamp,1,'int64'));
                for p=1:nTimeStamp
                    t1 = localClock();
                    timesRemote(p) = getRemoteTime(this.clientClock, request);
                    t2 = localClock();
                    timesLocalAsRemote(p) = this.synchronizer.localTimeToRemote((t1+t2)/2);
                end
                syncOff = median(abs(timesRemote-timesLocalAsRemote));
                assert(abs(syncOff)<2500,'TalkToProLab: Clock offset between remote Tobii Pro Lab and local time synced to remote time is more than 2.5 ms: synchronization to remote Tobii Pro Lab is not working correctly')
            else
                % for connection to local computer, just check clocks are
                % ok, for safety
                [timesLocalReq,timesLocalResp,timesRemote] = deal(zeros(nTimeStamp,1,'int64'));
                for p=1:nTimeStamp
                    timesLocalReq(p) = localClock();
                    timesRemote(p) = getRemoteTime(this.clientClock, request);
                    timesLocalResp(p) = localClock();
                end
                % get best estimate of clock offset (i.e., use sync with lowest
                % RTT)
                [~,i] = min(timesLocalResp-timesLocalReq);
                syncOff = (timesLocalResp(i) + timesLocalReq(i))/2 - timesRemote(i);
                assert(abs(syncOff)<2500,'TalkToProLab: Sanity check failed: Clock offset between the Tobii SDK and Tobii Pro Lab is more than 2.5 ms: either the two are not using the same clock (unsupported)')
            end
            
            % get info about opened project
            resp = this.getProjectInfo();
            assert(strcmp(resp.project_name,expectedProject),'TalkToProLab: You indicated that project ''%s'' should be open in Tobii Pro Lab, but instead project ''%s'' seems to be open',expectedProject,resp.project_name)
            this.projectID = resp.project_id;
            fprintf('TalkToProLab: Connected to Tobii Pro Lab, currently opened project is ''%s'' (%s)\n',resp.project_name,resp.project_id);
            
            % prep list of timestamps sent through stimulus messages
            this.resetEvents();
        end
        
        function delete(this)
            % clean up connections
            this.disconnect();
            this.projectID      = '';
            this.participantID  = '';
            this.recordingID    = '';
            this.resetEvents();
        end
        
        function disconnect(this)
            if ~isempty(this.clientClock) && this.clientClock.Status
                this.clientClock.close();
            end
            if ~isempty(this.clientProject) && this.clientProject.Status
                this.clientProject.close();
            end
            if ~isempty(this.clientEP) && this.clientEP.Status
                this.clientEP.close();
            end
        end
        
        function version = getApiVersion(this,service)
            % Query one service. Defaults to the clock service.
            if nargin<2, service = 'clock'; end
            switch lower(service)
                case 'clock'
                    client = this.clientClock;
                case 'project'
                    client = this.clientProject;
                case 'externalpresenter'
                    client = this.clientEP;
                otherwise
                    error('TalkToProLab:Service','Unknown service %s',service)
            end
            client.send(struct('operation','GetApiVersion'));
            resp = waitForResponse(client,'GetApiVersion');
            version = resp.version;
        end

        function info = getProjectInfo(this)
            this.clientProject.send(struct('operation','GetProjectInfo'));
            info = waitForResponse(this.clientProject,'GetProjectInfo');
        end

        function participants = listParticipants(this)
            this.clientProject.send(struct('operation','ListParticipants'));
            resp = waitForResponse(this.clientProject,'ListParticipants');
            participants = resp.participant_list;
            if isempty(participants)
                participants = struct('participant_name',{},'participant_id',{});
            end
        end

        function [participantID,info] = findParticipant(this,name)
            % Look up a participant without changing the recording participant.
            participants = this.listParticipants();
            info = participants(strcmp({participants.participant_name},name));
            participantID = '';
            if ~isempty(info), participantID = info(1).participant_id; end
        end

        function media = listMedia(this)
            % Media of different types can have different fields.
            this.clientProject.send(struct('operation','ListMedia'));
            resp = waitForResponse(this.clientProject,'ListMedia');
            media = resp.media_list;
            if ~iscell(media), media = num2cell(media); end
        end

        function participantID = createParticipant(this,name,allowExisting)
            if nargin<3 || isempty(allowExisting)
                allowExisting = false;
            end
            participantID = this.findParticipant(name);
            assert(isempty(participantID)||allowExisting,'TalkToProLab: createParticipant: Participant with name ''%s'' already exists',name)
            if isempty(participantID)
                % make new
                this.clientProject.send(struct('operation','AddParticipant','participant_name',name));
                resp            = waitForResponse(this.clientProject,'AddParticipant');
                participantID   = resp.participant_id;
            end
            this.participantID  = participantID;
        end
        
        function [mediaID,mediaInfo] = findMedia(this,name,throwWhenNotFound)
            if nargin<3 || isempty(throwWhenNotFound)
                throwWhenNotFound = false;
            end
            mediaID     = '';   % empty means no media with that name was found
            mediaInfo   = [];
            media = this.listMedia();
            idx = find(cellfun(@(item) strcmp(item.media_name,name),media),1);
            if ~isempty(idx)
                mediaInfo = media{idx};
                mediaID = mediaInfo.media_id;
            elseif throwWhenNotFound
                error('TalkToProLab: findMedia: Media with the name ''%s'' was not found in the project that is open in Pro Lab. Use TalkToProLab.uploadMedia to upload media with that name.',name)
            end
        end
        
        function [mediaID,wasUploaded] = uploadMedia(this,fileNameOrArray,name)
            % name must be unique, check, and return ID if already exists
            mediaID = this.findMedia(name);
            if ~isempty(mediaID)
                wasUploaded = false;
                return
            end
            
            if isstring(fileNameOrArray), fileNameOrArray = char(fileNameOrArray); end
            qIsRawImage = ~ischar(fileNameOrArray);
            if qIsRawImage
                data            = fileNameOrArray;
                fileNameOrArray = [tempname() '.png'];
                temporary = onCleanup(@() removeTemporary(fileNameOrArray));
                imwrite(data,fileNameOrArray);
            else
                assert(exist(fileNameOrArray,'file')==2,'TalkToProLab: uploadMedia: provided file ''%s'' cannot be found. If you did not provide a full path, consider doing that',fileNameOrArray);
            end
            
            % get mime type based on extension
            [~,~,ext] = fileparts(fileNameOrArray); if ~isempty(ext) && ext(1)=='.', ext(1) = []; end
            assert(~isempty(ext),'TalkToProLab: uploadMedia: file ''%s'' does not have extension, cannot deduce mime type',fileNameOrArray);
            switch lower(ext)
                case 'bmp'
                    mimeType = 'image/bmp';
                case {'jpg','jpeg'}
                    mimeType = 'image/jpeg';
                case 'png'
                    mimeType = 'image/png';
                case 'gif'
                    mimeType = 'image/gif';
                case {'mp4','mov'}
                    mimeType = 'video/mp4';
                case 'avi'
                    mimeType = 'video/x-msvideo';
                otherwise
                    error('TalkToProLab: uploadMedia: cannot deduce mime type from unknown extension ''%s''',ext);
            end
            
            % open file and get filesize
            [fid,msg] = fopen(fileNameOrArray,'rb');
            assert(fid>=0,'Cannot open %s: %s',fileNameOrArray,msg)
            fileGuard = onCleanup(@() fclose(fid));
            assert(fseek(fid,0,'eof')==0,'Could not determine media size')
            sz = ftell(fid);
            assert(sz>0 && fseek(fid,0,'bof')==0,'Media file is empty or not seekable')
            % inform pro lab of what we're up to
            request = struct('operation','UploadMedia',...
                'mime_type' , mimeType,...
                'media_name', name,...
                'media_size', sz...
                );
            this.clientProject.send(request);
            % Wait for Pro Lab to accept the upload before sending binary chunks.
            waitForResponse(this.clientProject,'UploadMedia');
            sent = 0;
            while sent<sz
                chunk = fread(fid,min(65536,sz-sent),'*uint8');
                if isempty(chunk)
                    this.clientProject.close();
                    error('TalkToProLab:Upload','Read only %d of %d bytes from %s',sent,sz,fileNameOrArray)
                end
                this.clientProject.send(chunk);
                sent = sent+numel(chunk);
            end
            clear fileGuard
            % The second response confirms receipt of the complete file and supplies its media ID.
            resp        = waitForResponse(this.clientProject,'UploadMedia');
            mediaID     = resp.media_id;
            wasUploaded = true;
        end
        
        function attachAOIToImage(this,mediaName,aoiName,aoiColor,vertices,tags)
            % vertices should be 2xN
            [mediaID,mediaInfo] = this.findMedia(mediaName);
            assert(~isempty(mediaID),'TalkToProLab: attachAOIToImage: no media with provided name, ''%s'' is known',mediaName)
            assert(~isempty(strfind(mediaInfo.mime_type,'image')),'TalkToProLab: attachAOIToImage: media with name ''%s'' is not an image, but a %s',mediaName,mediaInfo.mime_type)
            
            request = struct('operation','AddAois',...
                'media_id',mediaID);
            if nargin<6
                tags = [];
            end
            request.aois = {formatAOIForRequest(aoiName, aoiColor, vertices, 'image', tags)};   % enclose in cell so it becomes a json array
            request.merge_mode = 'replace_aois';
            
            % send and wait till successfully processed
            this.clientProject.send(request);
            waitForResponse(this.clientProject,'AddAois');
        end
        
        function attachAOIToVideo(this,mediaName,aoiName,aoiColor,key_frame_vertices,tags)
            % users are responsible for correctly setting up
            % key_frame_vertices. key_frame_vertices should be a
            % struct-array, with each element containing the following
            % three fields:
            % - is_active: boolean (true/false) indicating whether the AOI
            %   is active from this frame onward (until the next key
            %   frame).
            % - time: integer (microseconds) locating the keyframe in time.
            % - vertices: vertices describing the AOI (should be 2xN
            %   matrix).
            % key_frame_vertices entries should be sorted in time.
            % example:
            % key_frame_vertices.is_active = true;
            % key_frame_vertices.time = 0;
            % key_frame_vertices.vertices = [500 600 600 500; 500 500 600 600];
            % key_frame_vertices(2).is_active = false;
            % key_frame_vertices(2).time = 1000000;
            % key_frame_vertices(2).vertices = [500 600 600 500; 500 500 600 600];
            [mediaID,mediaInfo] = this.findMedia(mediaName);
            assert(~isempty(mediaID),'TalkToProLab: attachAOIToVideo: no media with provided name, ''%s'' is known',mediaName)
            assert(~isempty(strfind(mediaInfo.mime_type,'video')),'TalkToProLab: attachAOIToVideo: media with name ''%s'' is not a video, but a %s',mediaName,mediaInfo.mime_type)
            
            request = struct('operation','AddAois',...
                'media_id',mediaID);
            if nargin<6
                tags = [];
            end
            request.aois = {formatAOIForRequest(aoiName, aoiColor, key_frame_vertices, 'video', tags)};   % enclose in cell so it becomes a json array
            request.merge_mode = 'replace_aois';
            
            % send and wait till successfully processed
            this.clientProject.send(request);
            waitForResponse(this.clientProject,'AddAois');
        end
        
        function EPState = getExternalPresenterState(this)
            this.clientEP.send(struct('operation','GetState'));
            resp    = waitForResponse(this.clientEP,'GetState');
            EPState = resp.state;
        end
        
        function recordingID = startRecording(this,name,scrWidth,scrHeight,scrLatency,skipStateCheck)
            % first check if we're in the right state, unless requested
            % that we skip that
            if nargin<6 || isempty(skipStateCheck) || ~skipStateCheck
                state = this.getExternalPresenterState();
                assert(strcmpi(state,'ready'),'TalkToProLab: startRecording: Tobii Pro Lab is not in the expected state. Should be ''ready'', is ''%s''. Make sure Pro Lab is on the recording tab and that currently no recording is active',state);
            end
            % scrLatency is optional
            request = struct('operation','StartRecording',...
                'recording_name',name,...
                'participant_id',this.participantID,...
                'screen_width'  ,scrWidth,...
                'screen_height' ,scrHeight);
            if nargin>=5 && ~isempty(scrLatency)
                request.screen_latency = scrLatency;
            end
            this.clientEP.send(request);
            resp            = waitForResponse(this.clientEP,'StartRecording');
            recordingID     = resp.recording_id;
            this.recordingID= recordingID;
            this.resetEvents();
        end
        
        function stopRecording(this)
            this.clientEP.send(struct('operation','StopRecording'));
            waitForResponse(this.clientEP,'StopRecording');
        end
        
        function finalizeRecording(this)
            % Tobii Pro Lab requires there to be no gaps in the timeline
            % resolve gaps first based on record of timeStamps sent to
            % Tobii Pro Lab
            fillerName  = '!!emptyIntervalFiller!!';
            this.flushEvents();
            % Pro Lab accepts events out of order. Check for gaps in presentation
            % order, using the stimulus start times rather than the order sent.
            ts = sortrows(this.stimTimeStamps.data,3);
            iGap = stimulusGaps(ts(:,3:4));
            if ~isempty(iGap)
                mediaID = this.findMedia(fillerName);
                % see if we already have our fake filler media in this
                % Lab project.
                if isempty(mediaID)
                    % nope, upload one
                    mediaID = this.uploadMedia(zeros(10,10,'uint8'),fillerName);
                end
                % now plug the gaps
                for g=1:length(iGap)
                    st = ts(iGap(g)  ,4);   % start time of gap filler is end time of previous
                    et = ts(iGap(g)+1,3);   % end time of gap filler is start time of next
                    this.sendStimulusEvent(mediaID,[],st,et,[],false);
                end
            end
            
            % now send finalize
            this.clientEP.send(struct('operation','FinalizeRecording','recording_id',this.recordingID));
            waitForResponse(this.clientEP,'FinalizeRecording');
            this.recordingID = '';
            this.resetEvents();
        end
        
        function discardRecording(this)
            this.clientEP.send(struct('operation','DiscardRecording','recording_id',this.recordingID));
            waitForResponse(this.clientEP,'DiscardRecording');
            this.recordingID = '';
            this.resetEvents();
        end
        
        function sendStimulusEvent(this,mediaID,mediaPosition,startTimeStamp,endTimeStamp,background,qDoTimeConversion)
            % mediaPosition, endTimeStamp, background are optional, can be
            % left empty or not provided in call
            % NB: startTimeStamp and endTimeStamp should be provided in
            % local time (in seconds, as provided by PsychToolbox). These
            % will be converted to Pro Lab time, and if needed synchronized
            % to function correctly when running a two-computer setup. See
            % notes in TalkToProLab constructor.
            % qDoTimeConversion (from s to ms) is for internal use, do not
            % set it unless you know what you are doing.
            if nargin<7 || qDoTimeConversion
                qDoTimeConversion = true;
            end
            request = struct('operation','SendStimulusEvent',...
                'recording_id',this.recordingID,...
                'media_id',mediaID);
            
            % process input arguments
            % 1. media position
            if ~isempty(mediaPosition)
                % coordinate system is same as PTB, with (0,0) in top-left
                request.media_position = struct(...
                    'left'  , mediaPosition(1),...
                    'top'   , mediaPosition(2),...
                    'right' , mediaPosition(3),...
                    'bottom', mediaPosition(4)...
                    );
            end
            % 2. start time
            st = startTimeStamp;
            et = int64(-1);
            if qDoTimeConversion, st = this.localBoundary(st); end
            if nargin>4 && ~isempty(endTimeStamp)
                et = endTimeStamp;
                if qDoTimeConversion, et = this.localBoundary(et); end
                assert(et>st,'Stimulus end must follow its start')
            end
            if nargin>5 && ~isempty(background)
                if isnumeric(background)    % else we assume its a hexadecimal string already
                    % turn into RGBA so that user can provide also single gray
                    % value, etc
                    background = round(Titta.utils.color2RGBA(background));
                    background = reshape(dec2hex(background(1:3),2).',1,[]);
                end
                request.background = background;
            end
            
            % send
            if qDoTimeConversion
                this.submit(request,int64([st et]));
            else
                % Filler timestamps are already in Pro Lab time.
                this.transmit(request,int64([st et]),false);
            end
        end
        
        function sendCustomEvent(this,timestamp,eventType,value)
            % NB: timestamp should be provided in local time (in seconds,
            % as provided by PsychToolbox). It will be converted to Pro Lab
            % time, and if needed synchronized to function correctly when
            % running a two-computer setup. See notes in TalkToProLab
            % constructor.
            request = struct('operation','SendCustomEvent',...
                'recording_id',this.recordingID);
            
            % proces inputs
            if isempty(timestamp)
                timestamp = GetSecs();
            end
            timestamp = Titta.getTimeAsSystemTime(timestamp);   % convert timestamp for PTB time to Tobii system time
            request.event_type= eventType;
            if nargin>3 && ~isempty(value)
                value = regexprep(value,'[\n\r]','||'); % can't contain newlines/linefeeds
                value = regexprep(value,'\t','    ');   % can't contain tabs
                request.value = value;
            end
            
            % send
            this.submit(request,timestamp);
        end

        function flushEvents(this)
            % Call during an intermission, or let finalizeRecording flush.
            if this.isTwoComputerSetup, this.synchronizer.doSyncIfNeeded(); end
            while this.nextEvent<=numel(this.queuedEvents)
                event = this.queuedEvents{this.nextEvent};
                this.transmit(event.request,event.times,true);
                this.nextEvent = this.nextEvent+1;
            end
            this.queuedEvents = {};
            this.nextEvent = 1;
        end

        function hist = getSyncHistory(this)
            if ~this.isTwoComputerSetup
                hist = [];
            else
                hist = this.synchronizer.getSyncHistory();
            end
        end
    end
    
    methods (Access = private)
        function t = localBoundary(this,ptb)
            % On Linux the clock offset is measured at conversion time.
            % A shared flip must still have one identical timestamp.
            if ~IsLinux
                t = Titta.getTimeAsSystemTime(ptb);
            else
                if ~isKey(this.localBoundaries,ptb)
                    this.localBoundaries(ptb) = Titta.getTimeAsSystemTime(ptb);
                end
                t = this.localBoundaries(ptb);
            end
        end

        function resetEvents(this)
            this.localBoundaries = containers.Map('KeyType','double','ValueType','int64');
            this.stimTimeStamps = Titta.utils.simpleVec(int64([0 0 0 0]),1024);
            this.boundaries = containers.Map('KeyType','int64','ValueType','int64');
            this.queuedEvents = {};
            this.nextEvent = 1;
        end

        function submit(this,request,times)
            this.queuedEvents{end+1} = struct('request',request,'times',times);
            if ~this.bufferEvents, this.flushEvents(); end
        end

        function transmit(this,request,times,convert)
            remote = times;
            if convert && this.isTwoComputerSetup
                % Resolve both boundaries with one clock fit. Reuse an
                % already transmitted boundary even after a later refit.
                for k=1:numel(times)
                    t = times(k);
                    if t==-1, continue; end
                    if ~isKey(this.boundaries,t)
                        this.boundaries(t) = int64(this.synchronizer.localTimeToRemote(t));
                    end
                    remote(k) = this.boundaries(t);
                end
            end
            if isscalar(times)
                request.timestamp = remote;
            else
                request.start_timestamp = remote(1);
                if remote(2)~=-1, request.end_timestamp = remote(2); end
            end
            this.clientEP.send(request);
            waitForResponse(this.clientEP,request.operation);
            if numel(times)==2, this.stimTimeStamps.append([times remote]); end
        end
    end

    methods (Static)
        function tag = makeAOITag(tagName,groupName)
            tag.tag_name    = tagName;
            tag.group_name  = '';
            if nargin>1 && ~isempty(groupName)
                tag.group_name  = groupName;
            end
        end
    end
end


%%% helpers
function resp = waitForResponse(connection, operation, pauseDur)
if nargin<3 || isempty(pauseDur)
    pauseDur = 0.001;
end
% wait for response
started = tic;
while true
    resp = connection.lastRespText;
    if ~isempty(resp), break; end
    if ~isempty(connection.failure) || ~connection.Status
        error('TalkToProLab:Disconnected','Connection lost during %s. %s',operation,connection.failure)
    end
    if toc(started)>=connection.responseTimeout
        connection.close();
        error('TalkToProLab:Timeout','Timed out waiting for %s. Check Pro Lab before retrying.',operation)
    end
    % Give MATLAB time to dispatch the WebSocket callbacks that update lastRespText.
    pause(pauseDur);
end
if ~isfield(resp,'operation') || ~strcmp(resp.operation,operation) || ~isfield(resp,'status_code')
    connection.close();
    error('TalkToProLab:Response','Expected %s. Received %s',operation,jsonencode(resp))
end

if resp.status_code
    reason = '';
    if isfield(resp,'reason')
        reason = sprintf(': %s',resp.reason);
    end
    error('TalkToProLab: Command ''%s'' returned an error: %d (%s)%s',operation,resp.status_code,statusToText(resp.status_code),reason);
end
end

function str = statusToText(status)
switch status
    case 0
        str = 'Operation successful';
    case 100
        str = 'Bad request';
    case 101
        str = 'Invalid parameter';
    case 102
        str = 'Operation was unsuccessful';
    case 103
        str = 'Operation cannot be executed in current state';
    case 104
        str = 'Access to the service is forbidden';
    case 105
        str = 'Authorization during connection to a service has not been provided';
    case 201
        str = 'Recording finalization failed';
    otherwise
        str = '!!unknown status code';
end
end

function AOI = formatAOIForRequest(aoiName, aoiColor, vertices, verticesMode, tags)
    % build up AOI object
    AOI = struct('name',aoiName);
    % color
    if isnumeric(aoiColor)    % else we assume its a hexadecimal string already
        % turn into RGBA so that user can provide also single gray
        % value, etc
        aoiColor = round(Titta.utils.color2RGBA(aoiColor));
        aoiColor = reshape(dec2hex(aoiColor(1:3),2).',1,[]);
    end
    AOI.color = aoiColor;
    % vertices
    switch verticesMode
        case 'image'
            AOI.key_frames{1} = formatAOIVertices(true,0,vertices,'attachAOIToImage'); % NB: time appears to be ignored for image media, but set to 0 anyway to be safe
        case 'video'
        nKeyFrames = numel(vertices);
        assert(nKeyFrames>0,'Video AOIs require at least one keyframe')
        times = double([vertices.time]);
        assert(numel(times)==nKeyFrames && all(isfinite(times)) && times(1)>=0 && all(diff(times)>0), ...
            'Keyframe times must be finite, nonnegative and strictly increasing')
            addFrame = vertices(1).time>0;
            AOI.key_frames = cell(1,nKeyFrames+addFrame);
            if addFrame
                % first key frame must be at t=0, add one
                AOI.key_frames{1} = formatAOIVertices(false,0,vertices(1).vertices,'attachAOIToVideo');
            end
            for f=1+addFrame:nKeyFrames+addFrame
                AOI.key_frames{f} = formatAOIVertices( ...
                    vertices(f-addFrame).is_active, ...
                    vertices(f-addFrame).time, ...
                    vertices(f-addFrame).vertices, ...
                    'attachAOIToVideo');
            end
        otherwise
            error('Vertex mode %s unknown', verticesMode);
    end
    % tags
    if nargin>4 && ~isempty(tags)
        if ~iscell(tags)
            tags = num2cell(tags);
        end
        for t=1:length(tags)
            if isfield(tags{t},'group_name') && isempty(tags{t}.group_name)
                tags{t} = rmfield(tags{t},'group_name');
            end
        end
        AOI.tags = tags;
    else
        AOI.tags = {};
    end
end

function key_frames = formatAOIVertices(is_active,time,vertices,functionName)
assert(isnumeric(vertices) && ismatrix(vertices) && size(vertices,1)==2 && size(vertices,2)>=3 && all(isfinite(vertices(:))),'TalkToProLab: %s: AOI vertices should be a 2xN array',functionName)
nVert = size(vertices,2);
key_frames.is_active = ~~is_active;
key_frames.seconds = double(time)/1e6;
key_frames.vertices  = repmat(struct('x',0,'y',0),1,nVert);
vertices = num2cell(vertices);
[key_frames.vertices.x] = vertices{1,:};
[key_frames.vertices.y] = vertices{2,:};
end

function removeTemporary(file)
if isfile(file), delete(file); end
end

function remoteT = getRemoteTime(clientClock, request)
if nargin<2
    request = matlab.internal.webservices.toJSON(struct('operation','GetTimestamp'));
end
clientClock.send(request);
resp = waitForResponse(clientClock,'GetTimestamp');
remoteT = sscanf(resp.timestamp,'%ld');
end
