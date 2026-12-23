function disconnect(this)
    if ~isempty(this.clientClock) && this.clientClock.Status
        this.clientClock.close();
    end
    if ~isempty(this.clientProject) && this.clientProject.Status
        this.clientProject.close();
    end
    if ~isempty(this.clientEP) && this.clientEP.Status
        this.clientEP.close();
    end
end
