classdef ImageDisplay < handle
    properties (Access=private, Constant)
        calStateEnum = struct('undefined',0, 'showing',1, 'blinking',2);
    end
    properties (Access=private)
        calState;
        currentPoint;
        startT;
        blinkStartT;
        texs;
    end
    properties (SetAccess=private)
        images              = {};
        imageDurations      = [];
        imageScales         = [];
    end
    properties
        blinkInterval           = 0.3;
        blinkCount              = 2;
        restartAnimForEachPoint = true; % if true, each new point starts with first frame. if false, animation continues where it was, just moves position
        bgColor                 = 127;
    end
    properties (Access=private, Hidden = true)
        qFloatColorRange;
        cumDurations;
        qTexsLoaded;
    end
    
    
    methods
        function obj = ImageDisplay()
            obj.setCleanState();
        end
        
        function setCleanState(obj)
            obj.calState        = obj.calStateEnum.undefined;
            obj.currentPoint    = nan(1,3);
            obj.startT          = [];
            if ~isempty(obj.texs)
                Screen('Close',[obj.texs.tex]);
                obj.texs = [];
            end
            obj.qTexsLoaded     = false;
            obj.qFloatColorRange = [];
        end
        
        function setImages(obj,wpnt,imageFiles,imageDurations,imageScales)
            % check input
            imageInfo = Titta.ui.imageFrames(imageFiles);

            if isscalar(imageDurations)
                imageDurations = repmat(imageDurations,1,length(imageInfo));
            end
            assert(numel(imageDurations)==length(imageInfo),'either specify a single duration for all image files, or a duration per image file (or per image frame if files contain multiple frames, like animated gifs)')
            
            if nargin<5 || isempty(imageScales)
                imageScales = ones(1,length(imageInfo));
            elseif isscalar(imageScales)
                imageScales = repmat(imageScales,1,length(imageInfo));
            end
            assert(numel(imageScales)==length(imageInfo),'either specify a single scale for all image files, or a scale per image file (or per image frame if files contain multiple frames, like animated gifs)')
            obj.setCleanState();
            obj.imageDurations = imageDurations(:).';
            obj.cumDurations   = cumsum([0 obj.imageDurations]);
            obj.imageScales = imageScales;
            
            obj.images = imageInfo;
            
            % load images
            obj.loadImages();
            if ~isempty(wpnt)
                obj.uploadImages(wpnt);
            end
        end
        
        function qAllowAcceptKey = doDraw(obj,wpnt,drawCmd,currentPoint,pos,~,~)
            % last two inputs, tick (monotonously increasing integer) and
            % stage ("cal" or "val") are not used in this code
            
            % if called with drawCmd == 'fullCleanUp', this is a signal
            % that calibration/validation is done, and cleanup can occur if
            % wanted. If called with drawCmd == 'sequenceCleanUp' that
            % means there should be a gap in the drawing sequence (e.g. no
            % smooth animation between two positions). For this one we keep
            % image playback state unless asked to fully clean up.
            if ismember(drawCmd,{'fullCleanUp','sequenceCleanUp'})
                if strcmp(drawCmd,'fullCleanUp')
                    obj.setCleanState();
                end
                return;
            end
            
            % now that we have a wpnt, interrogate window
            if isempty(obj.qFloatColorRange)
                obj.qFloatColorRange    = Screen('ColorRange',wpnt)==1;
            end
            
            % delay-load images if needed
            if ~obj.qTexsLoaded
                obj.uploadImages(wpnt);
            end
            
            % check point changed
            curT = GetSecs;
            if strcmp(drawCmd,'new')
                obj.currentPoint    = [currentPoint pos];
                if isempty(obj.startT) || obj.restartAnimForEachPoint
                    obj.startT = curT;
                end
                obj.calState        = obj.calStateEnum.showing;
            elseif strcmp(drawCmd,'redo')
                % start blink, restart animation.
                obj.calState        = obj.calStateEnum.blinking;
                obj.blinkStartT     = curT;
            else % drawCmd == 'draw'
                % regular draw: check state transition
                if obj.calState==obj.calStateEnum.blinking && (curT-obj.blinkStartT)>obj.blinkInterval*obj.blinkCount*2
                    % blink finished
                    obj.calState    = obj.calStateEnum.showing;
                end
            end
            
            % determine current point position
            curPos = obj.currentPoint(2:3);
            
            % determine if we're ready to accept the user pressing the
            % accept calibration point button. User should not be able to
            % press it if point is not yet at the final position
            qAllowAcceptKey = obj.calState~=obj.calStateEnum.blinking;
            
            % draw
            if obj.calState~=obj.calStateEnum.blinking
                [~,~,whichIm] = histcounts(mod(curT-obj.startT,obj.cumDurations(end)),obj.cumDurations);
            else
                whichIm = 1;
            end
            Screen('FillRect',wpnt,obj.getColorForWindow(obj.bgColor)); % needed when multi-flipping participant and operator screen, doesn't hurt when not needed
            if obj.calState~=obj.calStateEnum.blinking || mod((curT-obj.blinkStartT)/obj.blinkInterval/2,1)>.5
                rect = CenterRectOnPointd(obj.texs(whichIm).scrRect,curPos(1),curPos(2));
                Screen('DrawTexture',wpnt,obj.texs(whichIm).tex,[],rect);
            end
        end
    end
    
    methods (Access = private, Hidden)
        function loadImages(obj)
            for p=1:length(obj.images)
                obj.images(p).imdata = Titta.ui.loadImage(obj.images(p));
            end
        end

        function uploadImages(obj,wpnt)
            scrSize = Screen('Rect',wpnt);
            scrSize(1:2) = [];
            for p=1:length(obj.images)
                if ~isfield(obj.images(p),'imdata') || isempty(obj.images(p).imdata)
                    obj.images(p).imdata = Titta.ui.loadImage(obj.images(p));
                end
                tex = Titta.ui.uploadImage(obj.images(p).imdata,wpnt,scrSize,true);
                tex.scaleFac = min(obj.imageScales(p), tex.scaleFac);
                tex.scrRect = CenterRectOnPointd([0 0 tex.ext].*min(tex.scaleFac),0,0);
                if p==1
                    obj.texs = tex;
                else
                    obj.texs(p) = tex;
                end
            end
            obj.qTexsLoaded = true;
        end
        
        function clr = getColorForWindow(obj,clr)
            if obj.qFloatColorRange
                clr = double(clr)/255;
            end
        end
    end
end
