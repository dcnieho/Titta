function feedback = showPracticeFeedback(tracker,wpnt,sv,trial)
% Peek after the target disappears, leaving the full recording in the buffer.
cfg = sv.practiceFeedback;
on = Titta.getTimeAsSystemTime(trial.targetOnsetT);
off = Titta.getTimeAsSystemTime(trial.targetOffsetT);
g = tracker.buffer.peekTimeRange('gaze',on,off);
settings = tracker.getOptions();
eyes = [ismember(settings.calibrateEye,{'both','left'}) ismember(settings.calibrateEye,{'both','right'})];
xy = Titta.gazePixels(g,sv.scr.rect,eyes);
expected = trial.dir;
if strcmpi(trial.blockType,'A'), expected = -expected; end
feedback.result = practiceResponse(xy(1,:)-sv.scr.center(1),g.systemTimeStamp,expected,...
    cfg.threshold*sv.targetEccentricityPix,cfg.holdMs,settings.freq);

target = sv.scr.center+[trial.dir*sv.targetEccentricityPix 0];
drawfixpoints(wpnt,sv.scr.center,{'.'},{sv.fixFrontSizePix},{sv.fixFrontColor},1);
drawfixpoints(wpnt,target,{'.'},{sv.targetDiameterPix},{sv.targetColor},1);
if cfg.showScanpath
    % Draw only adjacent valid samples. Do not connect separate gaze episodes.
    ok = all(isfinite(xy),1);
    pairs = find(ok(1:end-1) & ok(2:end) & double(diff(g.systemTimeStamp))<=1.5e6/settings.freq);
    if ~isempty(pairs)
        vertices = reshape([pairs(:) pairs(:)+1].',1,[]);
        Screen('DrawLines',wpnt,xy(:,vertices),1,[0 60 255]);
    end
end
if cfg.showResult
    color = [0 0 0];
    if strcmp(feedback.result,'Correct'), color = [0 100 0]; end
    if strcmp(feedback.result,'Incorrect'), color = [180 0 0]; end
    DrawFormattedText(wpnt,feedback.result,'center',round(.18*sv.scr.rect(2)),color);
end
if cfg.waitForKey
    DrawFormattedText(wpnt,'Press space to continue','center',round(.82*sv.scr.rect(2)),[0 0 0]);
end
feedback.onset = Screen('Flip',wpnt);
tracker.sendMessage(['PRACTICE FEEDBACK ON: ' feedback.result],feedback.onset);
if cfg.waitForKey
    while true
        [~,keys] = KbStrokeWait();
        if keys(KbName('space')), break; end
        if keys(KbName('ESCAPE')), error('Practice feedback interrupted'); end
    end
else
    WaitSecs(1);
end
feedback.offset = Screen('Flip',wpnt);
tracker.sendMessage('PRACTICE FEEDBACK OFF',feedback.offset);
end
