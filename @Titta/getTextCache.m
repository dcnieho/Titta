function [cache,txtbounds] = getTextCache(~,wpnt,text,rect,varargin)
    inputs.sx           = 0;
    inputs.xalign       = 'center';
    inputs.sy           = 0;
    inputs.yalign       = 'center';
    inputs.xlayout      = 'left';
    inputs.baseColor    = 0;
    if nargin>3 && ~isempty(rect)
        [inputs.sx,inputs.sy] = RectCenterd(rect);
    end
    for p=1:2:length(varargin)
        inputs.(varargin{p}) = varargin{p+1};
    end
    args = [fieldnames(inputs) struct2cell(inputs)].';
    % double() avoids encoding issues with, e.g., the degrees symbol
    [~,~,txtbounds,cache] = DrawFormattedText2(double(text),'win',wpnt,'cacheOnly',true,args{:});
end
