function [fix,dat] = detectFixations(dat,opt,eyes)
% Never interpolate or merge a fixation across a change of applicable eyes.
% Keep the two original eye columns for plotting, including pupil diameter.
edges = [1 find(any(eyes(:,2:end)~=eyes(:,1:end-1),1))+1 numel(dat.time)+1];
names = {'left','right'};
for e=1:2
    side = names{e};
    dat.(side).X(~eyes(e,:)) = nan;
    dat.(side).Y(~eyes(e,:)) = nan;
    dat.(side).missing = isnan(dat.(side).X) | isnan(dat.(side).Y);
end
dat.finalweights = nan(size(dat.time));
dat.average.X = mean([dat.left.X dat.right.X],2,'omitnan');
dat.average.Y = mean([dat.left.Y dat.right.Y],2,'omitnan');
dat.average.missing = dat.left.missing & dat.right.missing;
fix = struct('start',[],'end',[],'startT',[],'endT',[],'dur',[],'xpos',[],'ypos',[],...
             'RMSxy',[],'BCEA',[],'fixRangeX',[],'fixRangeY',[],'fracinterped',[]);
for k=1:numel(edges)-1
    idx = edges(k):edges(k+1)-1;
    if numel(idx)<max(2,ceil(opt.minFixDur*opt.freq/1000)), continue; end
    part = struct('time',dat.time(idx));
    for e=find(eyes(:,idx(1))).'
        side = names{e};
        part.(side).X = dat.(side).X(idx);
        part.(side).Y = dat.(side).Y(idx);
    end
    [f,part] = I2MCfunc(part,opt);
    if isfield(part,'finalweights'), dat.finalweights(idx) = part.finalweights; end
    if isempty(f) || isempty(f.start), continue; end
    % Times are already relative to the trial. Only sample indices are local.
    f.start = f.start + idx(1)-1;
    f.end = f.end + idx(1)-1;
    for field=fieldnames(f).'
        key = field{1};
        v = f.(key);
        if isscalar(v), v = repmat(v,numel(f.start),1); end
        if ~isfield(fix,key), fix.(key) = []; end
        fix.(key) = [fix.(key); v(:)];
    end
end
end
