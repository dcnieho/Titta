function filename = saveDataToHDF5(data,filename,doAppendVersion,compression)
    % Save a session, including experiment fields, to one portable .h5 file.
    % Titta.saveDataToHDF5(data,filename[,doAppendVersion[,compression]])
    % Append a number to avoid overwriting an existing file if requested
    % (default false). Compression is the gzip level, 0-9 (default 1).
    % See also Titta.loadDataFromHDF5, Titta.collectSessionData, Titta.saveData
    if nargin<3 || isempty(doAppendVersion), doAppendVersion = false; end
    if nargin<4 || isempty(compression), compression = 1; end
    validateattributes(compression,{'numeric'},{'scalar','integer','>=',0,'<=',9})
    filename = char(filename);
    if isempty(fileparts(filename)), filename = fullfile(pwd,filename); end
    filename = Titta.getFileName(filename,doAppendVersion,'h5');
    if isfield(data,'calibration')
        data.validationSummary = Titta.getValidationSummary(data.calibration);
    end
    writeTittaHDF5(filename,data,double(compression));
end
