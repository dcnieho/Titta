function settings = getDefaults(tracker)
    % Get the default settings for a given eye tracker
    %
    %    SETTINGS = Titta.getDefaults(TRACKER) returns a struct
    %    containing the default SETTINGS for the specified TRACKER.
    %    Supply a model name or one Titta.SDK.findAllEyeTrackers result.
    %
    %    See also the TITTA.TITTA constructor

    assert(nargin>=1,'Titta: you must provide a tracker name when calling getDefaults')
    % A discovery result selects the model, device and SDK together.
    if isstruct(tracker)
        [~,version] = Titta.SDK.detail.connection(tracker);
        settings = Titta.getDefaults(tracker.model);
        settings.serialNumber = tracker.serialNumber;
        settings.tittaMexVersion = version;
        return
    end
    settings.tracker    = tracker;

    % default tracking settings per eye-tracker
    settings.trackingMode           = 'Default';    % for all trackers except Spectrum, default tracking mode is "Default". So use that as a default
    settings.tittaMexVersion        = 1;            % set version of Tobii SDK that should be used for eye tracker. For all except the newest eye trackers v1 should be used, so use that as the default
    switch tracker
        case 'Tobii Pro Spectrum'
            settings.freq                   = 600;
            settings.trackingMode           = 'human';
            settings.tittaMexVersion        = 2;
        case 'Tobii Pro Fusion'
            settings.freq                   = 120;
            settings.tittaMexVersion        = 2;
        case 'Tobii Pro Nano'
            settings.freq                   = 60;
            settings.tittaMexVersion        = 2;
        case 'Tobii Pro Spark'
            settings.freq                   = 60;
            settings.tittaMexVersion        = 2;

        case 'Tobii TX300'
            settings.freq                   = 300;
        case 'Tobii T60 XL'
            settings.freq                   = 60;
        case {'Tobii Pro X3-120','Tobii Pro X3-120 EPU'}
            settings.freq                   = 120;
        case 'X2-60_Compact'
            settings.freq                   = 60;
        case 'X2-30_Compact'
            settings.freq                   = 40;   % reports 40Hz instead of actual 30Hz rate...
        case 'Tobii X60'
            settings.freq                   = 60;
        case 'Tobii X120'
            settings.freq                   = 120;
        case 'Tobii T60'
            settings.freq                   = 60;
        case 'Tobii T120'
            settings.freq                   = 120;

        case 'IS4_Large_Peripheral'
            settings.freq                   = 90;
    end

    % check have PTB, adjust text setting if needed
    textFac                     = 1;
    qUsingOldWindowsPTBRenderer = false;
    if ~~exist('PsychtoolboxVersion','file')
        if ispc && (~exist('libptbdrawtext_ftgl64.dll','file') || Screen('Preference','TextRenderer')==0)
            % seems text gets rendered a little larger with the old
            % text renderer, make sure we have good default sizes
            % anyway
            qUsingOldWindowsPTBRenderer = true;
            textFac                     = 0.75;
        end
    end

    % some default colors to be used below
    eyeColors           = {[255 127   0],[  0  95 191]};
    toggleButClr.fill   = {[199 221 255],[219 233 255],[ 17 108 248]};  % for buttons that toggle (e.g. show eye movements, show online gaze)
    toggleButClr.edge   = {[  0   0   0],[  5  75 181],[219 233 255]};
    toggleButClr.text   = {[  5  75 181],[  5  75 181],[219 233 255]};
    continueButClr.fill = {[ 84 185  72],[ 91 194  78],[ 92 201  79]};  % continue calibration, start recording
    continueButClr.edge = {[  0   0   0],[237 255 235],[237 255 235]};
    continueButClr.text = {[214 255 209],[237 255 235],[237 255 235]};
    backButClr.fill     = {[255 209 207],[255 231 229],[255  60  48]};  % redo cal, val, go back to set up
    backButClr.edge     = {[  0   0   0],[238  62  52],[255 231 229]};
    backButClr.text     = {[238  62  52],[238  62  52],[255 231 229]};
    optionButClr.fill   = {[255 225 199],[255 236 219],[255 147  56]};  % "sideways" actions: view previous calibrations, open menu and select different calibration
    optionButClr.edge   = {[  0   0   0],[255 116   0],[255 236 219]};
    optionButClr.text   = {[255 116   0],[255 116   0],[255 236 219]};

    % platform specific fonts
    if ispc
        sansFont = 'Segoe UI';
        monoFont = 'Consolas';
    else
        sansFont = 'Liberation Sans';
        monoFont = 'Liberation Mono';
    end

    % the rest here are good defaults for all
    settings.includeEyeOpennessInGaze   = true;                         % when supported at the selected sampling rate
    settings.calibrateEye               = 'both';                       % 'both', also possible if supported by eye tracker: 'left' and 'right'
    settings.serialNumber               = '';
    settings.licenseFile                = '';                           % should be single string or cell array of strings, with each string being the path to a license file to apply
    % Discovery can take several calls while the SDK locates trackers on the network.
    settings.numTries                   = 4;                            % total discovery attempts per SDK (v2 capped at two)
    settings.allowSDKFallback           = true;                         % try v1 when v2 discovery fails
    settings.calibrationTimeout         = 30;                           % seconds to wait for a result. Cleanup cannot interrupt a blocked SDK call
    settings.connectRetryWait           = [1 2];                        % seconds
    settings.UI.startScreen             = 1;                            % 1. start with head positioning interface; 0. skip head positioning, go straight to calibration (if not loading previous calibrations), or validation result screen (if loading previous calibrations when calling Titta.calibrate()
    settings.UI.hardExitClosesPTB       = true;                         % if true, when user presses shift-escape to exit calibration interface, PTB window is closed, and ListenChars state fixed up
    settings.UI.setup.referencePos      = [];                           % [x y z] in cm. if empty, default: ideal head positioning determined through eye tracker's positioning stream. If values given, refernce position circle is positioned referencePos(1) cm horizontally and referencePos(2) cm vertically from the center of the screen (assuming screen dimensions were correctly set in Tobii Eye Tracker Manager)
    settings.UI.setup.bgColor           = 127;
    settings.UI.setup.refCircleClr      = [0 0 255];
    settings.UI.setup.showHead          = true;                         % if false, the reference circle and head display are not shown on the participant monitor when showing setup display
    settings.UI.setup.headCircleEdgeClr = [255 255 0];
    settings.UI.setup.headCircleFillClr = [255 255 0 .3*255];
    settings.UI.setup.headCircleEdgeWidth= 5;
    settings.UI.setup.showYaw           = true;                         % show yaw of head?
    settings.UI.setup.showEyes          = true;
    settings.UI.setup.eyeClr            = 255;
    settings.UI.setup.eyeClrPosMissing  = [255 166 166];
    settings.UI.setup.eyeBorderClr      = 0;
    settings.UI.setup.eyeBorderWidth    = 1;
    settings.UI.setup.showEyeLids       = true;
    settings.UI.setup.eyeLidClr         = [210 210 0];
    settings.UI.setup.showPupils        = true;
    settings.UI.setup.pupilClr          = 0;
    settings.UI.setup.crossClr          = [255 0 0];
    settings.UI.setup.fixBackSize       = 20;
    settings.UI.setup.fixFrontSize      = 5;
    settings.UI.setup.fixBackColor      = 0;
    settings.UI.setup.fixFrontColor     = 255;
    settings.UI.setup.showInstruction   = true;                         % if false, the instruction text is not shown on the participant monitor when showing setup display
    settings.UI.setup.showFixPoints     = true;                         % if false, the fixation points in the corners of the screen are not shown on the participant monitor when showing setup display
    settings.UI.setup.eyeImageMargin    = 20;                           % distance between the eye images on the setup display
    % functions for drawing instruction and positioning information
    % on user and operator screen. Note that rx, ry and rz are
    % NaN (unknown) if reference position is not set by user
    settings.UI.setup.instruct.strFun   = @(x,y,z,rx,ry,rz) sprintf('Position yourself such that the two circles overlap.\nDistance: %.0f cm',z);
    settings.UI.setup.instruct.font     = sansFont;
    settings.UI.setup.instruct.size     = 24*textFac;
    settings.UI.setup.instruct.color    = 0;                            % only for messages on the screen, doesn't affect buttons
    settings.UI.setup.instruct.style    = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.setup.instruct.vSpacing = 1.5;
    settings.UI.setup.menu.bgColor          = 110;
    settings.UI.setup.menu.itemColor        = 140;
    settings.UI.setup.menu.itemColorActive  = 180;
    settings.UI.setup.menu.text.font        = sansFont;
    settings.UI.setup.menu.text.size        = 24*textFac;
    settings.UI.setup.menu.text.color       = 0;
    settings.UI.setup.menu.text.style       = 0;
    if ispc
        settings.UI.cursor.normal           = 0;                        % arrow
        settings.UI.cursor.clickable        = 2;                        % hand
        settings.UI.cursor.sizetopleft      = 10;
        settings.UI.cursor.sizetopright     = 9;
        settings.UI.cursor.sizebottomleft   = 9;
        settings.UI.cursor.sizebottomright  = 10;
        settings.UI.cursor.sizetop          = 4;
        settings.UI.cursor.sizebottom       = 4;
        settings.UI.cursor.sizeleft         = 5;
        settings.UI.cursor.sizeright        = 5;
    elseif isunix && ~ismac
        settings.UI.cursor.normal           = 2;                        % arrow
        settings.UI.cursor.clickable        = 58;                       % hand
        settings.UI.cursor.sizetopleft      = 134;
        settings.UI.cursor.sizetopright     = 136;
        settings.UI.cursor.sizebottomleft   = 12;
        settings.UI.cursor.sizebottomright  = 14;
        settings.UI.cursor.sizetop          = 138;
        settings.UI.cursor.sizebottom       = 16;
        settings.UI.cursor.sizeleft         = 70;
        settings.UI.cursor.sizeright        = 96;
    elseif ismac
        settings.UI.cursor.normal           = 0;                        % arrow
        settings.UI.cursor.clickable        = 10;                       % hand
        settings.UI.cursor.sizetopleft      = 0;
        settings.UI.cursor.sizetopright     = 0;
        settings.UI.cursor.sizebottomleft   = 0;
        settings.UI.cursor.sizebottomright  = 0;
        settings.UI.cursor.sizetop          = 0;
        settings.UI.cursor.sizebottom       = 0;
        settings.UI.cursor.sizeleft         = 0;
        settings.UI.cursor.sizeright        = 0;
    end
    settings.UI.button.margins          = [14 16];
    if qUsingOldWindowsPTBRenderer  % old text PTB renderer on Windows
        settings.UI.button.textVOff     = 3;                            % amount (pixels) to move single line text so that it is visually centered on requested coordinate
    end
    settings.UI.button.setup.text.font              = sansFont;
    settings.UI.button.setup.text.size              = 24*textFac;
    settings.UI.button.setup.text.style             = 0;
    settings.UI.button.setup.toggEyeIm.accelerator  = 'e';
    settings.UI.button.setup.toggEyeIm.visible      = true;
    settings.UI.button.setup.toggEyeIm.string       = 'eye images (<i>e<i>)';
    settings.UI.button.setup.toggEyeIm.fillColor    = toggleButClr.fill;
    settings.UI.button.setup.toggEyeIm.edgeColor    = toggleButClr.edge;
    settings.UI.button.setup.toggEyeIm.textColor    = toggleButClr.text;
    settings.UI.button.setup.cal.accelerator        = 'space';
    settings.UI.button.setup.cal.visible            = true;
    settings.UI.button.setup.cal.string             = 'calibrate (<i>spacebar<i>)';
    settings.UI.button.setup.cal.fillColor          = continueButClr.fill;
    settings.UI.button.setup.cal.edgeColor          = continueButClr.edge;
    settings.UI.button.setup.cal.textColor          = continueButClr.text;
    settings.UI.button.setup.prevcal.accelerator    = 'p';
    settings.UI.button.setup.prevcal.visible        = true;
    settings.UI.button.setup.prevcal.string         = 'previous calibrations (<i>p<i>)';
    settings.UI.button.setup.prevcal.fillColor      = optionButClr.fill;
    settings.UI.button.setup.prevcal.edgeColor      = optionButClr.edge;
    settings.UI.button.setup.prevcal.textColor      = optionButClr.text;
    settings.UI.button.setup.changeeye.accelerator  = 'c';
    settings.UI.button.setup.changeeye.visible      = false;
    settings.UI.button.setup.changeeye.string       = 'change eye (<i>c<i>)';
    settings.UI.button.setup.changeeye.fillColor    = optionButClr.fill;
    settings.UI.button.setup.changeeye.edgeColor    = optionButClr.edge;
    settings.UI.button.setup.changeeye.textColor    = optionButClr.text;
    settings.UI.button.val.text.font            = sansFont;
    settings.UI.button.val.text.size            = 24*textFac;
    settings.UI.button.val.text.style           = 0;
    settings.UI.button.val.recal.accelerator    = 'escape';
    settings.UI.button.val.recal.visible        = true;
    settings.UI.button.val.recal.string         = 'recalibrate (<i>esc<i>)';
    settings.UI.button.val.recal.fillColor      = backButClr.fill;
    settings.UI.button.val.recal.edgeColor      = backButClr.edge;
    settings.UI.button.val.recal.textColor      = backButClr.text;
    settings.UI.button.val.reval.accelerator    = 'v';
    settings.UI.button.val.reval.visible        = true;
    settings.UI.button.val.reval.string         = 'revalidate (<i>v<i>)';
    settings.UI.button.val.reval.fillColor      = backButClr.fill;
    settings.UI.button.val.reval.edgeColor      = backButClr.edge;
    settings.UI.button.val.reval.textColor      = backButClr.text;
    settings.UI.button.val.continue.accelerator = 'space';
    settings.UI.button.val.continue.visible     = true;
    settings.UI.button.val.continue.string      = 'continue (<i>spacebar<i>)';
    settings.UI.button.val.continue.fillColor   = continueButClr.fill;
    settings.UI.button.val.continue.edgeColor   = continueButClr.edge;
    settings.UI.button.val.continue.textColor   = continueButClr.text;
    settings.UI.button.val.selcal.accelerator   = 'c';
    settings.UI.button.val.selcal.visible       = true;
    settings.UI.button.val.selcal.string        = 'select other cal (<i>c<i>)';
    settings.UI.button.val.selcal.fillColor     = optionButClr.fill;
    settings.UI.button.val.selcal.edgeColor     = optionButClr.edge;
    settings.UI.button.val.selcal.textColor     = optionButClr.text;
    settings.UI.button.val.setup.accelerator    = 's';
    settings.UI.button.val.setup.visible        = true;
    settings.UI.button.val.setup.string         = 'setup (<i>s<i>)';
    settings.UI.button.val.setup.fillColor      = backButClr.fill;
    settings.UI.button.val.setup.edgeColor      = backButClr.edge;
    settings.UI.button.val.setup.textColor      = backButClr.text;
    settings.UI.button.val.toggGaze.accelerator = 'g';
    settings.UI.button.val.toggGaze.visible     = true;
    settings.UI.button.val.toggGaze.string      = 'show gaze (<i>g<i>)';
    settings.UI.button.val.toggGaze.fillColor   = toggleButClr.fill;
    settings.UI.button.val.toggGaze.edgeColor   = toggleButClr.edge;
    settings.UI.button.val.toggGaze.textColor   = toggleButClr.text;
    settings.UI.button.val.toggCal.accelerator  = 't';
    settings.UI.button.val.toggCal.visible      = false;
    settings.UI.button.val.toggCal.string       = 'show cal (<i>t<i>)';
    settings.UI.button.val.toggCal.fillColor    = toggleButClr.fill;
    settings.UI.button.val.toggCal.edgeColor    = toggleButClr.edge;
    settings.UI.button.val.toggCal.textColor    = toggleButClr.text;
    settings.UI.button.val.toggSpace.accelerator= 'x';
    settings.UI.button.val.toggSpace.visible    = true;
    settings.UI.button.val.toggSpace.string     = 'tracker space (<i>x<i>)';
    settings.UI.button.val.toggSpace.fillColor  = toggleButClr.fill;
    settings.UI.button.val.toggSpace.edgeColor  = toggleButClr.edge;
    settings.UI.button.val.toggSpace.textColor  = toggleButClr.text;
    settings.UI.button.val.toggPlot.accelerator = 'p';
    settings.UI.button.val.toggPlot.visible     = true;
    settings.UI.button.val.toggPlot.string      = 'show plot (<i>p<i>)';
    settings.UI.button.val.toggPlot.fillColor   = toggleButClr.fill;
    settings.UI.button.val.toggPlot.edgeColor   = toggleButClr.edge;
    settings.UI.button.val.toggPlot.textColor   = toggleButClr.text;
    settings.UI.plot.bgColor                = 180;
    settings.UI.plot.eyeColors              = eyeColors;                    % colors for data lines in plot screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.plot.lineWidth              = 2;
    settings.UI.plot.scrMargins             = [.01 .02 .09 .06];            % fraction of screen used as blank margin ([left right top bottom])
    settings.UI.plot.panelPad               = .02;                          % fraction of screen
    settings.UI.plot.dotPosLine.color       = 0;
    settings.UI.plot.dotPosLine.width       = 3;
    settings.UI.plot.referenceLine.color    = 150;
    settings.UI.plot.referenceLine.width    = 1;
    settings.UI.plot.referenceLine.stipple  = [6 4];    % pixels, [line length, gap length]
    settings.UI.plot.ax.bgColor             = 255;
    settings.UI.plot.ax.lineColor           = 0;
    settings.UI.plot.ax.lineWidth           = 1;
    settings.UI.plot.ax.tickLength          = .01;                          % fraction of screen height
    settings.UI.plot.ax.highlightColor      = [255 0 0 50];
    settings.UI.plot.ax.axisLbls.x          = 'time (s)';
    degChar = char(176);
    settings.UI.plot.ax.axisLbls.offset     = {sprintf('horizontal offset (%s)',degChar),sprintf('vertical offset (%s)',degChar),'pupil size (mm)','eye opennness (mm)'};
    settings.UI.plot.ax.axisLbls.full       = {'horizontal\ngaze position (px)','vertical\ngaze position (px)','pupil size (mm)','eye opennness (mm)'};
    settings.UI.plot.ax.axisLbl.font        = sansFont;
    settings.UI.plot.ax.axisLbl.size        = 22*textFac;
    settings.UI.plot.ax.axisLbl.color       = 0;
    settings.UI.plot.ax.axisLbl.style       = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.plot.ax.axisLbl.pad         = 10;
    settings.UI.plot.ax.tickLbl.font        = sansFont;
    settings.UI.plot.ax.tickLbl.size        = 18*textFac;
    settings.UI.plot.ax.tickLbl.color       = 0;
    settings.UI.plot.ax.tickLbl.style       = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.plot.ax.tickLbl.pad         = 7;
    settings.UI.plot.ax.valLbl.font         = sansFont;
    settings.UI.plot.ax.valLbl.size         = 22*textFac;
    settings.UI.plot.ax.valLbl.color        = 0;
    settings.UI.plot.ax.valLbl.style        = 1;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.plot.ax.valLbl.pad          = 5;
    settings.UI.plot.but.exit.accelerator   = 'escape';
    settings.UI.plot.but.exit.visible       = true;
    settings.UI.plot.but.exit.string        = 'return (<i>esc<i>)';
    settings.UI.plot.but.exit.fillColor     = optionButClr.fill;
    settings.UI.plot.but.exit.edgeColor     = optionButClr.edge;
    settings.UI.plot.but.exit.textColor     = optionButClr.text;
    settings.UI.plot.but.valSel.accelerator = 'c';
    settings.UI.plot.but.valSel.visible     = true;
    settings.UI.plot.but.valSel.string      = 'show context (<i>c<i>)';
    settings.UI.plot.but.valSel.fillColor   = toggleButClr.fill;
    settings.UI.plot.but.valSel.edgeColor   = toggleButClr.edge;
    settings.UI.plot.but.valSel.textColor   = toggleButClr.text;
    settings.UI.cal.errMsg.string           = 'Calibration failed\nPress any key to continue';  % NB: shown on participant screen during one-screen operation, on operator screen during two-screen operation
    settings.UI.cal.errMsg.font             = sansFont;
    settings.UI.cal.errMsg.size             = 36*textFac;
    settings.UI.cal.errMsg.color            = [150 0 0];
    settings.UI.cal.errMsg.style            = 1;                        % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.cal.errMsg.wrapAt           = 62;
    settings.UI.val.eyeColors               = eyeColors;                % colors for validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.val.bgColor                 = 127;                      % background color for validation output screen
    settings.UI.val.fixBackSize             = 20;
    settings.UI.val.fixFrontSize            = 5;
    settings.UI.val.fixBackColor            = 0;
    settings.UI.val.fixFrontColor           = 255;
    settings.UI.val.onlineGaze.eyeColors    = eyeColors;                % colors for online gaze display during validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.val.onlineGaze.fixBackSize  = 20;
    settings.UI.val.onlineGaze.fixFrontSize = 5;
    settings.UI.val.onlineGaze.fixBackColor = 0;
    settings.UI.val.onlineGaze.fixFrontColor= 255;
    settings.UI.val.avg.text.font       = monoFont;
    settings.UI.val.avg.text.size       = 24*textFac;
    settings.UI.val.avg.text.color      = 0;
    settings.UI.val.avg.text.eyeColors  = eyeColors;                    % colors for "left" and "right" in data quality report on top of validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.val.avg.text.style      = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.val.avg.text.vSpacing   = 1;
    settings.UI.val.waitMsg.string      = 'Please wait...';             % during two-screen operation, shown on participant screen when operator is on the validation result screen
    settings.UI.val.waitMsg.font        = sansFont;
    settings.UI.val.waitMsg.size        = 28*textFac;
    settings.UI.val.waitMsg.color       = 0;
    settings.UI.val.waitMsg.style       = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.val.hover.bgColor       = 110;
    settings.UI.val.hover.text.font     = monoFont;
    settings.UI.val.hover.text.size     = 20*textFac;
    settings.UI.val.hover.text.color    = 0;
    settings.UI.val.hover.text.eyeColors= eyeColors;                    % colors for "left" and "right" in per-point data quality report on validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.val.hover.text.style    = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.val.menu.bgColor        = 110;
    settings.UI.val.menu.itemColor      = 140;
    settings.UI.val.menu.itemColorActive= 180;
    settings.UI.val.menu.text.font      = sansFont;
    settings.UI.val.menu.text.size      = 24*textFac;
    settings.UI.val.menu.text.color     = 0;
    settings.UI.val.menu.text.eyeColors = eyeColors;                    % colors for "left" and "right" in calibration selection menu on validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.val.menu.text.style     = 0;
    settings.cal.pointPos               = Titta.getCalValPoints('calibration');
    settings.cal.pointPosTrackerSpace   = [];                           % if not empty, send these coordinates to the Tobii calibration routines, instead of those in settings.cal.pointPos. Useful if, e.g., you want to mirror the coordinates because participants view the screen through a mirror. If not empty, set settings.val.pointPosTrackerSpace as well
    settings.cal.autoPace               = 2;                            % 0: manually confirm each calibration point. 1: only manually confirm the first point, the rest will be autoaccepted. 2: all calibration points will be auto-accepted
    settings.cal.paceDuration           = 0.8;                          % minimum duration (s) that each point is shown
    settings.cal.doRandomPointOrder     = true;
    settings.cal.bgColor                = 127;
    settings.cal.fixBackSize            = 20;
    settings.cal.fixFrontSize           = 5;
    settings.cal.fixBackColor           = 0;
    settings.cal.fixFrontColor          = 255;
    settings.cal.drawFunction           = [];
    settings.cal.doRecordEyeImages      = false;
    settings.cal.doRecordExtSignal      = false;
    settings.cal.pointNotifyFunction    = [];                           % function that is called upon each calibration point completing
    settings.val.pointPos               = Titta.getCalValPoints('validation');
    settings.val.pointPosTrackerSpace   = [];                           % required if settings.cal.pointPosTrackerSpace is not empty. If not empty, these coordinates reflect where the validation point is in the calibrated eye tracker space
    settings.val.paceDuration           = 0.8;
    settings.val.collectDuration        = 0.5;
    settings.val.doRandomPointOrder     = true;
    settings.val.pointNotifyFunction    = [];                           % function that is called upon each validation point completing (note that validation doesn't check fixation, purely based on time)

    % settings for when using a two-screen setup, so you can change
    % look of participant screen and operator screen separately
    settings.UI.operator.setup                  = rmfield(settings.UI.setup,{'referencePos','fixBackSize','fixFrontSize','fixBackColor','fixFrontColor','showFixPoints','menu'});
    settings.UI.operator.setup.instruct.strFun  = @(x,y,z,rx,ry,rz) sprintf('Position:\nX: %.1f cm, should be: %.1f cm\nY: %.1f cm, should be: %.1f cm\nDistance: %.1f cm, should be: %.1f cm',x,rx,y,ry,z,rz);
    settings.UI.operator.setup.eyeImageMargin   = 50;                   % distance between the eye images on the operator display during setup, cal and validation
    settings.UI.operator.cal                    = rmfield(settings.cal   ,{'pointPos','pointPosTrackerSpace','autoPace','paceDuration','doRandomPointOrder','drawFunction','doRecordEyeImages','doRecordExtSignal','pointNotifyFunction'});
    settings.UI.operator.cal.eyeColors          = settings.UI.val.eyeColors;
    settings.UI.operator.val                    = rmfield(settings.UI.val,{'avg','waitMsg','hover','menu'});
    settings.UI.operator.gazeHistoryDuration    = 0.5;                  % length of history (s) of gaze position data to show to operator

    settings.UI.advcal.instruct.strFun  = @(x,y,z,rx,ry,rz) sprintf('X: %.1f cm, target: %.1f cm\nY: %.1f cm, target: %.1f cm\nDistance: %.1f cm, target: %.1f cm',x,rx,y,ry,z,rz);
    settings.UI.advcal.instruct.font    = sansFont;
    settings.UI.advcal.instruct.size    = 32*textFac;
    settings.UI.advcal.instruct.color   = 0;                            % only for messages on the screen, doesn't affect buttons
    settings.UI.advcal.instruct.style   = 0;                            % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.advcal.instruct.vSpacing= 1;
    settings.UI.button.advcal.margins   = settings.UI.button.margins;
    settings.UI.button.advcal.text.font             = sansFont;
    settings.UI.button.advcal.text.size             = 24*textFac;
    settings.UI.button.advcal.text.style            = 0;
    settings.UI.button.advcal.changeEye.accelerator = 'c';
    settings.UI.button.advcal.changeEye.visible     = false;
    settings.UI.button.advcal.changeEye.string      = 'change eye (<i>c<i>)';
    settings.UI.button.advcal.changeEye.fillColor   = optionButClr.fill;
    settings.UI.button.advcal.changeEye.edgeColor   = optionButClr.edge;
    settings.UI.button.advcal.changeEye.textColor   = optionButClr.text;
    settings.UI.button.advcal.toggEyeIm.accelerator = 'e';
    settings.UI.button.advcal.toggEyeIm.visible     = true;
    settings.UI.button.advcal.toggEyeIm.string      = 'eye images (<i>e<i>)';
    settings.UI.button.advcal.toggEyeIm.fillColor   = toggleButClr.fill;
    settings.UI.button.advcal.toggEyeIm.edgeColor   = toggleButClr.edge;
    settings.UI.button.advcal.toggEyeIm.textColor   = toggleButClr.text;
    settings.UI.button.advcal.calval.accelerator    = 'm';
    settings.UI.button.advcal.calval.visible        = true;
    settings.UI.button.advcal.calval.string         = 'change mode (<i>m<i>)';
    settings.UI.button.advcal.calval.fillColor      = optionButClr.fill;
    settings.UI.button.advcal.calval.edgeColor      = optionButClr.edge;
    settings.UI.button.advcal.calval.textColor      = optionButClr.text;
    settings.UI.button.advcal.continue.accelerator  = 'space';
    settings.UI.button.advcal.continue.visible      = true;
    settings.UI.button.advcal.continue.string       = 'continue (<i>space<i>)';
    settings.UI.button.advcal.continue.fillColor    = continueButClr.fill;
    settings.UI.button.advcal.continue.edgeColor    = continueButClr.edge;
    settings.UI.button.advcal.continue.textColor    = continueButClr.text;
    settings.UI.button.advcal.calibrate.accelerator = 'return';
    settings.UI.button.advcal.calibrate.visible     = true;
    settings.UI.button.advcal.calibrate.string      = 'calibrate\n(<i>enter<i>)';
    settings.UI.button.advcal.calibrate.fillColor   = continueButClr.fill;
    settings.UI.button.advcal.calibrate.edgeColor   = continueButClr.edge;
    settings.UI.button.advcal.calibrate.textColor   = continueButClr.text;
    settings.UI.button.advcal.discard.accelerator   = 'd';
    settings.UI.button.advcal.discard.visible       = true;
    settings.UI.button.advcal.discard.string        = 'discard\nall (<i>d<i>)';
    settings.UI.button.advcal.discard.fillColor     = backButClr.fill;
    settings.UI.button.advcal.discard.edgeColor     = backButClr.edge;
    settings.UI.button.advcal.discard.textColor     = backButClr.text;
    settings.UI.button.advcal.snapshot.accelerator  = 's';
    settings.UI.button.advcal.snapshot.visible      = true;
    settings.UI.button.advcal.snapshot.string       = 'snapshot (<i>s<i>)';
    settings.UI.button.advcal.snapshot.fillColor    = optionButClr.fill;
    settings.UI.button.advcal.snapshot.edgeColor    = optionButClr.edge;
    settings.UI.button.advcal.snapshot.textColor    = optionButClr.text;
    settings.UI.button.advcal.toggHead.accelerator  = 'h';
    settings.UI.button.advcal.toggHead.visible      = true;
    settings.UI.button.advcal.toggHead.string       = 'show head (<i>h<i>)';
    settings.UI.button.advcal.toggHead.fillColor    = toggleButClr.fill;
    settings.UI.button.advcal.toggHead.edgeColor    = toggleButClr.edge;
    settings.UI.button.advcal.toggHead.textColor    = toggleButClr.text;
    settings.UI.button.advcal.toggGaze.accelerator  = 'g';
    settings.UI.button.advcal.toggGaze.visible      = true;
    settings.UI.button.advcal.toggGaze.string       = 'show gaze (<i>g<i>)';
    settings.UI.button.advcal.toggGaze.fillColor    = toggleButClr.fill;
    settings.UI.button.advcal.toggGaze.edgeColor    = toggleButClr.edge;
    settings.UI.button.advcal.toggGaze.textColor    = toggleButClr.text;
    settings.UI.button.advcal.toggAuto.accelerator  = 'a';
    settings.UI.button.advcal.toggAuto.visible      = true;
    settings.UI.button.advcal.toggAuto.string       = 'auto (<i>a<i>)';
    settings.UI.button.advcal.toggAuto.fillColor    = backButClr.fill;
    settings.UI.button.advcal.toggAuto.edgeColor    = backButClr.edge;
    settings.UI.button.advcal.toggAuto.textColor    = backButClr.text;
    settings.UI.button.advcal.toggPlot.accelerator = 'p';
    settings.UI.button.advcal.toggPlot.visible     = true;
    settings.UI.button.advcal.toggPlot.string      = 'show plot (<i>p<i>)';
    settings.UI.button.advcal.toggPlot.fillColor   = toggleButClr.fill;
    settings.UI.button.advcal.toggPlot.edgeColor   = toggleButClr.edge;
    settings.UI.button.advcal.toggPlot.textColor   = toggleButClr.text;
    settings.UI.advcal.menu.bgColor         = 110;
    settings.UI.advcal.menu.itemColor       = 140;
    settings.UI.advcal.menu.itemColorActive = 180;
    settings.UI.advcal.menu.text.font       = sansFont;
    settings.UI.advcal.menu.text.size       = 24*textFac;
    settings.UI.advcal.menu.text.color      = 0;
    settings.UI.advcal.menu.text.eyeColors  = eyeColors;                % colors for "left" and "right" in calibration selection menu on validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.advcal.menu.text.style      = 0;
    settings.UI.advcal.calState.text.font   = sansFont;
    settings.UI.advcal.calState.text.size   = 20*textFac;
    settings.UI.advcal.calState.text.style  = 0;
    settings.UI.advcal.avg.text.font        = monoFont;
    settings.UI.advcal.avg.text.size        = 24*textFac;
    settings.UI.advcal.avg.text.color       = 0;
    settings.UI.advcal.avg.text.eyeColors   = eyeColors;                % colors for "left" and "right" in data quality report on top of validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.advcal.avg.text.style       = 0;                        % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.advcal.avg.text.vSpacing    = 1;
    settings.UI.advcal.hover.bgColor        = 110;
    settings.UI.advcal.hover.text.font      = monoFont;
    settings.UI.advcal.hover.text.size      = 20*textFac;
    settings.UI.advcal.hover.text.color     = 0;
    settings.UI.advcal.hover.text.eyeColors = eyeColors;                % colors for "left" and "right" in per-point data quality report on validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.advcal.hover.text.style     = 0;                        % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.advcal.onlineGaze.eyeColors = eyeColors;                % colors for online gaze display on validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility

    settings.UI.advcal.plot                     = settings.UI.plot;
    settings.UI.advcal.plot.but.valSel.string   = 'show pixels (<i>c<i>)';

    settings.UI.advcal.bgColor              = 127;                      % background color for operator screen
    settings.UI.advcal.showHead             = false;                    % show head display when interface opens? If false, can still be opened with button
    settings.UI.advcal.headScale            = .5;
    settings.UI.advcal.headPos              = [];                       % if empty, centered
    settings.UI.advcal.refCircleClr         = [0 0 255];
    settings.UI.advcal.headCircleEdgeClr    = [255 255 0];
    settings.UI.advcal.headCircleFillClr    = [255 255 0 .3*255];
    settings.UI.advcal.headCircleEdgeWidth  = 5;
    settings.UI.advcal.showYaw              = true;                     % show yaw of head?
    settings.UI.advcal.showEyes             = true;
    settings.UI.advcal.eyeClr               = 255;
    settings.UI.advcal.eyeClrPosMissing     = [255 166 166];
    settings.UI.advcal.eyeBorderClr         = 0;
    settings.UI.advcal.eyeBorderWidth       = 1;
    settings.UI.advcal.showEyeLids          = true;
    settings.UI.advcal.eyeLidClr            = [210 210 0];
    settings.UI.advcal.showPupils           = true;
    settings.UI.advcal.pupilClr             = 0;
    settings.UI.advcal.crossClr             = [255 0 0];
    settings.UI.advcal.referencePos         = [];                       % [x y z] in cm. if empty, default: ideal head positioning determined through eye tracker's positioning stream. If values given, refernce position circle is positioned referencePos(1) cm horizontally and referencePos(2) cm vertically from the center of the screen (assuming screen dimensions were correctly set in Tobii Eye Tracker Manager)
    settings.UI.advcal.eyeColors            = eyeColors;                % colors for validation output screen. L, R eye. The functions Titta.utils.rgb2hsl and Titta.utils.hsl2rgb may be helpful to adjust luminance of your chosen colors if needed for visibility
    settings.UI.advcal.bgColor              = 127;                      % background color for operator screen
    settings.UI.advcal.showGaze             = true;                     % if true, gaze is shown when interface opens. If false, gaze display can still be started with button
    settings.UI.advcal.gazeHistoryDuration  = 0.5;                      % length of history (s) of gaze position data to show to operator
    settings.UI.advcal.showEyeImages        = true;                     % if true, eye images are shown when interface opens. If false, eye images can still be shown with button
    settings.UI.advcal.eyeImageMargin       = 50;
    settings.UI.advcal.fixBackSize          = 20;
    settings.UI.advcal.fixFrontSize         = 5;
    settings.UI.advcal.fixBackColor         = 0;
    settings.UI.advcal.fixFrontColor        = 255;
    settings.UI.advcal.fixPoint.text.font   = monoFont;
    settings.UI.advcal.fixPoint.text.size   = 12*textFac;
    settings.UI.advcal.fixPoint.text.color  = 255;
    settings.UI.advcal.fixPoint.text.style  = 0;                        % can OR together, 0=normal,1=bold,2=italic,4=underline,8=outline,32=condense,64=extend.
    settings.UI.advcal.participant.showHead             = false;                    % show head display to participant when interface opens? If false, can still be opened with button by holding shift key
    settings.UI.advcal.participant.refCircleClr         = [0 0 255];
    settings.UI.advcal.participant.headCircleEdgeClr    = [255 255 0];
    settings.UI.advcal.participant.headCircleFillClr    = [255 255 0 .3*255];
    settings.UI.advcal.participant.headCircleEdgeWidth  = 5;
    settings.UI.advcal.participant.showYaw              = true;                     % show yaw of head?
    settings.UI.advcal.participant.showEyes             = true;
    settings.UI.advcal.participant.eyeClr               = 255;
    settings.UI.advcal.participant.eyeClrPosMissing     = [255 166 166];
    settings.UI.advcal.participant.eyeBorderClr         = 0;
    settings.UI.advcal.participant.eyeBorderWidth       = 1;
    settings.UI.advcal.participant.showEyeLids          = true;
    settings.UI.advcal.participant.eyeLidClr            = [210 210 0];
    settings.UI.advcal.participant.showPupils           = true;
    settings.UI.advcal.participant.pupilClr             = 0;
    settings.UI.advcal.participant.crossClr             = [255 0 0];
    settings.advcal.bgColor                 = 127;                      % background color for participant/calibration screen (can be overridden by settings.advcal.drawFunction())
    settings.advcal.fixBackSize             = 20;
    settings.advcal.fixFrontSize            = 5;
    settings.advcal.fixBackColor            = 0;
    settings.advcal.fixFrontColor           = 255;
    settings.advcal.drawFunction            = [];
    settings.advcal.doRecordEyeImages       = false;
    settings.advcal.doRecordExtSignal       = false;
    settings.advcal.cal.pointPos            = Titta.getCalValPoints('calibration');
    settings.advcal.cal.paceDuration        = 0.8;                      % minimum duration (s) that each point is shown
    settings.advcal.cal.pointNotifyFunction = [];                       % function that is called upon each calibration point completing
    settings.advcal.cal.useExtendedNotify   = false;                    % if true, settings.advcal.cal.pointNotifyFunction is also called to report on other calibration actions (point discarding, compute and apply, loading of stored calibration, mode switch to validation, accept)
    settings.advcal.cal.autoCalibrate       = false;                    % if true, a calibration attempt is automatically done when no more point collections or discards are queued up. If false, you have to do calibration attempts manually by pressing the calibrate button (by default invisible, see settings.UI.button.advcal.calibrate.visible)
    settings.advcal.val.pointPos            = Titta.getCalValPoints('validation');
    settings.advcal.val.paceDuration        = 0.8;                      % minimum duration (s) that each point is shown
    settings.advcal.val.collectDuration     = 0.5;
    settings.advcal.val.pointNotifyFunction = [];                       % function that is called upon each validation point completing (note that validation doesn't check fixation, purely based on time)
    settings.advcal.val.useExtendedNotify   = false;                    % if true, settings.advcal.val.pointNotifyFunction is also called to report on other validation actions (mode switch to calibration, accept)

    settings.debugMode                  = false;                        % for use with PTB's PsychDebugWindowConfiguration. e.g. does not hide cursor
end
