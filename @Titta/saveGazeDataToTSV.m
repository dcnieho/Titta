function filenameBase = saveGazeDataToTSV(data, filenameBase, doAppendVersion, messageTruncateMode)
    % Save gaze and message data to tsv files
    %
    %    FILENAMEBASE = Titta.saveGazeDataToTSV(DATA, FILENAMEBASE)
    %    saves the gaze and messages in DATA to a two tsv files
    %    starting with FILENAME. DATA is expected to contain
    %    the fields from Titta.CollectSessionData, and as such
    %    messages are expected at data.messages, and gaze data at
    %    data.data.gaze. Tab characters in the messages are
    %    replaced with \t. Overwrites existing files. Returns the
    %    FILENAMEBASE at which the files were saved.
    %
    %    FILENAMEBASE = Titta.saveGazeDataToTSV(DATA, FILENAMEBASE, DOAPPENDVERSION)
    %    allows to automatically append a version number (_1, _2,
    %    etc) to the specified FILENAMEBASE if the destination
    %    files already exist. Default: false.
    %
    %    FILENAMEBASE = Titta.saveGazeDataToTSV(DATA, FILENAMEBASE, DOAPPENDVERSION, MESSAGETRUNCATEMODE)
    %    allows to specify what happens with messages that consist
    %    of more than one line. By default (mode: 'truncate') only
    %    the first line of such messages is stored. Mode 'replace'
    %    replaces newline characters with \n.
    %
    %    See also TITTA.SAVEDATA, TITTA.COLLECTSESSIONDATA, TITTA.GETFILENAME

    % get filename and path
    if nargin<3
        doAppendVersion = false;
    end
    filenameBase = Titta.getFileName(filenameBase, doAppendVersion, 'tsv', true, false);

    % prepare messages
    data.messages(:,2) = Titta.utils.ensureStringIsChar(data.messages(:,2));
    data.messages(:,2) = strrep(data.messages(:,2),sprintf('\t'),'\t');
    if nargin<4
        messageTruncateMode = 'truncate';
    end
    if strcmp(messageTruncateMode,'truncate')
        data.messages(:,2) = regexprep(data.messages(:,2),'[\r\n].*','');
    elseif strcmp(messageTruncateMode,'replace')
        data.messages(:,2) = regexprep(data.messages(:,2),'\r\n?|\n','\\n');
    else
        error('message truncate mode ''%s'' is not understood, should be ''truncate'' or ''replace''',messageTruncateMode);
    end

    % save
    try
        [path,fileBase] = fileparts(filenameBase);
        % gaze data
        [fields, dat] = getFields(data.data.gaze, {},{});
        dat = cellfun(@transpose,dat,'uni',false);
        t = table(dat{:},'VariableNames',fields);
        writetable(t, fullfile(path, [fileBase '_gaze.tsv']), 'FileType', 'text', 'Delimiter', '\t');
        % messages
        t = table(cat(1,data.messages{:,1}),data.messages(:,2),'VariableNames',{'timestamp','message'});
        writetable(t, fullfile(path, [fileBase '_messages.tsv']), 'FileType', 'text', 'Delimiter', '\t');
    catch ME
        error('Titta: saveGazeDataToTSV: Error saving data:\n%s',ME.getReport('extended'))
    end
end

%%% Flatten columns for TSV export
function [fields, data] = getFields(dat, fields, data, prefix)
if nargin<4
    prefix = '';
end
assert(isstruct(dat),'Input should be a struct or struct array')
if isscalar(dat)
    % struct (struct of arrays)
    [fields, data] = getFieldsStruct(dat, fields, data, prefix);
else
    % array of structs
    [fields, data] = getFieldsStructArray(dat, fields, data, prefix);
end
end

function [fields, data] = getFieldsStruct(dat, fields, data, prefix)
fs = fieldnames(dat);
for f=1:length(fs)
    lbl = to_snake_case(fs{f});
    if ~isempty(prefix)
        lbl = [prefix '_' lbl];
    end

    if isstruct(dat.(fs{f}))
        [fields, data] = getFields(dat.(fs{f}), fields, data, lbl);
    else
        if ismember(size(dat.(fs{f}),1), [2,3])
            clbl = 'xyz';
            for i=1:size(dat.(fs{f}),1)
                fields{1,end+1} = [lbl '_' clbl(i)];
                data{1,end+1}   = dat.(fs{f})(i,:);
            end
        elseif size(dat.(fs{f}),1)>1
            % pack in cell
            fields{1,end+1} = lbl;
            data{1,end+1}   = num2cell(dat.(fs{f}),1);
        else
            fields{1,end+1} = lbl;
            data{1,end+1}   = dat.(fs{f});
        end
    end
end
end

function [fields, data] = getFieldsStructArray(dat, fields, data, prefix)
fs = fieldnames(dat);
dat= struct2table(dat);
for f=1:length(fs)
    lbl = to_snake_case(fs{f});
    if ~isempty(prefix)
        lbl = [prefix '_' lbl];
    end

    my_dat = dat(:,f).Variables.';
    if isstruct(my_dat)
        [fields, data] = getFields(my_dat, fields, data, lbl);
    else
        if ismember(size(my_dat,1), [2,3])
            clbl = 'xyz';
            for i=1:size(my_dat,1)
                fields{1,end+1} = [lbl '_' clbl(i)];
                data{1,end+1}   = my_dat(i,:);
            end
        elseif size(my_dat,1)>1
            % pack in cell
            fields{1,end+1} = lbl;
            data{1,end+1}   = num2cell(my_dat,1);
        else
            fields{1,end+1} = lbl;
            data{1,end+1}   = my_dat;
        end
    end
end
end

function str = to_snake_case(str)
iUpper = find(isstrprop(str,'upper'));
for i=fliplr(iUpper)
    str = [str(1:i-1) '_' lower(str(i)) str(i+1:end)];
end
end
