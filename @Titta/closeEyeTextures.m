function closeEyeTextures(obj,slots)
    if nargin<2
        slots = 1:numel(obj.liveEyeTextures);
    end
    handles = obj.liveEyeTextures(slots);
    handles = handles(handles>0);
    if isempty(handles), return; end
    if nargin<2
        % During teardown Psychtoolbox may already have closed the textures.
        handles = intersect(handles,Screen('Windows'));
    end
    if ~isempty(handles), Screen('Close',handles); end
    obj.liveEyeTextures(slots) = 0;
end
