function remote = remoteTimes(this,times)
    remote = times;
    if this.isTwoComputerSetup
        % Resolve both boundaries with one clock fit. Reuse an
        % already transmitted boundary even after a later refit.
        for k=1:numel(times)
            t = times(k);
            if t==-1, continue; end
            if ~isKey(this.boundaries,t)
                this.boundaries(t) = int64(this.synchronizer.localTimeToRemote(t));
            end
            remote(k) = this.boundaries(t);
        end
    end
end
