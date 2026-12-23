function [ts,gaps] = flushPending(this,final)
    if this.isTwoComputerSetup, this.synchronizer.doSyncIfNeeded(); end
    % Validate the entire pending batch against acknowledged events in
    % Pro Lab time before sending anything. Keep the same clock mapping
    % on transmission, including after a partially successful flush.
    pending = this.nextEvent:numel(this.queuedEvents);
    remote = cell(size(this.queuedEvents));
    intervals = zeros(numel(pending),2,'int64');
    n = 0;
    for k=pending
        remote{k} = this.remoteTimes(this.queuedEvents{k}.times);
        if numel(remote{k})==2
            n = n+1;
            intervals(n,:) = remote{k};
        end
    end
    if n || final
        sent = this.stimTimeStamps.data;
        ts = sortrows([sent(:,3:4); intervals(1:n,:)],1);
        gaps = stimulusGaps(ts,final);
    end
    for k=pending
        event = this.queuedEvents{k};
        this.transmit(event.request,event.times,remote{k});
        this.nextEvent = k+1;
    end
    this.queuedEvents = {};
    this.nextEvent = 1;
end
