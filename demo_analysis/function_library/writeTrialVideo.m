function writeTrialVideo(file,fps,times,render)
% Stream frames directly to disk. MPEG-4 requires even image dimensions.
profiles = VideoWriter.getProfiles();
if any(strcmp({profiles.Name},'MPEG-4'))
    writer = VideoWriter([file '.mp4'],'MPEG-4');
else
    writer = VideoWriter([file '.avi'],'Motion JPEG AVI');
end
writer.FrameRate = fps;
open(writer);
guard = onCleanup(@() close(writer));
for t=times
    frame = render(t);
    if mod(size(frame,1),2), frame(end+1,:,:) = frame(end,:,:); end
    if mod(size(frame,2),2), frame(:,end+1,:) = frame(:,end,:); end
    writeVideo(writer,frame);
end
end
