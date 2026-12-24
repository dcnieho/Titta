function transmit(this,request,remote)
    if isscalar(remote)
        request.timestamp = remote;
    else
        request.start_timestamp = remote(1);
        if remote(2)~=-1, request.end_timestamp = remote(2); end
    end
    this.clientEP.send(request);
    waitForResponse(this.clientEP,request.operation);
end
