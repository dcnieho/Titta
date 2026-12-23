function discardRecording(this)
    this.clientEP.send(struct('operation','DiscardRecording','recording_id',this.recordingID));
    waitForResponse(this.clientEP,'DiscardRecording');
    this.recordingID = '';
    this.resetEvents();
end
