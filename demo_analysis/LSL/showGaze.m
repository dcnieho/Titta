function showGaze(file)
% Compare local and remote participants in a recording from readme.m.
% FILE defaults to the most recent recording made with that demo.
here = fileparts(mfilename('fullpath'));
if nargin<1
    folder = fullfile(here,'..','..','demo_experiments','LSL');
    found = dir(fullfile(folder,'t*.mat'));
    found = found(~cellfun(@isempty,regexp({found.name},'^t(_\d+)?\.mat$','once')));
    assert(~isempty(found),'No recording found in %s',folder)
    [~,newest] = max([found.datenum]);
    file = fullfile(folder,found(newest).name);
end
showPaths = true;
saveVideo = false;
fps = 30;
originalPath = path;
restorePath = onCleanup(@() path(originalPath));
addpath(fullfile(here,'..','function_library'),fullfile(here,'..','..'));
fields = intersect(who('-file',file),{'remoteGaze','data','expt','messages','settings','calibration','remoteCalibratedEyes'});
s = load(file,fields{:});
streams = [{'local',s.data.gaze};s.remoteGaze];
labels = streams(:,1);
gazeEyes = true(numel(labels),2);
if isfield(s,'remoteCalibratedEyes')
    gazeEyes(2:end,:) = s.remoteCalibratedEyes;
    gazeEyes(~any(gazeEyes,2),:) = true;
end
colors = lines(size(streams,1));
on = find(startsWith(s.messages(:,2),'onset_'));
off = find(startsWith(s.messages(:,2),'offset_'));
assert(~isempty(on) && numel(on)==numel(off) && all(on<off) && all(off(1:end-1)<on(2:end)),...
    'Expected paired onset and offset messages')
for r=1:numel(on)
    name = extractAfter(s.messages{on(r),2},'onset_');
    assert(startsWith(s.messages{off(r),2},['offset_' name '_']),'Stimulus names differ')
    first = s.messages{on(r),1};
    last = s.messages{off(r),1};
    traces = cell(size(labels));
    figure('Name',name)
    for k=1:size(streams,1)
        g = streams{k,2};
        % LSL has already mapped source times into the recording PC clock.
        if k==1, ts = g.systemTimeStamp; else, ts = g.localSystemTimeStamp; end
        keep = ts>=first & ts<last;
        if k==1, eyes = Titta.getEyesToUse(s,ts(keep)); else, eyes = gazeEyes(k,:); end
        g.systemTimeStamp = ts(keep);
        for side={'left','right'}
            gp = g.(side{1}).gazePoint;
            g.(side{1}).gazePoint.onDisplayArea = gp.onDisplayArea(:,keep);
            g.(side{1}).gazePoint.valid = gp.valid(keep);
        end
        pos = Titta.gazePixels(g,s.expt.resolution,eyes);
        traces{k} = [double(ts(keep)-first)/1000;pos];
        for d=1:2
            subplot(2,1,d), hold on
            plot(traces{k}(1,:),pos(d,:),'Color',colors(k,:))
            if d==1, ylabel('X (px)'); else, ylabel('Y (px)'); end
        end
    end
    xlabel('Time since stimulus onset (ms)')
    legend(labels,'Interpreter','none')
    if ~showPaths && ~saveVideo, continue; end
    info = [s.expt.stim.fInfo];
    idx = find(strcmp({info.name},name),1);
    fileName = fullfile(info(idx).folder,name);
    if ~isfile(fileName), fileName = fullfile(fileparts(file),name); end
    if ~isfile(fileName)
        warning('Could not find %s for the overlay',name)
        continue
    end
    img = imread(fileName);
    if size(img,3)==1, img = repmat(img,1,1,3); end
    % The LSL demo draws the texture centred at its native size.
    origin = (s.expt.resolution(:)-[size(img,2);size(img,1)])/2;
    if showPaths
        figure('Name',name), image(img), axis image, hold on
        for k=1:numel(traces)
            plot(traces{k}(2,:)-origin(1),traces{k}(3,:)-origin(2),'Color',colors(k,:))
        end
        legend(labels,'Interpreter','none')
    end
    if saveVideo
        duration = double(last-first)/1000;
        times = 0:1000/fps:duration;
        [~,subject] = fileparts(file);
        writeTrialVideo(fullfile(here,sprintf('%s_R%03d',subject,r)),fps,times(times<duration),...
            @(time) replayFrame(img,traces,origin,colors,time));
    end
end
end

function img = replayFrame(img,traces,origin,colors,time)
for k=1:numel(traces)
    trace = traces{k};
    i = find(trace(1,:)<=time,1,'last');
    if isempty(i) || time-trace(1,i)>50, continue; end
    img = gazeOverlay(img,(trace(2:3,i)-origin).',10,255*colors(k,:),.8,false);
end
img = frameLabel(img,sprintf('%.2f s',time/1000));
end
