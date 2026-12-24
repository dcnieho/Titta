function [cache,txtbounds] = repositionTextCache(~,cache,offset)
    [~,~,txtbounds,cache] = DrawFormattedText2(cache,'cacheOnly',true,'sx',offset(1),'sy',offset(2));
end
