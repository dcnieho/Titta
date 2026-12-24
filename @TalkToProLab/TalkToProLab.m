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
        localStimuli    % sorted columns [start; end] for pending and acknowledged stimuli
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
            p   = fullfile(fileparts(fileparts(mfilename('fullpath'))),'+TalkToProLab','MatlabWebSocket');
            file= dir(fullfile(p,'jar','matlab-websocket-*.jar'));
            if isempty(file)
                error('The WebSocketClient required for TalkToProLab to function cannot be found. The folder ''%s'' is likely empty. If so, follow the install instructions provided here: https://github.com/dcnieho/Titta/#how-to-acquire to ensure that the right files are in the right place.',p)
            end

            % connect to needed Lab services
            this.clientClock    = TalkToProLab.detail.SimpleWSClient(['ws://' IPorFQDN ':8080/clock?client_id=TittaMATLAB']);
            assert(this.clientClock.Status==1,'TalkToProLab: Could not connect to clock service, did you start Tobii Pro Lab and open a project?');
            this.clientProject  = TalkToProLab.detail.SimpleWSClient(['ws://' IPorFQDN ':8080/project?client_id=TittaMATLAB']);
            assert(this.clientProject.Status==1,'TalkToProLab: Could not connect to project service, did you start Tobii Pro Lab and open an external presenter project?');
            this.clientEP       = TalkToProLab.detail.SimpleWSClient(['ws://' IPorFQDN ':8080/record/externalpresenter?client_id=TittaMATLAB']);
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
            request = jsonencode(struct('operation','GetTimestamp'));   % save conversion-to-JSON overhead so below requests are fired asap
            % ensure response is cleared
            if this.isTwoComputerSetup
                % we need a synchronizer
                this.synchronizer = TalkToProLab.detail.Synchronizer(localClock, @()getRemoteTime(this.clientClock, request));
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

        % Connection
        delete(this)
        disconnect(this)
        version = getApiVersion(this,service)

        % Project and participants
        info = getProjectInfo(this)
        participants = listParticipants(this)
        [participantID,info] = findParticipant(this,name)
        participantID = createParticipant(this,name,allowExisting)

        % Media and areas of interest
        media = listMedia(this)
        [mediaID,mediaInfo] = findMedia(this,name,throwWhenNotFound)
        [mediaID,wasUploaded] = uploadMedia(this,fileNameOrArray,name)
        attachAOIToImage(this,mediaName,aoiName,aoiColor,vertices,tags)
        attachAOIToVideo(this,mediaName,aoiName,aoiColor,key_frame_vertices,tags)

        % Recording
        EPState = getExternalPresenterState(this)
        recordingID = startRecording(this,name,scrWidth,scrHeight,scrLatency,skipStateCheck)
        stopRecording(this)
        finalizeRecording(this)
        discardRecording(this)

        % Events and synchronization
        sendStimulusEvent(this,mediaID,mediaPosition,startTimeStamp,endTimeStamp,background,qDoTimeConversion)
        sendCustomEvent(this,timestamp,eventType,value)
        flushEvents(this)
        hist = getSyncHistory(this)
    end

    methods (Access = private)
        t = localBoundary(this,ptb)
        resetEvents(this)
        submit(this,request,times)
        remote = remoteTimes(this,times)
        [ts,gaps] = flushPending(this,final)
        transmit(this,request,times,remote)
    end

    methods (Static)
        tag = makeAOITag(tagName,groupName)
    end
end

%%% helpers
function remoteT = getRemoteTime(clientClock, request)
if nargin<2
    request = jsonencode(struct('operation','GetTimestamp'));
end
clientClock.send(request);
resp = waitForResponse(clientClock,'GetTimestamp');
remoteT = sscanf(resp.timestamp,'%ld');
end
