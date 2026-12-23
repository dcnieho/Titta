function version = getApiVersion(this,service)
    % Query one service. Defaults to the clock service.
    if nargin<2, service = 'clock'; end
    switch lower(service)
        case 'clock'
            client = this.clientClock;
        case 'project'
            client = this.clientProject;
        case 'externalpresenter'
            client = this.clientEP;
        otherwise
            error('TalkToProLab:Service','Unknown service %s',service)
    end
    client.send(struct('operation','GetApiVersion'));
    resp = waitForResponse(client,'GetApiVersion');
    version = resp.version;
end
