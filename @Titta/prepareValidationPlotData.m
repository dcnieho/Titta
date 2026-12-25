function data = prepareValidationPlotData(obj,valData,forAdvanced)
    % Prepare the data shown by drawValidationDataPlots. No drawing.
    %
    % data has two views: 'all' is all gaze data collected during validation,
    % in pixels. 'off' is the data used for the validation of each point, as
    % offset from the point in degrees, with small gaps between the points.
    % Each view has:
    %   t           [1 x samples] time (s)
    %   x,y,p,o     [eyes x samples] horizontal and vertical position, pupil
    %               size and eye openness. o is only there if data.vars has it
    %   collectTs   [points x 2] interval of the data used for each point (s)
    % 'all' also has pointTs, [points x 2], when each point was on screen (s).
    % The other fields are:
    %   eyes        [left right], whether there is a row for this eye. The left
    %               eye always comes first
    %   vars        variables that there is data for, 'xyp' or 'xypo'
    %   pointIDs, pointsTrackSpace   ID and position of each point
    % data is empty if there are no gaze samples for any of the points.
    gapSize = 0.15;  % 15% gap

    if forAdvanced
        in = advancedInput(valData.allPoints,gapSize);
    else
        in = standardInput(valData);
    end
    if isempty(in)
        data = [];
        return
    end

    names       = {'left','right'};
    data.eyes   = isfield(in.allGaze,names);
    names       = names(data.eyes);
    data.vars   = 'xyp';
    % NB: openness is available for both eyes or for neither. It can be invalid
    % for one eye, its row then contains nan
    qHasOpenness= any(cellfun(@(n) isfield(in.allGaze.(n),'eyeOpenness') && any(in.allGaze.(n).eyeOpenness.available),names));
    if qHasOpenness
        data.vars = 'xypo';
    end
    data.pointIDs           = in.pointPos(:,1);
    data.pointsTrackSpace   = in.pointPos(:,4:5);
    nPoint      = size(in.pointPos,1);

    %%% 1. all gaze data, in pixels on the screen
    t0                  = in.allGaze.systemTimeStamp(1);
    data.all.t          = toSeconds(in.allGaze.systemTimeStamp-t0);
    data.all.pointTs    = in.pointTs(:,2:3) - toSeconds(t0);                % when point was on screen
    collectTs           = arrayfun(@(d) d.systemTimeStamp([1 end]),in.gaze,'uni',false);
    data.all.collectTs  = toSeconds(cat(1,collectTs{:})-t0);                % when data was collected for the point
    for e=1:length(names)
        eye = in.allGaze.(names{e});
        data.all.x(e,:) = eye.gazePoint.onDisplayArea(1,:) .* obj.scrInfo.resolution{1}(1);
        data.all.y(e,:) = eye.gazePoint.onDisplayArea(2,:) .* obj.scrInfo.resolution{1}(2);
        data.all.p(e,:) = eye.pupil.diameter;
        if qHasOpenness
            data.all.o(e,:) = eye.eyeOpenness.diameter;
        end
    end
    % cut off last bit of all validation data that lies beyond last bit used
    % for offset computation
    qRem = data.all.t>data.all.collectTs(end,2);
    for f=['t' data.vars]
        data.all.(f)(:,qRem) = [];
    end
    data.all.pointTs(end,2) = data.all.collectTs(end,2);

    %%% 2. offsets from the validation points
    % make new fake time signal to glue data together with only small gaps in
    % between
    tStart  = arrayfun(@(d) d.systemTimeStamp( 1 ),in.gaze);
    tEnd    = arrayfun(@(d) d.systemTimeStamp(end),in.gaze);
    dur     = tEnd-tStart;
    gapDur  = int64(mean(dur)*gapSize);
    parts   = struct();
    for v=nPoint:-1:1
        off             = -tStart(v) + sum([0; dur(1:v-1)]) + (v-1)*gapDur;
        parts(v).t      = toSeconds(in.gaze(v).systemTimeStamp+off);
        data.off.collectTs(v,:) = parts(v).t([1 end]);
        for e=1:length(names)
            eye             = in.gaze(v).(names{e});
            [angle,dir]     = obj.getOffsetFromPoint(eye,data.pointsTrackSpace(v,:));
            parts(v).x(e,:) = angle.*cos(dir);
            parts(v).y(e,:) = angle.*sin(dir);
            parts(v).p(e,:) = eye.pupil.diameter;
            if qHasOpenness
                parts(v).o(e,:) = eye.eyeOpenness.diameter;
            end
        end
    end
    % join, with nan in the gaps
    for f=['t' data.vars]
        joined          = [{parts.(f)}; repmat({nan(size(parts(1).(f),1),1)},1,nPoint)];
        data.off.(f)    = cat(2,joined{1:end-1});
    end
end

%%% input for the two modes. in has fields
% allGaze   all gaze data
% gaze      [points x 1] gaze data per point, only points that have samples
% pointPos  [points x 5] [ID x_pix y_pix x_tracker y_tracker]
% pointTs   [points x 3] [ID on off], time point was on screen (s)
function in = standardInput(valData)
in = pointsWithData(valData.gazeData,valData.pointPos,valData.pointTs);
if ~isempty(in)
    in.allGaze = valData.allData.gaze;
end
end

function in = advancedInput(allPoints,gapSize)
% points can be collected in any order, with any time in between. Put them in
% order of collection with only small gaps in between, as absolute placement is
% not relevant here and large whitespace just makes the plot hard to read
in = pointsWithData(allPoints.gazeData,allPoints.pointPos,[]);
if isempty(in), return; end
ts          = [arrayfun(@(d) d.systemTimeStamp(1),in.gaze) arrayfun(@(d) d.systemTimeStamp(end),in.gaze)];
[~,idx]     = sort(ts(:,1));
ts          = ts(idx,:);
in.pointPos = in.pointPos(idx,:);
in.gaze     = in.gaze(idx);
gapDur      = int64(mean(diff(ts,[],2))*gapSize);
offs        = cumsum([0; ts(1:end-1,2)+gapDur-ts(2:end,1)]);
ts          = bsxfun(@plus,ts,offs);
for p=1:length(in.gaze)
    in.gaze(p).systemTimeStamp = in.gaze(p).systemTimeStamp+offs(p);
end
in.pointTs  = [in.pointPos(:,1) toSeconds(ts)];

% join the data of all points, with a missing sample in each gap
between     = int64(mean([ts(1:end-1,2) ts(2:end,1)],2)).';
in.allGaze.systemTimeStamp = joinParts({in.gaze.systemTimeStamp},num2cell(between));
for f={'left','right'}
    if ~isfield(in.gaze,f{1}), continue; end
    eye     = [in.gaze.(f{1})];
    gp      = [eye.gazePoint];
    pupil   = [eye.pupil];
    in.allGaze.(f{1}).gazePoint.onDisplayArea   = joinParts({gp.onDisplayArea},nan(2,1));
    in.allGaze.(f{1}).pupil.diameter            = joinParts({pupil.diameter},nan);
    if isfield(eye,'eyeOpenness')
        openness = [eye.eyeOpenness];
        in.allGaze.(f{1}).eyeOpenness.available = joinParts({openness.available},false);
        in.allGaze.(f{1}).eyeOpenness.diameter  = joinParts({openness.diameter},nan);
    end
end
end

function in = pointsWithData(gaze,pointPos,pointTs)
qKeep = arrayfun(@(g) ~isempty(g.systemTimeStamp),gaze(:));
in = [];
if ~any(qKeep), return; end
in.gaze     = reshape(gaze(qKeep),[],1);
in.pointPos = pointPos(qKeep,:);
if ~isempty(pointTs)
    in.pointTs = pointTs(qKeep,:);
end
end

function out = joinParts(parts,filler)
if ~iscell(filler), filler = repmat({filler},1,length(parts)-1); end
all = [parts; [filler {[]}]];
out = [all{:}];
end

function t = toSeconds(t)
t = double(t)/1000/1000;
end
