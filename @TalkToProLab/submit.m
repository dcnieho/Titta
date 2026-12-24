function submit(this,request,times)
    if numel(times)==2
        % Check only the chronological neighbors before accepting a stimulus.
        % Keep the transmission queue in submission order.
        n = size(this.localStimuli,2);
        i = n+1;
        if n && times(1)<=this.localStimuli(1,n)
            i = find(this.localStimuli(1,:)>=times(1),1);
        end
        neighbors = times;
        if i>1,  neighbors = [this.localStimuli(:,i-1).'; neighbors]; end
        if i<=n, neighbors = [neighbors; this.localStimuli(:,i).']; end
        stimulusGaps(neighbors,false);

        if i<=n
            this.localStimuli(:,i+1:n+1) = this.localStimuli(:,i:n);
        end
        this.localStimuli(:,i) = times.';
    end
    this.queuedEvents{end+1} = struct('request',request,'times',times);
    if ~this.bufferEvents, this.flushEvents(); end
end
