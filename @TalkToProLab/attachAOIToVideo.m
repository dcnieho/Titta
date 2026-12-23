function attachAOIToVideo(this,mediaName,aoiName,aoiColor,key_frame_vertices,tags)
    % users are responsible for correctly setting up
    % key_frame_vertices. key_frame_vertices should be a
    % struct-array, with each element containing the following
    % three fields:
    % - is_active: boolean (true/false) indicating whether the AOI
    %   is active from this frame onward (until the next key
    %   frame).
    % - time: integer (microseconds) locating the keyframe in time.
    % - vertices: vertices describing the AOI (should be 2xN
    %   matrix).
    % key_frame_vertices entries should be sorted in time.
    % example:
    % key_frame_vertices.is_active = true;
    % key_frame_vertices.time = 0;
    % key_frame_vertices.vertices = [500 600 600 500; 500 500 600 600];
    % key_frame_vertices(2).is_active = false;
    % key_frame_vertices(2).time = 1000000;
    % key_frame_vertices(2).vertices = [500 600 600 500; 500 500 600 600];
    [mediaID,mediaInfo] = this.findMedia(mediaName);
    assert(~isempty(mediaID),'TalkToProLab: attachAOIToVideo: no media with provided name, ''%s'' is known',mediaName)
    assert(~isempty(strfind(mediaInfo.mime_type,'video')),'TalkToProLab: attachAOIToVideo: media with name ''%s'' is not a video, but a %s',mediaName,mediaInfo.mime_type)

    request = struct('operation','AddAois',...
        'media_id',mediaID);
    if nargin<6
        tags = [];
    end
    request.aois = {formatAOIForRequest(aoiName, aoiColor, key_frame_vertices, 'video', tags)};   % enclose in cell so it becomes a json array
    request.merge_mode = 'replace_aois';

    % send and wait till successfully processed
    this.clientProject.send(request);
    waitForResponse(this.clientProject,'AddAois');
end
