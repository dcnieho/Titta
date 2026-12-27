function [szs,poss,eyeImageRect,eyeImageRectLocal] = drawOperatorScreen(obj,wpnt,pos,highlight,eyes,qShowEyeImage,eyeStartTime,szs,poss,eyeImageRect,eyeImageRectLocal)
    % get live gaze data
    nDataPoint      = ceil(obj.settings.UI.operator.gazeHistoryDuration*Titta.detail.effectiveFrequency(obj.settings));
    gazeData        = obj.buffer.peekN('gaze',nDataPoint);
    % draw eye image
    if qShowEyeImage
        % get eye image
        if ~obj.settings.cal.doRecordEyeImages
            eyeIm       = obj.buffer.consumeTimeRange('eyeImage',eyeStartTime);  % from start time onward (default third argument: now)
        else
            eyeIm       = obj.buffer.peekN('eyeImage',4);    % peek (up to) last four from end, keep them in buffer
        end
        [szs,poss,eyeImageRectLocal]  = ...
            obj.uploadImages(eyeIm,szs,poss,eyeImageRectLocal,wpnt);

        % position eye images
        eyeImageMargin = obj.settings.UI.operator.setup.eyeImageMargin;
        if isempty(obj.eyeImageCanvasSize) && (any(szs(:,1).'~=diff(reshape(eyeImageRect(:,1),2,2))) || any(szs(:,3).'~=diff(reshape(eyeImageRect(:,3),2,2))))
            % if we don't have a canvas to draw eye images on, update eye image locations if size of returned eye image changed
            eyeImageRect(:,1) = OffsetRect([0 0 szs(:,1).'],obj.scrInfo.center{2}(1)-szs(1,1)-eyeImageMargin/2,obj.scrInfo.center{2}(2)-szs(2,1)/2);
            eyeImageRect(:,3) = OffsetRect([0 0 szs(:,3).'],obj.scrInfo.center{2}(1)         +eyeImageMargin/2,obj.scrInfo.center{2}(2)-szs(2,3)/2);
            qDrawEyeValidity = false;
        elseif ~isempty(obj.eyeImageCanvasSize)
            % turn canvas-local eye image locations into screen locations
            for p=1:size(eyeImageRectLocal,2)
                camIdx = abs(ceil(p/2)-3);  % [1 2] -> 1 -> 2, [3 4] -> 2 -> 1: flip 1<->2 at end because cam 1 is right camera, cam 2 left camera

                if camIdx==1
                    canvasPossUL = [obj.scrInfo.center{2}(1)-obj.eyeImageCanvasSize(1)-eyeImageMargin/2, obj.scrInfo.center{2}(2)-obj.eyeImageCanvasSize(2)/2].';
                else
                    canvasPossUL = [obj.scrInfo.center{2}(1)+eyeImageMargin/2                          , obj.scrInfo.center{2}(2)-obj.eyeImageCanvasSize(2)/2].';
                end

                eyeImageRect(:,p) = eyeImageRectLocal(:,p)+canvasPossUL([1 2 1 2]);
            end
            qDrawEyeValidity = true;
        end
        % draw eye images
        qTex = obj.liveEyeTextures>0;
        if any(qTex)
            if qDrawEyeValidity
                validityRects   = GrowRect(eyeImageRect.',3,3).';
                if ~isempty(gazeData.systemTimeStamp)
                    qValid          = [gazeData.left.gazeOrigin.valid(end) gazeData.right.gazeOrigin.valid(end)];
                else
                    qValid          = [false false];
                end
                qValid          = qValid([2 1 2 1]); % first and third are right eye, second and fourth left eye
                clrs            = zeros(3,4);
                clrs(:,qValid)  = repmat([0 120 0].',1,sum( qValid));
                clrs(:,~qValid) = repmat([150 0 0].',1,sum(~qValid));
                Screen('FillRect', wpnt(end), clrs(:,qTex), validityRects(:,qTex));
            end
            Screen('DrawTextures', wpnt(end), obj.liveEyeTextures(qTex),[],eyeImageRect(:,qTex));
        end
    end
    % draw indicator which point is being shown
    if ~isempty(highlight)
        Screen('gluDisk', wpnt,obj.getColorForWindow([255 0 0],wpnt), pos(highlight,1), pos(highlight,2), obj.settings.UI.operator.cal.fixBackSize*1.5/2);
    end
    % draw all points
    obj.drawFixationPointDefault(wpnt,[],[],pos,[],[], false,false);
    % draw live data
    clrs = {[],[]};
    if eyes(1)
        clrs{1} = obj.getColorForWindow(obj.settings.UI.operator.cal.eyeColors{1},wpnt);
    end
    if eyes(2)
        clrs{2} = obj.getColorForWindow(obj.settings.UI.operator.cal.eyeColors{2},wpnt);
    end
    Titta.ui.drawLiveData(wpnt,gazeData,obj.settings.UI.operator.gazeHistoryDuration,clrs{:},4,obj.scrInfo.resolution{1},obj.scrInfo.sFac,obj.scrInfo.offset);    % yes, that is resolution of screen 1 on purpose, sFac and offset transform it to screen 2
end
