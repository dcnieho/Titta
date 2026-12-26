function imageInfo = imageFrames(imageFiles)
    imageFiles = cellstr(imageFiles);
    imageInfo = cell2struct(cell(4,1,0),{'file','ext','frameIdx','info'});   % make empty struct
    for p=1:length(imageFiles)
        % get info about images
        [~,~,ext] = fileparts(imageFiles{p});
        if startsWith(ext,'.')
            ext(1) = [];
        end
        if ismember(lower(ext),{'gif','jpg','jpeg','png','tif','tiff'})
            imInfo = imfinfo(imageFiles{p});
            nImage = length(imInfo);    % gif and tiff may contain multiple images
            for f=1:nImage
                imageInfo(1,end+1) = struct('file',imageFiles{p},'ext',ext,'frameIdx',f,'info',[]); %#ok<AGROW>
                if ismember(lower(ext),{'tif','tiff'})
                    imageInfo(1,end).info = imInfo;
                else
                    imageInfo(1,end).info = imInfo(f);
                end
            end
        else
            error('Files other than gif, jpg, png and tif are not supported')
        end
    end
end
