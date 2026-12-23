function [mediaID,mediaInfo] = findMedia(this,name,throwWhenNotFound)
    if nargin<3 || isempty(throwWhenNotFound)
        throwWhenNotFound = false;
    end
    mediaID     = '';   % empty means no media with that name was found
    mediaInfo   = [];
    media = this.listMedia();
    idx = find(cellfun(@(item) strcmp(item.media_name,name),media),1);
    if ~isempty(idx)
        mediaInfo = media{idx};
        mediaID = mediaInfo.media_id;
    elseif throwWhenNotFound
        error('TalkToProLab: findMedia: Media with the name ''%s'' was not found in the project that is open in Pro Lab. Use TalkToProLab.uploadMedia to upload media with that name.',name)
    end
end
