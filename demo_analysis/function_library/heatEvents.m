function [events,sigma] = heatEvents(trials,res,opt)
% Columns are start/end (ms), image x/y, participant index, Gaussian
% kernel index and number of presentations for this participant.
% Trials share a stimulus but can have different display geometry and rates.
[~,~,id] = unique({trials.subject});
repeats = accumarray(id(:),1);
parts = cell(numel(trials),1);
sigma = zeros(numel(trials),2);
for j=1:numel(trials)
    t = trials(j);
    scale = res./(t.rect(3:4)-t.rect(1:2));
    sigma(j,:) = 2*opt.distanceCm*tand(opt.sigmaDeg/2)*t.res(1)/t.widthCm*scale;
    if strcmp(opt.source,'samples')
        s = t.samples;
        xy = mean(cat(3,s(:,2:3),s(:,4:5)),3,'omitnan');
        % Never carry a sample across a gap in the stream.
        stop = s(:,1)+1000/t.hz;
        stop(1:end-1) = min(stop(1:end-1),s(2:end,1));
        a = [s(:,1) stop xy];
    else
        a = t.fix;
    end
    a(:,1) = max(a(:,1),0);
    a(:,2) = min(a(:,2),t.duration);
    a = a(all(isfinite(a),2) & a(:,2)>a(:,1),:);
    a(:,3:4) = (a(:,3:4)-t.rect(1:2)).*scale;
    parts{j} = [a repmat([id(j) repeats(id(j)) sigma(j,:)],size(a,1),1)];
end
events = vertcat(parts{:});
% Group identical kernels, preserving each participant's display geometry.
[sigma,~,kernel] = unique(events(:,7:8),'rows');
events = [events(:,1:5) kernel events(:,6)];
end
