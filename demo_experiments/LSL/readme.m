% this demo code is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8
%
% This demo makes use of TittaLSL for building networked eye tracker
% experiments.
% TittaLSL can be found at https://github.com/dcnieho/Titta. Check there
% for the latest version.
% When using TittaLSL, please cite the following paper:
% 
% Niehorster, D.C., Nyström, M. (2025). TittaLSL: A toolbox for creating
% networked eye-tracking experiments in Python and MATLAB with Tobii eye
% trackers. Behavior Research Methods. doi: 10.3758/s13428-025-02714-2
%
%
% To run this experiment, refer to the README here:
% https://github.com/dcnieho/Titta/blob/master/demo_experiments/LSL/README.md
%
% Note that a Python version of this demo is available here:
% https://github.com/marcus-nystrom/Titta/tree/master/playground These
% Python versions are interoperable with the MATLAB version. You can freely
% mix Python and MATLAB clients and masters.

clear all
sca
KbName('UnifyKeyNames');    % for correct operation of the setup/calibration interface and for cancelling waits with escape, calling this is required


DEBUGlevel              = 0;
bgClr                   = 127;
useAnimatedCalibration  = true;
scr                     = max(Screen('Screens'));
% task parameters
wallyPos            = [965, 74];        % Pixel position of Wally in image
wallyImgFile        = 'wally_search.png';
wallyFaceImgFile    = 'wally_face.jpg';
maxSearchTime       = 20;               % seconds
drawOwnGaze         = true;             % Draw gaze marker for own gaze (true) or only for others?
filterGaze          = true;
takeScreenshots     = true;             % Take screenshots every second

% Locate the demo dependencies relative to this script.
here = fileparts(mfilename('fullpath'));
root = fileparts(fileparts(here));
addpath(root);
addTittaToPath(false);
addpath(fullfile(here,'function_library'));
addpath(genpath(fullfile(here,'liblsl_Matlab')));
% load LSL
lslLib = lsl_loadlib();
fprintf('Using LSL v%d\n',lsl_library_version(lslLib));


gazeColors = [240,163,255;0,117,220;153,63,0;76,0,92;25,25,25;0,92,49;43,206,72;255,204,153;128,128,128;148,255,181;143,124,0;157,204,0;194,0,136;0,51,128;255,164,5;255,168,187;66,102,0;255,0,16;94,241,242;0,153,143;224,255,102;116,10,255;153,0,0;255,255,128;255,255,0;255,80,5];
try
    % get setup struct (can edit that of course):
    settings = Titta.getDefaults('Tobii Pro Spectrum');
    % request some debug output to command window, can skip for normal use
    settings.debugMode      = true;
    % calibration display: custom calibration drawer
    calViz                      = Titta.calibration.AnimatedDisplay();
    settings.cal.drawFunction   = @calViz.doDraw;
    
    % init
    EThndl          = Titta(settings);
    EThndl.init();

    % setup connection with master
    hostname = string(java.net.InetAddress.getLocalHost().getHostName());
    % Find master and open a communication channel with it so that
    % commands from the master can be received
    timeout = 30; % seconds per network wait
    started = GetSecs();
    streams = {};
    while isempty(streams)
        checkWait(started,timeout,'Wally_master');
        streams = lsl_resolve_byprop(lslLib,'type','Wally_master',1,.2);
    end
    if length(streams)>1
        error('More than one Wally_master found on the network, can''t continue')
    end
    from_master = lsl_inlet(streams{1});
    
    % Open a communication channel to send messages to the master
    info = lsl_streaminfo(lslLib, 'Wally_finder', 'Wally_client', 1, 0, 'cf_string', sprintf('%s_%s',hostname,EThndl.serialNumber));
    to_master = lsl_outlet(info,1);

    % ensure we're properly connected
    warm_up_bidirectional_comms(to_master, from_master, timeout);

    % tell master about the connected eye tracker
    wait_for_message('get_eye_tracker', from_master, [], false, false, [], timeout);
    msg = sprintf('eye_tracker,%s,%s',EThndl.serialNumber,EThndl.address);
    to_master.push_sample({msg});
    
    demoState = Titta.ui.displayGuard();
    if DEBUGlevel>1
        % make screen partially transparent, so we can debug.
        PsychDebugWindowConfiguration;
    end
    if DEBUGlevel
        % Be pretty verbose about information and hints to optimize your code and system.
        Screen('Preference', 'Verbosity', 4);
    else
        % Only output critical errors and warnings.
        Screen('Preference', 'Verbosity', 2);
    end
    Screen('Preference', 'SyncTestSettings', 0.002);    % the systems are a little noisy, give the test a little more leeway
    Priority(1);
    [wpnt,winRect] = PsychImaging('OpenWindow', scr, bgClr, [], [], [], [], 4);
    hz = Titta.ui.screenRefreshRate(wpnt);
    Screen('BlendFunction', wpnt, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    Screen('Preference', 'TextAlphaBlending', 1);
    Screen('Preference', 'TextAntiAliasing', 2);
    % This preference setting selects the high quality text renderer on
    % each operating system: It is not really needed, as the high quality
    % renderer is the default on all operating systems, so this is more of
    % a "better safe than sorry" setting.
    Screen('Preference', 'TextRenderer', 1);
    
    % prep stimuli (get Wally)
    wallies = Titta.ui.loadStimuliFromFolder(here,{wallyFaceImgFile,wallyImgFile},wpnt,winRect(3:4));
    
    % do calibration
    try
        ListenChar(-1);
    catch ME
        % old PTBs don't have mode -1, use 2 instead which also supresses
        % keypresses from leaking through to matlab
        ListenChar(2);
    end
    tobii.calVal        = EThndl.calibrate(wpnt);
    ListenChar(0);

    % send calibration results to master
    deviation = [nan nan];
    sel = [];
    if ~isempty(tobii.calVal), sel = tobii.calVal.selectedCal; end
    if ~isempty(sel) && isfinite(sel(1)) && sel(1)>0
        attempt = tobii.calVal.attempt{sel(1)};
        [~,val] = Titta.latestValidation(attempt);
        if isfield(val,'acc1D')
            deviation(val.validatedEyes) = val.acc1D;
        end
    end
    msg = sprintf('calibration_done,%.2f,%.2f,%d%d',deviation,EThndl.calibratedEyes);
    to_master.push_sample({msg});
    
    % wait for master to tell us which clients to connect to
    connect_to = wait_for_message(sprintf('connect_to,%s',hostname), from_master, '', true, false, [], timeout);
    hosts_to_connect_to = {};
    if ~isempty(connect_to), hosts_to_connect_to = {connect_to.host}; end
    
    % start the eye tracker
    EThndl.buffer.start('gaze');
    EThndl.waitFor('gaze');   % wait for eye tracker to start and gaze to be picked up
    
    % create a TittaLSL sender that makes this eye tracker's gaze data stream available on the network
    sender = Titta.LSL.Sender(EThndl);
    sender.create('gaze');  % NB: by default starts sending immediately
    
    % Start receiving et data with LSL (find started remote streams)
    receivers   = cell(0,3); % host, receiver and calibration mask
    if drawOwnGaze
        receivers(end+1,:) = {'local',EThndl.buffer,EThndl.calibratedEyes};
    end
    t0          = GetSecs();
    while true
        checkWait(t0,timeout,'remote gaze streams');
        remote_streams = Titta.LSL.Receiver.GetStreams('gaze',.2);
        for r=1:length(remote_streams)
            scr_h = remote_streams(r).hostname;
            if any(strcmp(scr_h,receivers(:,1))) || ~any(strcmp(scr_h,hosts_to_connect_to))
                continue
            end
    
            receiver = Titta.LSL.Receiver(remote_streams(r).source_id);
            receiver.start();
            peer = connect_to(strcmp(scr_h,hosts_to_connect_to));
            receivers(end+1,:) = {scr_h,receiver,peer.calibratedEyes(:).'};
        end
        
        if size(receivers,1)==length(hosts_to_connect_to)+drawOwnGaze
            break
        end
    
        WaitSecs(0.05);
    end
    
    gazeEyes = cell(size(receivers,1),1);
    for r=1:size(receivers,1)
        gazeEyes{r} = Titta.getEyesToUse(receivers{r,3});
    end

    % prep filters
    filters = cell(0,2);
    if filterGaze
        for r=1:size(receivers,1)
            filters(end+1,:) = {receivers{r,1}, OlssonFilter()};
        end
    end

    % prep gaze timestamps
    last_ts = cell(0,2);
    for r=1:size(receivers,1)
        last_ts(end+1,:) = {receivers{r,1}, int64(0)};
    end

    % Show Wally
    [scr_w,scr_h] = RectSize(winRect);
    wallyRect = CenterRectOnPoint(wallies(1).scrRect,scr_w/2,scr_h/4);
    Screen('DrawTexture',wpnt,wallies(1).tex,[],wallyRect);

    os = Screen('TextSize', wpnt, 40);
    DrawFormattedText(wpnt,sprintf('Press the spacebar as soon as you have found Wally\n\nPlease wait for the experiment to start.'),'center','center',255,30);
    Screen('TextSize', wpnt, os);
    Screen('Flip',wpnt);

    % indicate we're ready to start
    to_master.push_sample({'ready_to_go'});

    % Wait for start command
    wait_for_message('start_exp', from_master, [], false, false, [], timeout);

    % Run the search
    % Present fixation dot and wait for one second
    drawFixPoint(wpnt,[scr_w scr_h]/2,[50 10],0,255);
    t_flip = Screen('Flip',wpnt);
    t_next = t_flip+1;
    EThndl.sendMessage('fix on', t_flip);
    t_flip = Screen('Flip',wpnt, t_next);
    EThndl.sendMessage('fix off', t_flip);

    % Search until keypress or timeout
    search_time = inf;
    to_skip = false(size(receivers,1),1);
    if takeScreenshots
        screenShots = cell(1,ceil(maxSearchTime));
        iScreenShot = 1;
    end
    for i=1:maxSearchTime*hz
        % Draw wally
        Screen('DrawTexture',wpnt,wallies(2).tex);

        % see if should disconnect from any remote streams
        while true
            msg = from_master.pull_sample(0.0);
            if isempty(msg)
                break
            end
            if startsWith(msg{1},'disconnect_stream')
                host_to_disconnect = msg{1}(length('disconnect_stream')+2:end);
                qRecv = strcmp(receivers(:,1),host_to_disconnect);
                if ~any(qRecv), continue; end
                receivers{qRecv,2}.stop(false);
                to_skip(qRecv) = true;
            end
        end

        % Get and draw most recent sample from other clients
        msgs = {};
        for r=1:size(receivers,1)
            if to_skip(r)
                continue
            end
            isLocal = strcmp(receivers{r,1},'local');

            if isLocal
                ts_field = 'systemTimeStamp';
                args = {'gaze', last_ts{r,2}};
            else
                ts_field = 'localSystemTimeStamp';
                args = last_ts(r,2);
            end
            samples = receivers{r,2}.peekTimeRange(args{:});
            if ~isempty(samples.(ts_field))
                last_ts{r,2} = samples.(ts_field)(end)+int64(1); % inclusive range
            end
            [x,y] = tobii_get_gaze(samples, ts_field, filters, receivers{r,1}, winRect(3:4), gazeEyes{r});
            if isnan(x) || isnan(y)
                continue
            end
            
            % Set color of dot based on receiver number
            if isLocal
                gazeClr     = [255 0 0];
                gazeRadius  = 25;
            else
                idx = mod(r-1,size(gazeColors,1))+1;
                gazeClr     = gazeColors(idx,:);
                gazeRadius  = 50;
            end
            
            % draw sample
            draw_sample(wpnt, x, y, gazeClr, gazeRadius);
    
            % Save sample as message
            if isLocal
                msg = sprintf('localsample_%d',samples.systemTimeStamp(end));
            else
                msg = sprintf('remotesample_%s_%d_%d',receivers{r,1},samples.remoteSystemTimeStamp(end),samples.localSystemTimeStamp(end));
                % remoteSystemTimeStamp: System time stamp of the sample on remote machine
                % localSystemTimeStamp: corresponding local system timestamp (synchronized with LSL's capabilities)
            end
            msgs{end+1} = sprintf('%s_%.2f_%.2f',msg,x,y);
        end
        t_flip = Screen('Flip',wpnt);
    
        if i==1
            t0 = t_flip;
            EThndl.sendMessage(sprintf('onset_%s',wallies(2).fInfo.name), t_flip);
        end
        for m=1:length(msgs)
            EThndl.sendMessage(msgs{m}, t_flip);
        end

        % take screenshot every second
        if takeScreenshots && i==round(iScreenShot*hz)
            screenShots{iScreenShot} = Screen('GetImage', wpnt);
            iScreenShot = iScreenShot+1;
        end

        % Check for keypress
        if checkKeyDown('space') && t_flip-t0>1
            search_time = t_flip - t0;
            break
        end
    end
    
    t_flip = Screen('Flip',wpnt);
    EThndl.sendMessage(sprintf('offset_%s_%.3f',wallies(2).fInfo.name,search_time), t_flip);

    % Send info about search time to master
    msg = sprintf('search_time,%s', jsonencode(search_time));
    to_master.push_sample({msg});

    % done, clean up
    for r=1:size(receivers,1)
        if isa(receivers{r,2},'Titta.SDK.EyeTracker')
            receivers{r,2}.stop('gaze');
        else
            receivers{r,2}.stop();
        end
    end
    sender.destroy('gaze');
    EThndl.buffer.stop('gaze');

    % show the correct location of Wally
    Screen('DrawTexture',wpnt,wallies(2).tex);
    Screen('FillRect',wpnt,255*[.5 .5 .5 .7],CenterRectOnPoint([0 0 320 300],wallyPos(1),wallyPos(2)));
    rect = CenterRectOnPointd([0 0 2 2]*60,wallyPos(1),wallyPos(2));
    Screen('FrameOval', wpnt, [255 0 0], rect, 10);
    os = Screen('TextSize', wpnt, 50);
    DrawFormattedText(wpnt,'Here is Wally','center','center',[255 0 0],30,[],[],[],[],[-10 100 10 120]+wallyPos([1 2 1 2]));
    Screen('TextSize', wpnt, os);
    t_next = Screen('Flip',wpnt) + 5;
    
    % save data to mat file, adding info about the experiment
    dat = EThndl.collectSessionData();
    dat.expt.resolution = winRect(3:4);
    dat.expt.stim       = wallies;
    % also add all the remote data
    dat.remoteGaze = cell(0,2);
    dat.remoteCalibratedEyes = false(0,2);
    for r=1:size(receivers,1)
        if strcmp(receivers{r,1},'local')
            continue
        end
        dat.remoteCalibratedEyes(end+1,:) = receivers{r,3};
        dat.remoteGaze(end+1,:) = {receivers{r,1}, receivers{r,2}.consumeN()};
    end
    % save
    EThndl.saveData(dat, fullfile(here,'t'), true);
    if takeScreenshots
        for iScreenShot=1:length(screenShots)
            if isempty(screenShots{iScreenShot})
                continue
            end
            imwrite(screenShots{iScreenShot},fullfile(here,sprintf('ss_%d.png',iScreenShot)),'png');
        end
    end

    % wait till the time to show Wally is finished
    Screen('Flip', wpnt, t_next);
    
    % shut down
    clear receiver receivers sender from_master to_master streams info
    EThndl.deInit();
catch me
    clear demoState receiver receivers sender from_master to_master streams info EThndl
    rethrow(me)
end
clear demoState
