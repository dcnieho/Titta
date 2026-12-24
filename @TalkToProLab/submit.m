function submit(this,request,times)
    i = [];
    if numel(times)==2
        % Check only the chronological neighbors before accepting a stimulus.
        n = size(this.stimTimeStamps,2);
        i = n+1;
        if n && times(1)<=this.stimTimeStamps(1,n)
            i = find(this.stimTimeStamps(1,:)>=times(1),1);
        end
        neighbors = times;
        if i>1,  neighbors = [this.stimTimeStamps(1:2,i-1).'; neighbors]; end
        if i<=n, neighbors = [neighbors; this.stimTimeStamps(1:2,i).']; end
        stimulusGaps(neighbors,false);
    end

    remote = times;
    if this.isTwoComputerSetup
        this.synchronizer.doSyncIfNeeded();
        remote = this.remoteTimes(times,i);
    end
    this.transmit(request,remote);

    % Only acknowledged events can constrain subsequent conversions.
    if this.isTwoComputerSetup
        for k=find(times~=-1)
            this.boundaries(times(k)) = remote(k);
        end
    end
    if ~isempty(i)
        if i<=n
            this.stimTimeStamps(:,i+1:n+1) = this.stimTimeStamps(:,i:n);
        end
        this.stimTimeStamps(:,i) = [times remote].';
    end
end
