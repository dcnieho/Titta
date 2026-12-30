function setOptions(obj,settings)
    % Change active settings
    %
    %    Titta.setOptions(SETTINGS) changes the active settings to
    %    those specified in SETTINGS. First use getOptions() to get
    %    an up-to-date settings struct, then edit the wanted
    %    settings and use this function to apply themm.
    %
    %    See also TITTA.GETOPTIONS

    % Validate everything before changing any state, so that rejected
    % settings leave both the active settings and the tracker untouched.
    if obj.isInitialized
        % only a subset of settings is allowed. Overwrite those
        % that are not allowed to be changed so that we are certain
        % they do exist in the input and have not been tampered
        % with
        cantTouch = obj.getDisAllowedOptions();
        for p=1:numel(cantTouch)
            settings.(cantTouch{p}) = obj.settings.(cantTouch{p});
        end
        expected    = getStructFieldsString(obj.settings);
    else
        expected    = getStructFieldsString(obj.getDefaults(settings.tracker));
    end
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

    % calibration point setup
    assert(isempty(settings.cal.pointPosTrackerSpace       ) || isequal(size(settings.cal.pointPosTrackerSpace       ),size(settings.cal.pointPos))       ,'settings.cal.pointPosTrackerSpace should either be empty or the same size as settings.cal.pointPos')
    assert(isempty(settings.val.pointPosTrackerSpace       ) || isequal(size(settings.val.pointPosTrackerSpace       ),size(settings.val.pointPos))       ,'settings.val.pointPosTrackerSpace should either be empty or the same size as settings.val.pointPos')
    if ~isempty(settings.cal.pointPosTrackerSpace)
        assert(~isequal(settings.cal.pointPosTrackerSpace,settings.cal.pointPos),'if settings.cal.pointPosTrackerSpace is set, it should not contain the same values as settings.cal.pointPos')
        assert(~isempty(settings.val.pointPosTrackerSpace),'If the position of calibration points is specified using settings.cal.pointPosTrackerSpace, the position of validation points in tracker space should also be specified using settings.val.pointPosTrackerSpace')
        assert(~isequal(settings.val.pointPosTrackerSpace,settings.val.pointPos),'if settings.val.pointPosTrackerSpace is set, it should not contain the same values as settings.val.pointPos')
    else
        assert( isempty(settings.val.pointPosTrackerSpace),'settings.val.pointPosTrackerSpace should not be specified if settings.cal.pointPosTrackerSpace is empty')
    end

    settings = normalizeColors(settings);

    if obj.isInitialized
        % setting frequency and tracking mode on the Titta object has
        % them changed on the eye tracker
        old = obj.settings;
        try
            configureTracker(obj,settings);
        catch ME
            % one of these was refused, undo those that were accepted
            try
                configureTracker(obj,old);
            catch ME2
                warning('Titta:setOptions:notRestored','Could not restore the previous configuration of the eye tracker: %s',ME2.message);
            end
            rethrow(ME);
        end
    end
    obj.settings = settings;
end

function configureTracker(obj,settings)
    if settings.freq ~= obj.settings.freq
        obj.frequency = settings.freq;
    end
    if ~strcmp(settings.trackingMode,obj.settings.trackingMode)
        obj.trackingMode = settings.trackingMode;
    end
    if settings.includeEyeOpennessInGaze~=obj.settings.includeEyeOpennessInGaze
        obj.configureEyeOpenness(settings.includeEyeOpennessInGaze);
    end
end

function settings = normalizeColors(settings)
    settings.UI.val.eyeColors               = Titta.utils.color2RGBA(settings.UI.val.eyeColors);
    settings.UI.val.onlineGaze.eyeColors    = Titta.utils.color2RGBA(settings.UI.val.onlineGaze.eyeColors);
    settings.UI.val.avg.text.eyeColors      = Titta.utils.color2RGBA(settings.UI.val.avg.text.eyeColors);
    settings.UI.val.hover.text.eyeColors    = Titta.utils.color2RGBA(settings.UI.val.hover.text.eyeColors);
    settings.UI.val.menu.text.eyeColors     = Titta.utils.color2RGBA(settings.UI.val.menu.text.eyeColors);

    settings.UI.setup.bgColor               = Titta.utils.color2RGBA(settings.UI.setup.bgColor);
    settings.UI.setup.refCircleClr          = Titta.utils.color2RGBA(settings.UI.setup.refCircleClr);
    settings.UI.setup.headCircleEdgeClr     = Titta.utils.color2RGBA(settings.UI.setup.headCircleEdgeClr);
    settings.UI.setup.headCircleFillClr     = Titta.utils.color2RGBA(settings.UI.setup.headCircleFillClr);
    settings.UI.setup.eyeClr                = Titta.utils.color2RGBA(settings.UI.setup.eyeClr);
    settings.UI.setup.eyeClrPosMissing      = Titta.utils.color2RGBA(settings.UI.setup.eyeClrPosMissing);
    settings.UI.setup.eyeBorderClr          = Titta.utils.color2RGBA(settings.UI.setup.eyeBorderClr);
    settings.UI.setup.eyeLidClr             = Titta.utils.color2RGBA(settings.UI.setup.eyeLidClr);
    settings.UI.setup.pupilClr              = Titta.utils.color2RGBA(settings.UI.setup.pupilClr);
    settings.UI.setup.crossClr              = Titta.utils.color2RGBA(settings.UI.setup.crossClr);
    settings.UI.setup.fixBackColor          = Titta.utils.color2RGBA(settings.UI.setup.fixBackColor);
    settings.UI.setup.fixFrontColor         = Titta.utils.color2RGBA(settings.UI.setup.fixFrontColor);
    settings.UI.setup.instruct.color        = Titta.utils.color2RGBA(settings.UI.setup.instruct.color);
    settings.UI.setup.menu.bgColor          = Titta.utils.color2RGBA(settings.UI.setup.menu.bgColor);
    settings.UI.setup.menu.itemColor        = Titta.utils.color2RGBA(settings.UI.setup.menu.itemColor);
    settings.UI.setup.menu.itemColorActive  = Titta.utils.color2RGBA(settings.UI.setup.menu.itemColorActive);
    settings.UI.setup.menu.text.color       = Titta.utils.color2RGBA(settings.UI.setup.menu.text.color);
    settings.UI.cal.errMsg.color            = Titta.utils.color2RGBA(settings.UI.cal.errMsg.color);
    settings.UI.val.bgColor                 = Titta.utils.color2RGBA(settings.UI.val.bgColor);
    settings.UI.val.fixBackColor            = Titta.utils.color2RGBA(settings.UI.val.fixBackColor);
    settings.UI.val.fixFrontColor           = Titta.utils.color2RGBA(settings.UI.val.fixFrontColor);
    settings.UI.val.onlineGaze.fixBackColor = Titta.utils.color2RGBA(settings.UI.val.onlineGaze.fixBackColor);
    settings.UI.val.onlineGaze.fixFrontColor= Titta.utils.color2RGBA(settings.UI.val.onlineGaze.fixFrontColor);
    settings.UI.val.avg.text.color          = Titta.utils.color2RGBA(settings.UI.val.avg.text.color);
    settings.UI.val.waitMsg.color           = Titta.utils.color2RGBA(settings.UI.val.waitMsg.color);
    settings.UI.val.hover.bgColor           = Titta.utils.color2RGBA(settings.UI.val.hover.bgColor);
    settings.UI.val.hover.text.color        = Titta.utils.color2RGBA(settings.UI.val.hover.text.color);
    settings.UI.val.menu.bgColor            = Titta.utils.color2RGBA(settings.UI.val.menu.bgColor);
    settings.UI.val.menu.itemColor          = Titta.utils.color2RGBA(settings.UI.val.menu.itemColor);
    settings.UI.val.menu.itemColorActive    = Titta.utils.color2RGBA(settings.UI.val.menu.itemColorActive);
    settings.UI.val.menu.text.color         = Titta.utils.color2RGBA(settings.UI.val.menu.text.color);
    settings.cal.bgColor                    = Titta.utils.color2RGBA(settings.cal.bgColor);
    settings.cal.fixBackColor               = Titta.utils.color2RGBA(settings.cal.fixBackColor);
    settings.cal.fixFrontColor              = Titta.utils.color2RGBA(settings.cal.fixFrontColor);

    settings.UI.button.setup.toggEyeIm.fillColor= Titta.utils.color2RGBA(settings.UI.button.setup.toggEyeIm.fillColor);
    settings.UI.button.setup.toggEyeIm.edgeColor= Titta.utils.color2RGBA(settings.UI.button.setup.toggEyeIm.edgeColor);
    settings.UI.button.setup.toggEyeIm.textColor= Titta.utils.color2RGBA(settings.UI.button.setup.toggEyeIm.textColor);
    settings.UI.button.setup.cal.fillColor      = Titta.utils.color2RGBA(settings.UI.button.setup.cal.fillColor);
    settings.UI.button.setup.cal.edgeColor      = Titta.utils.color2RGBA(settings.UI.button.setup.cal.edgeColor);
    settings.UI.button.setup.cal.textColor      = Titta.utils.color2RGBA(settings.UI.button.setup.cal.textColor);
    settings.UI.button.setup.prevcal.fillColor  = Titta.utils.color2RGBA(settings.UI.button.setup.prevcal.fillColor);
    settings.UI.button.setup.prevcal.edgeColor  = Titta.utils.color2RGBA(settings.UI.button.setup.prevcal.edgeColor);
    settings.UI.button.setup.prevcal.textColor  = Titta.utils.color2RGBA(settings.UI.button.setup.prevcal.textColor);
    settings.UI.button.setup.changeeye.fillColor= Titta.utils.color2RGBA(settings.UI.button.setup.changeeye.fillColor);
    settings.UI.button.setup.changeeye.edgeColor= Titta.utils.color2RGBA(settings.UI.button.setup.changeeye.edgeColor);
    settings.UI.button.setup.changeeye.textColor= Titta.utils.color2RGBA(settings.UI.button.setup.changeeye.textColor);
    settings.UI.button.val.recal.fillColor      = Titta.utils.color2RGBA(settings.UI.button.val.recal.fillColor);
    settings.UI.button.val.recal.edgeColor      = Titta.utils.color2RGBA(settings.UI.button.val.recal.edgeColor);
    settings.UI.button.val.recal.textColor      = Titta.utils.color2RGBA(settings.UI.button.val.recal.textColor);
    settings.UI.button.val.reval.fillColor      = Titta.utils.color2RGBA(settings.UI.button.val.reval.fillColor);
    settings.UI.button.val.reval.edgeColor      = Titta.utils.color2RGBA(settings.UI.button.val.reval.edgeColor);
    settings.UI.button.val.reval.textColor      = Titta.utils.color2RGBA(settings.UI.button.val.reval.textColor);
    settings.UI.button.val.continue.fillColor   = Titta.utils.color2RGBA(settings.UI.button.val.continue.fillColor);
    settings.UI.button.val.continue.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.val.continue.edgeColor);
    settings.UI.button.val.continue.textColor   = Titta.utils.color2RGBA(settings.UI.button.val.continue.textColor);
    settings.UI.button.val.selcal.fillColor     = Titta.utils.color2RGBA(settings.UI.button.val.selcal.fillColor);
    settings.UI.button.val.selcal.edgeColor     = Titta.utils.color2RGBA(settings.UI.button.val.selcal.edgeColor);
    settings.UI.button.val.selcal.textColor     = Titta.utils.color2RGBA(settings.UI.button.val.selcal.textColor);
    settings.UI.button.val.setup.fillColor      = Titta.utils.color2RGBA(settings.UI.button.val.setup.fillColor);
    settings.UI.button.val.setup.edgeColor      = Titta.utils.color2RGBA(settings.UI.button.val.setup.edgeColor);
    settings.UI.button.val.setup.textColor      = Titta.utils.color2RGBA(settings.UI.button.val.setup.textColor);
    settings.UI.button.val.toggGaze.fillColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggGaze.fillColor);
    settings.UI.button.val.toggGaze.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggGaze.edgeColor);
    settings.UI.button.val.toggGaze.textColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggGaze.textColor);
    settings.UI.button.val.toggCal.fillColor    = Titta.utils.color2RGBA(settings.UI.button.val.toggCal.fillColor);
    settings.UI.button.val.toggCal.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.val.toggCal.edgeColor);
    settings.UI.button.val.toggCal.textColor    = Titta.utils.color2RGBA(settings.UI.button.val.toggCal.textColor);
    settings.UI.button.val.toggSpace.fillColor  = Titta.utils.color2RGBA(settings.UI.button.val.toggSpace.fillColor);
    settings.UI.button.val.toggSpace.edgeColor  = Titta.utils.color2RGBA(settings.UI.button.val.toggSpace.edgeColor);
    settings.UI.button.val.toggSpace.textColor  = Titta.utils.color2RGBA(settings.UI.button.val.toggSpace.textColor);
    settings.UI.button.val.toggPlot.fillColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggPlot.fillColor);
    settings.UI.button.val.toggPlot.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggPlot.edgeColor);
    settings.UI.button.val.toggPlot.textColor   = Titta.utils.color2RGBA(settings.UI.button.val.toggPlot.textColor);

    settings.UI.operator.setup.bgColor                  = Titta.utils.color2RGBA(settings.UI.operator.setup.bgColor);
    settings.UI.operator.setup.refCircleClr             = Titta.utils.color2RGBA(settings.UI.operator.setup.refCircleClr);
    settings.UI.operator.setup.headCircleEdgeClr        = Titta.utils.color2RGBA(settings.UI.operator.setup.headCircleEdgeClr);
    settings.UI.operator.setup.headCircleFillClr        = Titta.utils.color2RGBA(settings.UI.operator.setup.headCircleFillClr);
    settings.UI.operator.setup.eyeClr                   = Titta.utils.color2RGBA(settings.UI.operator.setup.eyeClr);
    settings.UI.operator.setup.eyeClrPosMissing         = Titta.utils.color2RGBA(settings.UI.operator.setup.eyeClrPosMissing);
    settings.UI.operator.setup.eyeBorderClr             = Titta.utils.color2RGBA(settings.UI.operator.setup.eyeBorderClr);
    settings.UI.operator.setup.eyeLidClr                = Titta.utils.color2RGBA(settings.UI.operator.setup.eyeLidClr);
    settings.UI.operator.setup.pupilClr                 = Titta.utils.color2RGBA(settings.UI.operator.setup.pupilClr);
    settings.UI.operator.setup.crossClr                 = Titta.utils.color2RGBA(settings.UI.operator.setup.crossClr);
    settings.UI.operator.setup.instruct.color           = Titta.utils.color2RGBA(settings.UI.operator.setup.instruct.color);
    settings.UI.operator.cal.eyeColors                  = Titta.utils.color2RGBA(settings.UI.operator.cal.eyeColors);
    settings.UI.operator.cal.bgColor                    = Titta.utils.color2RGBA(settings.UI.operator.cal.bgColor);
    settings.UI.operator.cal.fixBackColor               = Titta.utils.color2RGBA(settings.UI.operator.cal.fixBackColor);
    settings.UI.operator.cal.fixFrontColor              = Titta.utils.color2RGBA(settings.UI.operator.cal.fixFrontColor);
    settings.UI.operator.val.eyeColors                  = Titta.utils.color2RGBA(settings.UI.operator.val.eyeColors);
    settings.UI.operator.val.bgColor                    = Titta.utils.color2RGBA(settings.UI.operator.val.bgColor);
    settings.UI.operator.val.fixBackColor               = Titta.utils.color2RGBA(settings.UI.operator.val.fixBackColor);
    settings.UI.operator.val.fixFrontColor              = Titta.utils.color2RGBA(settings.UI.operator.val.fixFrontColor);
    settings.UI.operator.val.onlineGaze.eyeColors       = Titta.utils.color2RGBA(settings.UI.operator.val.onlineGaze.eyeColors);
    settings.UI.operator.val.onlineGaze.fixBackColor    = Titta.utils.color2RGBA(settings.UI.operator.val.onlineGaze.fixBackColor);
    settings.UI.operator.val.onlineGaze.fixFrontColor   = Titta.utils.color2RGBA(settings.UI.operator.val.onlineGaze.fixFrontColor);

    settings.UI.plot.bgColor                    = Titta.utils.color2RGBA(settings.UI.plot.bgColor);
    settings.UI.plot.eyeColors                  = Titta.utils.color2RGBA(settings.UI.plot.eyeColors);
    settings.UI.plot.dotPosLine.color           = Titta.utils.color2RGBA(settings.UI.plot.dotPosLine.color);
    settings.UI.plot.referenceLine.color        = Titta.utils.color2RGBA(settings.UI.plot.referenceLine.color);
    settings.UI.plot.ax.bgColor                 = Titta.utils.color2RGBA(settings.UI.plot.ax.bgColor);
    settings.UI.plot.ax.lineColor               = Titta.utils.color2RGBA(settings.UI.plot.ax.lineColor);
    settings.UI.plot.ax.highlightColor          = Titta.utils.color2RGBA(settings.UI.plot.ax.highlightColor);
    settings.UI.plot.ax.axisLbl.color           = Titta.utils.color2RGBA(settings.UI.plot.ax.axisLbl.color);
    settings.UI.plot.ax.tickLbl.color           = Titta.utils.color2RGBA(settings.UI.plot.ax.tickLbl.color);
    settings.UI.plot.ax.valLbl.color            = Titta.utils.color2RGBA(settings.UI.plot.ax.valLbl.color);
    settings.UI.plot.but.exit.fillColor         = Titta.utils.color2RGBA(settings.UI.plot.but.exit.fillColor);
    settings.UI.plot.but.exit.edgeColor         = Titta.utils.color2RGBA(settings.UI.plot.but.exit.edgeColor);
    settings.UI.plot.but.exit.textColor         = Titta.utils.color2RGBA(settings.UI.plot.but.exit.textColor);
    settings.UI.plot.but.valSel.fillColor       = Titta.utils.color2RGBA(settings.UI.plot.but.valSel.fillColor);
    settings.UI.plot.but.valSel.edgeColor       = Titta.utils.color2RGBA(settings.UI.plot.but.valSel.edgeColor);
    settings.UI.plot.but.valSel.textColor       = Titta.utils.color2RGBA(settings.UI.plot.but.valSel.textColor);

    settings.UI.advcal.instruct.color               = Titta.utils.color2RGBA(settings.UI.advcal.instruct.color);
    settings.UI.button.advcal.changeEye.fillColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.changeEye.fillColor);
    settings.UI.button.advcal.changeEye.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.changeEye.edgeColor);
    settings.UI.button.advcal.changeEye.textColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.changeEye.textColor);
    settings.UI.button.advcal.toggEyeIm.fillColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.toggEyeIm.fillColor);
    settings.UI.button.advcal.toggEyeIm.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.toggEyeIm.edgeColor);
    settings.UI.button.advcal.toggEyeIm.textColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.toggEyeIm.textColor);
    settings.UI.button.advcal.calval.fillColor      = Titta.utils.color2RGBA(settings.UI.button.advcal.calval.fillColor);
    settings.UI.button.advcal.calval.edgeColor      = Titta.utils.color2RGBA(settings.UI.button.advcal.calval.edgeColor);
    settings.UI.button.advcal.calval.textColor      = Titta.utils.color2RGBA(settings.UI.button.advcal.calval.textColor);
    settings.UI.button.advcal.continue.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.continue.fillColor);
    settings.UI.button.advcal.continue.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.continue.edgeColor);
    settings.UI.button.advcal.continue.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.continue.textColor);
    settings.UI.button.advcal.calibrate.fillColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.calibrate.fillColor);
    settings.UI.button.advcal.calibrate.edgeColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.calibrate.edgeColor);
    settings.UI.button.advcal.calibrate.textColor   = Titta.utils.color2RGBA(settings.UI.button.advcal.calibrate.textColor);
    settings.UI.button.advcal.discard.fillColor     = Titta.utils.color2RGBA(settings.UI.button.advcal.discard.fillColor);
    settings.UI.button.advcal.discard.edgeColor     = Titta.utils.color2RGBA(settings.UI.button.advcal.discard.edgeColor);
    settings.UI.button.advcal.discard.textColor     = Titta.utils.color2RGBA(settings.UI.button.advcal.discard.textColor);
    settings.UI.button.advcal.snapshot.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.snapshot.fillColor);
    settings.UI.button.advcal.snapshot.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.snapshot.edgeColor);
    settings.UI.button.advcal.snapshot.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.snapshot.textColor);
    settings.UI.button.advcal.toggHead.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggHead.fillColor);
    settings.UI.button.advcal.toggHead.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggHead.edgeColor);
    settings.UI.button.advcal.toggHead.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggHead.textColor);
    settings.UI.button.advcal.toggGaze.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggGaze.fillColor);
    settings.UI.button.advcal.toggGaze.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggGaze.edgeColor);
    settings.UI.button.advcal.toggGaze.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggGaze.textColor);
    settings.UI.button.advcal.toggAuto.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggAuto.fillColor);
    settings.UI.button.advcal.toggAuto.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggAuto.edgeColor);
    settings.UI.button.advcal.toggAuto.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggAuto.textColor);
    settings.UI.button.advcal.toggPlot.fillColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggPlot.fillColor);
    settings.UI.button.advcal.toggPlot.edgeColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggPlot.edgeColor);
    settings.UI.button.advcal.toggPlot.textColor    = Titta.utils.color2RGBA(settings.UI.button.advcal.toggPlot.textColor);
    settings.UI.advcal.menu.bgColor                 = Titta.utils.color2RGBA(settings.UI.advcal.menu.bgColor);
    settings.UI.advcal.menu.itemColor               = Titta.utils.color2RGBA(settings.UI.advcal.menu.itemColor);
    settings.UI.advcal.menu.itemColorActive         = Titta.utils.color2RGBA(settings.UI.advcal.menu.itemColorActive);
    settings.UI.advcal.menu.text.color              = Titta.utils.color2RGBA(settings.UI.advcal.menu.text.color);
    settings.UI.advcal.menu.text.eyeColors          = Titta.utils.color2RGBA(settings.UI.advcal.menu.text.eyeColors);
    settings.UI.advcal.avg.text.color               = Titta.utils.color2RGBA(settings.UI.advcal.avg.text.color);
    settings.UI.advcal.avg.text.eyeColors           = Titta.utils.color2RGBA(settings.UI.advcal.avg.text.eyeColors);
    settings.UI.advcal.hover.bgColor                = Titta.utils.color2RGBA(settings.UI.advcal.hover.bgColor);
    settings.UI.advcal.hover.text.color             = Titta.utils.color2RGBA(settings.UI.advcal.hover.text.color);
    settings.UI.advcal.hover.text.eyeColors         = Titta.utils.color2RGBA(settings.UI.advcal.hover.text.eyeColors);
    settings.UI.advcal.onlineGaze.eyeColors         = Titta.utils.color2RGBA(settings.UI.advcal.onlineGaze.eyeColors);

    settings.UI.advcal.plot.bgColor                 = Titta.utils.color2RGBA(settings.UI.advcal.plot.bgColor);
    settings.UI.advcal.plot.eyeColors               = Titta.utils.color2RGBA(settings.UI.advcal.plot.eyeColors);
    settings.UI.advcal.plot.dotPosLine.color        = Titta.utils.color2RGBA(settings.UI.advcal.plot.dotPosLine.color);
    settings.UI.advcal.plot.referenceLine.color     = Titta.utils.color2RGBA(settings.UI.advcal.plot.referenceLine.color);
    settings.UI.advcal.plot.ax.bgColor              = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.bgColor);
    settings.UI.advcal.plot.ax.lineColor            = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.lineColor);
    settings.UI.advcal.plot.ax.highlightColor       = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.highlightColor);
    settings.UI.advcal.plot.ax.axisLbl.color        = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.axisLbl.color);
    settings.UI.advcal.plot.ax.tickLbl.color        = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.tickLbl.color);
    settings.UI.advcal.plot.ax.valLbl.color         = Titta.utils.color2RGBA(settings.UI.advcal.plot.ax.valLbl.color);
    settings.UI.advcal.plot.but.exit.fillColor      = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.exit.fillColor);
    settings.UI.advcal.plot.but.exit.edgeColor      = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.exit.edgeColor);
    settings.UI.advcal.plot.but.exit.textColor      = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.exit.textColor);
    settings.UI.advcal.plot.but.valSel.fillColor    = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.valSel.fillColor);
    settings.UI.advcal.plot.but.valSel.edgeColor    = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.valSel.edgeColor);
    settings.UI.advcal.plot.but.valSel.textColor    = Titta.utils.color2RGBA(settings.UI.advcal.plot.but.valSel.textColor);

    settings.UI.advcal.refCircleClr                 = Titta.utils.color2RGBA(settings.UI.advcal.refCircleClr);
    settings.UI.advcal.headCircleEdgeClr            = Titta.utils.color2RGBA(settings.UI.advcal.headCircleEdgeClr);
    settings.UI.advcal.headCircleFillClr            = Titta.utils.color2RGBA(settings.UI.advcal.headCircleFillClr);
    settings.UI.advcal.eyeClr                       = Titta.utils.color2RGBA(settings.UI.advcal.eyeClr);
    settings.UI.advcal.eyeClrPosMissing             = Titta.utils.color2RGBA(settings.UI.advcal.eyeClrPosMissing);
    settings.UI.advcal.eyeBorderClr                 = Titta.utils.color2RGBA(settings.UI.advcal.eyeBorderClr);
    settings.UI.advcal.eyeLidClr                    = Titta.utils.color2RGBA(settings.UI.advcal.eyeLidClr);
    settings.UI.advcal.pupilClr                     = Titta.utils.color2RGBA(settings.UI.advcal.pupilClr);
    settings.UI.advcal.crossClr                     = Titta.utils.color2RGBA(settings.UI.advcal.crossClr);
    settings.UI.advcal.eyeColors                    = Titta.utils.color2RGBA(settings.UI.advcal.eyeColors);
    settings.UI.advcal.bgColor                      = Titta.utils.color2RGBA(settings.UI.advcal.bgColor);
    settings.UI.advcal.fixBackColor                 = Titta.utils.color2RGBA(settings.UI.advcal.fixBackColor);
    settings.UI.advcal.fixFrontColor                = Titta.utils.color2RGBA(settings.UI.advcal.fixFrontColor);
    settings.UI.advcal.fixPoint.text.color          = Titta.utils.color2RGBA(settings.UI.advcal.fixPoint.text.color);
    settings.UI.advcal.participant.refCircleClr     = Titta.utils.color2RGBA(settings.UI.advcal.participant.refCircleClr);
    settings.UI.advcal.participant.headCircleEdgeClr= Titta.utils.color2RGBA(settings.UI.advcal.participant.headCircleEdgeClr);
    settings.UI.advcal.participant.headCircleFillClr= Titta.utils.color2RGBA(settings.UI.advcal.participant.headCircleFillClr);
    settings.UI.advcal.participant.eyeClr           = Titta.utils.color2RGBA(settings.UI.advcal.participant.eyeClr);
    settings.UI.advcal.participant.eyeClrPosMissing = Titta.utils.color2RGBA(settings.UI.advcal.participant.eyeClrPosMissing);
    settings.UI.advcal.participant.eyeBorderClr     = Titta.utils.color2RGBA(settings.UI.advcal.participant.eyeBorderClr);
    settings.UI.advcal.participant.eyeLidClr        = Titta.utils.color2RGBA(settings.UI.advcal.participant.eyeLidClr);
    settings.UI.advcal.participant.pupilClr         = Titta.utils.color2RGBA(settings.UI.advcal.participant.pupilClr);
    settings.UI.advcal.participant.crossClr         = Titta.utils.color2RGBA(settings.UI.advcal.participant.crossClr);
    settings.advcal.bgColor                         = Titta.utils.color2RGBA(settings.advcal.bgColor);
    settings.advcal.fixBackColor                    = Titta.utils.color2RGBA(settings.advcal.fixBackColor);
    settings.advcal.fixFrontColor                   = Titta.utils.color2RGBA(settings.advcal.fixFrontColor);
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
