function [AOI] = loadAOIFolder(stimdir,ext,includeList,threshold)
% [AOI] = loadAOIFolder(stimdir)
%
% Reads all AOI images and turns them into boolean masks

% A pixel belongs to the AOI when its normalized intensity exceeds threshold.
if nargin<4 || isempty(threshold), threshold = .8; end
validateattributes(threshold,{'numeric'},{'scalar','real','>=',0,'<',1})
extrain = {};
if nargin>1 && ~isempty(ext)
    extrain = {'ssilent',ext};
end
if nargin>2 && ~isempty(includeList) && ~iscell(includeList)
    includeList = {includeList};
end

AOIpl  = FileFromFolder(stimdir,extrain{:});       % get number of AOIs for this stimulus

% filter out AOIs not in the include list, if any
for p=length(AOIpl):-1:1
    if nargin>2 && ~isempty(includeList) && ~ismember(AOIpl(p).fname,includeList)
        AOIpl(p) = [];
    end
end

% early exit if no AOIs
if isempty(AOIpl)
    AOI = [];
    return;
end

% AOI2 comes before AOI10
[~,order] = natsortfiles({AOIpl.name});
AOIpl = AOIpl(order);

% load in AOIs
for q=length(AOIpl):-1:1
    AOIplnaam       = fullfile(stimdir, AOIpl(q).name);
    
    % get type of image
    info = imfinfo(AOIplnaam);
    if strcmp(info.ColorType,'indexed')
        [a,b] = imread(AOIplnaam);
        a = ind2rgb(a,b);
    else
        a = imread(AOIplnaam);
    end
    % convert to double
    if isinteger(a)
        a = double(a)/double(intmax(class(a)));
    end
    % now convert to bool mask
    AOI(q).bool     = a;
    AOI(q).bool     = AOI(q).bool(:,:,1);
    if ~islogical(AOI(q).bool)
        AOI(q).bool = AOI(q).bool > threshold;
    end
    
    AOI(q).name     = AOIpl(q).fname;                       % AOI name
    AOI(q).fname    = AOIpl(q).name;                        % AOI name
end
