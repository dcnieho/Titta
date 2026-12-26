function AOI = formatAOIForRequest(aoiName, aoiColor, vertices, verticesMode, tags)
    % build up AOI object
    AOI = struct('name',aoiName);
    % color
    if isnumeric(aoiColor)    % else we assume its a hexadecimal string already
        % turn into RGBA so that user can provide also single gray
        % value, etc
        aoiColor = round(Titta.utils.color2RGBA(aoiColor));
        aoiColor = reshape(dec2hex(aoiColor(1:3),2).',1,[]);
    end
    AOI.color = aoiColor;
    % vertices
    switch verticesMode
        case 'image'
            AOI.key_frames{1} = formatAOIVertices(true,0,vertices,'attachAOIToImage'); % NB: time appears to be ignored for image media, but set to 0 anyway to be safe
        case 'video'
        nKeyFrames = numel(vertices);
        assert(nKeyFrames>0,'Video AOIs require at least one keyframe')
        times = double([vertices.time]);
        assert(numel(times)==nKeyFrames && all(isfinite(times)) && times(1)>=0 && all(diff(times)>0), ...
            'Keyframe times must be finite, nonnegative and strictly increasing')
        assert(all(arrayfun(@(k) size(k.vertices,2),vertices)==size(vertices(1).vertices,2)), ...
            'All keyframes of an AOI must have the same number of vertices')
            addFrame = vertices(1).time>0;
            AOI.key_frames = cell(1,nKeyFrames+addFrame);
            if addFrame
                % first key frame must be at t=0, add one
                AOI.key_frames{1} = formatAOIVertices(false,0,vertices(1).vertices,'attachAOIToVideo');
            end
            for f=1+addFrame:nKeyFrames+addFrame
                AOI.key_frames{f} = formatAOIVertices( ...
                    vertices(f-addFrame).is_active, ...
                    vertices(f-addFrame).time, ...
                    vertices(f-addFrame).vertices, ...
                    'attachAOIToVideo');
            end
        otherwise
            error('Vertex mode %s unknown', verticesMode);
    end
    % tags
    if nargin>4 && ~isempty(tags)
        if ~iscell(tags)
            tags = num2cell(tags);
        end
        for t=1:length(tags)
            if isfield(tags{t},'group_name') && isempty(tags{t}.group_name)
                tags{t} = rmfield(tags{t},'group_name');
            end
        end
        AOI.tags = tags;
    else
        AOI.tags = {};
    end
end

function key_frames = formatAOIVertices(is_active,time,vertices,functionName)
assert(isnumeric(vertices) && ismatrix(vertices) && size(vertices,1)==2 && size(vertices,2)>=3 && all(isfinite(vertices(:))),'TalkToProLab: %s: AOI vertices should be a 2xN array',functionName)
nVert = size(vertices,2);
key_frames.is_active = ~~is_active;
key_frames.seconds = double(time)/1e6;
key_frames.vertices  = repmat(struct('x',0,'y',0),1,nVert);
vertices = num2cell(round(vertices));    % Pro Lab needs whole pixels
[key_frames.vertices.x] = vertices{1,:};
[key_frames.vertices.y] = vertices{2,:};
end
