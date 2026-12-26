% TalkToProLab is part of Titta, a toolbox providing convenient access to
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

classdef DummyMode < handle
    
    properties (SetAccess=protected)
        isTwoComputerSetup = false;
        projectID       = '';
        participantID   = '';
        recordingID     = '';
    end

    properties (Access=private)
        state           = 'ready';
    end
    
    methods
        function obj = DummyMode()
            % no-op, just check we have the same public interface as non
            % dummy-mode class
            % check we overwrite all public methods (for developer, to make
            % sure we override all accessible baseclass calls with no-ops)
            if 1
                thisInfo    = ?TalkToProLab.DummyMode;
                thisMethods = thisInfo.MethodList;
                superInfo   = ?TalkToProLab;
                superMethods= superInfo.MethodList;
                % for both, remove their constructors from list and limit
                % to only public methods
                superMethods(~strcmp({superMethods.Access},'public') | (~~[superMethods.Static]) | ismember({superMethods.Name},{'TalkToProLab'})) = [];
                thisMethods (~strcmp( {thisMethods.Access},'public') | (~~ [thisMethods.Static]) | ismember( {thisMethods.Name},{'DummyMode'})) = [];
                % for methods of this dummy mode class, also remove methods
                % defined by superclass. and for both remove all those from
                % handle class
                definingClass = [thisMethods.DefiningClass];
                thisMethods(~strcmp({definingClass.Name},thisInfo.Name)) = [];
                definingClass = [superMethods.DefiningClass];
                superMethods(~strcmp({definingClass.Name},superInfo.Name)) = [];
                
                % now check for problems:
                % 1. any methods we define here that are not in superclass?
                notInSuper = ~ismember({thisMethods.Name},{superMethods.Name});
                if any(notInSuper)
                    fprintf('methods that are in %s but not in %s:\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(notInSuper).Name);
                end
                
                % 2. methods from superclas that are not overridden.
                qNotOverridden = ~ismember({superMethods.Name},{thisMethods.Name});
                if any(qNotOverridden)
                    fprintf('methods from %s not overridden in %s:\n',superInfo.Name,thisInfo.Name);
                    fprintf('  %s\n',superMethods(qNotOverridden).Name);
                end
                
                % 3. right number of input arguments?
                qMatchingInput = false(size(thisMethods));
                for p=1:length(thisMethods)
                    realMethod = superMethods(strcmp({superMethods.Name},thisMethods(p).Name));
                    if isscalar(realMethod)
                        qMatchingInput(p) = (length(realMethod.InputNames) == length(thisMethods(p).InputNames)) || (length(realMethod.InputNames) < length(thisMethods(p).InputNames) && strcmp(realMethod.InputNames{end},'varargin')) || (length(thisMethods(p).InputNames) < length(realMethod.InputNames) && strcmp(thisMethods(p).InputNames{end},'varargin'));
                    else
                        qMatchingInput(p) = true;
                    end
                end
                if any(~qMatchingInput)
                    fprintf('methods in %s with wrong number of input arguments (mismatching %s):\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(~qMatchingInput).Name);
                end
                
                % 4. right number of output arguments?
                qMatchingOutput = false(size(thisMethods));
                for p=1:length(thisMethods)
                    superMethod = superMethods(strcmp({superMethods.Name},thisMethods(p).Name));
                    if isscalar(superMethod)
                        qMatchingOutput(p) = length(superMethod.OutputNames) == length(thisMethods(p).OutputNames);
                    else
                        qMatchingOutput(p) = true;
                    end
                end
                if any(~qMatchingOutput)
                    fprintf('methods in %s with wrong number of output arguments (mismatching %s):\n',thisInfo.Name,superInfo.Name);
                    fprintf('  %s\n',thisMethods(~qMatchingOutput).Name);
                end

                % 5. public properties that are missing here? The websocket
                % clients have no meaning in dummy mode.
                superProps  = superInfo.PropertyList;
                superProps(~cellfun(@(x) ischar(x) && strcmp(x,'public'),{superProps.GetAccess})) = [];
                qMissing    = ~ismember({superProps.Name},[{thisInfo.PropertyList.Name} {'clientClock','clientProject','clientEP'}]);
                if any(qMissing)
                    fprintf('properties from %s missing in %s:\n',superInfo.Name,thisInfo.Name);
                    fprintf('  %s\n',superProps(qMissing).Name);
                end
            end
        end
        
        function delete(~)
        end
        
        function disconnect(~)
        end
        
        function version = getApiVersion(~,~)
            version = '1.0';
        end

        function info = getProjectInfo(this)
            info = struct('project_id',this.projectID,'project_name','dummy');
        end

        function participants = listParticipants(~)
            participants = struct('participant_name',{},'participant_id',{});
        end

        function [participantID,info] = findParticipant(this,~)
            participantID = '';
            info = this.listParticipants();
        end

        function media = listMedia(~)
            media = {};
        end

        function participantID = createParticipant(this,~,~)
            participantID = 'fake_participant_id';
            this.participantID = participantID;
        end
        
        function [mediaID,mediaInfo] = findMedia(~,~,~)
            mediaID     = '';
            mediaInfo   = struct();
        end
        
        function [mediaID,wasUploaded] = uploadMedia(~,~,~)
            mediaID = '';
            wasUploaded = false;
        end
        
        function attachAOIToImage(~,~,~,~,~,~)
        end
        
        function attachAOIToVideo(~,~,~,~,~,~)
        end
        
        function EPState = getExternalPresenterState(this)
            EPState = this.state;
        end
        
        function recordingID = startRecording(this,~,~,~,~,~)
            recordingID     = 'fake_recording_id';
            this.recordingID= recordingID;
            this.state      = 'recording';
        end
        
        function stopRecording(this)
            this.state = 'awaits_finalization';
        end
        
        function finalizeRecording(this)
            this.recordingID = '';
            this.state = 'ready';
        end
        
        function discardRecording(this)
            this.recordingID = '';
            this.state = 'ready';
        end
        
        function sendStimulusEvent(~,~,~,~,~,~)
        end
        
        function sendCustomEvent(~,~,~,~)
        end

        function hist = getSyncHistory(~)
            hist = [];
        end
    end
    
    methods (Static)
        function tag = makeAOITag(varargin)
            tag = TalkToProLab.makeAOITag(varargin{:});
        end
    end
end
