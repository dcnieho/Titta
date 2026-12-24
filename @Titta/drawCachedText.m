function drawCachedText(~,cache,rect)
    args = {};
    if nargin>2
        args = {'sx','center','sy','center','xalign','center','yalign','center','winRect',rect};
    end
    for p=1:length(cache)
        DrawFormattedText2(cache(p),args{:});
    end
end
