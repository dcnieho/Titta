function remote = remoteTimes(this,times,i)
    % Convert both endpoints with one clock fit. Reuse shared timestamps
    % even if the fit changed since the preceding event was sent.
    remote = times;
    active = find(times~=-1);
    fixed = false(size(times));
    for k=active
        fixed(k) = isKey(this.boundaries,times(k));
        if fixed(k)
            remote(k) = this.boundaries(times(k));
        else
            remote(k) = this.synchronizer.localTimeToRemote(times(k));
        end
    end
    if isempty(i), return; end  % custom events may occur anywhere

    % Keep distinct local boundaries at least one microsecond apart.
    % An implicit end imposes no constraint beyond its stimulus start.
    lo = intmin('int64');
    hi = intmax('int64');
    if i>1
        prev = this.stimTimeStamps(:,i-1);
        k = 1 + (prev(2)~=-1);
        lo = prev(k+2) + int64(times(1)~=prev(k));
    end
    last = active(end);
    if i<=size(this.stimTimeStamps,2)
        next = this.stimTimeStamps(:,i);
        hi = next(3) - int64(times(last)~=next(1));
    end

    % Reserve room for an explicit end before adjusting the start.
    original = remote;
    if fixed(last), hi = min(hi,remote(last)); end
    remote(1) = min(max(remote(1),lo),hi-int64(last-1));
    if last==2
        remote(2) = min(max(remote(2),remote(1)+1),hi);
    end
    if remote(1)<lo || (last==2 && remote(2)<=remote(1)) || any(remote(fixed)~=original(fixed))
        error('TalkToProLab:NoTimestampSpace',...
            'Cannot place stimulus starting at %d us between acknowledged Pro Lab boundaries (allowed range %d to %d us).',times(1),lo,hi)
    end
    correction = max(abs(remote-original));
    if correction>1000
        warning('TalkToProLab:ClockCorrection',...
            'Adjusted stimulus starting at %d us by up to %d us to preserve timing order. Check clock synchronization.',times(1),correction)
    end
end
