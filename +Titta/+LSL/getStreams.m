function result = getStreams(varargin)
% Discover LSL streams by optional type and timeout in seconds.
result = Titta.LSL.Receiver.GetStreams(varargin{:});
end
