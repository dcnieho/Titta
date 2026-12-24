function cache = positionButtonText(~, cache, rect)
    [sx,sy] = RectCenterd(rect);
    for p=1:length(cache)
        [~,~,~,cache(p)] = DrawFormattedText2(cache(p),'cacheOnly',true,'sx',sx,'sy',sy,'xalign','center','yalign','center');
    end
end
