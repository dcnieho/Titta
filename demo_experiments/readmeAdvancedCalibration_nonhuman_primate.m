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
% This example uses the advanced calibration interface
% (Titta.calibrateAdvanced). When using this interface, please also cite
% the following paper:
%
% Niehorster, D.C., Whitham, W., Lake, B.R., Schapiro, S.J., Andolina, I.M.
% & Yorzinski, J.L. (2024). Enhancing eye tracking for nonhuman primates
% and other subjects unable to follow instructions: Adaptive calibration
% and validation of Tobii eye trackers with the Titta toolbox. Behavior
% Research Methods. doi: https://doi.org/10.3758/s13428-024-02540-y
%
% A video demoing the logic implemented in this class is available here:
% https://www.youtube.com/watch?v=THui9tIrM2s

% This version of readme.m demonstrates operation with separate
% presentation and operator screens. It furthermore demonstrates a
% procedure that is implemented using Titta's advanced calibration mode and
% designed for working with nonhuman primates (subjects unable to follow
% instructions). This version uses a controller for automatic positioning
% and calibration training, and uses video stimuli as calibration targets.
% Finally, different from the other example scripts, continuing to the
% stimuli is gaze contingent, a stimulus is shown after the fixation point
% is gaze at long enough, and gaze-contingent rewards are provided during
% data collection.
%
% NB: some care is taken to not update operator screen during timing
% critical bits of main script
% NB: this code assumes main and secondary screen have the same resolution.
% Titta's setup displays work fine if this is not the case, but the
% real-time gaze display during the mock experiment is not built for that.
% So if your two monitors have different resolutions, either adjust the
% code, or look into solutions e.g. with PsychImaging()'s 'UsePanelFitter'.

clear all
sca

DEBUGlevel              = 0;
fixClrs                 = [0 255];
bgClr                   = 127;
eyeColors               = {[255 127 0],[0 95 191]}; % for live data view on operator screen
videoFolder             = fullfile(PsychtoolboxRoot,'PsychDemos/MovieDemos/');
videoExt                = 'mov';
numCalPoints            = 2;        % 2, 3 or 5
forceRewardButton       = 'j';
scrParticipant          = 1;
scrOperator             = 2;
useWindowedOperatorScreen = false;  % if true, a windowed operator display smaller than the whole screen is made
% task parameters
imageTime               = 4;
% gaze contingent fixation point setup
fixMargin               = 100;    % square area around fixation point with sides 2x margin (pixels)
fixMinDur               = 0.35;   % s
fixRectColor            = [255 0 0];    % to draw on operator display
% live view parameters
dataWindowDur           = .5;   % s

% You can run addTittaToPath once to "install" it, or you can simply add a
% call to it in your script so each time you want to use Titta, it is
% ensured it is on path
home = cd;
cd ..;
addTittaToPath;
cd(home);

try
    demoState = Titta.ui.displayGuard();
    eyeColors = cellfun(@Titta.utils.color2RGBA,eyeColors,'uni',false);
    
    % get setup struct (can edit that of course):
    settings = Titta.getDefaults('Tobii Pro Spectrum');
    % request some debug output to command window, can skip for normal use
    settings.debugMode      = true;
    % customize colors of setup and calibration interface (yes, colors of
    % everything can be set, so there is a lot here).
    % operator screen
    settings.UI.advcal.bgColor              = bgClr;
    settings.UI.advcal.fixBackColor         = fixClrs(1);
    settings.UI.advcal.fixFrontColor        = fixClrs(2);
    settings.UI.advcal.fixPoint.text.color  = fixClrs(1);
    settings.UI.advcal.avg.text.color       = fixClrs(1);
    settings.UI.advcal.instruct.color       = fixClrs(1);
    settings.UI.advcal.gazeHistoryDuration  = dataWindowDur;
    % setup what is shown on operator display
    settings.UI.advcal.fixPoint.text.size   = 24;
    settings.UI.advcal.showHead             = true;     % show head display when interface opens
    settings.UI.advcal.headScale            = .30;
    settings.UI.advcal.headPos              = [.5 .15];
    settings.UI.advcal.instruct.size        = 54;
    settings.UI.advcal.instruct.strFun      = @(x,y,z,rx,ry,rz) sprintf('X: %.1f cm, Y: %.1f cm\nDistance: %.1f cm',x,y,z);
    % calibration display
    settings.advcal.cal.pointPos = [settings.advcal.cal.pointPos; .65, .35; .35, .65];
    settings.advcal.val.pointPos = [.2 1/3; .4 1/3; .6 1/3; .8 1/3; .2 2/3; .4 2/3; .6 2/3; .8 2/3];
    % calibration display: custom calibration drawer
    calViz                      = Titta.calibration.VideoDisplay();
    settings.advcal.drawFunction= @calViz.doDraw;
    calViz.bgColor              = bgClr;
    calViz.doMask               = true;     % set to true to draw calibration/validation video stimuli with a circular mask
    % calibration logic: custom controller
    rewardProvider = DemoRewardProvider();
    rewardProvider.dutyCycle = 170; % ms
    calController = Titta.calibration.NonHumanPrimateController([],calViz,[],rewardProvider);
    % hook up our controller with the state notifications provided by
    % Titta.calibrateAdvanced (request extended notification) so that the
    % calibration controller can keep track of whats going on and issue
    % appropriate commands.
    settings.advcal.cal.pointNotifyFunction = @calController.receiveUpdate;
    settings.advcal.val.pointNotifyFunction = @calController.receiveUpdate;
    settings.advcal.cal.useExtendedNotify = true;
    settings.advcal.val.useExtendedNotify = true;
    % show the button to start the controller.
    settings.UI.button.advcal.toggAuto.visible = true;
    if numCalPoints==2
        calPoints = [6 7];
    elseif numCalPoints==3
        calPoints = [3 6 7];
    elseif numCalPoints==5
        calPoints = [3 1 2 4 5];
    end
    calController.setCalPoints(calPoints,settings.advcal.cal.pointPos(calPoints,:));
    if ismember(numCalPoints,[3 5])
        % issue a calibration computation command after collecting the
        % first point (in the screen center!) before continuing to collect
        % calibration data for the other points?
        calController.calAfterFirstCollected = true;
    end
    calController.setValPoints([1:size(settings.advcal.val.pointPos,1)],settings.advcal.val.pointPos); %#ok<NBRAK2> 
    calController.forceRewardButton  = forceRewardButton;
    calController.skipTrainingButton = 'x';
    if DEBUGlevel>0
        calController.logTypes = 1+2*(DEBUGlevel==2)+4; % always log actions calController is taking and reward state changes. Additionally log info about received commands when DEBUGlevel==2
    end
    calController.logReceiver = 1;

    
    % init
    EThndl          = Titta(settings);
    % EThndl          = EThndl.setDummyMode();    % just for internal testing, enabling dummy mode for this readme makes little sense as a demo
    EThndl.init();
    calController.EThndl = EThndl;
    nLiveDataPoint  = ceil(dataWindowDur*EThndl.frequency);
    
    if DEBUGlevel>1
        % make screen partially transparent on OSX and windows vista or
        % higher, so we can debug.
        PsychDebugWindowConfiguration;
    end
    if DEBUGlevel
        % Be pretty verbose about information and hints to optimize your code and system.
        Screen('Preference', 'Verbosity', 4);
    else
        % Only output critical errors and warnings.
        Screen('Preference', 'Verbosity', 2);
    end
    PsychDefaultSetup(2);
    Screen('Preference', 'SyncTestSettings', 0.002);    % the systems are a little noisy, give the test a little more leeway
    Priority(1);
    [wpntP,winRectP] = PsychImaging('OpenWindow', scrParticipant, bgClr/255, [], [], [], [], 4);
    if useWindowedOperatorScreen
        wrect  = Screen('GlobalRect', scrOperator);
        [w, h] = Screen('WindowSize', scrOperator);
        wrect  = CenterRect([w*.1 h*.1 w*.9 h*.9],wrect);
        [wpntO,winRectO] = PsychImaging('OpenWindow', scrOperator, bgClr/255, wrect, [], [], [], 4, [], kPsychGUIWindow);
    else
        [wpntO,winRectO] = PsychImaging('OpenWindow', scrOperator, bgClr/255, [], [], [], [], 4);
    end
    hz = Titta.ui.screenRefreshRate(wpntP);
    Screen('BlendFunction', wpntP, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    Screen('BlendFunction', wpntO, GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA);
    Screen('Preference', 'TextAlphaBlending', 1);
    Screen('Preference', 'TextAntiAliasing', 2);
    % This preference setting selects the high quality text renderer on
    % each operating system: It is not really needed, as the high quality
    % renderer is the default on all operating systems, so this is more of
    % a "better safe than sorry" setting.
    Screen('Preference', 'TextRenderer', 1);
    KbName('UnifyKeyNames');    % for correct operation of the setup/calibration interface, calling this is required (NB: also done by PsychDefaultSetup(2) above)

    calController.scrRes = winRectP(3:4);

    vids = dir(fullfile(videoFolder,['*.' videoExt]));
    vids = arrayfun(@(x) fullfile(x.folder,x.name), vids, 'uni', false);
    vp = Titta.ui.VideoPlayer(wpntP,vids);
    calViz.setVideoPlayer(vp);

    
    % do calibration
    try
        ListenChar(-1);
    catch ME
        % old PTBs don't have mode -1, use 2 instead which also supresses
        % keypresses from leaking through to matlab
        ListenChar(2);
    end
    tobii.calVal{1} = EThndl.calibrateAdvanced([wpntP wpntO],[],[],calController);
    ListenChar(0);
    
    % prep stimuli - preload these before the trials to
    % ensure good timing
    stims = Titta.ui.loadStimuliFromFolder(fullfile(home,'assets'),{'im1.jpeg','im2.jpeg','im3.jpeg'},wpntP,winRectP(3:4));
    % where to show them on the operator screen
    for s=1:length(stims)
        stims(s).scrRectO = stims(s).scrRect.*winRectO([3 4 3 4])./winRectP([3 4 3 4]);
    end
    % prep gaze areas for gaze-contingent stimulus showing and for reward
    % when looking at the stimulus
    fixRect = bsxfun(@plus,[-fixMargin fixMargin fixMargin -fixMargin -fixMargin; -fixMargin -fixMargin fixMargin fixMargin -fixMargin],[winRectP(3); winRectP(4)]/2);
    for r=1:length(stims)
        stims(r).scrPoly = [stims(r).scrRect([1 3 3 1 1]); stims(r).scrRect([2 2 4 4 2])];
    end
    
    % later:
    EThndl.buffer.start('gaze');
    EThndl.waitFor('gaze');   % wait for eye tracker to start and gaze to be picked up
     
    % send message into ET data file
    EThndl.sendMessage('test');
    
    % First draw a fixation point
    Screen('gluDisk',wpntP,fixClrs(1),winRectP(3)/2,winRectP(4)/2,round(winRectP(3)/100));
    startT = Screen('Flip',wpntP);
    % log when fixation dot appeared in eye-tracker time. NB:
    % system_timestamp of the Tobii data uses the same clock as
    % PsychToolbox, so startT as returned by Screen('Flip') can be used
    % directly to segment eye tracking data
    tobiiStartT = EThndl.sendMessage('FIX ON',startT);
    dwell = [];
    
    % now update also operator screen, once timing critical bit is done
    % if we still have enough time till next flipT, update operator display
    rewarding = false;
    while true
        Screen('gluDisk',wpntO,fixClrs(1),winRectO(3)/2,winRectO(4)/2,round(winRectO(3)/100));
        Screen('FrameRect',wpntO,fixRectColor,[fixRect(:,1) fixRect(:,3)],4);
        Titta.ui.drawLiveData(wpntO,EThndl.buffer.peekN('gaze',nLiveDataPoint),dataWindowDur,eyeColors{:},4,winRectO(3:4));
        rewardTxt = 'off';
        if rewarding
            rewardTxt = 'on';
        end
        Screen('DrawText',wpntO,sprintf('reward: %s',rewardTxt),10,10,0);
        Screen('Flip',wpntO);
        
        % check if fixation point fixated
        [dur,currentlyInArea,dwell] = Titta.utils.getGazeDurationInArea(EThndl,tobiiStartT,[],winRectP(3:4),fixRect,true,dwell);
        if currentlyInArea && dur>fixMinDur
            break;
        end

        % provide reward
        rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton);
    end
    rewardProvider.stop();
    rewarding = false;
        
    
    % show on screen and log when it was shown in eye-tracker time.
    % NB: by setting a deadline for the flip, we ensure that the previous
    % screen (fixation point) stays visible for the indicated amount of
    % time. See PsychToolbox demos for further elaboration on this way of
    % timing your script.
    Screen('DrawTexture',wpntP,stims(1).tex,[],stims(1).scrRect);
    imgT = Screen('Flip',wpntP);
    tobiiStartT = EThndl.sendMessage(sprintf('STIM ON: %s [%.0f %.0f %.0f %.0f]',stims(1).fInfo.name,stims(1).scrRect),imgT);
    dwell = [];
    nextFlipT = imgT+imageTime-1/hz/2;
    
    % now update also operator screen, once timing critical bit is done
    % if we still have enough time till next flipT, update operator display
    while nextFlipT-GetSecs()>2/hz   % arbitrarily decide two frames is enough headway
        Screen('DrawTexture',wpntO,stims(1).tex,[],stims(1).scrRectO);
        Screen('FrameRect',wpntO,fixRectColor,stims(1).scrRectO,4);
        Titta.ui.drawLiveData(wpntO,EThndl.buffer.peekN('gaze',nLiveDataPoint),dataWindowDur,eyeColors{:},4,winRectO(3:4));
        rewardTxt = 'off';
        if rewarding
            rewardTxt = 'on';
        end
        Screen('DrawText',wpntO,sprintf('reward: %s',rewardTxt),10,10,0);
        Screen('Flip',wpntO);

        % provide reward
        [~,currentlyInArea,dwell] = Titta.utils.getGazeDurationInArea(EThndl,tobiiStartT,[],winRectP(3:4),stims(1).scrPoly,true,dwell);
        rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton);
    end
    
    % record x seconds of data, then clear screen. Indicate stimulus
    % removed, clean up
    endT = Screen('Flip',wpntP,nextFlipT);
    rewardProvider.stop();
    rewarding = false;
    EThndl.sendMessage(sprintf('STIM OFF: %s',stims(1).fInfo.name),endT);
    Screen('Close',stims(1).tex);
    
    % repeat the above for the other images. lets also record some eye
    % images, if supported on connected eye tracker
    if EThndl.buffer.hasStream('eyeImage')
       EThndl.buffer.start('eyeImage');
    end
    for s=2:length(stims)
        nextFlipT = endT+1; % less precise, about 1s give or take a frame, is fine
        
        % now update also operator screen, once timing critical bit is done
        % if we still have enough time till next flipT, update operator display
        while nextFlipT-GetSecs()>2/hz   % arbitrarily decide two frames is enough headway
            Titta.ui.drawLiveData(wpntO,EThndl.buffer.peekN('gaze',nLiveDataPoint),dataWindowDur,eyeColors{:},4,winRectO(3:4));
            Screen('Flip',wpntO);
        end
        
        % 1. fixation point
        Screen('gluDisk',wpntP,fixClrs(1),winRectP(3)/2,winRectP(4)/2,round(winRectP(3)/100));
        startT      = Screen('Flip',wpntP,nextFlipT);
        tobiiStartT = EThndl.sendMessage('FIX ON',startT);
        dwell = [];
        while true
            Screen('gluDisk',wpntO,fixClrs(1),winRectO(3)/2,winRectO(4)/2,round(winRectO(3)/100));
            Screen('FrameRect',wpntO,fixRectColor,[fixRect(:,1) fixRect(:,3)],4);
            Titta.ui.drawLiveData(wpntO,EThndl.buffer.peekN('gaze',nLiveDataPoint),dataWindowDur,eyeColors{:},4,winRectO(3:4));
            rewardTxt = 'off';
            if rewarding
                rewardTxt = 'on';
            end
            Screen('DrawText',wpntO,sprintf('reward: %s',rewardTxt),10,10,0);
            Screen('Flip',wpntO);
            
            % check if fixation point fixated
            [dur,currentlyInArea,dwell] = Titta.utils.getGazeDurationInArea(EThndl,tobiiStartT,[],winRectP(3:4),fixRect,true,dwell);
            if currentlyInArea && dur>fixMinDur
                break;
            end
    
            % provide reward
            rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton);
        end
        rewardProvider.stop();
        rewarding = false;
        % 2. image
        Screen('DrawTexture',wpntP,stims(s).tex,[],stims(s).scrRect);
        imgT = Screen('Flip',wpntP);
        tobiiStartT = EThndl.sendMessage(sprintf('STIM ON: %s [%.0f %.0f %.0f %.0f]',stims(s).fInfo.name,stims(s).scrRect),imgT);
        dwell = [];
        nextFlipT = imgT+imageTime-1/hz/2;
        while nextFlipT-GetSecs()>2/hz   % arbitrarily decide two frames is enough headway
            Screen('DrawTexture',wpntO,stims(s).tex,[],stims(s).scrRectO);
            Screen('FrameRect',wpntO,fixRectColor,stims(s).scrRectO,4);
            Titta.ui.drawLiveData(wpntO,EThndl.buffer.peekN('gaze',nLiveDataPoint),dataWindowDur,eyeColors{:},4,winRectO(3:4));
            rewardTxt = 'off';
            if rewarding
                rewardTxt = 'on';
            end
            Screen('DrawText',wpntO,sprintf('reward: %s',rewardTxt),10,10,0);
            Screen('Flip',wpntO);
    
            % provide reward
            [~,currentlyInArea,dwell] = Titta.utils.getGazeDurationInArea(EThndl,tobiiStartT,[],winRectP(3:4),stims(s).scrPoly,true,dwell);
            rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton);
        end
        
        % 3. end recording after x seconds of data again, clear screen.
        endT = Screen('Flip',wpntP,nextFlipT);
        rewardProvider.stop();
        rewarding = false;
        EThndl.sendMessage(sprintf('STIM OFF: %s',stims(s).fInfo.name),endT);
        Screen('Close',stims(s).tex);
    end
    Screen('Flip',wpntO);
    
    % stop recording
    if EThndl.buffer.hasStream('eyeImage')
        EThndl.buffer.stop('eyeImage');
    end
    EThndl.buffer.stop('gaze');
    
    % save data to mat file, adding info about the experiment
    dat = EThndl.collectSessionData();
    dat.expt.resolution = winRectP(3:4);
    dat.expt.stim       = stims;
    EThndl.saveData(dat, fullfile(cd,'t'), true);
    % To also save a portable HDF5 recording:
    % EThndl.saveDataToHDF5(dat, fullfile(cd,'t'), true);
    % All gaze data columns and messages can be dumped to tsv files using:
    % EThndl.saveGazeDataToTSV(dat, fullfile(cd,'t'), true);
    
    % shut down
    EThndl.deInit();
catch me
    if exist('rewardProvider','var'), rewardProvider.stop(); end
    clear demoState
    if exist('EThndl','var'), EThndl.deInit(); end
    rethrow(me)
end
clear demoState

function rewarding = provideRewardHelper(rewardProvider,currentlyInArea,forceRewardButton)
rewarding = false;
if isempty(rewardProvider), return; end
if ~isempty(forceRewardButton)
    [~,~,keys] = KbCheck();
    rewarding = any(KbMapKey(forceRewardButton,keys));
end
rewarding = currentlyInArea || rewarding;
if rewarding
    rewardProvider.start();
else
    rewardProvider.stop();
end
rewardProvider.tick();
end
