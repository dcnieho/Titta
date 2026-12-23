function filename = saveData(data, filename, doAppendVersion, useV73)
    % Save all session data to mat-file
    %
    %    FILENAME = Titta.saveData(DATA, FILENAME) saves the data
    %    DATA (e.g. what is returned by Titta.collectSessionData(),
    %    and optionally including extra metadata added by the
    %    user), to a mat-file with the specified FILENAME.
    %    Overwrites existing FILENAME file. Returns the FILENAME at
    %    which the file was saved.
    %
    %    FILENAME = Titta.saveData(DATA, FILENAME, DOAPPENDVERSION)
    %    allows to automatically append a version number (_1, _2,
    %    etc) to the specified FILENAME if the destination file
    %    already exists. Default: false.
    %
    %    Set the optional fourth argument to true to force MAT v7.3.
    %    Oversized variables automatically use v7.3.
    %
    %    See also TITTA.SAVEDATATOHDF5, TITTA.COLLECTSESSIONDATA, TITTA.GETFILENAME

    % get filename and path
    if nargin<3
        doAppendVersion = false;
    end
    filename = Titta.getFileName(filename, doAppendVersion);

    % save
    assert(~isfolder(filename),'Destination is a directory: %s',filename)
    tmp = [tempname(fileparts(filename)) '.mat'];
    cleanup = onCleanup(@() removeTemporaryFile(tmp));
    try
        if nargin<4 || isempty(useV73), useV73 = false; end
        % MAT v7 can silently skip a variable exceeding 2 GiB.
        info = whos('data');
        if ~useV73 && info.bytes>=2^31
            % The 2 GiB limit is per variable when using -struct.
            for name = fieldnames(data).'
                value = data.(name{1});
                info = whos('value');
                if info.bytes>=2^31, useV73 = true; break; end
            end
        end
        if useV73
            save(tmp,'-struct','data','-v7.3');
            saved = whos('-file',tmp);
        else
            save(tmp,'-struct','data');
            % whos reports in-memory size, which can differ from the size on disk.
            % If save omitted any fields despite the size check, retry with v7.3.
            saved = whos('-file',tmp);
            if ~all(ismember(fieldnames(data),{saved.name}))
                save(tmp,'-struct','data','-v7.3');
                saved = whos('-file',tmp);
            end
        end
        assert(all(ismember(fieldnames(data),{saved.name})),'Incomplete MAT-file.')
        movefile(tmp,filename,'f');
    catch ME
        error('Titta: saveData: Error saving data:\n%s',ME.getReport('extended'))
    end
end

function removeTemporaryFile(file)
if isfile(file), delete(file); end
end
