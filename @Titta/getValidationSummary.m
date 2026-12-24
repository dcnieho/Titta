function summary = getValidationSummary(history)
    % One row per eye and completed validation, in acquisition order.
    % Accepts either calibrate[Advanced] output or data.calibration.
    % Angles are in degrees and DataLoss is a percentage. Selected marks
    % only the latest usable validation of the chosen calibration.
    if ~iscell(history), history = {history}; end
    rows = struct('Session',{},'Type',{},'Attempt',{},'Calibration',{},...
        'Validation',{},'Selected',{},'Skipped',{},'Discarded',{},'RequestedEye',{},'CalibratedEyes',{},'Eye',{},...
        'Timestamp',{},'Points',{},'Accuracy',{},'OffsetX',{},'OffsetY',{},...
        'RMS',{},'STD',{},'DataLoss',{});
    for s=1:numel(history)
        session = history{s};
        if isempty(session) || ~isfield(session,'attempt'), continue; end
        advanced = strcmp(session.type,'advanced');
        skipped = isfield(session,'wasSkipped') && session.wasSkipped;
        sel = session.selectedCal;
        for i=1:numel(session.attempt)
            attempt = session.attempt{i};
            if ~isfield(attempt,'val'), continue; end
            selected = [];
            if ~isempty(sel) && sel(1)==i
                if ~advanced
                    selected = Titta.latestValidation(attempt);
                elseif numel(sel)>1
                    selected = Titta.latestValidation(attempt,sel(2));
                end
            end
            for j=1:numel(attempt.val)
                episode = attempt.val{j};
                if isempty(episode), continue; end
                discarded = isfield(episode,'wasDiscarded') && episode.wasDiscarded;
                if isfield(episode,'wasCancelled') && episode.wasCancelled, continue; end
                cal = 1;
                if advanced
                    cal = episode.whichCal;
                    if ~isfield(episode,'allPoints'), continue; end
                    v = episode.allPoints;
                else
                    if episode.status~=1, continue; end
                    v = episode;
                end
                if ~all(isfield(v,{'acc1D','RMS1D','STD1D','dataLoss'})), continue; end
                validated = Titta.eyeMask(attempt.eye);
                if isfield(v,'validatedEyes'), validated = v.validatedEyes; end
                eyes = {'left','right'};
                eyes = eyes(validated);
                calibrated = 'unknown';
                if isfield(v,'calibratedEyes')
                    labels = {'none','left','right','both'};
                    calibrated = labels{1+v.calibratedEyes(1)+2*v.calibratedEyes(2)};
                end
                timestamp = '';
                if isfield(episode,'timestamp'), timestamp = episode.timestamp; end
                points = nan;
                if isfield(v,'pointPos'), points = size(v.pointPos,1); end
                for e=1:numel(eyes)
                    offset = [nan;nan];
                    if isfield(v,'acc2D'), offset = v.acc2D(:,e); end
                    rows(end+1) = struct('Session',s,'Type',session.type,'Attempt',i,...
                        'Calibration',cal,'Validation',j,'Selected',isequal(selected,j),'Skipped',skipped,...
                        'Discarded',discarded,'RequestedEye',attempt.eye,'CalibratedEyes',calibrated,...
                        'Eye',eyes{e},'Timestamp',timestamp,...
                        'Points',points,'Accuracy',v.acc1D(e),'OffsetX',offset(1),'OffsetY',offset(2),...
                        'RMS',v.RMS1D(e),'STD',v.STD1D(e),'DataLoss',v.dataLoss(e)); %#ok<AGROW>
                end
            end
        end
    end
    if exist('OCTAVE_VERSION','builtin')
        summary = rows;
    else
        summary = struct2table(rows(:),'AsArray',true);
    end
end
