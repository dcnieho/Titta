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

classdef AdvancedCalState < handle
% State and rules of the advanced calibration interface
% (Titta.calibrateAdvanced). Internal.
%
% This class owns the attempt records, point states, queues, snapshots and
% outstanding eye tracker request (there is always only one). It decides
% whether an action is allowed and does all resets. It returns requests for
% the caller to carry out:
%
%   state.perform(action)       operator action. Returns false if refused
%   state.runCommands(commands) commands from a controller
%   state.startNext()           start the next queued point, if any
%   state.beginSampling(t)      the point has been shown long enough
%   state.complete(result,...)  result of the outstanding tracker request
%   state.takeRequests()        requests to carry out, in this order
%
% Actions are structs with field type, see can().
% Requests are cell arrays:
%   {'message',str}             log a message
%   {'notify',which,stage,point,event,result}  call pointNotifyFunction in
%                               settings.advcal.(which). stage and point are
%                               passed on to the function
%   {'tracker',kind,arg}        start a tracker action. kind is the SDK action
%                               name, also in state.pending.kind until its
%                               result is passed to complete()
%   {'reenter'}                 leave and enter calibration mode, which clears
%                               the calibration on the tracker
%   {'eye',eye}                 change which eye is calibrated. Followed by
%                               reenter
%   {'calibratedEyes',mask}     the tracker now uses a calibration for these eyes
%   {'aggregate'}               compute data quality for validationData() and
%                               pass it to setValidationQuality()
%   {'drawerCleanUp'}           there is a gap in the sequence of shown points

    properties (Constant)
        % display status of a point, as used by the interface
        pointStatus = struct('failed',-1, 'none',0, 'collected',1, 'displaying',2, 'collecting',3, 'enqueued',4, 'discarding',5);
        % calibration status, as used by the interface
        calStatus   = struct('failed',-1, 'none',0, 'calibrated',1, 'calibrating',2, 'loading',3);
    end
    properties (SetAccess=private)
        attempts        = {};           % all attempt records
        kCal            = 0;            % current attempt
        calAction       = 0;            % last calibration record in current attempt
        valAction       = 0;            % last validation record in current attempt
        whichCal        = 0;            % calibration record in the current attempt that the tracker uses, 0 if none
        snapshots       = cell(0,3);    % each row is a snapshot, indices indicating 1: which attempt, 2: which cal, 3: cal history

        stage           = 'cal';        % 'cal' or 'val'
        eye                             % which eye is calibrated: 'both', 'left' or 'right'
        points                          % per stage: pos (normalized), pix (pixels) and status. status is the lasting status: -1: failed, 0: not collected, 1: collected
        collectQueue    = [];           % points to show
        discardQueue    = [];           % points to discard
        active          = [];           % point being shown, see startNext()
        pending         = [];           % outstanding tracker request, see request()

        calibrationStatus       = 0;    % one of calStatus
        usedCalibrationPoints   = [];   % points used by the current calibration
        autoCalibrate   = false;        % if true, compute calibration when no more points are queued
        controllerActive= false;
        finished        = [];           % exit status once the interface is to be closed: 1: continue, 2: skip, -5: abort
        frameMessages   = {};           % messages to log with the time of the next flip

        % what changed since the interface last looked, see takeChanges()
        changes = struct('points',true,'lines',true,'status',true);
    end
    properties (Access=private)
        hasAuto                         % can the controller do calibration ('cal') and validation ('val')?
        now                             % function returning a time string for the records
        device
        requests        = {};
        deferred        = {};           % controller commands waiting for the tracker
        statusLastCal   = [];           % point status that the last calibration was computed from. Empty if unknown
        lastCompute     = [];           % last compute result
    end

    methods
        function obj = AdvancedCalState(setup)
            % setup is a struct with fields calPoints and valPoints (N x 2,
            % normalized), resolution (of the participant screen), eye,
            % device, autoCalibrate, hasAuto (struct with fields cal and
            % val) and now (returns a time string)
            obj.points.cal  = initPoints(setup.calPoints,setup.resolution);
            obj.points.val  = initPoints(setup.valPoints,setup.resolution);
            obj.eye         = setup.eye;
            obj.device      = setup.device;
            obj.autoCalibrate = setup.autoCalibrate;
            obj.hasAuto     = setup.hasAuto;
            obj.now         = setup.now;
        end

        function start(obj,attempts,selection)
            % Start with a new attempt in calibration mode or, if selection
            % ([attempt calibration] in attempts) is provided, by loading a
            % previous calibration in validation mode.
            if nargin<2 || all(isnan(selection))
                obj.newAttempt();
                obj.enterStage('cal');
            else
                obj.attempts    = attempts;
                obj.kCal        = selection(1);
                obj.enterStage('val');
                % clear old validation, if any, so that it doesn't get
                % copied over
                obj.attempts{selection(1)}.val = {};
                obj.load('previousCal',selection(1),selection(2),nan);
            end
        end

        %% actions
        function [allowed,reason] = can(obj,type,point)
            % Can this action be done now? Used both for drawing the
            % interface and for executing the action. Action types:
            %   collect, discard (point)    cancelCollect (all points)
            %   compute, clear              saveSnapshot
            %   changeEye (eye)             load (row in snapshots)
            %   toggleStage                 plot
            %   toggleController            toggleAutoCalibrate
            %   finish (status)
            % reason is 'busy' if the action may become possible later, else
            % 'invalid'.
            reason  = 'busy';
            phase   = obj.phase();
            switch type
                case 'collect'
                    allowed = ~strcmp(phase,'loading');
                    if allowed && nargin>2 && ismember(obj.displayStatus(point),[obj.pointStatus.displaying obj.pointStatus.collecting obj.pointStatus.enqueued])
                        allowed = false;
                        reason  = 'invalid';
                    end
                case 'discard'
                    allowed = ~strcmp(phase,'loading');
                case 'compute'
                    allowed = strcmp(phase,'idle') && ~obj.hasQueue();
                    if ~strcmp(obj.stage,'cal') || (allowed && isequal(obj.points.cal.status,obj.statusLastCal))
                        % computing again would yield the same calibration
                        allowed = false;
                        reason  = 'invalid';
                    end
                case {'clear','changeEye','load','saveSnapshot'}
                    allowed = ismember(phase,{'idle','displaying'});
                    if strcmp(type,'clear') && ~strcmp(obj.stage,'cal')
                        allowed = false;
                        reason  = 'invalid';
                    end
                case 'toggleStage'
                    allowed = strcmp(phase,'idle') && ~obj.hasQueue();
                case 'plot'
                    allowed = strcmp(phase,'idle') && ~obj.hasQueue() && strcmp(obj.stage,'val') && ~obj.controllerActive;
                case 'continue'
                    allowed = ismember(phase,{'idle','displaying'});
                case 'toggleController'
                    allowed = obj.hasAuto.(obj.stage);
                case {'cancelCollect','toggleAutoCalibrate','skip','abort'}
                    allowed = true;
                otherwise
                    error('Titta: advanced calibration: unknown action ''%s''',type)
            end
            allowed = allowed && isempty(obj.finished);
        end

        function [done,reason] = perform(obj,action)
            % Do an action by the operator, if allowed
            type = action.type;
            if strcmp(type,'finish')
                names   = {'continue','skip','abort'};
                type    = names{[1 2 -5]==action.status};
            end
            args = {};
            if isfield(action,'point'), args = {action.point}; end
            [done,reason] = obj.can(type,args{:});
            if ~done
                return
            end

            switch type
                case 'collect'
                    obj.collectQueue(1,end+1)   = action.point;
                    obj.changes.points          = true;
                case 'discard'
                    obj.discard(action.point);
                case 'cancelCollect'
                    % cancel all queued points, and the point being shown if
                    % not yet collecting data for it
                    obj.changes.points  = obj.changes.points || ~isempty(obj.collectQueue);
                    obj.collectQueue    = [];
                    obj.cancelDisplay();
                case 'compute'
                    obj.compute();
                case 'clear'
                    obj.dropWork();
                    obj.clearCalibration();
                case 'changeEye'
                    obj.dropWork();
                    obj.eye = action.eye;
                    obj.requests(end+1:end+2) = {{'eye',obj.eye},{'reenter'}};
                    obj.newAttempt();
                    obj.addNotification('cal',[],'cal_cleared',[]);
                case 'load'
                    obj.dropWork();
                    obj.load('snapshot',obj.snapshots{action.row,1},obj.snapshots{action.row,2},action.row);
                case 'saveSnapshot'
                    obj.saveSnapshot();
                case 'toggleStage'
                    stages = {'cal','val'};
                    obj.enterStage(stages{~strcmp(stages,obj.stage)});
                case 'toggleController'
                    obj.toggleController(obj.stage,obj.stage);
                case 'toggleAutoCalibrate'
                    obj.autoCalibrate = ~obj.autoCalibrate;
                case {'continue','skip','abort'}
                    obj.dropWork();
                    if strcmp(obj.phase(),'collecting') && strcmp(obj.stage,'val')
                        obj.cancelActive();     % no need to wait for this, but do wait for the eye tracker
                    end
                    obj.finished = action.status;
            end
        end

        function runCommands(obj,commands)
            % Do commands of a controller. The controller sends a command
            % once and then waits for the matching notification. So if the
            % eye tracker is busy, keep the command and try again later.
            % Commands for the other stage are ignored.
            keep        = cellfun(@(c) strcmp(c{1},obj.stage),commands);
            todo        = [obj.deferred commands(keep)];
            obj.deferred= {};
            left        = {};
            for c=1:length(todo)
                if ~strcmp(todo{c}{1},obj.stage)
                    continue;   % an earlier command changed stage
                end
                if ~isempty(left) || ~obj.runCommand(todo{c})
                    % keep commands in order
                    left{end+1} = todo{c}; %#ok<AGROW>
                end
            end
            obj.deferred = left;
        end

        %% progress of points and tracker requests
        function startNext(obj)
            % Start the next queued discard or collection, if nothing is
            % going on
            if ~isempty(obj.finished)
                return
            end
            while ~isempty(obj.discardQueue) && strcmp(obj.phase(),'idle')
                which               = obj.discardQueue(1);
                obj.discardQueue(1) = [];
                obj.message('POINT DISCARDING %d (%.0f %.0f, in tracker space: %.3f %.3f)',which);
                if strcmp(obj.stage,'cal')
                    obj.addRecord(which);
                    obj.request('DiscardData',which,obj.points.cal.pos(which,:));
                else
                    % done right away
                    obj.discardValidation(which);
                end
                obj.changes.points  = true;
            end
            if ~isempty(obj.collectQueue) && strcmp(obj.phase(),'idle')
                which               = obj.collectQueue(1);
                obj.collectQueue(1) = [];
                % phase: 'displaying' or 'collecting'. isNew: true until the
                % point has been drawn. readyTime: when the drawer first
                % indicated data collection may start. startTime: when it did
                obj.active          = struct('point',which, 'phase','displaying', 'isNew',true, 'readyTime',nan, 'startTime',nan);
                pos                 = obj.points.(obj.stage).pix(which,:);
                obj.frameMessages{end+1}    = sprintf('POINT ON %d (%.0f %.0f)',which,pos);
                obj.addRecord(which);
                obj.addNotification(obj.stage,which,[obj.stage '_collect_started'],[]);
                obj.changes.points  = true;
            end
        end

        function pointDrawn(obj,isReady,flipTime)
            % The active point was shown at flipTime. isReady indicates if
            % the drawer allows data collection.
            obj.active.isNew = false;
            if isReady && isnan(obj.active.readyTime)
                obj.active.readyTime = flipTime;
                obj.requests{end+1} = {'message',sprintf('POINT READY %d (%.0f %.0f)',obj.active.point,obj.points.(obj.stage).pix(obj.active.point,:)),flipTime};
            end
        end

        function beginSampling(obj,time)
            % Start collecting data for the active point
            which = obj.active.point;
            obj.active.phase     = 'collecting';
            obj.active.startTime = time;
            if strcmp(obj.stage,'cal')
                obj.request('CollectData',which,obj.points.cal.pos(which,:));
                % any previous data for this point is wiped now
                obj.points.cal.status(which) = obj.pointStatus.none;
                if ~isempty(obj.statusLastCal)
                    if ismember(obj.statusLastCal(which),[obj.pointStatus.none obj.pointStatus.failed])
                        obj.statusLastCal(which) = obj.pointStatus.none;
                    else
                        % data that the last calibration was computed from
                        % are gone. nan never equals a status, so that a
                        % new calibration can be computed also if this
                        % point is discarded
                        obj.statusLastCal(which) = nan;
                    end
                end
            end
            obj.message('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',which);
            obj.changes.points = true;
        end

        function complete(obj,result,varargin)
            % Process the result of the outstanding tracker request. Further
            % inputs: for Compute, the calibration result to store. For
            % GetCalibrationData, the mask of calibrated eyes.
            p = obj.pending;
            assert(~isempty(p) && strcmp(result.workItem.action,p.kind),'Titta: advanced calibration: unexpected tracker result ''%s''',result.workItem.action)
            obj.pending = [];
            switch p.kind
                case 'CollectData'
                    obj.collectDone(p,result);
                case 'DiscardData'
                    obj.discardDone(p,result);
                case 'Compute'
                    obj.computeDone(p,result,varargin{:});
                case 'GetCalibrationData'
                    obj.attempts{p.attempt}.cal{p.action}.computedCal    = result.calibrationData;
                    obj.attempts{p.attempt}.cal{p.action}.calibratedEyes = varargin{1};
                    obj.changes.points = true;
                case 'ApplyCalibrationData'
                    obj.loadDone(p,result);
            end
        end

        function completeValidation(obj,gazeData)
            % Gaze data for the active validation point has been collected
            which = obj.active.point;
            obj.attempts{obj.kCal}.val{obj.valAction}.gazeData = gazeData;
            obj.points.val.status(which) = obj.pointStatus.collected;
            obj.message('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',which);
            obj.frameMessages{end+1} = sprintf('POINT OFF %d (%.0f %.0f)',which,obj.points.val.pix(which,:));
            obj.addNotification('val',which,'val_collect_done',obj.attempts{obj.kCal}.val{obj.valAction});
            obj.requests{end+1} = {'aggregate'};
            obj.pointDone();
        end

        function setValidationQuality(obj,allPoints)
            % Store data quality computed from validationData() with the last
            % validation action
            for p=obj.valAction:-1:1
                rec = obj.attempts{obj.kCal}.val{p};
                if rec.whichCal==obj.whichCal && ~rec.wasCancelled && ~rec.wasDiscarded && (isnan(rec.point(1)) || ~isempty(rec.gazeData))
                    obj.attempts{obj.kCal}.val{p}.allPoints = allPoints;
                    break;
                end
            end
            obj.changes.lines   = true;
            obj.changes.points  = true;     % data quality info for the point may have changed
        end

        %% queries
        function requests = takeRequests(obj)
            requests        = obj.requests;
            obj.requests    = {};
        end

        function changes = takeChanges(obj)
            changes         = obj.changes;
            obj.changes     = struct('points',false,'lines',false,'status',false);
        end

        function tf = hasChanges(obj)
            tf = obj.changes.points || obj.changes.lines || obj.changes.status;
        end

        function msgs = takeFrameMessages(obj)
            msgs                = obj.frameMessages;
            obj.frameMessages   = {};
        end

        function phase = phase(obj)
            % What is going on:
            %   idle        nothing, but points may be queued
            %   displaying  a point is shown, no data collected for it yet
            %   collecting  collecting or discarding data for a point
            %   computing   computing and retrieving a calibration
            %   loading     loading a calibration
            if ~isempty(obj.pending)
                switch obj.pending.kind
                    case {'CollectData','DiscardData'}
                        phase = 'collecting';
                    case {'Compute','GetCalibrationData'}
                        phase = 'computing';
                    case 'ApplyCalibrationData'
                        phase = 'loading';
                end
            elseif isempty(obj.active)
                phase = 'idle';
            else
                phase = obj.active.phase;
            end
        end

        function status = displayStatus(obj,which)
            % Status per point in the current stage, see pointStatus. What is
            % going on with a point takes precedence over its lasting status
            status = obj.points.(obj.stage).status;
            if ~isempty(obj.pending) && strcmp(obj.pending.kind,'DiscardData')
                status(obj.pending.point) = obj.pointStatus.discarding;
            end
            status(obj.collectQueue) = obj.pointStatus.enqueued;
            if ~isempty(obj.active)
                status(obj.active.point) = obj.pointStatus.(obj.active.phase);
            end
            if nargin>1
                status = status(which);
            end
        end

        function val = validationData(obj)
            % Gaze data and [ID x_pix y_pix x_norm y_norm] of the points with
            % validation data for the current calibration. Empty if none
            val     = [];
            vals    = obj.attempts{obj.kCal}.val;
            idxs    = Titta.detail.advancedValRecords(obj.attempts{obj.kCal},obj.whichCal);
            if isempty(idxs)
                return
            end
            pos     = cell2mat(cellfun(@(v) v.point,vals(idxs).','uni',false));
            [~,i]   = sort(pos(:,1));
            gaze    = cellfun(@(v) v.gazeData,vals(idxs(i)),'uni',false);
            val.gazeData    = [gaze{:}];
            val.pointPos    = pos(i,:);
        end

        function [allPoints,episode] = validation(obj,whichAttempt,whichCal)
            % Data quality of the last validation of a calibration (default:
            % the current calibration), and the validation record holding it.
            % Empty if none
            if nargin<2
                whichAttempt = obj.kCal;
                whichCal     = obj.whichCal;
            end
            attempt = obj.attempts{whichAttempt};
            if ~isempty(obj.active) && strcmp(obj.stage,'val') && whichAttempt==obj.kCal
                % validation in progress, does not have data yet
                attempt.val(obj.valAction) = [];
            end
            [idx,allPoints] = Titta.latestValidation(attempt,whichCal);
            episode = [];
            if ~isempty(idx)
                episode = attempt.val{idx};
            end
        end

        function row = currentSnapshot(obj)
            % Row of the snapshot of the current calibration, nan if none
            row = nan;
            for r=1:size(obj.snapshots,1)
                if obj.snapshots{r,1}==obj.kCal && obj.snapshots{r,2}==obj.whichCal
                    row = r;
                end
            end
        end

        function tf = hasQueue(obj)
            tf = ~isempty(obj.collectQueue) || ~isempty(obj.discardQueue);
        end
    end

    methods (Access=private)
        %% resets
        function newAttempt(obj)
            % Start with a clean slate. Callers make sure that the tracker is
            % not busy and has no calibration
            assert(isempty(obj.pending) && isempty(obj.active),'Titta: advanced calibration: cannot start a new attempt while busy')
            rec             = Titta.detail.newCalRecord('advancedAttempt');
            rec.timestamp   = obj.now();
            rec.device      = obj.device;
            rec.eye         = obj.eye;
            obj.attempts{end+1} = rec;
            obj.kCal        = length(obj.attempts);
            obj.calAction   = 0;
            obj.valAction   = 0;
            obj.whichCal    = 0;
            obj.collectQueue= [];
            obj.discardQueue= [];
            obj.deferred    = {};
            obj.points.cal.status(:)    = obj.pointStatus.none;
            obj.points.val.status(:)    = obj.pointStatus.none;
            obj.calibrationStatus       = obj.calStatus.none;
            obj.usedCalibrationPoints   = [];
            obj.statusLastCal           = [];
            obj.lastCompute             = [];
            obj.changes = struct('points',true,'lines',true,'status',true);
        end

        function dropWork(obj)
            % Forget about all queued points and stop showing a point
            obj.collectQueue    = [];
            obj.discardQueue    = [];
            obj.deferred        = {};
            obj.cancelDisplay();
        end

        function clearCalibration(obj)
            obj.requests{end+1} = {'reenter'};
            obj.newAttempt();
            obj.addNotification('cal',[],'cal_cleared',[]);
        end

        %% stage and controller
        function enterStage(obj,stage)
            old         = obj.stage;
            if strcmp(old,stage), old = 'val'; end      % at start
            obj.stage   = stage;
            obj.deferred= {};
            if strcmp(stage,'cal')
                name = 'CALIBRATION';
            else
                name = 'VALIDATION';
            end
            obj.requests{end+1} = {'message',sprintf('ENTER %s MODE (%s), calibration no. %d',name,eyeLabel(obj.eye),obj.kCal)};
            % if auto mode is on, check if it should stay on
            if obj.controllerActive && ~obj.hasAuto.(stage)
                obj.toggleController(old,stage);
            end
            obj.requests{end+1} = {'notify',old,stage,[],[stage '_enter'],[]};
            obj.changes = struct('points',true,'lines',true,'status',true);
        end

        function toggleController(obj,which,stage)
            obj.controllerActive = ~obj.controllerActive;
            obj.deferred = {};
            state = 'deactivate';
            if obj.controllerActive
                state = 'activate';
            end
            obj.requests{end+1} = {'notify',which,stage,[],sprintf('%s_%s',which,state),[]};
            obj.changes.points = true;
        end

        function done = runCommand(obj,command)
            % returns false if the command should be tried again later
            done = true;
            if ismember(command{2},{'collect_point','discard_point'})
                [which,whichPos] = command{3:4};
                pos = obj.points.(obj.stage).pos;
                assert(which<=size(pos,1),'Point ID provided by calibration controller (%d) is unknown, only points 1--%d are known',which,size(pos,1));
                assert(all(pos(which,:)==whichPos(:).'),'Location of point ID provided by controller did not match expected location. Location for point %d should be %.3f,%.3f, not %.3f,%.3f',which,pos(which,:),whichPos);
            end
            switch command{2}
                case 'collect_point'
                    [ok,reason] = obj.perform(struct('type','collect','point',which));
                    done = ok || strcmp(reason,'invalid');  % already being shown is fine
                case 'discard_point'
                    done = obj.can('discard');
                    if done
                        obj.discardForController(which);
                    end
                case 'compute_and_apply'
                    [ok,reason] = obj.perform(struct('type','compute'));
                    done = ok || strcmp(reason,'invalid');
                    if ~ok && done && strcmp(obj.stage,'cal') && ~isempty(obj.lastCompute)
                        % no changes since last calibration, so its result
                        % is still valid
                        obj.addNotification('cal',[],'cal_compute_and_apply',obj.lastCompute);
                    end
                case 'clear'
                    [ok,reason] = obj.perform(struct('type','clear'));
                    done = ok || strcmp(reason,'invalid');
                case 'disable_controller'
                    if obj.controllerActive
                        obj.toggleController(obj.stage,obj.stage);
                    end
                otherwise
                    error('Titta: advanced calibration: received command ''%s'' from calibration controller that I do not understand',command{2});
            end
        end

        %% discarding and cancelling
        function discard(obj,which)
            % The first discard of a point that is queued or shown again only
            % cancels that, the data it already has are kept
            if any(obj.collectQueue==which)
                obj.collectQueue(obj.collectQueue==which) = [];
                obj.changes.points = true;
            elseif ~isempty(obj.active) && obj.active.point==which
                if strcmp(obj.active.phase,'displaying')
                    obj.cancelDisplay();
                else
                    obj.discardData(which);
                end
            elseif obj.points.(obj.stage).status(which)==obj.pointStatus.collected
                obj.discardData(which);
            end
        end

        function discardForController(obj,which)
            % A controller expects that the point has no data afterward, so
            % cancel and discard. It waits for a notification of the discard,
            % so also send that if there is nothing to discard
            isDiscarding = ~isempty(obj.pending) && strcmp(obj.pending.kind,'DiscardData') && obj.pending.point==which;
            if any(obj.collectQueue==which) || (~isempty(obj.active) && obj.active.point==which && strcmp(obj.active.phase,'displaying'))
                obj.discard(which);
            end
            if (~isempty(obj.active) && obj.active.point==which) || obj.points.(obj.stage).status(which)==obj.pointStatus.collected
                if ~isDiscarding
                    obj.discardData(which);
                end
            elseif ~isDiscarding
                result = [];
                if strcmp(obj.stage,'cal')
                    result = struct('status',0);
                end
                obj.addNotification(obj.stage,which,[obj.stage '_discard'],result);
            end
        end

        function discardData(obj,which)
            if ~any(obj.discardQueue==which)
                obj.discardQueue(1,end+1) = which;
            end
            if strcmp(obj.stage,'val') && ~isempty(obj.active) && obj.active.point==which
                % can stop right away. For calibration, the discard is only
                % possible once the tracker is done collecting data
                obj.cancelActive();
            end
            obj.changes.points = true;
        end

        function cancelDisplay(obj)
            % Stop showing a point if not yet collecting data for it
            if ~isempty(obj.active) && strcmp(obj.active.phase,'displaying')
                obj.cancelActive();
            end
        end

        function cancelActive(obj)
            which = obj.active.point;
            obj.frameMessages{end+1} = sprintf('POINT OFF %d (%.0f %.0f), cancelled',which,obj.points.(obj.stage).pix(which,:));
            obj.attempts{obj.kCal}.(obj.stage){obj.([obj.stage 'Action'])}.wasCancelled = true;
            obj.active = [];
            obj.addNotification(obj.stage,which,[obj.stage '_collect_cancelled'],[]);
            if ~obj.controllerActive
                obj.requests{end+1} = {'drawerCleanUp'};
            end
            obj.changes.points = true;
        end

        function discardValidation(obj,which)
            % mark all measurements of this point for the current calibration,
            % so that an older one isn't used instead
            for p=1:obj.valAction
                rec = obj.attempts{obj.kCal}.val{p};
                if rec.point(1)==which && rec.whichCal==obj.whichCal && ~rec.wasCancelled
                    obj.attempts{obj.kCal}.val{p}.wasDiscarded = true;
                end
            end
            obj.points.val.status(which) = obj.pointStatus.none;
            obj.message('POINT DISCARDED %d (%.0f %.0f, in tracker space: %.3f %.3f)',which);
            obj.addNotification('val',which,'val_discard',[]);
            % holds data quality for the remaining points
            obj.addRecord([]);
            obj.requests{end+1} = {'aggregate'};
            obj.changes.lines = true;
        end

        %% tracker requests and their results
        function request(obj,kind,which,arg)
            % There is never more than one outstanding request. Store what it
            % is for, so that the result ends up in the right place
            assert(isempty(obj.pending),'Titta: advanced calibration: eye tracker is busy')
            obj.pending = struct('kind',kind, 'attempt',obj.kCal, 'action',obj.calAction, 'point',which, 'isRetry',false, 'load',[]);
            obj.requests{end+1} = {'tracker',kind,arg};
        end

        function collectDone(obj,p,result)
            isOK = result.status==0;     % TOBII_RESEARCH_STATUS_OK
            if isOK
                obj.points.cal.status(p.point) = obj.pointStatus.collected;
                obj.message('POINT COLLECTED %d (%.0f %.0f, in tracker space: %.3f %.3f)',p.point);
                status = 'ok';
            else
                obj.message('POINT FAILED %d (%.0f %.0f, in tracker space: %.3f %.3f)',p.point);
                if ~p.isRetry && isempty(obj.finished)
                    % if failed first time, immediately try again
                    obj.request('CollectData',p.point,obj.points.cal.pos(p.point,:));
                    obj.pending.isRetry = true;
                    obj.message('POINT COLLECTING %d (%.0f %.0f, in tracker space: %.3f %.3f)',p.point);
                    return
                end
                obj.points.cal.status(p.point) = obj.pointStatus.failed;
                status = sprintf('failed (%s)',result.statusString);
            end
            obj.attempts{p.attempt}.cal{p.action}.collectStatus = result;
            obj.frameMessages{end+1} = sprintf('POINT OFF %d (%.0f %.0f), status: %s',p.point,obj.points.cal.pix(p.point,:),status);
            obj.addNotification('cal',p.point,'cal_collect_done',result);
            obj.pointDone();
            obj.computeAutomatically();
        end

        function pointDone(obj)
            obj.active = [];
            % if no points enqueued, reset calibration point drawer function
            if isempty(obj.collectQueue) && ~obj.controllerActive
                obj.requests{end+1} = {'drawerCleanUp'};
            end
            obj.changes.points = true;
        end

        function discardDone(obj,p,result)
            obj.points.cal.status(p.point) = obj.pointStatus.none;
            cals = obj.attempts{p.attempt}.cal;
            cals{p.action}.discardStatus = result;
            obj.message('POINT DISCARDED %d (%.0f %.0f, in tracker space: %.3f %.3f)',p.point);
            % find which point we just discarded, mark it as such
            for c=length(cals):-1:1
                if cals{c}.point(1)==p.point && ~cals{c}.wasCancelled && ~cals{c}.wasDiscarded && ~Titta.detail.hasValue(cals{c},'discardStatus')
                    cals{c}.wasDiscarded = true;
                    break;
                end
            end
            obj.attempts{p.attempt}.cal = cals;
            obj.addNotification('cal',p.point,'cal_discard',result);
            obj.changes.points = true;
            obj.computeAutomatically();
        end

        function computeAutomatically(obj)
            % if point states have changed and no further points are queued,
            % kick off a new calibration. But only if auto calibration is on
            if obj.autoCalibrate && ~obj.controllerActive && obj.can('compute')
                obj.compute();
            end
        end

        function compute(obj)
            obj.statusLastCal = obj.points.cal.status;
            if all(obj.points.cal.status==obj.pointStatus.none)
                % if no points left, user intention is to clear the
                % calibration
                obj.clearCalibration();
            else
                obj.calibrationStatus = obj.calStatus.calibrating;
                obj.request('Compute',nan,[]);
                obj.changes.status = true;
            end
        end

        function computeDone(obj,p,result,calResult)
            obj.attempts{p.attempt}.cal{p.action}.computeResult = calResult;
            obj.lastCompute = result;
            if ~strncmpi(calResult.status,'Success',7) % 1:7 so e.g. SuccessLeftEye is also supported
                % calibration unsuccessful, we bail now
                obj.calibrationStatus = obj.calStatus.failed;
                obj.requests{end+1} = {'message',sprintf('CALIBRATION FAILED (%s), calibration no. %d',eyeLabel(obj.eye),p.attempt)};
            else
                obj.calibrationStatus = obj.calStatus.calibrated;
                if ~isempty(calResult.points)
                    obj.whichCal = p.action;
                end
                % issue command to get calibration data. The calibration can
                % only be used for a snapshot once we have that
                obj.request('GetCalibrationData',nan,[]);
                % denote all validation points as not collected
                obj.points.val.status(:) = obj.pointStatus.none;
                % calibration output for a successful calibration may show
                % that data for some calibration points was removed, update
                % their state
                obj.usedCalibrationPoints = Titta.detail.calibrationPointIds(obj.points.cal.pos,calResult.points);
                qNoData = ~ismember(1:length(obj.points.cal.status),obj.usedCalibrationPoints);
                obj.points.cal.status(qNoData) = obj.pointStatus.none;
                obj.requests{end+1} = {'message',sprintf('CALIBRATION SUCCEEDED (%s), calibration no. %d, points [%s]',eyeLabel(obj.eye),p.attempt,pointList(obj.usedCalibrationPoints))};
            end
            obj.changes = struct('points',true,'lines',true,'status',true);
            obj.addNotification('cal',[],'cal_compute_and_apply',result);
        end

        %% snapshots
        function saveSnapshot(obj)
            % check if this snapshot already exists
            if isnan(obj.currentSnapshot())
                % collect cal actions that contributed to current state
                cals = Titta.detail.advancedCalRecords(obj.attempts{obj.kCal},obj.whichCal);
                obj.snapshots(end+1,:) = {obj.kCal obj.whichCal cals};
            end
        end

        function load(obj,source,whichAttempt,whichCal,row)
            % Load a calibration. source: 'snapshot', 'previousCal' or, to
            % get back the calibration after a failed load, 'restore'
            l.source        = source;
            l.whichAttempt  = whichAttempt;
            l.whichCal      = whichCal;
            l.row           = row;      % in snapshots
            l.eye           = obj.attempts{whichAttempt}.eye;
            if strcmp(source,'snapshot')
                l.cals      = obj.snapshots{row,3};
            else
                l.cals      = Titta.detail.advancedCalRecords(obj.attempts{whichAttempt},whichCal);
            end
            % what we have now, in case loading fails
            l.priorEye      = obj.eye;
            l.priorStatus   = obj.calibrationStatus;
            l.didSwitchEye  = ~strcmp(l.eye,obj.eye);

            if l.didSwitchEye
                obj.eye = l.eye;
                obj.requests(end+1:end+2) = {{'eye',obj.eye},{'reenter'}};
            end
            if whichCal==0
                % there is no calibration data to load. Clear the tracker's
                % calibration instead
                if ~l.didSwitchEye
                    obj.requests{end+1} = {'reenter'};
                end
                obj.useLoaded(l);
                obj.addNotification('cal',[],'cal_cleared',[]);
            else
                if isempty(l.cals) || ~Titta.detail.hasValue(l.cals{end},'computedCal')
                    error('Titta:CalibrationPayload','No saved calibration data to apply.')
                end
                obj.request('ApplyCalibrationData',nan,l.cals{end}.computedCal);
                obj.pending.load        = l;
                obj.calibrationStatus   = obj.calStatus.loading;
            end
            obj.changes = struct('points',true,'lines',true,'status',true);
        end

        function loadDone(obj,p,result)
            l = p.load;
            obj.changes = struct('points',true,'lines',true,'status',true);
            if result.status~=0
                obj.loadFailed(l,result);
                return
            end

            obj.requests{end+1} = {'calibratedEyes',Titta.snapshotEyes(l.cals{end})};
            if strcmp(l.source,'restore')
                obj.calibrationStatus = obj.calStatus.calibrated;
                % back to where we were. Data for points that were not part
                % of this calibration are lost
                obj.setUsedPoints(l.cals{end});
                obj.requests{end+1} = {'message',sprintf('CALIBRATION RESTORED (%s), attempt %d, cal %d',eyeLabel(obj.eye),l.whichAttempt,l.whichCal)};
                obj.addNotification('cal',[],'cal_load',result);
                return
            end
            obj.useLoaded(l);
            obj.calibrationStatus = obj.calStatus.calibrated;
            obj.requests{end+1} = {'message',sprintf('CALIBRATION LOADED (%s), attempt %d, cal %d',eyeLabel(obj.eye),l.whichAttempt,l.whichCal)};
            if strcmp(l.source,'previousCal')
                % save this previous calibration as a snapshot
                obj.saveSnapshot();
            end
            obj.addNotification('cal',[],'cal_load',result);
        end

        function loadFailed(obj,l,result)
            if strcmp(l.source,'previousCal')
                error('Titta:ApplyFailed','Could not restore previous calibration: %s',result.statusString)
            end
            warning('Titta:ApplyFailed','Could not load calibration: %s',result.statusString)
            obj.requests{end+1} = {'message',sprintf('CALIBRATION LOAD FAILED: %s',result.statusString)};
            if strcmp(l.source,'restore')
                % the tracker has no calibration
                obj.newAttempt();
                obj.addNotification('cal',[],'cal_cleared',[]);
            elseif ~l.didSwitchEye
                % the tracker still has the previous calibration
                obj.calibrationStatus = l.priorStatus;
            else
                % the previous calibration was lost when changing eye
                obj.eye = l.priorEye;
                obj.requests(end+1:end+2) = {{'eye',obj.eye},{'reenter'}};
                if obj.whichCal>0
                    obj.load('restore',obj.kCal,obj.whichCal,nan);
                else
                    obj.newAttempt();
                    obj.addNotification('cal',[],'cal_cleared',[]);
                end
            end
        end

        function useLoaded(obj,l)
            % Make a new attempt from what was loaded
            old         = obj.attempts{l.whichAttempt};
            attempt     = Titta.detail.newCalRecord('advancedAttempt');
            attempt.timestamp   = obj.now();
            attempt.device      = obj.device;
            attempt.eye         = l.eye;
            % 1. calibration points
            attempt.cal         = l.cals;
            % 2. validation points
            attempt.val         = old.val(Titta.detail.advancedValRecords(old,l.whichCal));
            for p=1:length(attempt.val)
                attempt.val{p}.whichCal  = length(attempt.cal);
                attempt.val{p}.allPoints = [];  % recomputed below for the last one
            end
            % 3. extra info
            attempt.loadedFrom.source       = l.source;
            attempt.loadedFrom.whichAttempt = l.whichAttempt;
            attempt.loadedFrom.whichCal     = l.whichCal;
            attempt.loadedFrom.timestamp    = old.timestamp;

            obj.newAttempt();
            if strcmp(l.source,'previousCal')
                % remove all previous attempts, just keep the loaded one
                obj.attempts = {};
                obj.kCal     = 1;
            end
            obj.attempts{obj.kCal} = attempt;
            obj.calAction   = length(attempt.cal);
            obj.valAction   = length(attempt.val);
            obj.whichCal    = obj.calAction;
            if obj.calAction>0
                obj.setUsedPoints(attempt.cal{end});
            end
            obj.requests{end+1} = {'message',sprintf('LOAD CALIBRATION (%s), attempt %d, cal %d, points [%s]',eyeLabel(l.eye),l.whichAttempt,l.whichCal,pointList(obj.usedCalibrationPoints))};
            if obj.valAction>0
                ids = cellfun(@(v) v.point(1),attempt.val);
                obj.points.val.status(ids) = obj.pointStatus.collected;
                obj.requests{end+1} = {'aggregate'};
            end
            if strcmp(l.source,'snapshot')
                % adjust this item in snapshot menu to the current one (only
                % first two items, cals still fine)
                obj.snapshots(l.row,1:2) = {obj.kCal obj.calAction};
            end
        end

        function setUsedPoints(obj,cal)
            obj.usedCalibrationPoints = Titta.detail.calibrationPointIds(obj.points.cal.pos,cal.computeResult.points);
            obj.points.cal.status(:) = obj.pointStatus.none;
            obj.points.cal.status(obj.usedCalibrationPoints) = obj.pointStatus.collected;
            obj.statusLastCal = [];
            obj.lastCompute   = [];
        end

        %% helpers
        function addRecord(obj,which)
            % add record for an action in the current stage. For validation,
            % without point if which is empty
            pos = nan(1,5);
            if ~isempty(which)
                p   = obj.points.(obj.stage);
                pos = [which p.pix(which,:) p.pos(which,:)];
            end
            if strcmp(obj.stage,'cal')
                rec             = Titta.detail.newCalRecord('advancedCal');
                obj.calAction   = obj.calAction+1;
                idx             = obj.calAction;
            else
                rec             = Titta.detail.newCalRecord('advancedVal');
                rec.whichCal    = obj.whichCal;     % for which calibration this validation is
                obj.valAction   = obj.valAction+1;
                idx             = obj.valAction;
            end
            rec.point       = pos;
            rec.timestamp   = obj.now();
            obj.attempts{obj.kCal}.(obj.stage){idx} = rec;
        end

        function message(obj,format,which)
            p = obj.points.(obj.stage);
            obj.requests{end+1} = {'message',sprintf(format,which,p.pix(which,:),p.pos(which,:))};
        end

        function addNotification(obj,which,point,event,result)
            obj.requests{end+1} = {'notify',which,obj.stage,point,event,result};
        end
    end
end

%% helpers
function points = initPoints(pos,resolution)
points = struct('pos',pos, 'pix',bsxfun(@times,pos,resolution), 'status',zeros(size(pos,1),1));
end

function str = eyeLabel(eye)
str = sprintf('%s eye',eye);
if strcmp(eye,'both')
    str = [str 's'];
end
end

function str = pointList(points)
str = sprintf('%d ',sort(points));
str = str(1:end-1);
end
