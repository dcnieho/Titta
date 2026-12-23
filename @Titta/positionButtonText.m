function cache = positionButtonText(obj, cache, rect, previousOff)
    [sx,sy] = RectCenterd(rect);
    if obj.usingFTGLTextRenderer
        for p=1:length(cache)
            [~,~,~,cache(p)] = DrawFormattedText2(cache(p),'cacheOnly',true,'sx',sx,'sy',sy,'xalign','center','yalign','center');
        end
    else
        % offset the text to sx,sy (assumes it was centered on 0,0,
        % which is ok for current code)
        for p=1:length(cache)
            cache.px    = cache.px-previousOff(1)+sx;
            cache.py    = cache.py-previousOff(2)+sy;
            cache.bbox  = OffsetRect(cache.bbox,-previousOff(1)+sx,-previousOff(2)+sy);
        end
    end
end
