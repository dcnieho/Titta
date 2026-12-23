function attachAOIToImage(this,mediaName,aoiName,aoiColor,vertices,tags)
    % vertices should be 2xN
    [mediaID,mediaInfo] = this.findMedia(mediaName);
    assert(~isempty(mediaID),'TalkToProLab: attachAOIToImage: no media with provided name, ''%s'' is known',mediaName)
    assert(~isempty(strfind(mediaInfo.mime_type,'image')),'TalkToProLab: attachAOIToImage: media with name ''%s'' is not an image, but a %s',mediaName,mediaInfo.mime_type)

    request = struct('operation','AddAois',...
        'media_id',mediaID);
    if nargin<6
        tags = [];
    end
    request.aois = {formatAOIForRequest(aoiName, aoiColor, vertices, 'image', tags)};   % enclose in cell so it becomes a json array
    request.merge_mode = 'replace_aois';

    % send and wait till successfully processed
    this.clientProject.send(request);
    waitForResponse(this.clientProject,'AddAois');
end
