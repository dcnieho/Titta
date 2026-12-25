function filename = getFileName(filename, doAppendVersion, ext, ignoreSuffix, addExt)
    % Get the filename for saving data
    %
    %    FILENAME = Titta.getFileName(FILENAME) checks the provided
    %    FILENAME.
    %
    %    FILENAME = Titta.getFileName(FILENAME, DOAPPENDVERSION)
    %    allows to automatically append a version number (_1, _2,
    %    etc) to the specified FILENAME if the destination file
    %    already exists. Default: false.
    %
    %    FILENAME = Titta.getFileName(FILENAME, DOAPPENDVERSION, EXT)
    %    extension to use when checking if file exists. Default:
    %    'mat'.
    %
    %    FILENAME = Titta.getFileName(FILENAME, DOAPPENDVERSION, EXT, IGNORESUFFIX)
    %    ignores suffixes of the provided filename when checking if
    %    files exist. E.g. if 'test' is provided as filename, and
    %    'test_gaze.tsv' exists at the provided path, this will be
    %    considered a hit when the '_gaze' suffix is ignored.
    %    Default: false.
    %
    %    FILENAME = Titta.getFileName(FILENAME, DOAPPENDVERSION, EXT, IGNORESUFFIX, ADDEXT)
    %    add the extension EXT to the end of the output filename.
    %    May be unwanted when generating a base filename, such as
    %    when storing data to a series of TSV files. Default:
    %    true.
    %
    %    See also TITTA.SAVEDATA, TITTA.SAVEDATATOHDF5

    if nargin<3
        ext = 'mat';
    end
    if nargin<4
        ignoreSuffix = false;
    end
    if nargin<5
        addExt = true;
    end

    % 1. get filename and path
    filename = Titta.utils.ensureStringIsChar(filename);
    ext = Titta.utils.ensureStringIsChar(ext);
    assert(ischar(filename) && isrow(filename) && ischar(ext) && isrow(ext), ...
        'Filename and extension must be character vectors or scalar strings.')
    [path,file,fext] = fileparts(filename);
    assert(~isempty(path),'Titta: getFileName: filename should contain a path')
    % eat extention off filename, preserve any other extension user may
    % have provided
    if ~isempty(fext) && ~strcmpi(fext,['.' ext])
        file = [file fext];
    end
    % add versioning info to file name, if wanted and if already
    % exists
    if nargin>=2 && doAppendVersion
        % see what files we have in data folder with the same name
        f = dir(path);
        f = f(~[f.isdir]);
        regStr = ['^' regexptranslate('escape',file) '(_\d+)?'];
        if ignoreSuffix
            regStr = [regStr '(?:_.*)?'];
        end
        regStr = [regStr '\.' regexptranslate('escape',ext) '$'];
        if ispc, regStr = ['(?i)' regStr]; end
        [starts,tokens] = regexp({f.name},regStr,'start','tokens','once');
        % An unnumbered match has an empty capture. It still counts as
        % version zero, so the first suffix is _1.
        matched = ~cellfun(@isempty,starts);
        if any(matched)
            versions = zeros(1,nnz(matched));
            hits = tokens(matched);
            for k=1:numel(hits)
                if ~isempty(hits{k}) && ~isempty(hits{k}{1})
                    versions(k) = str2double(hits{k}{1}(2:end));
                end
            end
            file = sprintf('%s_%.0f',file,max(versions)+1);
        end
    end
    % now make sure file ends with expected extension, or that it
    % does not if not wanted
    if addExt
        file = [file '.' ext];
    end
    % construct full filename
    filename = fullfile(path,file);
    if nargin>=2 && doAppendVersion && addExt
        assert(~isfile(filename) && ~isfolder(filename),'Destination already exists: %s',filename)
    end
end
