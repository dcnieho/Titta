function out = calibrateAdvanced(obj,wpnt,eye,previousCalibs,controller)
    % Do participant setup and calibration for non-compliant subjects
    %
    %    CALIBRATION = Titta.calibrateAdvanced(WPNT) displays the
    %    participant and operator screens of the participant setup
    %    and calibration interface on the PsychToolbox windows
    %    specified by WPNT, an array of two window pointers. The
    %    first window pointer is taken to refer to the participant
    %    screen, and the second to an operator screen.
    %
    %    CALIBRATION is a struct containing information about the
    %    calibration/validation run.
    %
    %    EYE selects 'both' (default), 'left' or 'right'. With previous
    %    calibrations, [] defaults to the selected attempt's eye.
    %    The returned calibratedEyes records the applied calibration.
    %    eyeHistory timestamps changes in system microseconds.
    %
    %    CALIBRATION = Titta.calibrateAdvanced(WPNT,EYE,PREVIOUSCALIBS) allows
    %    to prepopulate the interface with previous calibration(s).
    %    The previously selected calibration is made active and it
    %    can then be revalidated and used, or replaced.
    %    PREVIOUSCALIBS is expected to be a CALIBRATION output from
    %    a previous run of Titta.calibrateAdvanced.
    %
    %    CALIBRATION = Titta.calibrateAdvanced(WPNT,EYE,...,CONTROLLER) allows
    %    using a controller class that automatically runs a
    %    calibration and/or validation.
    %
    %    INTERFACE
    %    The interface can be fully controlled by key combinations.
    %    Some key combinations are hardcoded, others can be changed through
    %    Titta's settings. In the latter case, their default value
    %    is listed here, and the settings name is indicated in
    %    abbreviated form (e.g. `toggEyeIm` refers to the setting
    %    `settings.UI.button.advcal.toggEyeIm.accelerator`, gotten
    %    from Titta.getDefaults() or Titta.getOptions()). Some of
    %    these keys have a clickable button in the interface
    %    associated with them. Most of these buttons are visible by
    %    default, but some are not. You can change button
    %    visibility by changing, e.g.,
    %    `settings.UI.button.advcal.toggEyeIm.visible`. Invisible
    %    buttons can still be activated or deactivated by means of
    %    the configured keys.
    %
    %    The following hardcoded key combinations are available:
    %      shift-escape - hard exit from the calibration mode. By
    %                     default (see
    %                     settings.UI.hardExitClosesPTB), this
    %                     causes en error to be thrown and script
    %                     execution to stop if that error is not
    %                     caught.
    %      shift-s      - skip calibration. The currently active
    %                     calibration (as shown in the interface at
    %                     the time of skipping) will remain active.
    %      shift-d      - take screenshot of the participant
    %                     display, which will be stored to the
    %                     current active directory (cd).
    %      shift-o      - take a screenshot of the operator
    %                     display, which will be stored to the
    %                     current active directory (cd).
    %
    %    Calibration or validation data (depending on current mode)
    %    for a specific point is collected by either clicking on a
    %    fixation target on the operator screen, or by pressing the
    %    fixation target's corresponding number key on the
    %    keyboard. Already collected data is discarded by holding
    %    down the shift key while clicking the target or pressing
    %    its corresponding key. If a calibration/validation point
    %    collection or discarding is currently ongoing, clicking a
    %    fixation target or pressing its corresponding key enqueues
    %    this action, which will cause it to execute directly when
    %    the previous action is finished. E.g., rapidly pressing 3,
    %    1, 5 while in calibration mode will cause calibration data
    %    to be acquired for points 3, 1 and 5 in one sequence.
    %    If a point that already has data is queued or shown again,
    %    the first discard only cancels that and keeps the data. A
    %    second discard removes the data. Clearing, changing eye,
    %    loading a snapshot and continuing cancel all queued points.
    %    Actions that are not possible while the eye tracker is busy
    %    are ignored, and their buttons are greyed out.
    %
    %    The following configurable key combinations are available:
    %      e         - toggle eye images, if available
    %                  (toggEyeIm)
    %      m         - change between calibration and validation
    %                  modes (calval)
    %      c         - open menu to change which eye will be
    %                  calibrated (both, left, right). The menu can
    %                  be keyboard-controlled: each of the items in
    %                  the menu are preceded by the number to press
    %                  to activate that option. Available only if
    %                  the eye tracker supports monocular
    %                  calibration (changeeye)
    %      spacebar  - select currently active calibration and
    %                  exit the interface/continue experiment
    %                  (continue)
    %      enter     - if automatic calibration is switched off,
    %                  manually kick off a calibration attempt.
    %                  Shift-clicking the button or holding down
    %                  shift while pressing this accelerator
    %                  toggles between automatic calibration mode
    %                  and manual mode (calibrate)
    %      d         - discard current calibration (and/or
    %                  collected points' data), if any. I.e., start
    %                  with a clean slate.
    %      s         - opens a menu that allows the current
    %                  calibration state to be snapshotted, and any
    %                  existing snapshots to be loaded. The menu can
    %                  be keyboard-controlled: each of the items in
    %                  the menu are preceded by the key to press
    %                  to activate that option (snapshot)
    %      g         - toggle whether online gaze position is
    %                  visualized on the screen. Gaze will only be
    %                  visualized to the operator. Press shift-g
    %                  (or hold down shift while pressing the
    %                  interface button with the mouse) to also
    %                  show the online gaze position on the
    %                  participant screen (toggGaze)
    %      h         - toggle whether online head position
    %                  visualization is shown on the screen. It
    %                  will only be shown to the operator. Press
    %                  shift-h (or hold down shift while pressing
    %                  the interface button with the mouse) to also
    %                  show the head position visualization on the
    %                  participant screen (toggHead)
    %      a         - if a controller is provided, toggle
    %                  automatic calibration/validation (as
    %                  available) on or off (toggAuto)
    %      p         - bring up plot of gaze and pupil data
    %                  collected during validation (toggPlot)
    %
    %    When using this function, along with the main Titta paper
    %    (Niehorster et al., 2020), please also cite the following
    %    paper:
    %
    %    Niehorster, D.C., Whitham, W., Lake, B.R., Schapiro, S.J.,
    %    Andolina, I.M. & Yorzinski, J.L. (2024). Enhancing eye
    %    tracking for nonhuman primates and other subjects unable
    %    to follow instructions: Adaptive calibration and
    %    validation of Tobii eye trackers with the Titta toolbox.
    %    Behavior Research Methods.
    %    doi: https://doi.org/10.3758/s13428-024-02540-y
    %
    %    See also TITTA.CALIBRATE, TITTA.GETOPTIONS,
    %    TITTA.GETDEFAULTS

    % this function does all setup, draws the interface, etc
    assert(numel(wpnt)==2,'Titta.calibrateAdvanced: need a two screen setup for this mode')
    if nargin<5 || isempty(controller)
        controller = [];
    end
    if nargin<4 || isempty(previousCalibs)
        previousCalibs = [];
    end

    if nargin<3, eye = []; end
    obj.beginEyeHistory(eye,previousCalibs);

    % get info about screen
    screenState = obj.getScreenInfo(wpnt);
    restore = obj.calibrationGuard(wpnt,screenState,'advcal',controller);

    % get state we may need to restore (see note in calibrate())
    eyeTrackerState.frequency   = obj.frequency;
    eyeTrackerState.trackingMode= obj.trackingMode;

    % some preliminary setup, to make sure we are in known state
    % NB: in contrast to calibrate() above, this function always
    % wipes calibration state upon entry
    obj.resetCalibrationMode();
    obj.doEnterCalibrationMode();
    obj.stopRecordAll();

    % setup the setup/calibration screens
    if ~isempty(previousCalibs)
        % check the provided previous calibration is also from
        % calibrateAdvanced(). NB: this was previously called
        % 'manual', so check for that too.
        assert(ismember(previousCalibs.type,{'manual','advanced'}),'Titta.calibrateAdvanced: only previous calibrations created by Titta.calibrateAdvanced can be loaded, not those from Titta.calibrate')
        % prepopulating and loading is done inside doAdvancedCalib,
        % here only copy over the previous calibrations passed by
        % user
        out                 = previousCalibs;
        % preload the one previously selected by user
        currentSelection    = previousCalibs.selectedCal;
    else
        currentSelection    = [nan nan];
    end
    out.type            = 'advanced';
    out.selectedCal     = [nan nan];
    out.wasSkipped      = false;

    % run the setup/calibration process
    out = obj.doAdvancedCalib(wpnt,out,currentSelection,controller);
    switch out.status
        case 1
            % all good, we're done
        case 2
            % skip setup
            out.wasSkipped  = true;
            % NB: even though skipped, if done so at this stage, we
            % may still have a calibration applied, so that is
            % still logged in the output of doAdvancedCalib()
        case -5
            % full stop
            obj.buffer.leaveCalibrationMode();
            if obj.settings.UI.hardExitClosesPTB
                sca
                ListenChar(0); Priority(0);
            end
            error('Titta: run ended from advanced calibration routine')
        otherwise
            error('Titta: status %d not implemented',out.status);
    end

    % clean up and reset PTB state

    % leave calibration mode: issue a leave here now and wait for
    % it to complete
    if obj.buffer.isInCalibrationMode()
        obj.doLeaveCalibrationMode();
    end

    % log information about data quality from validation, if any
    message = obj.getValidationQualityMessage(out);
    obj.sendMessage(message);

    % restore state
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
