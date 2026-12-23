function media = listMedia(this)
    % Media of different types can have different fields.
    this.clientProject.send(struct('operation','ListMedia'));
    resp = waitForResponse(this.clientProject,'ListMedia');
    media = resp.media_list;
    if ~iscell(media), media = num2cell(media); end
end
