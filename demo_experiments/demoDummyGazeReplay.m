function gaze = demoDummyGazeReplay(filename)
% Replay gaze through the Titta.SDK.EyeTracker dummy buffer without an eye tracker.
%
% gaze = demoDummyGazeReplay('session.mat') replays up to five seconds
% of a MAT or HDF5 recording and plots valid gaze points
% for both eyes. Omit the filename to select a recording interactively.
%
% The returned gaze struct contains all recorded gaze fields. Replay
% preserves the original sample intervals and shifts system timestamps
% to the start of the replay.
%
% Requires Titta on the MATLAB path and Psychtoolbox for GetSecs.
%
% this demo code is part of Titta, a toolbox providing convenient access to
% eye tracking functionality using Tobii eye trackers
%
% Titta can be found at https://github.com/dcnieho/Titta. Check there for
% the latest version.
% When using Titta, please cite the following paper:
%
% Niehorster, D.C., Andersson, R. & Nystrom, M., (2020). Titta: A toolbox
% for creating Psychtoolbox and Psychopy experiments with Tobii eye
% trackers. Behavior Research Methods.
% doi: https://doi.org/10.3758/s13428-020-01358-8

gaze = [];
if nargin<1
    [file,folder] = uigetfile('*.mat;*.h5','Select a Titta recording');
    if isequal(file,0), return; end
    filename = fullfile(folder,file);
end
if endsWith(filename,'.h5','IgnoreCase',true)
    recording = Titta.loadDataFromHDF5(filename,'data/gaze');
else
    recording = load(filename,'data');
end
ts = recording.data.gaze.systemTimeStamp;
assert(~isempty(ts),'The recording contains no gaze samples.')

% With an initialized Titta dummy tracker, use buffer = EThndl.buffer instead.
buffer = Titta.SDK.DummyEyeTracker(2);
buffer.replayGaze = recording.data.gaze;  % set before starting, replaces mouse input
buffer.start('gaze');

% Samples arrive at their original intervals, with new system timestamps.
% Preview up to five seconds. An experiment would run its trial loop here.
pause(min(5,double(ts(end)-ts(1))/1e6));
buffer.stop('gaze');
gaze = buffer.consumeN('gaze');           % read all samples collected so far

% All recorded gaze fields are available, including pupil diameter and
% eye openness. Plot only valid gaze points in normalized screen coordinates.
left  = gaze.left.gazePoint.onDisplayArea(:,gaze.left.gazePoint.valid);
right = gaze.right.gazePoint.onDisplayArea(:,gaze.right.gazePoint.valid);
figure('Name','Replayed gaze');
plot(left(1,:),left(2,:),'.',right(1,:),right(2,:),'.');
axis ij
axis([0 1 0 1])
legend('Left eye','Right eye')
xlabel('Horizontal position')
ylabel('Vertical position')
end
