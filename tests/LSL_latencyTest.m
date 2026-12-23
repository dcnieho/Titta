function result = LSL_latencyTest(sourceID,seconds,sdk,outputPrefix)
% LSL_latencyTest() compares direct SDK and loopback reception on one PC.
% Pass a remote gaze source ID to measure reception on another PC.
% Run addTittaToPath first. All timestamps in the returned tables are in us.
if nargin<1, sourceID = ''; end
if nargin<2 || isempty(seconds), seconds = 10; end
if nargin<3 || isempty(sdk), sdk = 2; end
if nargin<4, outputPrefix = ''; end
validateattributes(seconds,{'numeric'},{'scalar','finite','positive'})
clock = Titta.SDK.EyeTracker(sdk);
loopback = isempty(sourceID);
if loopback
    trackers = clock.findAllEyeTrackers();
    assert(numel(trackers)==1,'Loopback needs exactly one local eye tracker')
    clock.init(trackers(1).address);
    sender = Titta.LSL.Sender(clock,sdk);
    sender.create('gaze');
    sourceID = sender.getStreamSourceID('gaze');
    fprintf('Gaze source ID %s\n',sourceID)
    clock.start('gaze');
end
rx = Titta.LSL.Receiver(sourceID,4096,true,sdk);
info = rx.getInfo();
hz = info.nominal_srate;
assert(hz>0,'Expected gaze stream with a nominal sampling rate')
% Warm up clock synchronization and discard the startup backlog.
pause(2)
rx.consumeN();
if loopback, clock.consumeN('gaze'); end
buffer = zeros(ceil(hz*(seconds+1)),5,'int64');
direct = buffer;
nr = 0;
nd = 0;
start = tic;
while toc(start)<seconds
    if loopback
        g = clock.consumeN('gaze');
        received = clock.systemTimestamp;
        n = numel(g.deviceTimeStamp);
        if n
            direct(nd+(1:n),:) = [repmat(received,n,1) g.systemTimeStamp(:) g.systemTimeStamp(:) ...
                g.deviceTimeStamp(:) repmat(int64(n),n,1)];
            nd = nd+n;
        end
    end
    g = rx.consumeN();
    received = clock.systemTimestamp;
    n = numel(g.deviceTimeStamp);
    if n
        buffer(nr+(1:n),:) = [repmat(received,n,1) g.localSystemTimeStamp(:) g.remoteSystemTimeStamp(:) ...
            g.deviceTimeStamp(:) repmat(int64(n),n,1)];
        nr = nr+n;
    end
end
rx.stop();
assert(nr>0,'No gaze samples received from %s',sourceID)
result.lsl = summarize(buffer(1:nr,:),hz,'LSL',outputPrefix);
if loopback
    clock.stop('gaze');
    assert(nd>0,'No direct SDK samples received')
    result.sdk = summarize(direct(1:nd,:),hz,'SDK',outputPrefix);
    % Compare reception of the very same samples. This includes polling time.
    [~,i,j] = intersect(result.lsl.DeviceUs,result.sdk.DeviceUs);
    result.extraMs = double(result.lsl.ReceivedUs(i)-result.sdk.ReceivedUs(j))/1000;
    report('Additional LSL delay',result.extraMs)
end
end

function data = summarize(raw,hz,label,prefix)
data = array2table(raw,'VariableNames',{'ReceivedUs','LocalUs','SourceUs','DeviceUs','BatchSize'});
data.LatencyMs = double(data.ReceivedUs-data.LocalUs)/1000;
data.IntervalMs = [nan;double(diff(data.DeviceUs))/1000];
missing = sum(max(0,round(data.IntervalMs(2:end)*hz/1000)-1));
fprintf('%s received %d, estimated missing inside recording %d, largest batch %d\n',...
    label,height(data),missing,max(data.BatchSize))
report([label ' latency'],data.LatencyMs)
report([label ' intersample interval'],data.IntervalMs(2:end))
if ~isempty(prefix)
    writetable(data,[prefix '_' label '.tsv'],'FileType','text','Delimiter','tab')
end
end

function report(name,x)
if isempty(x), warning('No observations for %s',name); return; end
x = sort(x);
fprintf('%s (ms) median %.3f, p95 %.3f, p99 %.3f\n',name,median(x),x(ceil(.95*end)),x(ceil(.99*end)))
end
