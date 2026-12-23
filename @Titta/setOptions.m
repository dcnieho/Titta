function setOptions(obj,settings)
    % Change active settings
    %
    %    Titta.setOptions(SETTINGS) changes the active settings to
    %    those specified in SETTINGS. First use getOptions() to get
    %    an up-to-date settings struct, then edit the wanted
    %    settings and use this function to apply themm.
    %
    %    See also TITTA.GETOPTIONS

    % special handling of changes to frequency and tracking mode:
    % setting them on the Titta object has them changed on the eye
    % tracker
    if isfield(settings,'freq') && isfield(obj.settings,'freq') && settings.freq ~= obj.settings.freq
        obj.frequency = settings.freq;
    end
    if isfield(settings,'trackingMode') && isfield(obj.settings,'trackingMode') && ~strcmp(settings.trackingMode,obj.settings.trackingMode)
        obj.trackingMode = settings.trackingMode;
    end

    if obj.isInitialized && settings.includeEyeOpennessInGaze~=obj.settings.includeEyeOpennessInGaze
        obj.configureEyeOpenness(settings.includeEyeOpennessInGaze);
    end
    % handle other settings
    if obj.isInitialized
        % only a subset of settings is allowed. Overwrite those
        % that are not allowed to be changed so that we are certain
        % they do exist in the input and have not been tampered
        % with
        cantTouch = obj.getDisAllowedOptions();
        for p=1:numel(cantTouch)
            settings.(cantTouch{p}) = obj.settings.(cantTouch{p});
        end

        obj.settings = settings;
    else
        defaults    = obj.getDefaults(settings.tracker);
        expected    = getStructFieldsString(defaults);
        input       = getStructFieldsString(settings);
        qMissing    = ~ismember(expected,input);
        qAdded      = ~ismember(input,expected);
        if any(qMissing)
            params = sprintf('\n  settings.%s',expected{qMissing});
            error('Titta: For the %s tracker, the following settings are expected, but were not provided by you:%s\nAdd these to your settings input.',settings.tracker,params);
        end
        if any(qAdded)
            params = sprintf('\n  settings.%s',input{qAdded});
            error('Titta: For the %s tracker, the following settings are not expected, but were provided by you:%s\nRemove these from your settings input.',settings.tracker,params);
        end
        obj.settings = settings;
    end

    % check requested eye calibration mode
    obj.changeAndCheckCalibEyeMode();

    % calibration point setup
    assert(isempty(settings.cal.pointPosTrackerSpace       ) || isequal(size(settings.cal.pointPosTrackerSpace       ),size(settings.cal.pointPos))       ,'settings.cal.pointPosTrackerSpace should either be empty or the same size as settings.cal.pointPos')
    if ~isempty(settings.cal.pointPosTrackerSpace)
        assert(~isequal(obj.settings.cal.pointPosTrackerSpace,obj.settings.cal.pointPos),'if settings.cal.pointPosTrackerSpace is set, it should not contain the same values as settings.cal.pointPos')
        assert(~isempty(settings.val.pointPosTrackerSpace),'If the position of calibration points is specified using settings.cal.pointPosTrackerSpace, the position of validation points in tracker space should also be specified using settings.val.pointPosTrackerSpace')
        assert(~isequal(obj.settings.val.pointPosTrackerSpace,obj.settings.val.pointPos),'if settings.val.pointPosTrackerSpace is set, it should not contain the same values as settings.val.pointPos')
    else
        assert( isempty(settings.val.pointPosTrackerSpace),'settings.val.pointPosTrackerSpace should not be specified if settings.cal.pointPosTrackerSpace is empty')
    end

    % setup colors
    obj.settings.UI.val.eyeColors               = Titta.utils.color2RGBA(obj.settings.UI.val.eyeColors);
    obj.settings.UI.val.onlineGaze.eyeColors    = Titta.utils.color2RGBA(obj.settings.UI.val.onlineGaze.eyeColors);
    obj.settings.UI.val.avg.text.eyeColors      = Titta.utils.color2RGBA(obj.settings.UI.val.avg.text.eyeColors);
    obj.settings.UI.val.hover.text.eyeColors    = Titta.utils.color2RGBA(obj.settings.UI.val.hover.text.eyeColors);
    obj.settings.UI.val.menu.text.eyeColors     = Titta.utils.color2RGBA(obj.settings.UI.val.menu.text.eyeColors);

    obj.settings.UI.setup.bgColor               = Titta.utils.color2RGBA(obj.settings.UI.setup.bgColor);
    obj.settings.UI.setup.refCircleClr          = Titta.utils.color2RGBA(obj.settings.UI.setup.refCircleClr);
    obj.settings.UI.setup.headCircleEdgeClr     = Titta.utils.color2RGBA(obj.settings.UI.setup.headCircleEdgeClr);
    obj.settings.UI.setup.headCircleFillClr     = Titta.utils.color2RGBA(obj.settings.UI.setup.headCircleFillClr);
    obj.settings.UI.setup.eyeClr                = Titta.utils.color2RGBA(obj.settings.UI.setup.eyeClr);
    obj.settings.UI.setup.eyeClrPosMissing      = Titta.utils.color2RGBA(obj.settings.UI.setup.eyeClrPosMissing);
    obj.settings.UI.setup.eyeBorderClr          = Titta.utils.color2RGBA(obj.settings.UI.setup.eyeBorderClr);
    obj.settings.UI.setup.eyeLidClr             = Titta.utils.color2RGBA(obj.settings.UI.setup.eyeLidClr);
    obj.settings.UI.setup.pupilClr              = Titta.utils.color2RGBA(obj.settings.UI.setup.pupilClr);
    obj.settings.UI.setup.crossClr              = Titta.utils.color2RGBA(obj.settings.UI.setup.crossClr);
    obj.settings.UI.setup.fixBackColor          = Titta.utils.color2RGBA(obj.settings.UI.setup.fixBackColor);
    obj.settings.UI.setup.fixFrontColor         = Titta.utils.color2RGBA(obj.settings.UI.setup.fixFrontColor);
    obj.settings.UI.setup.instruct.color        = Titta.utils.color2RGBA(obj.settings.UI.setup.instruct.color);
    obj.settings.UI.setup.menu.bgColor          = Titta.utils.color2RGBA(obj.settings.UI.setup.menu.bgColor);
    obj.settings.UI.setup.menu.itemColor        = Titta.utils.color2RGBA(obj.settings.UI.setup.menu.itemColor);
    obj.settings.UI.setup.menu.itemColorActive  = Titta.utils.color2RGBA(obj.settings.UI.setup.menu.itemColorActive);
    obj.settings.UI.setup.menu.text.color       = Titta.utils.color2RGBA(obj.settings.UI.setup.menu.text.color);
    obj.settings.UI.cal.errMsg.color            = Titta.utils.color2RGBA(obj.settings.UI.cal.errMsg.color);
    obj.settings.UI.val.bgColor                 = Titta.utils.color2RGBA(obj.settings.UI.val.bgColor);
    obj.settings.UI.val.fixBackColor            = Titta.utils.color2RGBA(obj.settings.UI.val.fixBackColor);
    obj.settings.UI.val.fixFrontColor           = Titta.utils.color2RGBA(obj.settings.UI.val.fixFrontColor);
    obj.settings.UI.val.onlineGaze.fixBackColor = Titta.utils.color2RGBA(obj.settings.UI.val.onlineGaze.fixBackColor);
    obj.settings.UI.val.onlineGaze.fixFrontColor= Titta.utils.color2RGBA(obj.settings.UI.val.onlineGaze.fixFrontColor);
    obj.settings.UI.val.avg.text.color          = Titta.utils.color2RGBA(obj.settings.UI.val.avg.text.color);
    obj.settings.UI.val.waitMsg.color           = Titta.utils.color2RGBA(obj.settings.UI.val.waitMsg.color);
    obj.settings.UI.val.hover.bgColor           = Titta.utils.color2RGBA(obj.settings.UI.val.hover.bgColor);
    obj.settings.UI.val.hover.text.color        = Titta.utils.color2RGBA(obj.settings.UI.val.hover.text.color);
    obj.settings.UI.val.menu.bgColor            = Titta.utils.color2RGBA(obj.settings.UI.val.menu.bgColor);
    obj.settings.UI.val.menu.itemColor          = Titta.utils.color2RGBA(obj.settings.UI.val.menu.itemColor);
    obj.settings.UI.val.menu.itemColorActive    = Titta.utils.color2RGBA(obj.settings.UI.val.menu.itemColorActive);
    obj.settings.UI.val.menu.text.color         = Titta.utils.color2RGBA(obj.settings.UI.val.menu.text.color);
    obj.settings.cal.bgColor                    = Titta.utils.color2RGBA(obj.settings.cal.bgColor);
    obj.settings.cal.fixBackColor               = Titta.utils.color2RGBA(obj.settings.cal.fixBackColor);
    obj.settings.cal.fixFrontColor              = Titta.utils.color2RGBA(obj.settings.cal.fixFrontColor);

    obj.settings.UI.button.setup.toggEyeIm.fillColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.toggEyeIm.fillColor);
    obj.settings.UI.button.setup.toggEyeIm.edgeColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.toggEyeIm.edgeColor);
    obj.settings.UI.button.setup.toggEyeIm.textColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.toggEyeIm.textColor);
    obj.settings.UI.button.setup.cal.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.button.setup.cal.fillColor);
    obj.settings.UI.button.setup.cal.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.button.setup.cal.edgeColor);
    obj.settings.UI.button.setup.cal.textColor      = Titta.utils.color2RGBA(obj.settings.UI.button.setup.cal.textColor);
    obj.settings.UI.button.setup.prevcal.fillColor  = Titta.utils.color2RGBA(obj.settings.UI.button.setup.prevcal.fillColor);
    obj.settings.UI.button.setup.prevcal.edgeColor  = Titta.utils.color2RGBA(obj.settings.UI.button.setup.prevcal.edgeColor);
    obj.settings.UI.button.setup.prevcal.textColor  = Titta.utils.color2RGBA(obj.settings.UI.button.setup.prevcal.textColor);
    obj.settings.UI.button.setup.changeeye.fillColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.changeeye.fillColor);
    obj.settings.UI.button.setup.changeeye.edgeColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.changeeye.edgeColor);
    obj.settings.UI.button.setup.changeeye.textColor= Titta.utils.color2RGBA(obj.settings.UI.button.setup.changeeye.textColor);
    obj.settings.UI.button.val.recal.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.recal.fillColor);
    obj.settings.UI.button.val.recal.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.recal.edgeColor);
    obj.settings.UI.button.val.recal.textColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.recal.textColor);
    obj.settings.UI.button.val.reval.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.reval.fillColor);
    obj.settings.UI.button.val.reval.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.reval.edgeColor);
    obj.settings.UI.button.val.reval.textColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.reval.textColor);
    obj.settings.UI.button.val.continue.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.continue.fillColor);
    obj.settings.UI.button.val.continue.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.continue.edgeColor);
    obj.settings.UI.button.val.continue.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.continue.textColor);
    obj.settings.UI.button.val.selcal.fillColor     = Titta.utils.color2RGBA(obj.settings.UI.button.val.selcal.fillColor);
    obj.settings.UI.button.val.selcal.edgeColor     = Titta.utils.color2RGBA(obj.settings.UI.button.val.selcal.edgeColor);
    obj.settings.UI.button.val.selcal.textColor     = Titta.utils.color2RGBA(obj.settings.UI.button.val.selcal.textColor);
    obj.settings.UI.button.val.setup.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.setup.fillColor);
    obj.settings.UI.button.val.setup.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.setup.edgeColor);
    obj.settings.UI.button.val.setup.textColor      = Titta.utils.color2RGBA(obj.settings.UI.button.val.setup.textColor);
    obj.settings.UI.button.val.toggGaze.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggGaze.fillColor);
    obj.settings.UI.button.val.toggGaze.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggGaze.edgeColor);
    obj.settings.UI.button.val.toggGaze.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggGaze.textColor);
    obj.settings.UI.button.val.toggCal.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggCal.fillColor);
    obj.settings.UI.button.val.toggCal.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggCal.edgeColor);
    obj.settings.UI.button.val.toggCal.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggCal.textColor);
    obj.settings.UI.button.val.toggPlot.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggPlot.fillColor);
    obj.settings.UI.button.val.toggPlot.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggPlot.edgeColor);
    obj.settings.UI.button.val.toggPlot.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.val.toggPlot.textColor);

    obj.settings.UI.operator.setup.bgColor                  = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.bgColor);
    obj.settings.UI.operator.setup.refCircleClr             = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.refCircleClr);
    obj.settings.UI.operator.setup.headCircleEdgeClr        = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.headCircleEdgeClr);
    obj.settings.UI.operator.setup.headCircleFillClr        = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.headCircleFillClr);
    obj.settings.UI.operator.setup.eyeClr                   = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.eyeClr);
    obj.settings.UI.operator.setup.eyeClrPosMissing         = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.eyeClrPosMissing);
    obj.settings.UI.operator.setup.eyeBorderClr             = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.eyeBorderClr);
    obj.settings.UI.operator.setup.eyeLidClr                = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.eyeLidClr);
    obj.settings.UI.operator.setup.pupilClr                 = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.pupilClr);
    obj.settings.UI.operator.setup.crossClr                 = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.crossClr);
    obj.settings.UI.operator.setup.instruct.color           = Titta.utils.color2RGBA(obj.settings.UI.operator.setup.instruct.color);
    obj.settings.UI.operator.cal.eyeColors                  = Titta.utils.color2RGBA(obj.settings.UI.operator.cal.eyeColors);
    obj.settings.UI.operator.cal.bgColor                    = Titta.utils.color2RGBA(obj.settings.UI.operator.cal.bgColor);
    obj.settings.UI.operator.cal.fixBackColor               = Titta.utils.color2RGBA(obj.settings.UI.operator.cal.fixBackColor);
    obj.settings.UI.operator.cal.fixFrontColor              = Titta.utils.color2RGBA(obj.settings.UI.operator.cal.fixFrontColor);
    obj.settings.UI.operator.val.eyeColors                  = Titta.utils.color2RGBA(obj.settings.UI.operator.val.eyeColors);
    obj.settings.UI.operator.val.bgColor                    = Titta.utils.color2RGBA(obj.settings.UI.operator.val.bgColor);
    obj.settings.UI.operator.val.fixBackColor               = Titta.utils.color2RGBA(obj.settings.UI.operator.val.fixBackColor);
    obj.settings.UI.operator.val.fixFrontColor              = Titta.utils.color2RGBA(obj.settings.UI.operator.val.fixFrontColor);
    obj.settings.UI.operator.val.onlineGaze.eyeColors       = Titta.utils.color2RGBA(obj.settings.UI.operator.val.onlineGaze.eyeColors);
    obj.settings.UI.operator.val.onlineGaze.fixBackColor    = Titta.utils.color2RGBA(obj.settings.UI.operator.val.onlineGaze.fixBackColor);
    obj.settings.UI.operator.val.onlineGaze.fixFrontColor   = Titta.utils.color2RGBA(obj.settings.UI.operator.val.onlineGaze.fixFrontColor);

    obj.settings.UI.plot.bgColor                    = Titta.utils.color2RGBA(obj.settings.UI.plot.bgColor);
    obj.settings.UI.plot.eyeColors                  = Titta.utils.color2RGBA(obj.settings.UI.plot.eyeColors);
    obj.settings.UI.plot.dotPosLine.color           = Titta.utils.color2RGBA(obj.settings.UI.plot.dotPosLine.color);
    obj.settings.UI.plot.referenceLine.color        = Titta.utils.color2RGBA(obj.settings.UI.plot.referenceLine.color);
    obj.settings.UI.plot.ax.bgColor                 = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.bgColor);
    obj.settings.UI.plot.ax.lineColor               = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.lineColor);
    obj.settings.UI.plot.ax.highlightColor          = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.highlightColor);
    obj.settings.UI.plot.ax.axisLbl.color           = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.axisLbl.color);
    obj.settings.UI.plot.ax.tickLbl.color           = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.tickLbl.color);
    obj.settings.UI.plot.ax.valLbl.color            = Titta.utils.color2RGBA(obj.settings.UI.plot.ax.valLbl.color);
    obj.settings.UI.plot.but.exit.fillColor         = Titta.utils.color2RGBA(obj.settings.UI.plot.but.exit.fillColor);
    obj.settings.UI.plot.but.exit.edgeColor         = Titta.utils.color2RGBA(obj.settings.UI.plot.but.exit.edgeColor);
    obj.settings.UI.plot.but.exit.textColor         = Titta.utils.color2RGBA(obj.settings.UI.plot.but.exit.textColor);
    obj.settings.UI.plot.but.valSel.fillColor       = Titta.utils.color2RGBA(obj.settings.UI.plot.but.valSel.fillColor);
    obj.settings.UI.plot.but.valSel.edgeColor       = Titta.utils.color2RGBA(obj.settings.UI.plot.but.valSel.edgeColor);
    obj.settings.UI.plot.but.valSel.textColor       = Titta.utils.color2RGBA(obj.settings.UI.plot.but.valSel.textColor);

    obj.settings.UI.advcal.instruct.color               = Titta.utils.color2RGBA(obj.settings.UI.advcal.instruct.color);
    obj.settings.UI.button.advcal.changeEye.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.changeEye.fillColor);
    obj.settings.UI.button.advcal.changeEye.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.changeEye.edgeColor);
    obj.settings.UI.button.advcal.changeEye.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.changeEye.textColor);
    obj.settings.UI.button.advcal.toggEyeIm.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggEyeIm.fillColor);
    obj.settings.UI.button.advcal.toggEyeIm.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggEyeIm.edgeColor);
    obj.settings.UI.button.advcal.toggEyeIm.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggEyeIm.textColor);
    obj.settings.UI.button.advcal.calval.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calval.fillColor);
    obj.settings.UI.button.advcal.calval.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calval.edgeColor);
    obj.settings.UI.button.advcal.calval.textColor      = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calval.textColor);
    obj.settings.UI.button.advcal.continue.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.continue.fillColor);
    obj.settings.UI.button.advcal.continue.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.continue.edgeColor);
    obj.settings.UI.button.advcal.continue.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.continue.textColor);
    obj.settings.UI.button.advcal.calibrate.fillColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calibrate.fillColor);
    obj.settings.UI.button.advcal.calibrate.edgeColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calibrate.edgeColor);
    obj.settings.UI.button.advcal.calibrate.textColor   = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.calibrate.textColor);
    obj.settings.UI.button.advcal.discard.fillColor     = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.discard.fillColor);
    obj.settings.UI.button.advcal.discard.edgeColor     = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.discard.edgeColor);
    obj.settings.UI.button.advcal.discard.textColor     = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.discard.textColor);
    obj.settings.UI.button.advcal.snapshot.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.snapshot.fillColor);
    obj.settings.UI.button.advcal.snapshot.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.snapshot.edgeColor);
    obj.settings.UI.button.advcal.snapshot.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.snapshot.textColor);
    obj.settings.UI.button.advcal.toggHead.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggHead.fillColor);
    obj.settings.UI.button.advcal.toggHead.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggHead.edgeColor);
    obj.settings.UI.button.advcal.toggHead.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggHead.textColor);
    obj.settings.UI.button.advcal.toggGaze.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggGaze.fillColor);
    obj.settings.UI.button.advcal.toggGaze.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggGaze.edgeColor);
    obj.settings.UI.button.advcal.toggGaze.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggGaze.textColor);
    obj.settings.UI.button.advcal.toggAuto.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggAuto.fillColor);
    obj.settings.UI.button.advcal.toggAuto.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggAuto.edgeColor);
    obj.settings.UI.button.advcal.toggAuto.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggAuto.textColor);
    obj.settings.UI.button.advcal.toggPlot.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggPlot.fillColor);
    obj.settings.UI.button.advcal.toggPlot.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggPlot.edgeColor);
    obj.settings.UI.button.advcal.toggPlot.textColor    = Titta.utils.color2RGBA(obj.settings.UI.button.advcal.toggPlot.textColor);
    obj.settings.UI.advcal.menu.bgColor                 = Titta.utils.color2RGBA(obj.settings.UI.advcal.menu.bgColor);
    obj.settings.UI.advcal.menu.itemColor               = Titta.utils.color2RGBA(obj.settings.UI.advcal.menu.itemColor);
    obj.settings.UI.advcal.menu.itemColorActive         = Titta.utils.color2RGBA(obj.settings.UI.advcal.menu.itemColorActive);
    obj.settings.UI.advcal.menu.text.color              = Titta.utils.color2RGBA(obj.settings.UI.advcal.menu.text.color);
    obj.settings.UI.advcal.menu.text.eyeColors          = Titta.utils.color2RGBA(obj.settings.UI.advcal.menu.text.eyeColors);
    obj.settings.UI.advcal.avg.text.color               = Titta.utils.color2RGBA(obj.settings.UI.advcal.avg.text.color);
    obj.settings.UI.advcal.avg.text.eyeColors           = Titta.utils.color2RGBA(obj.settings.UI.advcal.avg.text.eyeColors);
    obj.settings.UI.advcal.hover.bgColor                = Titta.utils.color2RGBA(obj.settings.UI.advcal.hover.bgColor);
    obj.settings.UI.advcal.hover.text.color             = Titta.utils.color2RGBA(obj.settings.UI.advcal.hover.text.color);
    obj.settings.UI.advcal.hover.text.eyeColors         = Titta.utils.color2RGBA(obj.settings.UI.advcal.hover.text.eyeColors);
    obj.settings.UI.advcal.onlineGaze.eyeColors         = Titta.utils.color2RGBA(obj.settings.UI.advcal.onlineGaze.eyeColors);

    obj.settings.UI.advcal.plot.bgColor                 = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.bgColor);
    obj.settings.UI.advcal.plot.eyeColors               = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.eyeColors);
    obj.settings.UI.advcal.plot.dotPosLine.color        = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.dotPosLine.color);
    obj.settings.UI.advcal.plot.referenceLine.color     = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.referenceLine.color);
    obj.settings.UI.advcal.plot.ax.bgColor              = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.bgColor);
    obj.settings.UI.advcal.plot.ax.lineColor            = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.lineColor);
    obj.settings.UI.advcal.plot.ax.highlightColor       = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.highlightColor);
    obj.settings.UI.advcal.plot.ax.axisLbl.color        = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.axisLbl.color);
    obj.settings.UI.advcal.plot.ax.tickLbl.color        = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.tickLbl.color);
    obj.settings.UI.advcal.plot.ax.valLbl.color         = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.ax.valLbl.color);
    obj.settings.UI.advcal.plot.but.exit.fillColor      = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.exit.fillColor);
    obj.settings.UI.advcal.plot.but.exit.edgeColor      = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.exit.edgeColor);
    obj.settings.UI.advcal.plot.but.exit.textColor      = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.exit.textColor);
    obj.settings.UI.advcal.plot.but.valSel.fillColor    = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.valSel.fillColor);
    obj.settings.UI.advcal.plot.but.valSel.edgeColor    = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.valSel.edgeColor);
    obj.settings.UI.advcal.plot.but.valSel.textColor    = Titta.utils.color2RGBA(obj.settings.UI.advcal.plot.but.valSel.textColor);

    obj.settings.UI.advcal.refCircleClr                 = Titta.utils.color2RGBA(obj.settings.UI.advcal.refCircleClr);
    obj.settings.UI.advcal.headCircleEdgeClr            = Titta.utils.color2RGBA(obj.settings.UI.advcal.headCircleEdgeClr);
    obj.settings.UI.advcal.headCircleFillClr            = Titta.utils.color2RGBA(obj.settings.UI.advcal.headCircleFillClr);
    obj.settings.UI.advcal.eyeClr                       = Titta.utils.color2RGBA(obj.settings.UI.advcal.eyeClr);
    obj.settings.UI.advcal.eyeClrPosMissing             = Titta.utils.color2RGBA(obj.settings.UI.advcal.eyeClrPosMissing);
    obj.settings.UI.advcal.eyeBorderClr                 = Titta.utils.color2RGBA(obj.settings.UI.advcal.eyeBorderClr);
    obj.settings.UI.advcal.eyeLidClr                    = Titta.utils.color2RGBA(obj.settings.UI.advcal.eyeLidClr);
    obj.settings.UI.advcal.pupilClr                     = Titta.utils.color2RGBA(obj.settings.UI.advcal.pupilClr);
    obj.settings.UI.advcal.crossClr                     = Titta.utils.color2RGBA(obj.settings.UI.advcal.crossClr);
    obj.settings.UI.advcal.eyeColors                    = Titta.utils.color2RGBA(obj.settings.UI.advcal.eyeColors);
    obj.settings.UI.advcal.bgColor                      = Titta.utils.color2RGBA(obj.settings.UI.advcal.bgColor);
    obj.settings.UI.advcal.fixBackColor                 = Titta.utils.color2RGBA(obj.settings.UI.advcal.fixBackColor);
    obj.settings.UI.advcal.fixFrontColor                = Titta.utils.color2RGBA(obj.settings.UI.advcal.fixFrontColor);
    obj.settings.UI.advcal.fixPoint.text.color          = Titta.utils.color2RGBA(obj.settings.UI.advcal.fixPoint.text.color);
    obj.settings.UI.advcal.participant.refCircleClr     = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.refCircleClr);
    obj.settings.UI.advcal.participant.headCircleEdgeClr= Titta.utils.color2RGBA(obj.settings.UI.advcal.headCircleEdgeClr);
    obj.settings.UI.advcal.participant.headCircleFillClr= Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.headCircleFillClr);
    obj.settings.UI.advcal.participant.eyeClr           = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.eyeClr);
    obj.settings.UI.advcal.participant.eyeClrPosMissing = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.eyeClrPosMissing);
    obj.settings.UI.advcal.participant.eyeBorderClr     = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.eyeBorderClr);
    obj.settings.UI.advcal.participant.eyeLidClr        = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.eyeLidClr);
    obj.settings.UI.advcal.participant.pupilClr         = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.pupilClr);
    obj.settings.UI.advcal.participant.crossClr         = Titta.utils.color2RGBA(obj.settings.UI.advcal.participant.crossClr);
    obj.settings.advcal.bgColor                         = Titta.utils.color2RGBA(obj.settings.advcal.bgColor);
    obj.settings.advcal.fixBackColor                    = Titta.utils.color2RGBA(obj.settings.advcal.fixBackColor);
    obj.settings.advcal.fixFrontColor                   = Titta.utils.color2RGBA(obj.settings.advcal.fixFrontColor);
end

function fieldString = getStructFieldsString(str)
fieldInfo = getStructFields(str);

% add dots
for c=size(fieldInfo,2):-1:2
    qHasField = ~cellfun(@isempty,fieldInfo(:,c));
    temp = repmat({''},size(fieldInfo,1),1);
    temp(qHasField) = {'.'};
    fieldInfo = [fieldInfo(:,1:c-1) temp fieldInfo(:,c:end)];
end

% concat per row
fieldInfo = num2cell(fieldInfo,2);
fieldString = cellfun(@(x) cat(2,x{:}),fieldInfo,'uni',false);
end

function fieldInfo = getStructFields(str)
qSubStruct  = structfun(@isstruct,str);
fieldInfo   = fieldnames(str);
if any(qSubStruct)
    idx         = find(qSubStruct);
    for p=length(idx):-1:1
        temp = getStructFields(str.(fieldInfo{idx(p),1}));
        if size(temp,2)+1>size(fieldInfo,2)
            extraCol = size(temp,2)+1-size(fieldInfo,2);
            fieldInfo = [fieldInfo repmat({''},size(fieldInfo,1),extraCol)]; %#ok<AGROW>
        end
        add = repmat(fieldInfo(idx(p),:),size(temp,1),1);
        add(:,(1:size(temp,2))+1) = temp;
        fieldInfo = [fieldInfo(1:idx(p)-1,:); add; fieldInfo(idx(p)+1:end,:)];
    end
end
end
