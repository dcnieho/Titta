function [cache,txtbounds] = getTextCache(obj,wpnt,text,rect,varargin)
    inputs.sx           = 0;
    inputs.xalign       = 'center';
    inputs.sy           = 0;
    inputs.yalign       = 'center';
    inputs.xlayout      = 'left';
    inputs.baseColor    = 0;
    if nargin>3 && ~isempty(rect)
        [inputs.sx,inputs.sy] = RectCenterd(rect);
    end

    if obj.usingFTGLTextRenderer
        text = double(text);     % this seems to solve encoding issues with, e.g., degrees symbol. Doesn't work with Titta.ui.DrawFormattedText2GDI below though, so just fix it for the vast majority of users sadly...
        for p=1:2:length(varargin)
            inputs.(varargin{p}) = varargin{p+1};
        end
        args = [fieldnames(inputs) struct2cell(inputs)].';
        [~,~,txtbounds,cache] = DrawFormattedText2(text,'win',wpnt,'cacheOnly',true,args{:});
    else
        inputs.vSpacing = [];
        fs=fieldnames(inputs);
        for p=1:length(fs)
            qHasOpt = strcmp(varargin,fs{p});
            if any(qHasOpt)
                inputs.(fs{p}) = varargin{find(qHasOpt)+1};
            end
        end
        if nargin>3 && ~isempty(rect)
            inputs.sy = inputs.sy + obj.settings.UI.button.textVOff;
        end
        [~,~,txtbounds,cache] = Titta.ui.DrawFormattedText2GDI(wpnt,text,inputs.sx,inputs.xalign,inputs.sy,inputs.yalign,inputs.xlayout,inputs.baseColor,[],inputs.vSpacing,[],[],true);
    end
end
