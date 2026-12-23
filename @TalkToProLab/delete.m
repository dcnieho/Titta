function delete(this)
    % clean up connections
    this.disconnect();
    this.projectID      = '';
    this.participantID  = '';
    this.recordingID    = '';
    this.resetEvents();
end
