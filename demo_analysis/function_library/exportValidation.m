function exportValidation(session,prefix,selectedOnly,drawCalibration)
if isempty(session) || ~isfield(session,'attempt'), return; end
advanced = strcmp(session.type,'advanced');
if selectedOnly
    summary = Titta.getValidationSummary(session);
    if ~isstruct(summary), summary = table2struct(summary); end
    selected = [summary([summary.Selected]).Validation];
end
attempts = 1:numel(session.attempt);
if selectedOnly
    if isempty(session.selectedCal) || ~isfinite(session.selectedCal(1)) || session.selectedCal(1)<1, return; end
    attempts = session.selectedCal(1);
end
for i=attempts
    a = session.attempt{i};
    file = sprintf('%s_attempt%02d',prefix,i);
    if isfield(a,'val')
        % Advanced validation updates allPoints after collecting individual
        % points. For the selected calibration keep its last usable snapshot.
        for j=numel(a.val):-1:1
            if selectedOnly && ~ismember(j,selected), continue; end
            v = a.val{j};
            if isempty(v), continue; end
            if advanced
                if ~isfield(v,'allPoints') || (isfield(v,'wasCancelled') && v.wasCancelled) || ...
                        (isfield(v,'wasDiscarded') && v.wasDiscarded), continue; end
                if selectedOnly && v.whichCal~=session.selectedCal(2), continue; end
                v = v.allPoints;
            elseif v.status~=1
                continue
            end
            if ~isfield(v,'gazeData') || isempty(v.gazeData), continue; end
            plotEpisode(v,a.eye,sprintf('%s_validation%02d',file,j),false);
            if selectedOnly, break; end
        end
    end
    if ~drawCalibration || ~isfield(a,'cal'), continue; end
    if advanced
        indices = 1:numel(a.cal);
        if selectedOnly, indices = session.selectedCal(2); end
        for j=indices
            if isfinite(j) && j>0 && isfield(a.cal{j},'computeResult')
                plotEpisode(a.cal{j}.computeResult,a.eye,sprintf('%s_calibration%02d',file,j),true);
            end
        end
    elseif isfield(a.cal,'result')
        plotEpisode(a.cal.result,a.eye,[file '_calibration'],true);
    end
end
end

function plotEpisode(v,eye,file,isCal)
if isCal
    if ~isfield(v,'points') || isempty(v.points), return; end
    targets = cat(2,v.points.position).';
else
    targets = v.pointPos(:,4:5);
end
fig = figure('Visible','off','Color','white','Position',[50 50 1100 700]);
guard = onCleanup(@() close(fig));
ax = axes(fig);
hold(ax,'on')
colors = [0.85 .15 .1; .1 .35 .9];
names = {'left','right'};
summary = {};
for e=1:2
    side = names{e};
    if ~ismember(eye,{'both',side}), continue; end
    if isfield(v,'validatedEyes') && ~v.validatedEyes(e), continue; end
    label = side;
    if ~isCal && isfield(v,'acc1D')
        idx = min(e,numel(v.acc1D));
        label = sprintf('%s   accuracy %.2f deg   RMS %.2f deg   SD %.2f deg   loss %.1f%%',...
            side,v.acc1D(idx),v.RMS1D(idx),v.STD1D(idx),v.dataLoss(idx));
    end
    summary{end+1} = label; %#ok<AGROW>
    for p=1:size(targets,1)
        if isCal
            g = v.points(p).samples.(side);
            xy = g.position(:,strcmp(g.validity,'validAndUsed'));
        else
            g = v.gazeData(p).(side).gazePoint;
            xy = g.onDisplayArea(:,logical(g.valid));
        end
        xy = xy(:,all(isfinite(xy),1));
        if isempty(xy), continue; end
        plot(ax,xy(1,:),xy(2,:),'.','Color',colors(e,:))
        % Line from target to mean gaze gives the signed offset.
        endpoints = [targets(p,:);mean(xy,2).'];
        plot(ax,endpoints(:,1),endpoints(:,2),'-','Color',colors(e,:),'LineWidth',2)
    end
end
plot(ax,targets(:,1),targets(:,2),'ko','LineWidth',1.5)
axis(ax,[0 1 0 1])
set(ax,'YDir','reverse')
xlabel(ax,'Normalized tracker x (left eye red, right eye blue)')
ylabel(ax,'Normalized tracker y')
[~,name] = fileparts(file);
title(ax,[{name} summary],'Interpreter','none')
print(fig,[file '.png'],'-dpng','-r120')
end
