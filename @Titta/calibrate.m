function out = calibrate(obj,wpnt,eye,flag,previousCalibs)
    % Do participant setup and calibration
    %
    %    CALIBRATIONATTEMPT = Titta.calibrate(WPNT) displays the
    %    participant setup and calibration interface on the
    %    PsychToolbox window specified by WPNT.
    %
    %    WPNT can also be an array of two window pointers.
    %    In this case, the first window pointer is taken to refer
    %    to the participant screen, and the second to an operator
    %    screen. A minimal interface is then presented on the
    %    participant screen, while full information is shown on the
    %    operator screen, including a live view of gaze data and
    %    eye images (if available) during calibration and
    %    validation.
    %
    %    CALIBRATIONATTEMPT is a struct containing information
    %    about the calibration/validation run.
    %
    %    EYE selects 'both' (default), 'left' or 'right'. With previous
    %    calibrations, [] defaults to the selected attempt's eye.
    %    The returned calibratedEyes records the applied calibration.
    %    eyeHistory timestamps changes in system microseconds.
    %
    %    CALIBRATIONATTEMPT = Titta.calibrate(WPNT,EYE,FLAG) provides
    %    control over whether the call causes the eye tracker's
    %    calibration mode to be entered or left. The available
    %    flags are:
    %      1 - enter calibration mode when starting calibration
    %      2 - exit calibration mode when calibration finished
    %      3 - (default) both enter and exit calibration mode
    %
    %    FLAG is used for bimonocular calibrations, when
    %    Titta.calibrate() is called twice in a row, first to
    %    calibrate the first eye (use FLAG=1 to enter calibration
    %    mode here but not exit), and then a second time to
    %    calibrate the other eye (use FLAG=2 to exit calibration
    %    mode when done).
    %
    %    CALIBRATIONATTEMPT = Titta.calibrate(WPNT,EYE,FLAG,PREVIOUSCALIBS)
    %    allows to prepopulate the interface with previous
    %    calibration(s). The previously selected calibration is
    %    made active and it can then be revalidated and used, or
    %    replaced. PREVIOUSCALIBS is expected to be a
    %    CALIBRATIONATTEMPT output from a previous run of
    %    Titta.calibrate. Note that the PREVIOUSCALIBS
    %    functionality should be used together with bimonocular
    %    calibration _only_ when the calibration of the first eye
    %    is not replaced (validating it is ok, and recommended).
    %    This because prepopulating calibrations for the second eye
    %    will load this previous calibration, and thus undo any new
    %    calibration for the first eye.
    %
    %    INTERFACE
    %    During anywhere on the participant setup and calibration
    %    screens, the following key combinations are available:
    %      shift-escape - hard exit from the calibration mode. By
    %                     default (see
    %                     settings.UI.hardExitClosesPTB), this
    %                     causes en error to be thrown and script
    %                     execution to stop if that error is not
    %                     caught.
    %      shift-s      - skip calibration. If still at setup
    %                     screen for the first time, the last
    %                     calibration (perhaps of a previous
    %                     session) remains active. To clear any
    %                     calibration, first enter the calibration
    %                     screen and immediately then skip with
    %                     this key combination.
    %      shift-d      - take screenshot of the participant
    %                     display, which will be stored to the
    %                     current active directory (cd).
    %      shift-o      - when in dual-screen mode, take a
    %                     screenshot of the operator display, which
    %                     will be stored to the current active
    %                     directory (cd).
    %      shift-g      - when in dual screen mode, by default the
    %                     show gaze button on the validation result
    %                     screen only shows real-time gaze position
    %                     on the operator's screen. If the shift
    %                     key is held down while clicking the
    %                     button with the mouse, or when pressing
    %                     the functionality's hotkey (g by
    %                     default, see documentation of validation
    %                     results screen interface below),
    %                     real-time gaze will also be shown on the
    %                     participant's screen.
    %
    %    In addition to these, the three different screens that
    %    make up this procedure each have their own keys available.
    %    Some of these are hardcoded, others can be changed through
    %    Titta's settings. In the latter case, their default value
    %    is listed here, and the settings name is indicated in
    %    abbreviated form (e.g. `setup.toggEyeIm` refers to the
    %    setting `settings.UI.button.setup.toggEyeIm.accelerator`,
    %    gotten from Titta.getDefaults() or Titta.getOptions()).
    %    For the setup and validation result displays, these keys
    %    have a clickable button in the interface associated with
    %    them. Most of these buttons are visible by default, but
    %    some are not. You can change button visibility by
    %    changing, e.g.,
    %    `settings.UI.button.setup.toggEyeIm.visible`. Invisible
    %    buttons can still be activated or deactivated by means of
    %    the configured keys.
    %
    %    Setup display:
    %      spacebar  - start a calibration (setup.cal)
    %      e         - toggle eye images, if available
    %                  (setup.toggEyeIm)
    %      p         - return to validation result display,
    %                  available if there are any previous
    %                  calibrations (setup.prevcal)
    %      c         - open menu to change which eye will be
    %                  calibrated (both, left, right). The menu can
    %                  be keyboard-controlled: each of the items in
    %                  the menu are preceded by the number to press
    %                  to activate that option. Available only if
    %                  the eye tracker supports monocular
    %                  calibration (setup.changeeye)
    %
    %    Calibration and validation display:
    %      escape    - return to setup screen.
    %      r         - restart calibration sequence from the
    %                  beginning
    %      backspace - redo the current calibration/validation
    %                  point. When using the
    %                  Titta.calibration.AnimatedDisplay class
    %                  (settings.cal.drawFunction), this causes the
    %                  currently displayed point to blink.
    %      spacebar  - accept current calibration/validation point.
    %                  Whether it is needed to press spacebar to
    %                  collect data for a point depends on the
    %                  settings.cal.autoPace setting.
    %
    %    Validation result display:
    %      spacebar  - select currently displayed calibration and
    %                  exit the interface/continue experiment
    %                  (val.continue)
    %      escape    - start a new calibration (val.recal)
    %      v         - revalidate the current calibration
    %                  (val.reval)
    %      s         - return to the setup screen (val.setup)
    %      c         - bring up a menu from which other
    %                  calibrations performed in the same session
    %                  can be selected (val.selcal)
    %      g         - toggle whether online gaze position is
    %                  visualized on the screen. When in dual
    %                  screen mode, gaze will only be visualized to
    %                  the operator. Press shift-g (or hold down
    %                  shift while pressing the interface button
    %                  with the mouse) to also show the online
    %                  gaze position on the participant screen
    %                  (val.toggGaze)
    %      p         - bring up plot of gaze and pupil data
    %                  collected during validation (val.toggPlot)
    %      t         - toggle between whether gaze data collected
    %                  during validation or during calibration is
    %                  shown in the interface (val.toggCal)
    %      x         - toggle between whether gaze data and
    %                  calibrations are shown in screen space or
    %                  tracker space (these are the same unless
    %                  settings.cal.pointPosTrackerSpace is
    %                  specified) are shown in the interface
    %                  (val.toggSpace)
    %
    %    See also TITTA.CALIBRATEADVANCED, TITTA.GETOPTIONS,
    %    TITTA.GETDEFAULTS

    % this function does all setup, draws the interface, etc
    % flag is for if you want to calibrate the two eyes separately,
    % monocularly. When doing first eye, set flag to 1, when second
    % eye set flag to 2. Internally for Titta flag 1 has the
    % meaning "first calibration" and flag 2 "final calibration".
    % This is checked against with bitand, so when user didn't
    % specify we assume a single calibration will be done (which is
    % thus both first and final) and thus set flag to 3.
    if nargin<4 || isempty(flag)
        flag = 3;
    end
    if nargin<5 || isempty(previousCalibs)
        previousCalibs = [];
    end

    if nargin<3, eye = []; end
    obj.beginEyeHistory(eye,previousCalibs);

    % get info about screen
    screenState = obj.getScreenInfo(wpnt);
    restore = obj.calibrationGuard(wpnt,screenState,'cal',[]);

    % init key, mouse state
    [~,~,obj.keyState] = KbCheck();
    [~,~,obj.mouseState] = GetMouse();

    %%% 1. some preliminary setup, to make sure we are in known
    % state, and can restore state that may change
    % 1.1 For some eye trackers (Spark), tracking frequency may
    % change during calibration routine due to order in which gaze
    % stream is subscribed to and calibration mode entered. Store
    % here so we can reset it, ensuring user is not surprised. For
    % good measure, also store the tracking mode
    eyeTrackerState.frequency   = obj.frequency;
    eyeTrackerState.trackingMode= obj.trackingMode;
    if bitand(flag,1)
        obj.resetCalibrationMode();
    end
    obj.stopRecordAll();

    %%% 2. enter the setup/calibration screens
    % The below is a big loop that will run possibly multiple
    % calibration until exiting because skipped or a calibration is
    % selected by user.
    % there are two start modes:
    % 0. skip head positioning, go straight to calibration
    % 1. start with head positioning interface
    startScreen             = obj.settings.UI.startScreen;
    qHasEnteredCalMode      = false;
    qGoToValidationViewer   = false;
    if ~isempty(previousCalibs) && ~isempty(previousCalibs.selectedCal) && previousCalibs.selectedCal(1)>0
        assert(strcmp(previousCalibs.type,'standard'),'Titta.calibrate: only previous calibrations created by Titta.calibrate can be loaded, not those from Titta.calibrateAdvanced')
        % prepopulate with previous calibrations passed by user
        out                 = previousCalibs;
        % preload the one previously selected by user
        kCal                = out.selectedCal;      % index into list of calibration attempts
        if bitand(flag,1) && ~qHasEnteredCalMode
            % else, assume calibration mode has already been
            % entered. If that is not the case, its user error when
            % the loadOtherCal() below fails.
            obj.doEnterCalibrationMode();
            qHasEnteredCalMode = true;
        end
        obj.loadOtherCal(out.attempt{kCal},kCal,[],true);
        currentSelection    = kCal;                 % keeps track of calibration that is currently applied
        % NB: qNewCal should also in this case be true, as the
        % setup screen shown first is the start of a potential new
        % calibration, if users skip to previously loaded
        % calibrations, they cancel this potential new calibration
        % like normal. Also, without this, when loading a previous
        % calibration (this code branch) and then pressing
        % continue/calibrate on the setup screen, a new validation
        % is added for the loaded calibration, not a new
        % calibration started.
        if startScreen==0
            % when user wants to skip the setup screen, bring them
            % straight to the validation result screen when loading
            % a previous calibration.
            qGoToValidationViewer = true;
        end
    else
        kCal                = 0;                    % index into list of calibration attempts
        currentSelection    = nan;                  % keeps track of calibration that is currently applied
    end
    qNewCal             = true;
    out.type            = 'standard';
    out.selectedCal     = nan;
    out.wasSkipped      = false;
    while true
        if qNewCal
            if ~kCal
                kCal = 1;
            else
                kCal = length(out.attempt)+1;
            end
            out.attempt{kCal}           = Titta.detail.newCalRecord('standardAttempt');
            out.attempt{kCal}.timestamp = datestr(now,'yyyy-mm-dd HH:MM:SS.FFF');
            out.attempt{kCal}.device    = obj.settings.tracker;
        end
        if startScreen==1
            %%% 2a: show head positioning screen
            [out.attempt{kCal}.setupStatus,qCalReset] = obj.showHeadPositioning(wpnt,out);
            if qCalReset
                currentSelection = nan;
            end
            switch out.attempt{kCal}.setupStatus
                case 1
                    % all good, continue
                case 2
                    % skip setup
                    out.wasSkipped = true;
                    out.selectedCal = currentSelection; % though skipped, we may have a previous succesful calibration applied at this stage already, log that
                    break;
                case -4
                    % go to validation viewer screen
                    qGoToValidationViewer = true;
                case -5
                    % full stop
                    obj.buffer.leaveCalibrationMode();
                    if obj.settings.UI.hardExitClosesPTB
                        sca
                        ListenChar(0); Priority(0);
                    end
                    error('Titta: run ended from calibration routine')
                otherwise
                    error('Titta: status %d not implemented',out.attempt{kCal}.setupStatus);
            end
        end

        %%% 2b: calibrate and validate
        if ~qGoToValidationViewer
            % enter calibration mode if we should and if we haven't
            % yet. Only do this now, so previous calibration
            % survives a "skip calibration" during the setup screen
            if bitand(flag,1) && ~qHasEnteredCalMode
                obj.doEnterCalibrationMode();
                qHasEnteredCalMode = true;
            end
            out.attempt{kCal} = obj.doCalAndVal(wpnt,kCal,out.attempt{kCal});
            % A successful calibration is active on the tracker from here
            % on, also when the operator leaves during its validation.
            if Titta.detail.hasValue(out.attempt{kCal},'cal') && out.attempt{kCal}.cal.status==1
                currentSelection = kCal;
            end
            % check returned action state
            switch out.attempt{kCal}.status
                case 1
                    % all good, continue
                case 2
                    % skip setup
                    out.wasSkipped  = true;
                    out.selectedCal = currentSelection; % though skipped, we may have a previous succesful calibration applied at this stage already, log that
                    break;
                case -1
                    % restart calibration
                    startScreen = 0;
                    qNewCal     = ~(Titta.detail.hasValue(out.attempt{kCal},'cal') && out.attempt{kCal}.cal.status==1);   % new calibration unless we have a successful calibration already, then we're restarting a validation
                    continue;
                case -3
                    % go to setup
                    startScreen = 1;
                    qNewCal     = true;
                    continue;
                case -5
                    % full stop
                    obj.buffer.leaveCalibrationMode();
                    if obj.settings.UI.hardExitClosesPTB
                        sca
                        ListenChar(0); Priority(0);
                    end
                    error('Titta: run ended from calibration routine')
                otherwise
                    error('Titta: status %d not implemented',out.attempt{kCal}.status);
            end

            % store information about last calibration as message
            if out.attempt{kCal}.val{end}.status==1
                message = obj.getValidationQualityMessage(out.attempt{kCal},kCal);
                obj.sendMessage(message);
            end
        end

        %%% 2c: show calibration results
        % show validation result and ask to continue
        qGoToValidationViewer = false;
        [out.attempt,kCal,qCalLost] = obj.showCalValResult(wpnt,out.attempt,currentSelection);
        currentSelection = kCal;
        if qCalLost
            currentSelection = nan;
        end
        switch out.attempt{kCal}.valReviewStatus
            case 1
                % all good, we're done
                out.selectedCal = kCal;
                break;
            case 2
                % skip setup
                out.wasSkipped = true;
                out.selectedCal = kCal; % even though skipped, if done so at this stage, we still have a calibration applied, so log that
                break;
            case {-1,-2}
                % -1: redo calibration+validation
                % -2: redo validation only, so add a validation to
                %     the current calibration
                startScreen = 0;
                % indicate if redo cal or redo val
                qNewCal     = out.attempt{kCal}.valReviewStatus==-1;    % true if redo calibration, false if only redo validation
                continue;
            case -3
                % go to setup
                startScreen = 1;
                qNewCal     = true;
                continue;
            case -5
                % full stop
                obj.buffer.leaveCalibrationMode();
                if obj.settings.UI.hardExitClosesPTB
                    sca
                    ListenChar(0); Priority(0);
                end
                error('Titta: run ended from calibration routine')
            otherwise
                error('Titta: status %d not implemented',out.attempt{kCal}.valReviewStatus);
        end
    end

    % if we want to exit calibration mode because:
    % 1. user requests it (flag bit 2 is set)
    % 2. user didn't request it, but we entered calibration mode
    %    and operator skipped calibration,
    % then issue a leave here now and wait for it to complete
    if obj.buffer.isInCalibrationMode() && (bitand(flag,2) || (out.wasSkipped && qHasEnteredCalMode))
        obj.doLeaveCalibrationMode();
    end

    % clean up and reset PTB state and eye tracker state
    if obj.frequency~=eyeTrackerState.frequency
        obj.frequency = eyeTrackerState.frequency;
    end
    if ~strcmp(obj.trackingMode,eyeTrackerState.trackingMode)
        obj.trackingMode = eyeTrackerState.trackingMode;
    end

    % log whole process in calibrateHistory and log to messages
    % which calibration was selected
    out = obj.logCalib(out);
    obj.calibrationComplete = true;
end
