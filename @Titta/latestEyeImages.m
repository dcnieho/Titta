function [samples,reset] = latestEyeImages(image)
% Return the latest sample index for each texture slot (0 if absent).
% The SDK uses 0 for right and 1 for left for both cameraID and regionID.
% MATLAB slot = 2*cameraID + regionID + 1
%   slot   cameraID   regionID
%     1       0          0       right camera, right eye
%     2       0          1       right camera, left eye
%     3       1          0       left camera,  right eye
%     4       1          1       left camera,  left eye
samples = zeros(1,4);
reset = false(1,2);

% Scan backwards so the first sample found for each slot is the newest.
for p=numel(image.cameraID):-1:1
    cam = double(image.cameraID(p))+1;
    if reset(cam), continue; end
    slots = [2*cam-1 2*cam];
    idx = slots(double(image.regionID(p))+1);
    if strcmp(image.type{p},'TOBII_RESEARCH_EYE_IMAGE_TYPE_FULL')
        % Ignore older images from this camera. Keep the full frame only
        % if we haven't already found a newer region of interest (ROI).
        reset(cam) = true;
        if any(samples(slots)), continue; end
    end
    if samples(idx)==0, samples(idx) = p; end
    if all(samples), break; end
end
end
