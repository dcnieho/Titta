"""Reading and writing the HDF5 session format, see HDF5_FORMAT.md.

The format stores for each field its MATLAB name, type and shape. When a loaded
session is saved again, these are kept for everything that was not changed.
"""
import dataclasses
import datetime
import enum
import os
import re
import sys
import uuid
from pathlib import Path

import h5py
import numpy as np

from ..errors import SessionFileError
from ..names import file_name, matlab_name, valid_name
from ..struct import Cell, Messages, Struct, Table

TEXT = h5py.string_dtype('utf-8')
BLOCK = 8 * 1024 * 1024
# Parts of a session that Titta itself makes, which have MATLAB names
OWN = {'data', 'messages', 'tobii_log', 'system_info', 'software_info', 'geometry', 'settings',
       'calibration', 'validation_summary'}
# Lists in those parts that are cell arrays in MATLAB, also if all elements have the same fields
CELLS = {'calibration', 'attempt', 'val', 'cal', 'point_status', 'eye_colors', 'fill_color', 'edge_color', 'text_color'}
# Arrays in those parts that keep two dimensions, also if one of them is 1
MATRICES = {'point_pos', 'point_ts', 'acc_2d', 'rms_2d', 'std_2d', 'offs'}
# Coordinates for one point, which are columns in MATLAB
COLUMNS = re.compile(r'/calibration/.*(/quality(/\d+)?/(left|right)/(acc|rms|std)_2d|/points(/\d+)?/position)')
# Lists with an element for each point. In MATLAB these are struct arrays, and in the file there is no difference between
# a struct and an array with one of them. The gaze data of an advanced validation record are for one point, and not a list
PER_POINT = re.compile(r'/calibration/.*(/val/\d+(/all_points)?/(quality|gaze_data)|result/points)')
STREAM = re.compile(r'/(gaze|gaze_data|eye_images|time_sync|external_signals)/')
# The eye tracker delivers these with single precision
MEASUREMENT = re.compile(
    r'/(data|calibration)/(.*/)?(gaze|gaze_data)(/\d+)?/(left|right)/(gaze_origin|gaze_point|pupil|eye_openness)/'
    r'(on_display_area|in_user_coords|in_track_box_coords|diameter)')


# ---- writing ----

def write(filename, data, compression=1):
    """Write a session. The file is only replaced once the new one is complete."""
    filename = Path(filename)
    if filename.is_dir():
        raise SessionFileError(f'Expected a file, found a folder: {filename}')
    if not filename.parent.is_dir():
        raise SessionFileError(f'Destination folder does not exist: {filename.parent}')
    if compression not in range(10):
        raise ValueError('The compression level must be 0 to 9.')
    tmp = filename.parent / f'titta_{uuid.uuid4().hex}.h5'
    try:
        with h5py.File(tmp, 'x') as f:
            _Writer(int(compression)).fields(f, '', data)
        os.replace(tmp, filename)
    finally:
        tmp.unlink(missing_ok=True)


class _Writer:
    def __init__(self, level):
        self.level = level
        self.image_level = level

    def fields(self, group, path, value, in_table=False):
        keys = {}
        for key in value:
            name = value._info[key].get('name')
            if name is None:
                own = path.split('/')[1] in OWN if path else key in OWN
                name = matlab_name(key, path) if own else key
            name = valid_name(name)
            if file_name(name) in keys:
                raise SessionFileError(f'Cannot write {path}: two fields would be called {file_name(name)}')
            keys[file_name(name)] = name, key
        _text_attr(group, 'fields', [name for name, _ in keys.values()])
        for file_key, (_, key) in keys.items():
            self.node(group, file_key, path, value[key], value._info[key], in_table)

    def node(self, parent, key, base, v, info=None, in_table=False):
        path = f'{base}/{key}'
        try:
            self._node(parent, key, base, path, v, info or {}, in_table)
        except SessionFileError:
            raise
        except Exception as e:
            raise SessionFileError(f'Cannot write {path}: {e}') from e

    def _node(self, parent, key, base, path, v, info, in_table):
        own = path.split('/')[1] in OWN
        if path == '/messages' and v is not None:
            v = Messages(v)
            for t, text in v:
                if isinstance(t, (bool, float)) or not isinstance(text, str):
                    raise TypeError('Messages are pairs of a time in integer microseconds and a text.')
            g = _group(parent, key, 'messages')
            n = len(v)
            self.array(g, 'system_time_stamp', v.system_time_stamp, (n, 1) if n else (0, 0))
            _text(g, 'message', v.message, 'cellstr', (n, 1))
            return
        if key == 'image' and base.endswith('/eye_images'):
            return self.images(parent, key, v)

        v = _convert(v, own, key)
        if isinstance(v, Struct):
            if isinstance(v, Table):
                g = _group(parent, key, 'table')
                lengths = {len(v[c]) for c in v}
                if len(lengths) > 1:
                    raise ValueError('The columns of a table must have the same length.')
                n = lengths.pop() if lengths else 0
                _shape_attr(g, (n, len(v)))
                _text_attr(g, 'row_names', v.row_names)
                self.fields(g, path, v, True)
            elif path == '/tobii_log' or key == 'notifications' and 'notification' in v:
                self.records(parent, key, path, v, info)
            else:
                g = _group(parent, key, 'struct')
                level = self.image_level
                if key == 'eye_images' and 'is_gif' in v and np.all(v.is_gif):
                    self.image_level = 0    # GIF frames are already compressed
                self.fields(g, path, v)
                self.image_level = level
        elif isinstance(v, str):
            _text(parent, key, [v], 'string' if info.get('kind') == 'string' else 'char', info.get('shape'))
        elif isinstance(v, list):
            self.list(parent, key, path, v, own, in_table)
        else:
            shape = info.get('shape')
            if v is None:
                v, shape = np.empty(0), (0, 0)
            v = np.asarray(v)
            measurement = MEASUREMENT.fullmatch(path)
            if measurement and v.dtype == np.float64:
                v = v.astype(np.float32)
            coordinates = bool(measurement) and key != 'diameter'
            if shape is None and v.shape == (2,) and COLUMNS.fullmatch(path):
                shape = (2, 1)
            if v.ndim == 0 and (in_table or STREAM.search(path)):
                v = v.reshape(1)
            self.array(parent, key, v, shape, coordinates, in_table)

    def list(self, parent, key, path, v, own, in_table):
        shape = v.shape if isinstance(v, Cell) and np.prod(v.shape) == len(v) else \
            (0, 0) if not v and not in_table else (len(v), 1) if in_table or own and key == 'gaze_data' and '/all_points/' not in path else (1, len(v))
        kind = v._kind if isinstance(v, Cell) else None
        if kind == 'char' and len({len(x) for x in v}) == 1:
            # The rows of a character matrix
            return _text(parent, key, [''.join(map(''.join, zip(*v)))], 'char', (len(v), len(v[0])))
        if all(isinstance(x, str) for x in v) and (v or kind in ('cellstr', 'string') or in_table):
            return _text(parent, key, v, 'string' if kind in ('string', 'string_missing') else 'cellstr', shape)
        if v and all(x is None or isinstance(x, str) for x in v) and (kind == 'string_missing' or in_table):
            return _text(parent, key, v, 'string_missing', shape)
        structs = [isinstance(x, (Struct, dict)) or dataclasses.is_dataclass(x) for x in v]
        if v and all(structs):
            v_ = [_convert(x, own, '') for x in v]
            uniform = len({tuple(x) for x in v_}) == 1
        else:
            v_, uniform = v, not v
        infos = getattr(v, '_child_info', None)
        if len(v) == 1 and uniform and kind in ('struct_array', None) and own and PER_POINT.fullmatch(path):
            return self.node(parent, key, path.rsplit('/', 1)[0], v_[0], infos[0] if infos else None)
        if uniform and (kind == 'struct_array' or kind is None and v and not (own and key in CELLS)):
            g = _group(parent, key, 'struct_array')
            # The names of the first element apply to all
            names = getattr(v, '_child_fields', None)
            if v_:
                names = [n if n is not None else matlab_name(k) if own else k
                         for k, n in ((k, v_[0]._info[k].get('name')) for k in v_[0])]
            _text_attr(g, 'fields', list(map(valid_name, names or [])))
        else:
            g = _group(parent, key, 'cell')
        _shape_attr(g, shape)
        for k, x in enumerate(v_):
            self.node(g, str(k + 1), path, x, infos[k] if infos and len(infos) == len(v_) else None)

    def records(self, parent, key, path, v, info):
        g = _group(parent, key, 'records')
        n = {len(v[k]) for k in v}
        if len(n) != 1:
            raise ValueError('The columns must have the same length.')
        n = n.pop()
        shape = info.get('shape') or (n, 1)
        _shape_attr(g, shape if np.prod(shape) == n else (n, 1))
        _text_attr(g, 'fields', [v._info[k].get('name') or matlab_name(k) for k in v])
        for k in v:
            if k == 'value':
                c = _group(g, k, 'cell')
                _shape_attr(c, (1, n) if n else (0, 0))
                infos = getattr(v[k], '_child_info', None)
                for i, x in enumerate(v[k]):
                    self.node(c, str(i + 1), f'{path}/{k}', x, infos[i] if infos and len(infos) == n else None)
            elif k == 'system_time_stamp':
                self.array(g, k, np.asarray(v[k], np.int64), (1, n) if n else (0, 0))
            else:
                _text(g, k, list(v[k]), 'cellstr', (1, n) if n else (0, 0))

    def array(self, parent, key, v, shape=None, coordinates=False, in_table=False):
        """Write numbers. The shape is the one in MATLAB, and is only used if it fits."""
        if v.dtype.kind not in 'biuf':
            raise TypeError(f'Unsupported type of data: {v.dtype}')
        if v.dtype.kind == 'f' and v.dtype.itemsize not in (4, 8):
            v = v.astype(np.float64)
        kind = 'numeric'
        # In MATLAB vectors are matrices too, and these become arrays of one dimension here. Remember that this one is not
        is_matrix = v.ndim == 2 and (1 in v.shape or v.shape == (0, 0)) and parent.name.split('/')[1] not in OWN and key not in OWN
        if v.dtype == bool:
            v, kind = v.astype(np.uint8), 'logical'
        fits = shape is not None and np.prod(shape) == v.size
        if v.ndim == 0:
            shape = (1, 1)
        elif coordinates:
            kind = 'coordinates'
            if v.ndim != 2:
                raise ValueError('Expected samples by coordinates.')
            if v.size or not fits:
                shape = v.shape[::-1]
            v = v.reshape(shape[::-1])
        elif v.ndim == 1:
            if not fits or sum(d != 1 for d in shape) > 1 and v.size:
                shape = (v.size, 1) if in_table else (1, v.size)
        else:
            shape = v.shape
            if v.ndim == 2 and 1 in shape or shape == (0, 0):
                v = v.reshape(-1)
        ds = _dataset(parent, key, v.dtype.newbyteorder('='), v.shape, self.level)
        if v.size:
            ds[...] = v
        _text_attr(ds, 'kind', [kind])
        _shape_attr(ds, shape)
        if is_matrix:
            ds.attrs.create('python_dimensions', np.uint64(2))

    def images(self, parent, key, v):
        frames = [] if v is None else list(v)
        for x in frames:
            if not isinstance(x, np.ndarray) or x.dtype != np.uint8:
                raise TypeError('Expected images as uint8 arrays.')
        g = _group(parent, key, 'images')
        offsets = np.cumsum([0] + [x.size for x in frames], dtype=np.uint64)
        self.array(g, 'offsets', offsets)
        ds = _dataset(g, 'data', np.uint8, (int(offsets[-1]),), self.image_level)
        # Combine small frames, as writing in blocks is faster
        block, size, start = [], 0, 0
        for k, x in enumerate(frames):
            block.append(x.reshape(-1))
            size += x.size
            if size and (size >= BLOCK or k == len(frames) - 1):
                ds[start:start + size] = np.concatenate(block)
                block, size, start = [], 0, start + size


def _convert(v, own, key):
    """Turn a value into a Struct, str, list, array, number or None."""
    if isinstance(v, np.ma.MaskedArray):
        raise TypeError('Masked arrays are not supported. Fill them first.')
    if isinstance(v, (Struct, str)) or v is None:
        return str(v) if isinstance(v, str) else v
    pd = sys.modules.get('pandas')
    if pd is not None:
        if isinstance(v, pd.DataFrame):
            return _table(v, pd)
        if isinstance(v, (pd.Series, pd.Index)):
            return _column(v, pd)
    if isinstance(v, enum.Enum):
        return v.name
    # Functions and display objects are stored as their name, also if they are dataclasses
    if isinstance(v, dict) or dataclasses.is_dataclass(v) and not callable(v):
        return Struct(v)
    if isinstance(v, (Path, os.PathLike)):
        return os.fspath(v)
    if isinstance(v, (datetime.date, datetime.time)):
        return v.isoformat()
    if isinstance(v, (bytes, bytearray)):
        return np.frombuffer(v, np.uint8)
    if isinstance(v, np.ndarray):
        if v.dtype.kind in 'OUMm':
            if v.ndim == 0:
                return str(v)
            if v.ndim > 1:
                raise TypeError('Text and objects can only be stored in lists of one dimension.')
            return v.tolist() if v.dtype.kind in 'OU' else v.astype(str).tolist()
        return v
    if isinstance(v, (bool, float, np.bool_, np.number)):
        return v
    if isinstance(v, int):
        return _integers(v, own, key)
    if isinstance(v, Cell):
        return v
    if isinstance(v, (list, tuple, range)):
        v = list(v)
        # Numbers, also in rows of equal length, become an array
        rows = [x if isinstance(x, (list, tuple)) else None for x in v]
        matrix = v and None not in rows and len({len(x) for x in rows}) == 1 and not (own and key in CELLS)
        flat = [x for r in rows for x in r] if matrix else v
        if flat and all(isinstance(x, (bool, np.bool_)) for x in flat):
            return np.array(v)
        if flat and all(isinstance(x, (int, float, np.number)) and not isinstance(x, bool) for x in flat):
            if all(isinstance(x, int) for x in flat):
                return _integers(v, own, key)
            return np.array(v)
        return v
    if callable(v):
        name = getattr(v, '__qualname__', None)
        return f'{v.__module__}.{name}' if name else f'{type(v).__module__}.{type(v).__qualname__}'
    raise TypeError(f'Unsupported type: {type(v).__name__}')


def _integers(v, own, key):
    """MATLAB uses doubles for its settings and records. Data of the user stay integers."""
    if own and not key.endswith('time_stamp'):
        return np.array(v, np.float64)
    try:
        return np.array(v, np.int64)
    except OverflowError:
        return np.array(v, np.uint64)


def _table(df, pd):
    index = df.index
    row_names = []
    if len(index) and index.is_unique and all(isinstance(x, str) and x for x in index):
        row_names = list(index)
    elif any(name is not None for name in index.names) or not (
            isinstance(index, pd.RangeIndex) and index.start == 0 and index.step == 1):
        # Keep original row identifiers, including those left after filtering a DataFrame.
        df = df.reset_index()
    out = Table(row_names=row_names)
    for name in df.columns:
        if not isinstance(name, (str, int)):
            raise TypeError(f'Unsupported column name: {name!r}')
        if name in out:
            raise ValueError(f'Two columns would be called {file_name(str(name))}')
        out[name] = _column(df[name], pd)
    return out


def _column(s, pd):
    values = s.to_numpy()
    if values.dtype.kind in 'biuf':
        return values
    if pd.api.types.is_numeric_dtype(s.dtype) and values.dtype.kind == 'O':
        return s.to_numpy(np.float64, na_value=np.nan)      # integers with missing values
    absent = s.isna()
    if values.dtype.kind in 'Mm':
        values = s.astype(str)
    return [None if gone else x for x, gone in zip(values, absent)]


def _group(parent, key, kind):
    g = parent.create_group(key)
    _text_attr(g, 'kind', [kind])
    return g


def _text_attr(obj, name, items):
    items = list(items) or ['']
    obj.attrs.create(name, np.array(items, object), (len(items),), TEXT)


def _shape_attr(obj, shape):
    obj.attrs.create('shape', np.array(shape, np.uint64))


def _text(parent, key, items, kind, shape):
    absent = [k + 1 for k, x in enumerate(items) if x is None]
    items = ['' if x is None else x for x in items]
    if any('\0' in x for x in items):
        raise ValueError('Embedded NUL in text.')
    if kind == 'char':
        # MATLAB counts UTF-16 units
        n = len(items[0].encode('utf-16-le', 'surrogatepass')) // 2
        if shape is None or np.prod(shape) != n:
            shape = (1, n) if n else (0, 0)
    elif shape is None or np.prod(shape) != len(items):
        shape = (1, len(items))
    ds = parent.create_dataset(key, (len(items),), TEXT)
    if items:
        ds[...] = np.array(items, object)
    _text_attr(ds, 'kind', [kind])
    _shape_attr(ds, shape)
    if kind == 'string_missing':
        ds.attrs.create('missing', np.array(absent, np.uint64))


def _dataset(parent, key, dtype, dims, level):
    options = {}
    if int(np.prod(dims, dtype=np.int64)) >= 8192 and dims:
        chunk = list(dims)
        for k in range(len(dims)):
            chunk[k] = min(chunk[k], max(1, 65536 // int(np.prod(chunk[k + 1:], dtype=np.int64))))
        options['chunks'] = tuple(chunk)
        if level:
            options.update(shuffle=True, compression='gzip', compression_opts=level)
    return parent.create_dataset(key, dims, dtype, **options)


# ---- reading ----

def read(filename, paths=None, into=Struct):
    """Read a session, or only the requested parts of it."""
    if isinstance(paths, (str, os.PathLike)):
        paths = [paths]
    paths = [str(p).strip('/').split('/') for p in paths or []]
    filename = Path(filename)
    if not filename.is_file():
        raise FileNotFoundError(f'File not found: {filename}')
    with h5py.File(filename, 'r') as f:
        if 'fields' not in f.attrs:
            raise SessionFileError(f'Not a session file of Titta 3: {filename}')
        return _read_fields(f, '', paths, into())


def _names(obj):
    names = list(obj.attrs['fields'])
    return [] if names == [''] else names


def _shape(obj):
    return tuple(int(d) for d in np.atleast_1d(obj.attrs['shape']))


def _read_fields(group, path, paths, out):
    names = _names(group)
    keys = [file_name(n) for n in names]
    for p in paths:
        if p[0] not in names and p[0] not in keys:
            raise SessionFileError(f'No such field: {path}/{p[0]}')
    for name, key in zip(names, keys):
        sub = [p[1:] for p in paths if p[0] in (name, key)]
        if paths and not sub:
            continue
        if any(not p for p in sub):
            sub = []        # the entire field
        value, info = _read(group, key, path, sub, in_table=isinstance(out, Table))
        out[name] = value
        out._info[key] = {'name': name, **info}
    return out


def _read(parent, key, base, paths=(), in_table=False):
    """A value, and what is needed to store it in the same way again."""
    path = f'{base}/{key}'
    obj = parent[key]
    kind = obj.attrs['kind'][0]
    if paths and kind != 'struct':
        raise SessionFileError(f'Select the complete {kind} at {path}, or read parts of it with h5py.')
    own = path.split('/')[1] in OWN
    if kind == 'struct':
        v = _read_fields(obj, path, paths, Struct())
        if key == 'eye_images':
            _shape_images(v)
        if PER_POINT.fullmatch(path) and (key != 'gaze_data' or 'point_pos' in parent):
            return Cell([v], (1, 1), 'struct_array', [{}], _names(obj)), {}
        return v, {}
    if kind == 'messages':
        return Messages(zip(map(int, obj['system_time_stamp'][()]), obj['message'].asstr()[()])), {}
    info = {'kind': kind}
    if kind == 'images':
        offsets = obj['offsets'][()].astype(np.int64)
        data = obj['data'][()]
        return [data[a:b] for a, b in zip(offsets[:-1], offsets[1:])], info
    info['shape'] = shape = _shape(obj)
    if kind in ('table', 'records'):
        v = _read_fields(obj, path, (), Table(row_names=[r for r in obj.attrs['row_names'] if r]) if kind == 'table' else Struct())
        return v, info
    if kind in ('cell', 'struct_array'):
        children = [_read(obj, str(k + 1), path) for k in range(int(np.prod(shape)))]
        return Cell([v for v, _ in children], shape, kind, [i for _, i in children],
                    _names(obj) if kind == 'struct_array' else None), info
    if kind in ('char', 'string', 'string_missing', 'cellstr'):
        items = list(obj.asstr()[()]) if obj.size else []
        if kind == 'char':
            text = items[0] if items else ''
            if len(shape) == 2 and shape[0] > 1 and text and len(text) == np.prod(shape):
                rows = [text[k::shape[0]] for k in range(shape[0])]
                return Cell(rows, (1, len(rows)), kind), info
            return text, info
        for k in np.atleast_1d(obj.attrs.get('missing', [])):
            items[int(k) - 1] = None
        if kind.startswith('string') and shape == (1, 1) and items[0] is not None and not in_table:
            return items[0], info
        return Cell(items, shape, kind), info
    if kind not in ('numeric', 'logical', 'coordinates'):
        raise SessionFileError(f'Unknown kind {kind} at {path}')
    v = obj[()]
    if kind == 'logical':
        v = v.astype(bool)
    if 'python_dimensions' in obj.attrs:
        return v.reshape(shape), info
    if obj.ndim == 0:
        return (bool(v) if kind == 'logical' else float(v) if v.dtype == np.float64 else v), info
    if shape == (0, 0):
        if MEASUREMENT.fullmatch(path) and key != 'diameter':
            v = np.empty((0, 2 if key == 'on_display_area' else 3), v.dtype)
        elif v.dtype == np.float64 and kind == 'numeric' and not STREAM.search(path) and not own_matrix(path, own):
            v = None
    elif own_matrix(path, own):
        v = v.reshape(shape)
    return v, info


def own_matrix(path, own):
    return own and not COLUMNS.fullmatch(path) and (path.rsplit('/', 1)[1] in MATRICES or path.endswith((
        '/eye_history/calibrated_eyes', '/samples/left/position', '/samples/right/position')))


def _shape_images(v):
    """Raw frames become height by width. GIF images stay as they are."""
    if not all(k in v for k in ('image', 'width', 'height')):
        return
    gif = np.broadcast_to(v.is_gif if 'is_gif' in v else False, len(v.image))
    for k, (x, w, h, g) in enumerate(zip(v.image, v.width, v.height, gif)):
        if not g and x.size and x.size == int(w) * int(h):
            v.image[k] = x.reshape(int(h), int(w))
