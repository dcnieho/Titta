function [mediaID,wasUploaded] = uploadMedia(this,fileNameOrArray,name)
    % name must be unique, check, and return ID if already exists
    mediaID = this.findMedia(name);
    if ~isempty(mediaID)
        wasUploaded = false;
        return
    end

    if isstring(fileNameOrArray), fileNameOrArray = char(fileNameOrArray); end
    qIsRawImage = ~ischar(fileNameOrArray);
    if qIsRawImage
        data            = fileNameOrArray;
        fileNameOrArray = [tempname() '.png'];
        temporary = onCleanup(@() removeTemporary(fileNameOrArray));
        imwrite(data,fileNameOrArray);
    else
        assert(exist(fileNameOrArray,'file')==2,'TalkToProLab: uploadMedia: provided file ''%s'' cannot be found. If you did not provide a full path, consider doing that',fileNameOrArray);
    end

    % get mime type based on extension
    [~,~,ext] = fileparts(fileNameOrArray); if ~isempty(ext) && ext(1)=='.', ext(1) = []; end
    assert(~isempty(ext),'TalkToProLab: uploadMedia: file ''%s'' does not have extension, cannot deduce mime type',fileNameOrArray);
    switch lower(ext)
        case 'bmp'
            mimeType = 'image/bmp';
        case {'jpg','jpeg'}
            mimeType = 'image/jpeg';
        case 'png'
            mimeType = 'image/png';
        case 'gif'
            mimeType = 'image/gif';
        case {'mp4','mov'}
            mimeType = 'video/mp4';
        case 'avi'
            mimeType = 'video/x-msvideo';
        otherwise
            error('TalkToProLab: uploadMedia: cannot deduce mime type from unknown extension ''%s''',ext);
    end

    % Close the file before the temporary image can be deleted, even on error.
    sendMediaFile(this.clientProject,fileNameOrArray,name,mimeType);
    % The second response confirms receipt of the complete file and supplies its media ID.
    resp        = waitForResponse(this.clientProject,'UploadMedia');
    mediaID     = resp.media_id;
    wasUploaded = true;
end

function sendMediaFile(client,file,name,mimeType)
% open file and get filesize
[fid,msg] = fopen(file,'rb');
assert(fid>=0,'Cannot open %s: %s',file,msg)
fileGuard = onCleanup(@() fclose(fid));
assert(fseek(fid,0,'eof')==0,'Could not determine media size')
sz = ftell(fid);
assert(sz>0 && fseek(fid,0,'bof')==0,'Media file is empty or not seekable')
% inform pro lab of what we're up to
request = struct('operation','UploadMedia',...
    'mime_type' , mimeType,...
    'media_name', name,...
    'media_size', int64(sz)...     % integer, a double can be encoded in exponential notation
    );
client.send(request);
% Wait for Pro Lab to accept the upload before sending binary chunks.
waitForResponse(client,'UploadMedia');
sent = 0;
while sent<sz
    chunk = fread(fid,min(65536,sz-sent),'*uint8');
    if isempty(chunk)
        client.close();
        error('TalkToProLab:Upload','Read only %d of %d bytes from %s',sent,sz,file)
    end
    client.send(chunk);
    sent = sent+numel(chunk);
end
end

function removeTemporary(file)
if isfile(file), delete(file); end
end
