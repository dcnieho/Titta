"""Containers for session data."""
import dataclasses

import numpy as np

from .names import attribute, field, file_name


class Struct:
    """Named fields, available as attributes and as items.

    ``s.system_time_stamp``, ``s['system_time_stamp']`` and, for data that is
    shared with MATLAB, ``s['systemTimeStamp']`` are the same field. Iterating
    gives the names of the fields. Assigning to a new name adds a field.
    ``Struct(s, name=value)`` makes a copy, in which this field is changed or added.
    """
    __slots__ = ('_fields', '_info')

    def __init__(self, fields=None, /, **more):
        self._fields = {}
        self._info = {}     # per field: MATLAB name, kind and shape, if they are known
        for group in (items(fields) if fields else (), more.items()):
            keys = set()
            for name, value in group:
                key = self._key(name)
                if key in keys:
                    raise KeyError(f'{name} and {self._matlab_name(name)} would have the same name in a file.')
                keys.add(key)
                self[name] = value
        if isinstance(fields, Struct):
            self._info = {k: dict(v) for k, v in fields._info.items()} | {k: self._info[k] for k in more if k in self._info}

    def _key(self, name):
        if not isinstance(name, str):
            if isinstance(name, (int, np.integer)) and not isinstance(name, bool):
                name = str(name)
            else:
                raise TypeError(f'Field names are text, not {type(name).__name__}.')
        name = field(name)
        return name if name in self._fields else file_name(name)

    def _matlab_name(self, name):
        key = self._key(name)
        return self._info.get(key, {}).get('name', key)

    def __getitem__(self, name):
        return self._fields[self._key(name)]

    def __setitem__(self, name, value):
        key = self._key(name)
        if not key:
            raise KeyError(f'Not a usable field name: {name!r}')
        # Another spelling of an existing field is the same field, and keeps its original name.
        original = self._info.get(key, {}).get('name') if key in self._fields else \
            None if key == name else field(str(name))
        self._fields[key] = value
        self._info[key] = {'name': original} if original else {}

    def __delitem__(self, name):
        key = self._key(name)
        del self._fields[key]
        self._info.pop(key, None)

    def __getattr__(self, name):
        if name.startswith('_'):
            raise AttributeError(name)
        try:
            return self[name]
        except KeyError:
            raise AttributeError(f"There is no field '{name}'. Fields: {', '.join(self._fields) or 'none'}") from None

    def __setattr__(self, name, value):
        if name in Struct.__slots__:
            object.__setattr__(self, name, value)
        else:
            self[name] = value

    def __delattr__(self, name):
        try:
            del self[name]
        except KeyError:
            raise AttributeError(name) from None

    def __copy__(self):
        out = type(self).__new__(type(self))
        Struct.__init__(out, self)
        return out

    def __contains__(self, name):
        return isinstance(name, (str, int)) and self._key(name) in self._fields

    def __iter__(self):
        return iter(self._fields)

    def __len__(self):
        return len(self._fields)

    def __dir__(self):
        return [*super().__dir__(), *map(attribute, self._fields)]

    def __eq__(self, other):
        return isinstance(other, Struct) and same(self, other)

    __hash__ = None

    def __repr__(self):
        return f'{type(self).__name__}({", ".join(f"{k}={_brief(v)}" for k, v in self._fields.items())})'

    def to_dict(self):
        """Nested dicts, for example to print or to pass on to other packages."""
        def plain(v):
            if isinstance(v, Struct):
                return v.to_dict()
            return [plain(x) for x in v] if isinstance(v, list) else v
        return {k: plain(v) for k, v in self._fields.items()}

    def to_dataframe(self):
        """One row per sample. Nested fields get names such as ``left_pupil_diameter``. Needs pandas."""
        import pandas as pd
        return pd.DataFrame(dict(flatten(self)))


class Cell(list):
    """A list that came from a file.

    It remembers its shape in MATLAB, so that it gets the same shape when it is
    saved again. Lists of more than one dimension are in MATLAB order, column by column.
    """

    def __init__(self, values=(), shape=None, kind='cell', info=None, fields=None):
        super().__init__(values)
        self.shape = tuple(shape) if shape is not None else (1, len(self))
        self._kind = kind
        self._child_info = info
        self._child_fields = fields


class Table(Struct):
    """Named columns of equal length. Use ``to_dataframe()`` for a pandas DataFrame."""
    __slots__ = ('row_names',)

    def __init__(self, columns=None, /, row_names=None, **more):
        object.__setattr__(self, 'row_names', list(row_names or []))
        super().__init__(columns, **more)

    def __copy__(self):
        return type(self)(self, row_names=self.row_names)

    def __setattr__(self, name, value):
        if name == 'row_names':
            object.__setattr__(self, name, value)
        else:
            super().__setattr__(name, value)

    def to_dataframe(self):
        """As a pandas DataFrame, with the original names of the columns."""
        import pandas as pd
        return pd.DataFrame({self._matlab_name(k): list(v) if isinstance(v, Cell) else v for k, v in self._fields.items()},
                            index=self.row_names or None)


class Messages(list):
    """Messages in the order in which they were stored, as (time, text) pairs."""

    @property
    def system_time_stamp(self):
        """The times, in microseconds on the system clock."""
        return np.array([t for t, _ in self], np.int64)

    @property
    def message(self):
        """The texts."""
        return [text for _, text in self]

    def to_dataframe(self):
        """A pandas DataFrame with the columns ``system_time_stamp`` and ``message``."""
        import pandas as pd
        return pd.DataFrame({'system_time_stamp': self.system_time_stamp, 'message': self.message})


def get(record, name, default=None):
    """A field of a Struct, dict or object, or the default if it is absent or None."""
    if isinstance(record, (Struct, dict)):
        value = record[name] if name in record else None
    else:
        value = getattr(record, name, None)
    return default if value is None else value


def has_value(record, name):
    """Whether a field is present and not empty."""
    value = get(record, name)
    return value is not None and (not hasattr(value, '__len__') or len(value) > 0)


def flatten(data, prefix=''):
    """Yield (name, column) for all columns in nested data. Coordinates are split into x, y and z."""
    for name in data:
        value = data[name]
        label = prefix + name
        if isinstance(value, Struct):
            yield from flatten(value, label + '_')
        elif isinstance(value, np.ndarray) and value.ndim == 2 and value.shape[1] in (2, 3):
            for axis, column in zip('xyz', value.T):
                yield f'{label}_{axis}', column
        else:
            yield label, value


def same(a, b):
    """Whether two pieces of session data are equal. NaN equals NaN, and types of arrays matter."""
    if isinstance(a, Struct) and isinstance(b, Struct):
        return type(a) is type(b) and list(a) == list(b) and all(same(a[k], b[k]) for k in a)
    if isinstance(a, (list, tuple)) and isinstance(b, (list, tuple)):
        return len(a) == len(b) and all(map(same, a, b))
    if isinstance(a, (np.ndarray, np.generic)) or isinstance(b, (np.ndarray, np.generic)):
        a, b = np.asarray(a), np.asarray(b)
        return a.dtype == b.dtype and a.shape == b.shape and \
            np.array_equal(a, b, equal_nan=a.dtype.kind in 'fc')
    return type(a) is type(b) and (a == b or a != a and b != b)


def items(record):
    """(name, value) pairs of a Struct, dict or dataclass."""
    if isinstance(record, dict):
        return list(record.items())
    if dataclasses.is_dataclass(record):
        return [(field(f.name), getattr(record, f.name)) for f in dataclasses.fields(record)]
    return [(name, record[name]) for name in record]


def _brief(value):
    if isinstance(value, np.ndarray) and value.size > 6:
        return f'<{"x".join(map(str, value.shape))} {value.dtype}>'
    if isinstance(value, list) and len(value) > 6:
        return f'<list of {len(value)}>'
    return repr(value)
