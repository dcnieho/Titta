function submit(this,request,times)
    this.queuedEvents{end+1} = struct('request',request,'times',times);
    if ~this.bufferEvents, this.flushEvents(); end
end
