"""A recording session."""
import numpy as np

from ..quality import get_validation_summary
from ..struct import Messages, Struct, Table
from . import hdf5, tsv
from .filenames import get_filename

_COUNTS = ('session', 'attempt', 'calibration', 'validation')


class Session(Struct):
    """All data of a recording session.

    Its parts are described in HDF5_FORMAT.md. Add data of the experiment by
    assigning to new fields, for example ``session.expt = {'resolution': win.size}``.
    """
    __slots__ = ()

    def __setitem__(self, name, value):
        super().__setitem__(name, value)
        if name == 'messages' and value is not None and not isinstance(value, Messages):
            super().__setitem__(name, Messages(value))

    @property
    def validation_summary(self):
        """Table with one row per eye and completed validation.

        Angles are in degrees and ``data_loss`` is a percentage. ``selected``
        marks the last usable validation of the calibration that was chosen.
        """
        if 'calibration' in self:
            return get_validation_summary(self.calibration)
        return self['validation_summary']

    def save(self, filename, append_version=False, compression=1):
        """Save to an HDF5 file, that also MATLAB can read. Returns the name of the file.

        ``filename`` includes the folder, such as ``'recordings/subj1'``, or ``'./subj1'`` for the current one.
        ``append_version`` numbers the file if there is one already, otherwise
        that one is replaced. ``compression`` is 0 (none) to 9.

        For pandas DataFrames, unique nonempty string labels become table row names.
        Other indexes become columns, except for the default unnamed RangeIndex.
        """
        filename = get_filename(filename, append_version)
        out = Struct(self)
        if 'calibration' in self:
            summary = self.validation_summary
            for name in _COUNTS:
                summary[name] = summary[name].astype(np.float64)    # as in MATLAB
            out['validation_summary'] = summary
        hdf5.write(filename, out, compression)
        return filename

    def save_tsv(self, filename, append_version=False, message_mode='truncate'):
        """Save gaze and messages as text, see :func:`titta.io.tsv.save`."""
        return tsv.save(self, filename, append_version, message_mode)


def load_session(filename, paths=None):
    """Load a session that was saved from Python or MATLAB.

    ``paths`` limits what is read, for example ``['data/gaze', 'messages']``.
    Names can be those of Python or of MATLAB.
    """
    session = hdf5.read(filename, paths, Session)
    if 'validation_summary' in session:
        summary = session['validation_summary']
        if isinstance(summary, Table) and 'session' in summary:
            if summary.session is None:     # MATLAB stores an empty table without types
                session['validation_summary'] = get_validation_summary([])
            else:
                for name in _COUNTS:
                    summary[name] = summary[name].astype(np.int64)
                for name in summary:
                    summary._info[name].pop('name', None)       # the same names as in a new summary
    return session
