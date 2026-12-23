function [cache,txtbounds] = repositionTextCache(obj,cache,offset)
    if obj.usingFTGLTextRenderer
        [~,~,txtbounds,cache] = DrawFormattedText2(cache,'cacheOnly',true,'sx',offset(1),'sy',offset(2));
    else
        % offset the text to sx,sy (assumes it was centered on 0,0,
        % which is ok for current code)
        cache.px    = cache.px+sx;
        cache.py    = cache.py+sy;
        cache.bbox  = OffsetRect(cache.bbox,off(1),off(2));
        txtbounds   = cache.bbox;
    end
end
