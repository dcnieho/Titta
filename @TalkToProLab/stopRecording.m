function stopRecording(this)
    this.clientEP.send(struct('operation','StopRecording'));
    waitForResponse(this.clientEP,'StopRecording');
end
