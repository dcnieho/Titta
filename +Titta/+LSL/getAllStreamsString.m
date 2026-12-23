function result = getAllStreamsString(varargin)
% List available stream names with optional quote character and snake case.
result = Titta.LSL.detail.Base.GetAllStreamsString(varargin{:});
end
