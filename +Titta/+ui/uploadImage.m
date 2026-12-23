function tex = uploadImage(imdata,wpnt,scrSize,qDontScaleUp)
    % get some info about image
    tex.size  = [size(imdata,1) size(imdata,2)];
    tex.ext   = fliplr(tex.size);   % size is [y x], for rects need [x y]

    % store image data
    if nargin>1 && ~isempty(wpnt)
        % upload as PTB texture
        if Screen('ColorRange',wpnt)==1
            tex.tex = Screen('MakeTexture',wpnt,imdata,[],[],1);
        else
            imdata  = uint8(round(imdata*255));
            tex.tex = Screen('MakeTexture',wpnt,imdata);
        end
    else
        % simply pass back out
        tex.imdata = imdata;
    end

    if nargin>2 && ~isempty(scrSize)
        % find scale fac to make it fit on screen
        tex.scaleFac = min(scrSize./tex.ext);
        if nargin>3 && ~isempty(qDontScaleUp) && qDontScaleUp
            % make sure image is not scaled up (scaleFac not higher
            % than 1)
            tex.scaleFac = min(1, tex.scaleFac);
        end
        tex.scrRect = CenterRect([0 0 tex.ext].*tex.scaleFac,[0 0 scrSize]);
    end
end
