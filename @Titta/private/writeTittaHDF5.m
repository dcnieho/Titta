function writeTittaHDF5(filename,data,level)
% Build the entire file beside the destination before replacing it.
assert(isstruct(data) && isscalar(data),'Expected a scalar session struct.')
folder = fileparts(filename);
assert(~isfolder(filename),'Expected a file, found a folder: %s',filename)
assert(isfolder(folder),'Destination folder does not exist: %s',folder)
tmp = [tempname(folder) '.h5'];
cleanup = onCleanup(@() removeTemporary(tmp));
writeSession(tmp,data,level);
[ok,msg] = movefile(tmp,filename,'f');
assert(ok,'Could not replace %s: %s',filename,msg)
end

function removeTemporary(tmp)
if isfile(tmp), delete(tmp); end
end

function writeSession(filename,data,level)
file = H5F.create(filename,'H5F_ACC_EXCL','H5P_DEFAULT','H5P_DEFAULT');
guard = onCleanup(@() H5F.close(file));
% H5ML identifiers returned by the low-level API close on leaving scope.
cfg.text = H5T.copy('H5T_C_S1');
H5T.set_size(cfg.text,'H5T_VARIABLE');
H5T.set_cset(cfg.text,'H5T_CSET_UTF8');
cfg.level = level;
cfg.imageLevel = level;
writeFields(file,'',data,cfg);
H5F.flush(file,'H5F_SCOPE_GLOBAL');
end

function writeFields(group,path,value,cfg)
cfg.tableColumn = istable(value);
if cfg.tableColumn
    names = value.Properties.VariableNames;
else
    names = fieldnames(value);
end
keys = tittaH5Names(names);
textAttr(group,'fields',names,cfg);
for k=1:numel(names)
    writeNode(group,keys{k},path,value.(names{k}),cfg);
end
end

function writeNode(parent,key,base,v,cfg)
path = [base '/' key];
try
    if isa(v,'function_handle'), v = func2str(v); end
    if strcmp(path,'/messages') && iscell(v)
        g = groupOf(parent,key,'messages',cfg);
        if isempty(v)
            times = int64([]);
            messages = cell(0,1);
        else
            times = int64(vertcat(v{:,1}));
            messages = Titta.utils.ensureStringIsChar(v(:,2));
        end
        writeArray(g,'system_time_stamp',times,false,cfg);
        writeText(g,'message',messages,'cellstr',cfg);
    elseif isstruct(v) && (strcmp(path,'/tobii_log') || ...
            (strcmp(key,'notifications') && isfield(v,'notification')))
        % Columns for the common fields, one indexed payload per notification.
        g = groupOf(parent,key,'records',cfg);
        shapeAttr(g,size(v));
        names = fieldnames(v);
        textAttr(g,'fields',names,cfg);
        keys = tittaH5Names(names);
        for k=1:numel(names)
            column = {v.(names{k})};
            if strcmp(keys{k},'value')
                writeIndexed(g,keys{k},path,column,cfg);
            elseif strcmp(keys{k},'system_time_stamp')
                writeArray(g,keys{k},int64([column{:}]),false,cfg);
            else
                writeText(g,keys{k},column,'cellstr',cfg);
            end
        end
    elseif strcmp(key,'image') && endsWith(base,'/eye_images')
        writeImages(parent,key,v,cfg);
    elseif istable(v)
        g = groupOf(parent,key,'table',cfg);
        shapeAttr(g,size(v));
        textAttr(g,'row_names',v.Properties.RowNames,cfg);
        writeFields(g,path,v,cfg);
    elseif isstruct(v) && isscalar(v)
        if strcmp(key,'eye_images') && isfield(v,'isGif') && all(v.isGif(:))
            cfg.imageLevel = 0; % GIF frames are already compressed.
        end
        g = groupOf(parent,key,'struct',cfg);
        writeFields(g,path,v,cfg);
    elseif isstruct(v) || (iscell(v) && (isempty(v) || ~iscellstr(v)))
        writeIndexed(parent,key,base,v,cfg);
    elseif ischar(v) || isstring(v) || iscellstr(v)
        kind = class(v);
        if iscell(v), kind = 'cellstr'; end
        writeText(parent,key,v,kind,cfg);
    elseif (isnumeric(v) || islogical(v)) && isreal(v) && ~issparse(v)
        % SDK observations are floats promoted to doubles by the MEX.
        % Leave computed quality, target positions and user data untouched.
        measurement = (startsWith(path,'/data/') || startsWith(path,'/calibration/')) && ...
            ~isempty(regexp(path,'/(gaze|gaze_data)(/\d+)?/(left|right)/(gaze_origin|gaze_point|pupil|eye_openness)/(on_display_area|in_user_coords|in_track_box_coords|diameter)$','once'));
        if measurement && isa(v,'double'), v = single(v); end
        % One-sample stream and table columns must remain vectors.
        scalar = isscalar(v) && ~cfg.tableColumn && isempty(regexp(path,...
            '/(gaze|gaze_data|eye_images|time_sync|external_signals)/','once'));
        writeArray(parent,key,v,measurement,cfg,scalar);
    else
        error('Unsupported HDF5 value (%s).',class(v))
    end
catch ME
    if strcmp(ME.identifier,'Titta:HDF5Write'), rethrow(ME); end
    error('Titta:HDF5Write','Cannot write %s: %s',path,ME.message)
end
end

function writeIndexed(parent,key,base,v,cfg)
if isstruct(v)
    g = groupOf(parent,key,'struct_array',cfg);
    textAttr(g,'fields',fieldnames(v),cfg);
    v = num2cell(v);
else
    g = groupOf(parent,key,'cell',cfg);
end
shapeAttr(g,size(v));
for k=1:numel(v)
    writeNode(g,num2str(k),[base '/' key],v{k},cfg);
end
end

function g = groupOf(parent,key,kind,cfg)
g = H5G.create(parent,key,0);
textAttr(g,'kind',{kind},cfg);
end

function textAttr(obj,name,items,cfg)
if isempty(items), items = {''}; end
space = H5S.create_simple(1,numel(items),[]);
attr = H5A.create(obj,name,cfg.text,space,'H5P_DEFAULT');
H5A.write(attr,cfg.text,items(:));
end

function shapeAttr(obj,dims)
space = H5S.create_simple(1,numel(dims),[]);
attr = H5A.create(obj,'shape','H5T_NATIVE_ULLONG',space,'H5P_DEFAULT');
H5A.write(attr,'H5T_NATIVE_ULLONG',uint64(dims));
end

function writeText(parent,key,v,kind,cfg)
dims = size(v);
if ischar(v)
    items = {v(:).'};
elseif isstring(v)
    absent = find(ismissing(v(:)));
    if ~isempty(absent)
        kind = 'string_missing';
        v(absent) = "";
    end
    items = cellstr(v(:));
else
    items = v(:);
end
if any(cellfun(@(x) any(x==0,'all'),items)), error('Embedded NUL in text.'); end
space = H5S.create_simple(1,numel(items),[]);
ds = H5D.create(parent,key,cfg.text,space,'H5P_DEFAULT');
if ~isempty(items)
    H5D.write(ds,cfg.text,'H5S_ALL','H5S_ALL','H5P_DEFAULT',items);
end
textAttr(ds,'kind',{kind},cfg);
shapeAttr(ds,dims);
if strcmp(kind,'string_missing')
    space = H5S.create_simple(1,numel(absent),[]);
    attr = H5A.create(ds,'missing','H5T_NATIVE_ULLONG',space,'H5P_DEFAULT');
    H5A.write(attr,'H5T_NATIVE_ULLONG',uint64(absent));
end
end

function writeArray(parent,key,v,measurement,cfg,scalar)
persistent types
if isempty(types)
    types = struct('double','DOUBLE','single','FLOAT','int8','SCHAR','uint8','UCHAR',...
        'int16','SHORT','uint16','USHORT','int32','INT','uint32','UINT',...
        'int64','LLONG','uint64','ULLONG');
end
shape = size(v);
kind = 'numeric';
if islogical(v)
    v = uint8(v);
    kind = 'logical';
end
if nargin==6 && scalar
    dims = [];
elseif measurement && ~strcmp(key,'diameter')
    % MATLAB stores coordinates x samples. HDF5 sees samples x coordinates.
    dims = fliplr(shape);
    kind = 'coordinates';
elseif isvector(v) || isequal(shape,[0 0])
    dims = numel(v);
else
    dims = shape;
    v = permute(v,ndims(v):-1:1);
end
ds = numericDataset(parent,key,['H5T_NATIVE_' types.(class(v))],dims,cfg.level);
if ~isempty(v)
    H5D.write(ds,'H5ML_DEFAULT','H5S_ALL','H5S_ALL','H5P_DEFAULT',v);
end
textAttr(ds,'kind',{kind},cfg);
shapeAttr(ds,shape);
end

function ds = numericDataset(parent,key,type,dims,level)
if isempty(dims)
    space = H5S.create('H5S_SCALAR');
else
    space = H5S.create_simple(numel(dims),dims,[]);
end
props = 'H5P_DEFAULT';
if prod(dims)>=8192
    props = H5P.create('H5P_DATASET_CREATE');
    chunk = dims;
    for k=1:numel(dims)
        chunk(k) = min(chunk(k),max(1,floor(65536/prod(chunk(k+1:end)))));
    end
    H5P.set_chunk(props,chunk);
    if level>0
        H5P.set_shuffle(props);
        H5P.set_deflate(props,level);
    end
end
ds = H5D.create(parent,key,type,space,props);
end

function writeImages(parent,key,v,cfg)
% Equal-sized images are columns. Variable-length frames are uint8 cells.
g = groupOf(parent,key,'images',cfg);
if iscell(v)
    lengths = cellfun(@numel,v);
    assert(all(cellfun(@(x) isa(x,'uint8'),v(:))),'Expected uint8 frames.')
else
    assert(isempty(v) || isa(v,'uint8'),'Expected uint8 image bytes.')
    lengths = repmat(size(v,1),1,size(v,2));
end
offsets = uint64([0 cumsum(lengths(:).')]);
writeArray(g,'offsets',offsets,false,cfg);
total = double(offsets(end));
ds = numericDataset(g,'data','H5T_NATIVE_UCHAR',total,cfg.imageLevel);
space = H5D.get_space(ds);
first = 1;
while first<=numel(lengths)
    % Bound additional memory to about 8 MiB or one large frame.
    last = first;
    while last<numel(lengths) && offsets(last+2)-offsets(first)<=8388608
        last = last+1;
    end
    start = double(offsets(first));
    count = double(offsets(last+1))-start;
    if count>0
        if iscell(v)
            bytes = zeros(count,1,'uint8');
            for k=first:last
                pos = double(offsets(k))-start;
                bytes(pos+1:pos+lengths(k)) = v{k}(:);
            end
        else
            bytes = v(:,first:last);
        end
        mem = H5S.create_simple(1,count,[]);
        H5S.select_hyperslab(space,'H5S_SELECT_SET',start,[],count,[]);
        H5D.write(ds,'H5ML_DEFAULT',mem,space,'H5P_DEFAULT',bytes(:));
    end
    first = last+1;
end
end
