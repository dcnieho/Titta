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
if endsWith(filename,'.h5','IgnoreCase',true)
    if isempty(which('Titta'))
        addpath(fileparts(fileparts(fileparts(mfilename('fullpath')))));
    end
    session = Titta.loadDataFromHDF5(filename,varargin);
else
    fields = unique(regexprep(varargin,'/.*$',''));
    session = load(filename,fields{:});
end
end
