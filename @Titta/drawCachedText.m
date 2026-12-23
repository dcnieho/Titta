function drawCachedText(obj,cache,rect)
    if obj.usingFTGLTextRenderer
        args = {};
        if nargin>2
            args = {'sx','center','sy','center','xalign','center','yalign','center','winRect',rect};
        end
        for p=1:length(cache)
            DrawFormattedText2(cache(p),args{:});
        end
    else
        for p=1:length(cache)
            if nargin>2
                [cx,cy] = RectCenterd(rect);
                cache(p).px = cache(p).px+cx;
                cache(p).py = cache(p).py+cy;
            end
            Titta.ui.DrawFormattedText2GDI(cache(p));
        end
    end
end
