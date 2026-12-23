function texs = loadStimulus(stimFile,wpnt,scrSize,qDontScaleUp)
if nargin<2, wpnt = []; end
if nargin<3, scrSize = []; end
if nargin<4, qDontScaleUp = false; end

stimFile = Titta.utils.ensureStringIsChar(stimFile);
frames = Titta.ui.imageFrames({stimFile});
info = dir(stimFile);
[~,info.fname] = fileparts(stimFile);
info.ext = frames(1).ext;
for i=1:numel(frames)
    data = Titta.ui.loadImage(frames(i));
    tex = Titta.ui.uploadImage(data,wpnt,scrSize,qDontScaleUp);
    tex.fInfo = info;
    % TIFF decoding needs the complete directory, other formats one frame.
    tex.iInfo = frames(i).info(min(i,end));
    texs(1,i) = tex; %#ok<AGROW>
end
end
