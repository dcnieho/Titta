function resetEvents(this)
    this.localBoundaries = containers.Map('KeyType','double','ValueType','int64');
    this.stimTimeStamps = zeros(4,0,'int64');
    this.boundaries = containers.Map('KeyType','int64','ValueType','int64');
end
