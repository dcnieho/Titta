function t = localBoundary(this,ptb)
    % On Linux and macOS the clock offset is measured at conversion time.
    % A shared flip must still have one identical timestamp.
    if ispc
        t = Titta.getTimeAsSystemTime(ptb);
    else
        if ~isKey(this.localBoundaries,ptb)
            this.localBoundaries(ptb) = Titta.getTimeAsSystemTime(ptb);
        end
        t = this.localBoundaries(ptb);
    end
end
