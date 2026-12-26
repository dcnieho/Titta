% this demo code is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% This script shows the integration with Tobii Pro Lab using the
% TalkToProLab class included with Titta.
% To run this demo,
% 1) Open an External Presenter project in Tobii Pro Lab, make sure its
%    name matches the TobiiProLabProject variable below.
% 2) Navigate to the 'record'-tab in Pro Lab
% 3) Make sure that the correct eye tracker is selected on the record tab.
% 4) Make sure that the External presenter button is red and says 'not
%    connected'
% 5) Run this script
%
% N.B. If you run Pro Lab on a different computer than the computer running
% this script, provide the IP address of the computer running Pro Lab as a
% second input argument to the TalkToProLab() constructor call below.
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8

clear all
sca

DEBUGlevel              = 0;
fixClrs                 = [0 255];
bgClr                   = 127;
useAnimatedCalibration  = true;
doBimonocularCalibration= false;
scr                     = max(Screen('Screens'));
% task parameters
fixTime                 = .5;
imageTime               = 4;

TobiiProLabProject      = 'EPTest'; % to use external presenter functionality, provide the name of the external presenter project here
TobiiProLabParticipant  = 'tester';
TobiiProLabRecordingName= 'recording1';

% You can run addTittaToPath once to "install" it, or you can simply add a
% call to it in your script so each time you want to use Titta, it is
% ensured it is on path
home = cd;
cd ..;
addTittaToPath;
cd(home);

try
    demoState = Titta.ui.displayGuard();
    % get setup struct (can edit that of course):
    settings = Titta.getDefaults('Tobii Pro Spectrum');
    % request some debug output to command window, can skip for normal use
    settings.debugMode      = true;
    % customize colors of setup and calibration interface (yes, colors of
    % everything can be set, so there is a lot here).
    % 1. setup screen
    settings.UI.setup.bgColor       = bgClr;
    settings.UI.setup.instruct.color= fixClrs(1);
    settings.UI.setup.fixBackColor  = fixClrs(1);
    settings.UI.setup.fixFrontColor = fixClrs(2);
    % 2. calibration display
    if useAnimatedCalibration
        % custom calibration drawer
        calViz                      = Titta.calibration.AnimatedDisplay();
        settings.cal.drawFunction   = @calViz.doDraw;
        calViz.bgColor              = bgClr;
        calViz.fixBackColor         = fixClrs(1);
        calViz.fixFrontColor        = fixClrs(2);
    else
        % set color of built-in fixation points
        settings.cal.bgColor        = bgClr;
        settings.cal.fixBackColor   = fixClrs(1);
        settings.cal.fixFrontColor  = fixClrs(2);
    end
    % 3. validation result screen
    settings.UI.val.bgColor                 = bgClr;
    settings.UI.val.avg.text.color          = fixClrs(1);
    settings.UI.val.fixBackColor            = fixClrs(1);
    settings.UI.val.fixFrontColor           = fixClrs(2);
    settings.UI.val.onlineGaze.fixBackColor = fixClrs(1);
    settings.UI.val.onlineGaze.fixFrontColor= fixClrs(2);
    
    % init
    EThndl          = Titta(settings);
    % EThndl          = EThndl.setDummyMode();    % just for internal testing, enabling dummy mode for this readme makes little sense as a demo
    EThndl.init();
    
    % get class for integration with Tobii Pro Lab
    if isempty(TobiiProLabProject)
        TalkToProLabInstance = TalkToProLab.DummyMode();
    else
        TalkToProLabInstance = TalkToProLab(TobiiProLabProject,[],EThndl.buffer);
    end
    % create participant (setting second parameter to true means that no
    % error is thrown if a participant by that name already exists, instead
    % a new recording is added to that participant.
    TalkToProLabInstance.createParticipant(TobiiProLabParticipant,true);
    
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
    KbName('UnifyKeyNames');    % for correct operation of the setup/calibration interface, calling this is required
    
    % do calibration
    try
        ListenChar(-1);
    catch ME
        % old PTBs don't have mode -1, use 2 instead which also supresses
        % keypresses from leaking through to matlab
        ListenChar(2);
    end
    if doBimonocularCalibration
        % do sequential monocular calibrations for the two eyes
        settings                = EThndl.getOptions();
        settings.UI.button.setup.cal.string = 'calibrate left eye (<i>spacebar<i>)';
        str = settings.UI.button.val.continue.string;
        settings.UI.button.val.continue.string = 'calibrate other eye (<i>spacebar<i>)';
        EThndl.setOptions(settings);
        tobii.calVal{1}         = EThndl.calibrate(wpnt,'left',1);
        if ~isempty(tobii.calVal{1}) && ~tobii.calVal{1}.wasSkipped
            settings.UI.button.setup.cal.string = 'calibrate right eye (<i>spacebar<i>)';
            settings.UI.button.val.continue.string = str;
            EThndl.setOptions(settings);
            tobii.calVal{2}         = EThndl.calibrate(wpnt,'right',2);
        end
    else
        % do binocular calibration
        tobii.calVal{1}         = EThndl.calibrate(wpnt);
    end
    ListenChar(0);
    
    % prep stimuli - preload these before the trials to
    % ensure good timing
    stims = Titta.ui.loadStimuliFromFolder(fullfile(home,'assets'),{'im1.jpeg','im2.jpeg','im3.jpeg'},wpnt,winRect(3:4));
    
    % later:
    EThndl.buffer.start('gaze');
    % also start Pro Lab recording
    fprintf('Current Pro Lab state: %s\n',TalkToProLabInstance.getExternalPresenterState()); % just to show this function in the API as well, startRecording() by default checks state first
    TalkToProLabInstance.startRecording(TobiiProLabRecordingName,RectWidth(winRect),RectHeight(winRect));
    % send info about validation quality to Pro Lab
    % if you have information about your participant, its a good idea to
    % send it here too using similar calls
    for c=1:length(tobii.calVal)
        cal = tobii.calVal{c};
        if isempty(cal) || cal.wasSkipped || isempty(cal.selectedCal) || ~isfinite(cal.selectedCal(1)), continue; end
        selected = cal.attempt{cal.selectedCal(1)};
        if isfield(selected,'valReviewStatus') && selected.valReviewStatus==1
            TalkToProLabInstance.sendCustomEvent([],'validationResult',EThndl.getValidationQualityMessage(tobii.calVal{c}));
        end
    end
    EThndl.waitFor('gaze');   % wait for eye tracker to start and gaze to be picked up
    
    % send message into ET data file
    EThndl.sendMessage('test');
    
    % First draw a fixation point
    Screen('gluDisk',wpnt,fixClrs(1),winRect(3)/2,winRect(4)/2,round(winRect(3)/100));
    startT = Screen('Flip',wpnt);
    % log when fixation dot appeared in eye-tracker time. NB:
    % system_timestamp of the Tobii data uses the same clock as
    % PsychToolbox, so startT as returned by Screen('Flip') can be used
    % directly to segment eye tracking data
    EThndl.sendMessage('FIX ON',startT);
    % take screenshot to be uploaded to pro lab if this image doesn't exist
    % yet
    fixMediaID = TalkToProLabInstance.findMedia('fixationPoint');
    if isempty(fixMediaID)
        screenShotFixPoint = Screen('GetImage', wpnt);
    end
    
    % show on screen and log when it was shown in eye-tracker time.
    % NB: by setting a deadline for the flip, we ensure that the previous
    % screen (fixation point) stays visible for the indicated amount of
    % time. See PsychToolbox demos for further elaboration on this way of
    % timing your script.
    Screen('DrawTexture',wpnt,stims(1).tex,[],stims(1).scrRect);
    imgT = Screen('Flip',wpnt,startT+fixTime-1/hz/2);                   % bit of slack to make sure requested presentation time can be achieved
    EThndl.sendMessage(sprintf('STIM ON: %s [%.0f %.0f %.0f %.0f]',stims(1).fInfo.name,stims(1).scrRect),imgT);
    
    % record x seconds of data, then clear screen. Indicate stimulus
    % removed, clean up
    endT = Screen('Flip',wpnt,imgT+imageTime-1/hz/2);
    EThndl.sendMessage(sprintf('STIM OFF: %s',stims(1).fInfo.name),endT);
    Screen('Close',stims(1).tex);
    
    % upload screens for this trial to Pro Lab
    if isempty(fixMediaID)
        fixMediaID = TalkToProLabInstance.uploadMedia(screenShotFixPoint,'fixationPoint');
        % add AOI around fixation point location
        fixRect = CenterRectOnPoint([0 0 1 1]*round(winRect(3)/100*4),winRect(3)/2,winRect(4)/2);   % make AOI twice the size of the fixation point (and *2 again because radius->diameter, *2 to double size, so *4 in total)
        vertices= fixRect([1 3 3 1; 2 2 4 4]);
        TalkToProLabInstance.attachAOIToImage('fixationPoint','fixationPoint',[255 0 0],vertices,TalkToProLabInstance.makeAOITag('fixPoint','points'));
    end
    stimMediaID = TalkToProLabInstance.findMedia(stims(1).fInfo.fname);
    if isempty(stimMediaID)
        stimFName = fullfile(stims(1).fInfo.folder,stims(1).fInfo.name);
        stimMediaID = TalkToProLabInstance.uploadMedia(stimFName,stims(1).fInfo.fname);
    end
    % Send the original flip times between trials. Pro Lab requests wait
    % for a response and may also trigger clock synchronization.
    TalkToProLabInstance.sendStimulusEvent(fixMediaID,[],startT);
    TalkToProLabInstance.sendStimulusEvent(stimMediaID,stims(1).scrRect,imgT,endT,bgClr);
    
    % repeat the above for the other images. lets also record some eye
    % images, if supported on connected eye tracker
    if EThndl.buffer.hasStream('eyeImage')
        EThndl.buffer.start('eyeImage');
    end
    for s=2:length(stims)
        % slightly less precise ISI is fine..., about 1s give or take a frame
        % or continue immediately if the above upload actions took longer than
        % a second.
        WaitSecs(1-(GetSecs-endT(s-1)));
        
        % 1. fixation point
        Screen('gluDisk',wpnt,fixClrs(1),winRect(3)/2,winRect(4)/2,round(winRect(3)/100));
        startT(s) = Screen('Flip',wpnt);
        EThndl.sendMessage('FIX ON',startT(s));
        % 2. image
        Screen('DrawTexture',wpnt,stims(s).tex,[],stims(s).scrRect);
        imgT(s) = Screen('Flip',wpnt,startT(s)+fixTime-1/hz/2);                   % bit of slack to make sure requested presentation time can be achieved
        EThndl.sendMessage(sprintf('STIM ON: %s [%.0f %.0f %.0f %.0f]',stims(s).fInfo.name,stims(s).scrRect),imgT(s));
        
        % 4. end recording after x seconds of data again, clear screen.
        endT(s) = Screen('Flip',wpnt,imgT(s)+imageTime-1/hz/2);
        EThndl.sendMessage(sprintf('STIM OFF: %s',stims(s).fInfo.name),endT(s));
        Screen('Close',stims(s).tex);
    end
    
    % stop recording
    if EThndl.buffer.hasStream('eyeImage')
        EThndl.buffer.stop('eyeImage');
    end
    EThndl.buffer.stop('gaze');
    % save data to mat file, adding info about the experiment
    dat = EThndl.collectSessionData();
    dat.expt.resolution = winRect(3:4);
    dat.expt.stim       = stims;
    if TalkToProLabInstance.isTwoComputerSetup
        dat.ttpl.syncHistory = TalkToProLabInstance.getSyncHistory();
    end
    EThndl.saveData(dat, fullfile(cd,'t'), true);
    % To also save a portable HDF5 recording:
    % EThndl.saveDataToHDF5(dat, fullfile(cd,'t'), true);
    % All gaze data columns and messages can be dumped to tsv files using:
    % EThndl.saveGazeDataToTSV(dat, fullfile(cd,'t'), true);
    
    TalkToProLabInstance.stopRecording();

    % upload media and send stimulus events for the other trials
    % NB: fixation point we have already uploaded, so no need to do it again
    for s=2:length(stims)
        stimMediaID = TalkToProLabInstance.findMedia(stims(s).fInfo.fname);
        if isempty(stimMediaID)
            stimFName = fullfile(stims(s).fInfo.folder,stims(s).fInfo.name);
            stimMediaID = TalkToProLabInstance.uploadMedia(stimFName,stims(s).fInfo.fname);
        end
        % send events
        TalkToProLabInstance.sendStimulusEvent(fixMediaID,[],startT(s));
        TalkToProLabInstance.sendStimulusEvent(stimMediaID,stims(s).scrRect,imgT(s),endT(s),bgClr);
    end

    % finalize recording in Pro Lab (NB: must go into lab and confirm)
    TalkToProLabInstance.finalizeRecording();
    
    % shut down
    EThndl.deInit();
    TalkToProLabInstance.disconnect();
catch me
    clear demoState
    if exist('EThndl','var'), EThndl.deInit(); end
    if exist('TalkToProLabInstance','var')
        % stop the recording if one is ongoing. It can then still be
        % finalized or discarded in Pro Lab
        try
            if ~isempty(TalkToProLabInstance.recordingID)
                TalkToProLabInstance.stopRecording();
            end
        catch stopError
            warning('Titta:ProLab','Could not stop the Pro Lab recording: %s',stopError.message)
        end
        TalkToProLabInstance.disconnect();
    end
    rethrow(me)
end
clear demoState
