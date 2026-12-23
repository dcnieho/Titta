classdef (Abstract) Base < handle
    properties (GetAccess = private, SetAccess = private, Hidden = true, Transient = true)
        type;
        instanceHandle;         % integer handle to a class instance in MEX function
    end
    properties (GetAccess = protected, SetAccess = private, Hidden = false)
        mexClassWrapperFnc;     % the MEX function owning the class instances
    end
    properties (Dependent, SetAccess=private)
        TobiiSDKVersion
        LSLVersion
    end

    methods (Static = true, Access = protected)
        function mexClassWrapperFnc = getMexFnc(SDKVersion, debugMode)
            if nargin<1, SDKVersion = []; end
            if nargin<2, debugMode = false; end
            mexClassWrapperFnc = Titta.detail.getMexFunction('LSL',SDKVersion,debugMode);
        end
    end

    methods (Static)
        % dll info
        function SDKVersion = GetTobiiSDKVersion(SDKVersion)
            if nargin<1
                SDKVersion = [];
            end
            fnc = Titta.LSL.detail.Base.getMexFnc(SDKVersion);
            SDKVersion = fnc('GetTobiiSDKVersion');
        end
        function LSLVersion = GetLSLVersion()
            fnc = Titta.LSL.detail.Base.getMexFnc();
            LSLVersion = fnc('GetLSLVersion');
        end

        % stream info
        function streams = GetAllStreamsString(quoteChar,snakeCase)
            fnc = Titta.LSL.detail.Base.getMexFnc();
            if nargin>1
                if isempty(quoteChar), quoteChar = ''; end
                streams = fnc('GetAllStreamsString',Titta.utils.ensureStringIsChar(quoteChar),logical(snakeCase));
            elseif nargin>0
                streams = fnc('GetAllStreamsString',Titta.utils.ensureStringIsChar(quoteChar));
            else
                streams = fnc('GetAllStreamsString');
            end
        end
    end

    % methods dealing with the instance
    methods (Access = protected, Sealed = true)
        function varargout = cppmethod(this, methodName, varargin)
            if isempty(this.instanceHandle)
                error('TittaLSLMex:invalidHandle','No class handle. Did you call newInstance() yet?');
            end
            [varargout{1:nargout}] = this.mexClassWrapperFnc(methodName, this.instanceHandle, varargin{:});
        end

        function varargout = cppmethodGlobal(this, methodName, varargin)
            [varargout{1:nargout}] = this.mexClassWrapperFnc(methodName, varargin{:});
        end

        function newInstance(this, varargin)
            this.type           = varargin{1};
            this.instanceHandle = this.cppmethodGlobal('new',varargin{:});
        end
    end

    methods (Hidden)
        function delete(this)
            if ~isempty(this.instanceHandle)
                this.cppmethod('delete');
                this.instanceHandle = [];
            end
        end
    end

    methods
        function this = Base(SDKVersion)
            this.mexClassWrapperFnc = Titta.LSL.detail.Base.getMexFnc(SDKVersion);
        end

        % getters
        function SDKVersion = get.TobiiSDKVersion(this)
            SDKVersion = this.cppmethodGlobal('GetTobiiSDKVersion');
        end
        function LSLVersion = get.LSLVersion(this)
            LSLVersion = this.cppmethodGlobal('GetLSLVersion');
        end
    end
end
