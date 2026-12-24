function [eyes,changes] = getEyesToUse(source,timestamps)
% Select eyes for gaze processing from a tracker or saved session.
% Without timestamps return [left right]. With system timestamps (us)
% return a 2-by-N logical mask. Unknown calibration permits both eyes.
% The second output lists recorded calibration state change times.
    changes = int64([]);
    history = {};
    current = [];
    active = [];
    if isa(source,'Titta')
        current = source.calibratedEyes;
        if nargin>1 || nargout>1
            history = source.calibrateHistory;
            active = source.eyeHistory;
        end
    elseif isstruct(source)
        if isfield(source,'calibration'), history = source.calibration; end
    elseif islogical(source) && numel(source)==2
        current = source;
    else
        current = Titta.eyeMask(source);
    end
    if isstruct(history), history = num2cell(history); end
    if isempty(current)
        current = recordedEyes(history,source);
    end
    eyes = logical(current(:).');
    if ~any(eyes), eyes = [true true]; end
    if nargin<2 && nargout<2, return; end

    masks = false(2,0);
    if isempty(history), history = {}; end
    if ~isempty(active), history{end+1} = struct('eyeHistory',active); end
    for k=1:numel(history)
        entry = history{k};
        if isfield(entry,'eyeHistory') && ~isempty(entry.eyeHistory)
            h = entry.eyeHistory;
            changes = [changes h.systemTimeStamp(:).']; %#ok<AGROW>
            masks = [masks h.calibratedEyes]; %#ok<AGROW>
        elseif isfield(entry,'calibratedEyes') && isfield(entry,'systemTimeStamp')
            changes(end+1) = entry.systemTimeStamp; %#ok<AGROW>
            masks(:,end+1) = entry.calibratedEyes(:); %#ok<AGROW>
        end
    end
    if isempty(changes)
        if nargin>1, eyes = repmat(eyes.',1,numel(timestamps)); end
        return
    end
    % Repeated calls start with the preceding state. At equal timestamps
    % the last SDK result wins. A change applies at the exact boundary.
    keep = [diff(changes)~=0 true];
    changes = changes(keep);
    masks = masks(:,keep);
    keep = [true any(masks(:,2:end)~=masks(:,1:end-1),1)];
    changes = changes(keep);
    masks = masks(:,keep);
    if nargin<2, return; end
    masks(:,~any(masks,1)) = true;
    idx = ones(1,numel(timestamps));
    for k=2:numel(changes)
        idx(timestamps>=changes(k)) = k;
    end
    eyes = masks(:,idx);
end

function eyes = recordedEyes(history,source)
% An old selection can identify a snapshot, but consecutive monocular
% attempts alone do not establish that both eyes were calibrated.
    eyes = [];
    for k=numel(history):-1:1
        entry = history{k};
        if isfield(entry,'calibratedEyes'), eyes = entry.calibratedEyes; return; end
        if ~isfield(entry,'selectedCal') || isempty(entry.selectedCal), continue; end
        sel = entry.selectedCal;
        if ~isfinite(sel(1)) || sel(1)<1 || ~isfield(entry,'attempt'), continue; end
        attempt = entry.attempt{sel(1)};
        if ~isfield(attempt,'cal'), break; end
        cal = attempt.cal;
        if iscell(cal)
            if numel(sel)<2 || ~(sel(2)>0), break; end
            cal = cal{sel(2)};
        end
        eyes = Titta.snapshotEyes(cal);
        if ~isempty(eyes), return; end
        break
    end
    if isfield(source,'settings'), source = source.settings; end
    if isfield(source,'calibrateEye'), eyes = Titta.eyeMask(source.calibrateEye); end
end
