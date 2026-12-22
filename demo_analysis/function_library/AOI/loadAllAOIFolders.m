function [AOI] = loadAllAOIFolders(stimdir,ext,includeFolderList,includeAOIList,threshold)
% [AOI] = loadAllAOIFolders(stimdir,ext,includeFolderList,includeAOIList,threshold)
% 
% For all stimuli, reads all AOI images and turns them into boolean masks,
% organized by stimulus

if nargin<5, threshold = []; end
if nargin<2
    ext = '';
end
if nargin>2 && ~isempty(includeFolderList) && ~iscell(includeFolderList)
    includeFolderList = {includeFolderList};
end
if nargin<4
    includeAOIList = {};
end

AOI = struct('name',{},'AOIs',{});
foldnm = FolderFromFolder(stimdir,'ssilent');

i=1;
for p=length(foldnm):-1:1
    if nargin>2 && ~isempty(includeFolderList) && ~ismember(foldnm(p).name,includeFolderList)
        continue;
    end
    AOI(i).name = foldnm(p).name;
    AOI(i).AOIs = loadAOIFolder(fullfile(stimdir, foldnm(p).name),ext,includeAOIList,threshold);
    i=i+1;
end
