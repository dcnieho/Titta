function smoke_matlab(folder)
% Test the extracted archive without a tracker or Psychtoolbox.
old = pwd;
oldPath = path;
cleanup = onCleanup(@() restore(old,oldPath));
cd(folder)
restoredefaultpath
addTittaToPath(false)
assert(nargin(@Titta.ui.loadStimuliFromFolder)==5 && nargin(@Titta.ui.loadStimulus)==4)
assert(isequal(Titta.utils.bool2bounds([true false true]),[1 3]))
assert(Titta.detail.mynanmean([1 nan 3])==2)
assert(~isempty(meta.class.fromName('TalkToProLab.detail.Synchronizer')))
assert(~isempty(meta.class.fromName('Titta.ui.VideoPlayer')))
assert(~isempty(meta.class.fromName('Titta.utils.JuicePumper')))
Titta.calibration.AnimatedDisplay();
Titta.calibration.ImageDisplay();
Titta.calibration.MultiStepController([],Titta.calibration.MultiTargetDisplay());
Titta.calibration.NonHumanPrimateController([],Titta.calibration.VideoDisplay());
ws = fullfile(pwd,'+TalkToProLab','MatlabWebSocket');
assert(strcmp(which('WebSocketClient'),fullfile(ws,'src','WebSocketClient.m')))
assert(~isempty(meta.class.fromName('TalkToProLab.detail.SimpleWSClient')))
assert(~isempty(meta.class.fromName('TalkToProLab')))
tag = TalkToProLab.makeAOITag('target','trial');
assert(strcmp(tag.tag_name,'target') && strcmp(tag.group_name,'trial'))
dummy = TalkToProLab.DummyMode();
assert(isequal(tag,dummy.makeAOITag('target','trial')))
jar = dir(fullfile(ws,'jar','matlab-websocket-*.jar'));
assert(isscalar(jar) && strcmp(which(jar.name),fullfile(ws,'jar',jar.name)))
assert(isfile(fullfile(ws,'LICENSE')))
info = fileread('VERSION.txt');
checkVersion(info,'Titta MATLAB',Titta.getVersion())
checkVersion(info,'MATLAB SDK wrapper',Titta.SDK.getVersion())
checkVersion(info,'MATLAB LSL wrapper',Titta.LSL.getVersion())
assert(isequal(Titta.SDK.getAvailableSDKs(),[2 1]))
label = regexp(info,'liblsl\s+([\d.]+)','tokens','once');
expected = sscanf(label{1},'%d.%d.%d');
for sdk = [2 1]
    tracker = Titta.SDK.EyeTracker(sdk);
    checkVersion(info,sprintf('Tobii Pro SDK v%d',sdk),tracker.SDKVersion)
    assert(strcmp(tracker.SDKVersion,Titta.LSL.getTobiiSDKVersion(sdk)))
    assert(isnumeric(tracker.systemTimestamp))
    assert(strcmp(tracker.wrapperVersion,Titta.SDK.getVersion()),'Stale SDK v%d MEX',sdk)
    lsl = Titta.detail.getMexFunction('LSL',sdk);
    assert(strcmp(lsl('getWrapperVersion'),Titta.LSL.getVersion()),'Stale LSL SDK v%d MEX',sdk)
    assert(lsl('GetLSLVersion')==100*expected(1)+expected(2))
end
assert(~isempty(meta.class.fromName('Titta.ui.ETHead')))
realTracker = Titta('Tobii Pro Spectrum');
converted = realTracker.setDummyMode();
assert(isa(converted,'Titta.DummyMode') && isa(converted,'Titta'))
et = Titta.DummyMode('Tobii Pro Spectrum');
et.init();
session = et.collectSessionData();
assert(strcmp(session.softwareInfo.tittaVersion,Titta.getVersion()))
assert(strcmp(session.softwareInfo.tittaSDKVersion,Titta.SDK.getVersion()))
assert(strcmp(session.softwareInfo.tittaLSLVersion,Titta.LSL.getVersion()))
assert(strcmp(session.softwareInfo.tittaMexVersion,et.buffer.wrapperVersion))
d = struct('softwareInfo',session.softwareInfo);
file = Titta.saveDataToHDF5(d,tempname);
remove = onCleanup(@() delete(file));
loaded = Titta.loadDataFromHDF5(file);
assert(isequal(loaded.softwareInfo,d.softwareInfo))
disp('MATLAB distribution checks passed')
end

function checkVersion(info,name,value)
assert(contains(info,sprintf('%-24s%s',name,value)),'Unexpected %s version %s',name,value)
end

function restore(folder,oldPath)
cd(folder)
path(oldPath)
end
