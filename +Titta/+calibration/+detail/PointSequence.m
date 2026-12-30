% This class is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta or this class, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8

classdef PointSequence < handle
% Sequence of calibration or validation points of Titta.calibrate. Internal.
%
% This class decides which point is next, when data collection for a point may
% start, and whether a point is tried again. It also keeps the record of the
% points that were shown. It does not draw, does not talk to the eye tracker,
% and does not read the keyboard or clock. Use it like this:
%
%   seq = PointSequence(points,qCal,paceTicks,autoPace,isStart)
%   each frame:
%       if seq.isDone, seq.next()       until next() returns false
%       seq.drawCommand()               command for the function that draws
%       seq.shown(flipT,tick,qReady)    after the flip
%       seq.accept(), seq.redo()        when requested by the operator
%       if seq.canCollect(tick)
%           seq.startCollecting(flipT)  if ~seq.isCollecting
%           seq.receivedResult(result)  when calibrating
%           seq.receivedData(data)      when validating
%   seq.finish(flipT)                   when the last point is removed
%
% If collecting calibration data for a point fails, it is immediately tried
% again. If that fails too, the point is shown again after all other points.
% Then again two attempts are made, for a total of four.
    properties (SetAccess=private)
        isDone          = true;     % true if done with the current point, or before the first
        isCollecting    = false;    % true if data collection started for the current point
        collectStart    = nan;      % flip time at which collection for the current point started
        % record, one row per time a point was shown. A point that is shown
        % again after failing has more than one
        pointPos        = [];       % [ID x_pix y_pix x_tracker y_tracker]
        pointTs         = [];       % [ID on off], flip times (Psychtoolbox time)
        pointStatus     = {};       % calibration: result of last collection
        gazeData        = [];       % validation: gaze data
    end
    properties (Dependent, SetAccess=private)
        point                       % struct with fields id, pos (normalized), pix and tracker for the current point. Empty before the first
    end
    properties (Access=private)
        points                      % see constructor
        isRetry                     % for each point, whether it is shown again after failing
        qCal
        paceTicks
        autoPace
        isStart
        current         = 0;        % index of the current point
        command         = '';
        isNew           = false;    % current point has not been shown yet
        isReady         = false;    % drawing function allows collecting data
        isAccepted      = false;
        readyTick       = nan;      % tick at which the point was ready
        nAttempt        = 0;        % collection attempts for the current point, since it was shown
    end

    methods
        function obj = PointSequence(points,qCal,paceTicks,autoPace,isStart)
            % points    [ID x_norm y_norm x_pix y_pix x_tracker y_tracker] for
            %           each point, in the order in which to show them
            % qCal      true for calibration, false for validation
            % paceTicks minimum number of ticks between point ready and start of
            %           data collection
            % autoPace  0: operator accepts each point, 1: only the first of a
            %           sequence, 2: none
            % isStart   whether these points are the start of a sequence. False
            %           for a validation that follows a calibration
            obj.points      = points;
            obj.isRetry     = false(size(points,1),1);
            obj.qCal        = qCal;
            obj.paceTicks   = paceTicks;
            obj.autoPace    = autoPace;
            obj.isStart     = isStart;
        end

        function p = get.point(obj)
            p = [];
            if ~obj.current, return; end
            row = obj.points(obj.current,:);
            p   = struct('id',row(1),'pos',row(2:3),'pix',row(4:5),'tracker',row(6:7));
        end

        function tf = next(obj)
            % go to next point. Returns false if there is none, the last point
            % then remains the current point
            tf = obj.current<size(obj.points,1);
            if ~tf, return; end
            obj.current         = obj.current+1;
            p                   = obj.point;
            obj.pointPos(end+1,:) = [p.id p.pix p.tracker];
            obj.pointTs (end+1,:) = [p.id nan nan];
            obj.isDone          = false;
            obj.isCollecting    = false;
            obj.nAttempt        = 0;
            obj.isNew           = true;
            obj.command         = 'new';
            obj.resetPacing();
        end

        function cmd = drawCommand(obj)
            % 'new' or 'redo' once, then 'draw'
            cmd         = obj.command;
            obj.command = 'draw';
        end

        function [nowOn,nowReady] = shown(obj,flipT,tick,qReady)
            % current point was shown. qReady is the output of the function
            % that drew it. Outputs are true for the first frame on which the
            % point is shown and the first on which it is ready, respectively.
            % For an animated target there can be several frames in between
            nowOn       = obj.isNew;
            nowReady    = qReady && ~obj.isReady;
            if nowOn
                % the flip that first shows this point also ends exposure to
                % the previous one
                if obj.current>1
                    obj.pointTs(end-1,3) = flipT;
                end
                obj.pointTs(end,2)  = flipT;
                obj.isNew           = false;
            end
            if nowReady
                obj.isReady     = true;
                obj.readyTick   = tick;
            end
        end

        function finish(obj,flipT)
            % current point was removed from the screen
            obj.pointTs(end,3) = flipT;
        end

        function accept(obj)
            % operator accepts the point
            obj.isAccepted = true;
        end

        function tf = redo(obj)
            % start over with the current point. Returns false if too late
            % because data collection already started
            tf = ~obj.isCollecting;
            if tf
                obj.command = 'redo';
                obj.resetPacing();
            end
        end

        function tf = canCollect(obj,tick)
            tf = obj.isAccepted && tick>obj.readyTick+obj.paceTicks;
        end

        function startCollecting(obj,flipT)
            % also when trying again
            obj.isCollecting    = true;
            obj.collectStart    = flipT;
            obj.nAttempt        = obj.nAttempt+1;
        end

        function qTryAgain = receivedResult(obj,result)
            % result of collecting calibration data. If qTryAgain, start
            % collecting again immediately
            qFailed     = result.status~=0;     % TOBII_RESEARCH_STATUS_OK
            qTryAgain   = qFailed && obj.nAttempt==1;
            if qTryAgain, return; end
            if qFailed && ~obj.isRetry(obj.current)
                % show once more, after the other points
                obj.points(end+1,:) = obj.points(obj.current,:);
                obj.isRetry(end+1)  = true;
            end
            obj.pointStatus{obj.current} = result;
            obj.isDone = true;
        end

        function receivedData(obj,data)
            % validation data for the current point
            if isempty(obj.gazeData)
                obj.gazeData = data;
            else
                obj.gazeData(end+1,1) = data;
            end
            obj.isDone = true;
        end

        function rec = addTo(obj,rec)
            % store what was shown in calibration or validation record
            rec.pointPos    = obj.pointPos;
            rec.pointTs     = obj.pointTs;
            if obj.qCal
                rec.pointStatus = obj.pointStatus;
            else
                rec.gazeData    = obj.gazeData;
            end
        end
    end

    methods (Access=private)
        function resetPacing(obj)
            % point has to become ready again, and be accepted if needed
            obj.isReady     = false;
            obj.readyTick   = nan;
            obj.isAccepted  = ~(obj.autoPace==0 || (obj.autoPace==1 && obj.isStart && obj.current==1));
        end
    end
end
