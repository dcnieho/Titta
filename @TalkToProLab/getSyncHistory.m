function hist = getSyncHistory(this)
    if ~this.isTwoComputerSetup
        hist = [];
    else
        hist = this.synchronizer.getSyncHistory();
    end
end
