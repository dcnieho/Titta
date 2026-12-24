function session = loadRecording(filename,varargin)
% Read only the requested branches. When given a subject ID without an
% extension, use the same precedence as sessionFiles.
[~,~,ext] = fileparts(filename);
if ~ismember(lower(ext),{'.h5','.mat'})
    if isfile([filename '.mat'])
        filename = [filename '.mat'];
    else
        filename = [filename '.h5'];
    end
end
if isempty(which('Titta'))
    addpath(fileparts(fileparts(fileparts(mfilename('fullpath')))));
end
hdf = endsWith(filename,'.h5','IgnoreCase',true);
% Gaze analyses also need eye selection. Older recordings may lack
% individual fields, so only request those present in this file.
if any(strcmp(varargin,'data/gaze')) || any(strcmp(varargin,'eyeSelection'))
    varargin(strcmp(varargin,'eyeSelection')) = [];
    if hdf
        names = h5readatt(filename,'/','fields');
    else
        names = who('-file',filename);
    end
    fields = intersect({'calibration','settings'},names);
    varargin = union(varargin,fields);
end
if hdf
    session = Titta.loadDataFromHDF5(filename,varargin);
else
    fields = unique(regexprep(varargin,'/.*$',''));
    session = load(filename,fields{:});
end
end
