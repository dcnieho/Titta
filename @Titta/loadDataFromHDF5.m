function data = loadDataFromHDF5(filename,paths)
    % Load a session or selected paths, preserving the MATLAB hierarchy.
    % Example: Titta.loadDataFromHDF5(file,{'data/gaze','validation_summary'})
    % Paths accept either snake_case or original MATLAB field names.
    % See also Titta.saveDataToHDF5, h5read
    if nargin<2, paths = {}; end
    data = readTittaHDF5(char(filename),paths);
end
