function summary = getValidationSummary(history)
    % One row per eye and completed validation, in acquisition order.
    % Accepts either calibrate[Advanced] output or data.calibration.
    % Angles are in degrees and DataLoss is a fraction. Selected marks
    % only the latest usable validation of the chosen calibration.
    if ~iscell(history), history = {history}; end
    rows = struct('Session',{},'Type',{},'Attempt',{},'Calibration',{},...
        'Validation',{},'Selected',{},'Skipped',{},'Discarded',{},'Eye',{},...
        'Timestamp',{},'Points',{},'Accuracy',{},'OffsetX',{},'OffsetY',{},...
        'RMS',{},'STD',{},'DataLoss',{});
    for s=1:numel(history)
        session = history{s};
        if isempty(session) || ~isfield(session,'attempt'), continue; end
        advanced = strcmp(session.type,'advanced');
        skipped = isfield(session,'wasSkipped') && session.wasSkipped;
        sel = session.selectedCal;
        selectedRows = [];
        for i=1:numel(session.attempt)
            attempt = session.attempt{i};
            if ~isfield(attempt,'val'), continue; end
            for j=1:numel(attempt.val)
                episode = attempt.val{j};
                if isempty(episode), continue; end
                discarded = isfield(episode,'wasDiscarded') && episode.wasDiscarded;
                if isfield(episode,'wasCancelled') && episode.wasCancelled, continue; end
                cal = 1;
                selected = ~skipped && ~isempty(sel) && sel(1)==i;
                if advanced
                    cal = episode.whichCal;
                    selected = selected && numel(sel)>1 && sel(2)==cal;
                    % A discard can remove the last point. Do not
                    % fall back to an older, now obsolete snapshot.
                    if selected, selectedRows = []; end
                    if ~isfield(episode,'allPoints'), continue; end
                    v = episode.allPoints;
                else
                    if episode.status~=1, continue; end
                    v = episode;
                end
                if ~all(isfield(v,{'acc1D','RMS1D','STD1D','dataLoss'})), continue; end
                if strcmp(attempt.eye,'both')
                    eyes = {'left','right'};
                else
                    eyes = {attempt.eye};
                end
                timestamp = '';
                if isfield(episode,'timestamp'), timestamp = episode.timestamp; end
                points = nan;
                if isfield(v,'pointPos'), points = size(v.pointPos,1); end
                first = numel(rows)+1;
                for e=1:numel(eyes)
                    offset = [nan;nan];
                    if isfield(v,'acc2D'), offset = v.acc2D(:,e); end
                    rows(end+1) = struct('Session',s,'Type',session.type,'Attempt',i,...
                        'Calibration',cal,'Validation',j,'Selected',false,'Skipped',skipped,...
                        'Discarded',discarded,'Eye',eyes{e},'Timestamp',timestamp,...
                        'Points',points,'Accuracy',v.acc1D(e),'OffsetX',offset(1),'OffsetY',offset(2),...
                        'RMS',v.RMS1D(e),'STD',v.STD1D(e),'DataLoss',v.dataLoss(e)); %#ok<AGROW>
                end
                if selected && ~discarded, selectedRows = first:numel(rows); end
            end
        end
        for idx=selectedRows, rows(idx).Selected = true; end
    end
    if exist('OCTAVE_VERSION','builtin')
        summary = rows;
    else
        summary = struct2table(rows(:),'AsArray',true);
    end
end
