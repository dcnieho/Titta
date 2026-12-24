function trials = analysisTrials(root,needFix,needSamples,includeBaseline)
% Read each session once. Keep repeated presentations separate, keyed by run.
files = sessionFiles(fullfile(root,'data','mat'));
trials = struct([]);
for k=1:numel(files)
    [~,subject] = fileparts(files(k).name);
    fields = {'messages','expt','settings','systemInfo','geometry'};
    if needSamples, fields{end+1} = 'data/gaze'; end
    s = loadRecording(fullfile(files(k).folder,files(k).name),fields{:});
    [times,names] = parseMsgs(s.messages);
    info = [s.expt.stim.fInfo];
    if needSamples
        g = s.data.gaze;
        ordered = issorted(g.systemTimeStamp);
        use = Titta.getEyesToUse(s,g.systemTimeStamp);
    end
    for r=1:numel(names)
        t.subject = subject;
        t.id = sprintf('%s_R%03d',subject,r);
        t.name = names{r};
        idx = find(strcmp({info.name},t.name));
        assert(isscalar(idx),'Expected one stimulus definition for %s',t.name)
        t.file = fullfile(root,'stimuli',t.name);
        if ~isfile(t.file), t.file = fullfile(info(idx).folder,t.name); end
        t.rect = reshape(s.expt.stim(idx).scrRect,1,4);
        t.res = reshape(s.expt.resolution,1,2);
        t.hz = trialFrequency(s);
        t.widthCm = s.geometry.displayArea.width/10;
        t.duration = double(times.end(r)-times.start(r))/1000;
        t.start = 0;
        if includeBaseline, t.start = double(times.fix(r)-times.start(r))/1000; end
        % Columns are start, end (ms relative to onset), x and y (screen pixels).
        t.fix = zeros(0,4);
        if needFix
            file = fullfile(root,'data','fixDet',[t.id '.mat']);
            assert(isfile(file),'Run b_detFix first. Missing %s',file)
            d = load(file,'dat');
            f = d.dat.fix;
            % Use the duration reported by I2MC for time-window clipping.
            t.fix = [f.startT(:) f.startT(:)+f.dur(:) f.xpos(:) f.ypos(:)];
            t.fix = t.fix(t.fix(:,1)<t.duration & t.fix(:,2)>t.start,:);
        end
        t.samples = zeros(0,5);
        if needSamples
            first = times.start(r);
            if includeBaseline, first = times.fix(r); end
            if ordered
                sel = lowerBound(g.systemTimeStamp,first):lowerBound(g.systemTimeStamp,times.end(r))-1;
            else
                sel = g.systemTimeStamp>=first & g.systemTimeStamp<times.end(r);
            end
            stamp = double(g.systemTimeStamp(sel)-times.start(r))/1000;
            t.samples = nan(numel(stamp),5);
            t.samples(:,1) = stamp(:);
            eyes = {'left','right'};
            for e=1:2
                if isempty(stamp), continue; end
                gp = g.(eyes{e}).gazePoint;
                xy = gp.onDisplayArea(:,sel).'.*t.res;
                valid = gp.valid(sel) & use(e,sel);
                xy(~valid(:) | ~all(isfinite(xy),2),:) = nan;
                t.samples(:,2*e:2*e+1) = xy;
            end
        end
        if isempty(trials), trials = t; else, trials(end+1) = t; end %#ok<AGROW>
    end
end
assert(~isempty(trials),'No trials found in %s',fullfile(root,'data','mat'))
end

function lo = lowerBound(stamps,t)
% First index at or after t, or one past the end.
lo = 1;
hi = numel(stamps)+1;
while lo<hi
    mid = floor((lo+hi)/2);
    if stamps(mid)<t, lo = mid+1; else, hi = mid; end
end
end
