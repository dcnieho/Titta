function imdata = loadImage(image)
    switch lower(image.ext)
        case {'jpg','jpeg','png'}
            assert(image.frameIdx==1,'Reading more than one frame from jpg or png file is not supported')
            [imdata,cmap,a] = imread(image.file);
        case {'gif'}
            [imdata,cmap]   = imread(image.file,image.frameIdx);
            % check if gif has a transparent color. If so,
            % create alpha layer
            % 1. get which color is transparent
            tIdx            = nan;
            if isfield(image.info,'TransparentColor')
                tIdx        = image.info.TransparentColor;
            end
            % 2. create the alpha layer
            if ~isempty(tIdx) && ~isnan(tIdx)
                a = imdata ~= tIdx-1;   % indexed image is zero-based, tIdx is 1-based
                a = cast(a,'like',imdata) * intmax(class(imdata));
            else
                a = [];
            end
        case {'tif','tiff'}
            [imdata,cmap,a] = imread(image.file,'Index',image.frameIdx,'Info',image.info);
    end

    % if indexed image, turn into RGB image
    if ~isempty(cmap)
        imdata = ind2rgb(imdata,cmap);
    end

    % convert to double with 0--1 range
    if isinteger(imdata)
        imdata = double(imdata)/double(intmax(class(imdata)));
    end

    % if single plane (grayscale, expand to three planes)
    if size(imdata,3)==1
        imdata = repmat(imdata,1,1,3);
    end

    % add alpha channel, if any.
    % ensure its of right type
    if islogical(a)
        a = double(a);
    elseif isinteger(a)
        a = double(a)/double(intmax(class(a)));
    end
    % add
    imdata = cat(3,imdata,a);
end
