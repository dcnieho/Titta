function clr = getColorForWindow(obj,clr,wpnt)
    if obj.qFloatColorRange(obj.wpnts==wpnt)
        if iscell(clr)
            clr = cellfun(@(c) double(c)/255, clr, 'uni',false);
        else
            clr = double(clr)/255;
        end
    end
end
