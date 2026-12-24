function gaze = demoDummyGazeReplay(filename)
% Replay gaze through the Titta.SDK.EyeTracker dummy buffer without an eye tracker.
%
% gaze = demoDummyGazeReplay('session.mat') replays up to five seconds
% of a MAT or HDF5 recording and plots valid gaze points
% for the applicable eyes. Omit the filename to select a recording interactively.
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
% Load the original eye selection along with the recorded gaze.
here = fileparts(mfilename('fullpath'));
oldPath = path;
restore = onCleanup(@() path(oldPath));
addpath(fullfile(here,'..','demo_analysis','function_library'));
recording = loadRecording(filename,'data/gaze');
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
% Map replay time back into the original recording for eye selection.
if isempty(gaze.systemTimeStamp), return; end
original = ts(1) + (gaze.systemTimeStamp-gaze.systemTimeStamp(1));
eyes = Titta.getEyesToUse(recording,original);
[~,left,right] = Titta.gazePixels(gaze,[1 1],eyes);
figure('Name','Replayed gaze');
hold on
if any(eyes(1,:)), plot(left(1,:),left(2,:),'.','DisplayName','Left eye'); end
if any(eyes(2,:)), plot(right(1,:),right(2,:),'.','DisplayName','Right eye'); end
axis ij
axis([0 1 0 1])
legend('show')
xlabel('Horizontal position')
ylabel('Vertical position')
end
