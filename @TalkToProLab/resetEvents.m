function resetEvents(this)
    this.localBoundaries = containers.Map('KeyType','double','ValueType','int64');
    this.stimTimeStamps = Titta.utils.simpleVec(int64([0 0 0 0]),1024);
    this.boundaries = containers.Map('KeyType','int64','ValueType','int64');
    this.localStimuli = zeros(2,0,'int64');
    this.queuedEvents = {};
    this.nextEvent = 1;
end
