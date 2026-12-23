function EPState = getExternalPresenterState(this)
    this.clientEP.send(struct('operation','GetState'));
    resp    = waitForResponse(this.clientEP,'GetState');
    EPState = resp.state;
end
