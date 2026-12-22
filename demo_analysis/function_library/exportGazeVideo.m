function exportGazeVideo(t,root,out,opt)
[base,scale] = trialImage(t,root,opt.showAOIs);
s = t.samples;
xy = cat(3,s(:,2:3),s(:,4:5));
if ~opt.separateEyes, xy = mean(xy,3,'omitnan'); end
xy = (xy-t.rect(1:2)).*scale;
colors = [255 40 40;40 120 255];
fps = min(opt.fps,t.hz);
assert(opt.speed>0 && fps>0)
times = t.start:1000*opt.speed/fps:t.duration;
sample = 0;
fix = 1;
writeTrialVideo(fullfile(out,t.id),fps,times(times<t.duration),@render);

    function img = render(time)
        img = base;
        if time<0
            img(:) = 127;
            img = gazeOverlay(img,(t.res/2-t.rect(1:2)).*scale,6,[0 0 0],1,false);
        end
        % Advance monotonically, retaining only the latest non-stale sample.
        while sample<size(s,1) && s(sample+1,1)<=time, sample = sample+1; end
        if sample && time-s(sample,1)<=1.5e3/t.hz
            for eye=1:size(xy,3)
                for k=sample:-1:2
                    if time-s(k-1,1)>opt.trailMs || s(k,1)-s(k-1,1)>1.5e3/t.hz, break; end
                    img = gazeOverlay(img,xy(k-1:k,:,eye),2,colors(eye,:),.6,true);
                end
                img = gazeOverlay(img,xy(sample,:,eye),10,colors(eye,:),.8,false);
            end
        end
        while fix<=size(t.fix,1) && t.fix(fix,2)<=time, fix = fix+1; end
        if opt.showFixations && fix<=size(t.fix,1) && t.fix(fix,1)<=time
            r = 12+opt.growFixations*sqrt(time-t.fix(fix,1));
            pos = (t.fix(fix,3:4)-t.rect(1:2)).*scale;
            img = gazeOverlay(img,pos,r,[0 255 60],.45,false);
        end
        if opt.timecode, img = frameLabel(img,sprintf('%.2f s',time/1000)); end
    end
end
