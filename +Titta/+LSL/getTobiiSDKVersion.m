function result = getTobiiSDKVersion(varargin)
% Return the full Tobii SDK version for the selected LSL binary.
result = Titta.LSL.detail.Base.GetTobiiSDKVersion(varargin{:});
end
