function transmit(this,request,times,convert)
    remote = times;
    if convert && this.isTwoComputerSetup
        % Resolve both boundaries with one clock fit. Reuse an
        % already transmitted boundary even after a later refit.
        for k=1:numel(times)
            t = times(k);
            if t==-1, continue; end
            if ~isKey(this.boundaries,t)
                this.boundaries(t) = int64(this.synchronizer.localTimeToRemote(t));
            end
            remote(k) = this.boundaries(t);
        end
    end
    if isscalar(times)
        request.timestamp = remote;
    else
        request.start_timestamp = remote(1);
        if remote(2)~=-1, request.end_timestamp = remote(2); end
    end
    this.clientEP.send(request);
    waitForResponse(this.clientEP,request.operation);
    if numel(times)==2, this.stimTimeStamps.append([times remote]); end
end
