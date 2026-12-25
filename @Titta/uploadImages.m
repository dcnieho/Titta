function [szs,poss,eyeImageRect] = uploadImages(obj,image,szs,poss,eyeImageRect,wpnt)
    if isempty(image)
        return;
    end
    canvasSize = obj.eyeImageCanvasSize;
    [samples,reset] = Titta.latestEyeImages(image);
    % A full frame invalidates both cached regions for that camera.
    % Clear their textures, sizes and positions before uploading new images.
    for cam = find(reset)
        slots = [2*cam-1 2*cam];
        obj.closeEyeTextures(slots);
        szs(:,slots) = 0;
        poss(:,slots) = 0;
    end
    for idx = find(samples)
        p = samples(idx);
        % Flip the regionID bit in the zero-based index to get the
        % other eye from the same camera, then restore MATLAB indexing.
        otherRegionIdx = bitxor(idx-1,1)+1;
        % A full image cached by the previous batch cannot share a camera
        % with the first new ROI. A NaN position marks that full image.
        if isnan(poss(1,otherRegionIdx)) && obj.liveEyeTextures(otherRegionIdx)
            obj.closeEyeTextures(otherRegionIdx);
            poss(:,otherRegionIdx) = 0;
        end

        w = image.width(p);
        h = image.height(p);
        if iscell(image.image)
            im = image.image{p};
        else
            im = image.image(:,p);
        end
        im = reshape(im,w,h).';
        obj.closeEyeTextures(idx);
        % Mirror the image and skip mipmap generation (flag 8).
        obj.liveEyeTextures(idx) = Screen('MakeTexture',wpnt,fliplr(im),[],8);
        szs(:,idx) = [w h].';
        poss(:,idx)= [image.regionLeft(p) image.regionTop(p)].';    % store position of eye image on sensor
        if strcmp(image.type{p},'TOBII_RESEARCH_EYE_IMAGE_TYPE_FULL')
            poss(:,idx) = nan;
        end

        % update image rects
        % position eye image
        if obj.liveEyeTextures(otherRegionIdx)~=0
            % if we have a position for other region of same camera, update
            % position of both to center the constellation on the canvas
            minX    = min(poss(1,[idx otherRegionIdx]));
            rangeX  = max(poss(1,[idx otherRegionIdx])+szs(1,[idx otherRegionIdx]))-minX;
            minY    = min(poss(2,[idx otherRegionIdx]));
            rangeY  = max(poss(2,[idx otherRegionIdx])+szs(2,[idx otherRegionIdx]))-minY;
            for r=[idx otherRegionIdx]
                x = poss(1,r)-minX + (canvasSize(1)-rangeX)/2;
                y = poss(2,r)-minY + (canvasSize(2)-rangeY)/2;
                eyeImageRect(:,r) = [x y x+szs(1,r) y+szs(2,r)].';
            end
            % since leftmost on sensor is right eye (looking from other
            % perspective), mirror image positions around the middle of the
            % canvas. We want the screen to be like a mirror, with left eye
            % displayed left of the right eye on both canvasses
            eyeImageRect([1 3],[idx otherRegionIdx]) = canvasSize(1)-eyeImageRect([3 1],[idx otherRegionIdx]);
        else
            % if this is the only image, simply center it on canvas
            if isempty(canvasSize)
                % no canvas
                eyeImageRect(:,idx) = [0 0 w h].';
            else
                eyeImageRect(:,idx) = CenterRectOnPointd([0 0 w h],canvasSize(1)/2,canvasSize(2)/2);
            end
        end
    end
end
