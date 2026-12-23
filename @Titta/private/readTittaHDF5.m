function data = readTittaHDF5(filename,paths)
% Only descend into requested branches. A full stream can also be sliced
% directly with h5read, independently of this reconstruction code.
if ischar(paths) || isstring(paths), paths = cellstr(paths); end
paths = regexprep(paths,'^/+|/+$','');
file = H5F.open(filename,'H5F_ACC_RDONLY','H5P_DEFAULT');
guard = onCleanup(@() H5F.close(file));
data = readFields(file,'',paths);
end

function out = readFields(group,path,paths)
names = fieldNames(group);
keys = tittaH5Names(names);
out = struct();
if ~isempty(paths)
    roots = regexprep(paths,'/.*$','');
    missing = roots(~ismember(roots,[names(:);keys(:)]));
    if ~isempty(missing)
        error('Titta:HDF5Path','No such field: %s/%s',path,missing{1})
    end
end
for k=1:numel(names)
    sub = {};
    if ~isempty(paths)
        match = strcmp(roots,names{k}) | strcmp(roots,keys{k});
        if ~any(match), continue; end
        sub = paths(match);
        if any(~contains(sub,'/'))
            sub = {};
        else
            sub = regexprep(sub,'^[^/]+/','');
        end
    end
    out.(names{k}) = readNode(group,keys{k},path,sub);
end
end

function v = readNode(parent,key,base,paths)
path = [base '/' key];
obj = H5O.open(parent,key,'H5P_DEFAULT');
kind = attribute(obj,'kind');
kind = kind{1};
if ~isempty(paths) && ~strcmp(kind,'struct')
    error('Titta:HDF5Path','Select the complete %s at %s or use h5read.',kind,path)
end
switch kind
    case 'struct'
        v = readFields(obj,path,paths);
    case 'messages'
        times = readNode(obj,'system_time_stamp',path,{});
        msg = readNode(obj,'message',path,{});
        v = [num2cell(times(:)) msg(:)];
    case 'table'
        columns = readFields(obj,path,{});
        names = fieldnames(columns);
        dims = shape(obj);
        values = struct2cell(columns);
        if isempty(names)
            v = table('Size',dims,'VariableTypes',{});
        else
            v = table(values{:},'VariableNames',names);
        end
        rows = attribute(obj,'row_names');
        if ~isempty(rows{1}), v.Properties.RowNames = rows; end
    case 'records'
        columns = readFields(obj,path,{});
        names = fieldnames(columns);
        v = emptyRecords(names,shape(obj));
        for k=1:numel(names)
            column = columns.(names{k});
            if ~iscell(column), column = num2cell(column); end
            if ~isempty(v), [v.(names{k})] = column{:}; end
        end
    case {'cell','struct_array'}
        dims = shape(obj);
        if strcmp(kind,'cell')
            v = cell(dims);
            for k=1:numel(v)
                v{k} = readNode(obj,num2str(k),path,{});
            end
        else
            v = emptyRecords(fieldNames(obj),dims);
            for k=1:numel(v)
                v(k) = readNode(obj,num2str(k),path,{});
            end
        end
    case 'images'
        offsets = double(readNode(obj,'offsets',path,{}));
        bytes = H5D.open(obj,'data');
        lengths = diff(offsets);
        if isempty(lengths)
            v = uint8([]);
        elseif all(lengths==lengths(1))
            v = reshape(H5D.read(bytes),lengths(1),numel(lengths));
        else
            v = cell(1,numel(lengths));
            space = H5D.get_space(bytes);
            % Read consecutive frames in blocks of about 8 MiB, as in the writer.
            first = 1;
            while first<=numel(v)
                last = first;
                while last<numel(v) && offsets(last+2)-offsets(first)<=8388608
                    last = last+1;
                end
                start = offsets(first);
                n = offsets(last+1)-start;
                block = uint8([]);
                if n>0
                    mem = H5S.create_simple(1,n,[]);
                    H5S.select_hyperslab(space,'H5S_SELECT_SET',start,[],n,[]);
                    block = H5D.read(bytes,'H5ML_DEFAULT',mem,space,'H5P_DEFAULT');
                end
                for k=first:last
                    v{k} = reshape(block(offsets(k)-start+1:offsets(k+1)-start),1,[]);
                end
                first = last+1;
            end
        end
    case {'char','cellstr','string','string_missing'}
        dims = shape(obj);
        if prod(dims)==0
            items = cell(dims);
        else
            items = H5D.read(obj);
        end
        if strcmp(kind,'char')
            if isempty(items), v = reshape('',dims); else, v = reshape(items{1},dims); end
        elseif startsWith(kind,'string')
            v = reshape(string(items),dims);
            if strcmp(kind,'string_missing'), v(attribute(obj,'missing')) = missing; end
        else
            v = reshape(items,dims);
        end
    case {'numeric','coordinates','logical'}
        dims = shape(obj);
        v = H5D.read(obj);
        if strcmp(kind,'logical'), v = logical(v); end
        if ~strcmp(kind,'coordinates') && nnz(dims~=1)>1
            v = permute(reshape(v,fliplr(dims)),numel(dims):-1:1);
        else
            v = reshape(v,dims);
        end
    otherwise
        error('Titta:HDF5Type','Unknown kind %s at %s',kind,path)
end
end

function out = emptyRecords(names,dims)
out = repmat(cell2struct(cell(numel(names),1),names,1),dims);
end

function names = fieldNames(obj)
names = attribute(obj,'fields');
if isempty(names{1}), names = {}; end
end

function dims = shape(obj)
dims = double(reshape(attribute(obj,'shape'),1,[]));
end

function v = attribute(obj,name)
attr = H5A.open_name(obj,name);
v = H5A.read(attr);
end
