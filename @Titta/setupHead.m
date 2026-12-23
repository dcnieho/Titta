function [head,refPos] = setupHead(obj,wpnt,objField,refSz,scrRes,fac,isParticipantScreen)
    % create head and setup looks
    if strcmp(objField,'setup')
        if isParticipantScreen
            uiSettings = obj.settings.UI.setup;
        else
            uiSettings = obj.settings.UI.operator.setup;
        end
    elseif strcmp(objField,'advcal')
        if isParticipantScreen
            uiSettings = obj.settings.UI.advcal.participant;
        else
            uiSettings = obj.settings.UI.advcal;
        end
    end
    if isfield(obj.geom,'trackBox')
        head = Titta.ui.ETHead(wpnt,obj.geom.trackBox.halfWidth,obj.geom.trackBox.halfHeight);
    else
        head = Titta.ui.ETHead(wpnt);
    end
    head.refSz              = refSz;
    head.rectWH             = scrRes*fac;
    head.headCircleFillClr  = uiSettings.headCircleFillClr;
    head.headCircleEdgeClr  = uiSettings.headCircleEdgeClr;
    head.headCircleEdgeWidth= uiSettings.headCircleEdgeWidth*fac;
    head.showYaw            = uiSettings.showYaw;
    head.showEyes           = uiSettings.showEyes;
    head.eyeClr             = uiSettings.eyeClr;
    head.eyeClrPosMissing   = uiSettings.eyeClrPosMissing;
    head.eyeBorderClr       = uiSettings.eyeBorderClr;
    head.eyeBorderWidth     = uiSettings.eyeBorderWidth;
    head.showEyeLids        = uiSettings.showEyeLids;
    head.eyeLidClr          = uiSettings.eyeLidClr;
    head.showPupils         = uiSettings.showPupils;
    head.pupilClr           = uiSettings.pupilClr;
    head.crossClr           = uiSettings.crossClr;
    head.crossEye           = (~obj.calibrateLeftEye)*1+(~obj.calibrateRightEye)*2; % will be 0, 1 or 2 (as we must calibrate at least one eye)

    % get reference position
    if isempty(obj.settings.UI.(objField).referencePos)
        obj.settings.UI.(objField).referencePos = [NaN NaN NaN];
    end
    head.referencePos       = obj.settings.UI.(objField).referencePos;

    % position reference circle on screen
    refPos          = scrRes/2*fac;
    allPosOff       = [0 0];
    if isParticipantScreen && ~isnan(obj.settings.UI.(objField).referencePos(1)) && any(obj.settings.UI.(objField).referencePos(1:2)~=0)
        scrWidth        = obj.geom.displayArea.width/10;
        scrHeight       = obj.geom.displayArea.height/10;
        pixPerCm        = mean(scrRes./[scrWidth scrHeight])*[1 -1];   % flip Y because positive UCS is upward, should be downward for drawing on screen
        allPosOff       = obj.settings.UI.(objField).referencePos(1:2).*pixPerCm*fac;
    end
    refPos          = refPos+allPosOff;
    head.allPosOff  = allPosOff;
end
