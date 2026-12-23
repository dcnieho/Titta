function flushEvents(this)
    % Call during an intermission, or let finalizeRecording flush.
    this.flushPending(false);
end
