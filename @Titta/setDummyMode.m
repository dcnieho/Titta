function out = setDummyMode(obj)
    % Enable dummy mode
    %
    %    Turn the current Titta instance into a dummy mode class.
    %    EThndl = Titta.setDummyMode() returns a handle to a
    %    Titta.DummyMode instance.

    assert(nargout==1,'Titta: you must use the output argument of setDummyMode, like: TobiiHandle = TobiiHandle.setDummyMode(), or TobiiHandle = setDummyMode(TobiiHandle)')
    out = Titta.DummyMode(obj);
end
