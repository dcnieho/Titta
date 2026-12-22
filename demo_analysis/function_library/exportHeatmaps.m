function exportHeatmaps(root,opt,video)
assert(opt.distanceCm>0 && opt.sigmaDeg>0 && opt.sigmaDeg<180 && opt.scale>0)
assert(ismember(opt.source,{'samples','fixations'}),'Unknown heatmap source')
if video
    folder = 'heatmapVideos';
    assert(ismember(opt.mode,{'window','cumulative'}) && opt.windowMs>0 && opt.gridStep>=0)
    opt.normalize = strcmp(opt.mode,'cumulative');
    opt.weightDuration = true;
else
    folder = 'heatmaps';
    assert(opt.window(1)<opt.window(2),'Empty heatmap window')
end
out = fullfile(root,'results',folder);
if ~isfolder(out), mkdir(out); end
samples = strcmp(opt.source,'samples');
trials = analysisTrials(root,~samples,samples,false);
groups = string({trials.name});
if opt.perParticipant, groups = string({trials.subject})+"_"+groups; end
for name=unique(groups)
    group = trials(groups==name);
    base = trialImage(group(1),root,false);
    res = round([size(base,2) size(base,1)]*opt.scale);
    if opt.scale~=1
        base = base(round(linspace(1,size(base,1),res(2))),round(linspace(1,size(base,2),res(1))),:);
    end
    [events,sigma] = heatEvents(group,res,opt);
    opt.participantCount = numel(unique({group.subject}));
    file = fullfile(out,char(name));
    if video
        % First pass fixes the colour scale across the whole video without
        % retaining a full-resolution array for every frame.
        duration = max([group.duration]);
        times = min((1:ceil(duration*opt.fps/1000))*1000/opt.fps,duration);
        peak = 0;
        for t=times
            map = heatFrame(events,sigma,res,interval(t,opt),opt);
            peak = max(peak,max(map(:)));
        end
        writeTrialVideo(file,opt.fps,times,@render);
    else
        [map,n] = heatFrame(events,sigma,res,opt.window,opt);
        file = sprintf('%s_n%d',file,n);
        imwrite(overlay(base,map,max(map(:)),opt),[file '.png']);
        if opt.saveValues, save([file '.mat'],'map','n','opt'); end
    end
end

    function frame = render(t)
        [heat,count] = heatFrame(events,sigma,res,interval(t,opt),opt);
        frame = overlay(base,heat,peak,opt);
        if opt.timecode, frame = frameLabel(frame,sprintf('%.2f s   n=%d',t/1000,count)); end
    end
end

function win = interval(t,opt)
win = [0 t];
if strcmp(opt.mode,'window'), win(1) = max(0,t-opt.windowMs); end
end

function img = overlay(img,map,peak,opt)
if peak<=0, return; end
v = min(1,map/peak);
alpha = opt.opacity*v.*(v>=opt.threshold);
rgb = reshape(opt.colors(1+round(v(:)*(size(opt.colors,1)-1)),:),size(img));
img = uint8(double(img).*(1-alpha)+255*rgb.*alpha);
end
