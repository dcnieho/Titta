function flushEvents(this)
    % Call during an intermission, or let finalizeRecording flush.
    if this.isTwoComputerSetup, this.synchronizer.doSyncIfNeeded(); end
    while this.nextEvent<=numel(this.queuedEvents)
        event = this.queuedEvents{this.nextEvent};
        this.transmit(event.request,event.times,true);
        this.nextEvent = this.nextEvent+1;
    end
    this.queuedEvents = {};
    this.nextEvent = 1;
end
