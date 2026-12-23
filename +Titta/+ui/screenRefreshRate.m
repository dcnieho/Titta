function hz = screenRefreshRate(window)
hz = Screen('NominalFrameRate',window);
if hz<=0, hz = 1/Screen('GetFlipInterval',window); end
end
