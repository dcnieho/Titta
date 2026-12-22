function [img,scale] = trialImage(t,root,showAOIs)
% The stimulus may occupy only part of the display. Use its recorded
% presentation rectangle to map screen pixels into original image pixels.
[img,map] = imread(t.file);
if ~isempty(map), img = uint8(255*ind2rgb(img,map)); end
if isa(img,'uint16'), img = uint8(double(img)/257); end
if islogical(img), img = uint8(255*double(img)); end
if size(img,3)==1, img = repmat(img,1,1,3); end
scale = [size(img,2) size(img,1)]./(t.rect(3:4)-t.rect(1:2));
if showAOIs
    folder = fullfile(root,'AOIs',t.name);
    if ~isfolder(folder), return; end
    masks = loadAOIFolder(folder,'png');
    for j=1:numel(masks)
        m = masks(j).bool;
        assert(isequal(size(m),[size(img,1) size(img,2)]),'AOI and stimulus sizes differ')
        edge = m & conv2(double(m),ones(3),'same')<9;
        for c=1:3
            layer = img(:,:,c);
            layer(edge) = 255*(c~=1);
            img(:,:,c) = layer;
        end
    end
end
end
