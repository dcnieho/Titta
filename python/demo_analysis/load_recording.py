"""Finding and loading recordings and their trials, for all scripts in this folder.

Recordings are the HDF5 files that Titta for Python and Titta 3 for MATLAB save, and those of version 2 of Titta for
Python. Some information is not in the latter: fill it in below.
"""
import io
import json
import pickle
import re
import sys
import warnings
from pathlib import Path

import h5py
import numpy as np

from titta import Session, Struct, load_session
from titta.analysis import TrialMessages, find_trials, natural_order  # noqa: F401
from titta.struct import get

# ---- Options, for all scripts ----

# Which messages mark the start and end of a stimulus? None: those of the Titta demos, or those of the demos of
# version 2 (onset_<name> and offset_<name>). For other messages, fill in regular expressions that match them:
MESSAGES = None     # for example TrialMessages(start='show (.+)', end='hide (.+)', baseline='fixation point')

# These are only used for recordings that do not contain them. Recordings of version 2 never have the first two, and
# recordings made without an eye tracker (dummy=True) do not have the size of the screen
RESOLUTION = None       # (width, height) of the screen in pixels, for example (1920, 1080)
STIMULUS_RECT = None    # where the stimuli were: (left, top, right, bottom) in pixels. None: they filled the screen
SCREEN_SIZE = None      # (width, height) of the screen in mm, for example (527, 296). Heatmaps need it

# ----------------------------------


def analysis_folder():
    """The folder to analyze: that of these scripts, or the one that is given on the command line."""
    return Path(sys.argv[1]).absolute() if len(sys.argv) > 1 else Path(__file__).parent


def find_recordings(folder):
    """The files with recordings in the folder data/recordings, in the order of their names."""
    files = sorted((folder / 'data/recordings').glob('*.h5'), key=lambda f: natural_order(f.name))
    if not files:
        print(f"There are no recordings in {folder / 'data/recordings'}")
    return files


def load_recording(file, gaze=True):
    """Load a recording, without the parts that are not used here. ``gaze=False`` also leaves out the gaze data."""
    with h5py.File(file) as f:
        is_new = 'fields' in f.attrs
        paths = ['messages', 'calibration', 'settings', 'system_info', 'geometry', 'expt', *['data/gaze'] * gaze]
        paths = [path for path in paths if path in f]
    session = load_session(file, paths) if is_new else load_version2(file, gaze)
    if get(session, 'expt') is None:
        session.expt = Struct()
    if SCREEN_SIZE is not None and get(get(session, 'geometry', Struct()), 'display_area') is None:
        width, height = SCREEN_SIZE
        session.geometry = Struct(display_area=Struct(width=float(width), height=float(height)))
    if 'resolution' not in session.expt and RESOLUTION is not None:
        session.expt.resolution = np.array(RESOLUTION, float)
    if 'stim' not in session.expt and 'resolution' in session.expt:
        rect = (0, 0, *np.ravel(session.expt.resolution)) if STIMULUS_RECT is None else STIMULUS_RECT
        names = dict.fromkeys(trial.name for trial in _find_trials(Struct(session, data=None)))
        session.expt.stim = [Struct({'fInfo': Struct(name=name), 'scrRect': np.array(rect, float)}) for name in names]
    return session


def _find_trials(session, subject=''):
    return find_trials(session, subject, MESSAGES)


def load_trials(folder, gaze=True, fixations=False):
    """Yield the trials of all recordings. The name of the file is the name of the subject.

    ``fixations`` adds the fixations, for which b_detFix.py has to run first.
    """
    if fixations:
        import pandas as pd
        file = folder / 'results/allfixations.txt'
        if not file.is_file():
            raise FileNotFoundError(f'Run b_detFix.py first. There is no file {file}')
        columns = pd.read_csv(file, sep='\t', nrows=0).columns
        table = pd.read_csv(file, sep='\t', dtype={'Subject': str, 'Stimulus': str}, keep_default_na=False,
                            na_values={name: ['', 'NaN'] for name in columns if name not in ('Subject', 'Stimulus')})
        done = set(zip(table.Subject, table.RunNr))
        table = table.dropna(subset='FixStart')         # the rows of trials without fixations
        table = table.astype({name: int for name in ('StartSample', 'EndSample') if name in table and table[name].notna().all()})
        groups = dict(list(table.groupby(['Subject', 'RunNr'])))
    for file in find_recordings(folder):
        for trial in _find_trials(load_recording(file, gaze), file.stem):
            if fixations:
                key = trial.subject, trial.run
                if key not in done:
                    raise ValueError(f'{trial.id} is not in results/allfixations.txt. Run b_detFix.py again.')
                trial.fixations = groups.get(key, table.iloc[:0])
            yield trial


# ---- Recordings of version 2 of Titta for Python ----

def load_version2(file, gaze=True):
    """Load a recording of version 2: gaze, messages, information about the eye tracker and validation results."""
    file = Path(file)
    session = Session()
    with h5py.File(file) as f:
        info = {k: v for k, v in f.attrs.items() if isinstance(v, (str, float, int, np.number))}
        if gaze:
            table = _table(f['gaze'])
            session.data = Struct(gaze=Struct(
                system_time_stamp=table['system_time_stamp'].astype(np.int64), left=_eye(table, 'left'), right=_eye(table, 'right')))
        table = _table(f['msg'])
        session.messages = [(int(t), text) for t, text in zip(table['system_time_stamp'], table['msg'])]
        results = _table(f['calibration_history']) if 'calibration_history' in f else {}
    for sidecar in (file.with_suffix('.json'), file.with_name(f'{file.stem}_info.json')):
        if sidecar.is_file():
            info |= json.loads(sidecar.read_text())
            break
    if 'sampling_frequency' in info:
        session.settings = Struct(freq=float(info['sampling_frequency']))
    session.system_info = Struct(model=info.get('model', ''))
    if 'display_area' in info:
        session.geometry = Struct(display_area=Struct({k: np.array(v, float) if isinstance(v, list) else float(v)
                                                       for k, v in info['display_area'].items()}))
    session.metrics = 'titta2'      # the validation results were not computed in the same way as in version 3
    session.calibration = _validations(results, session.messages, info.get('titta_version'), file.name)
    return session


class _SafeUnpickler(pickle.Unpickler):
    """Only reads arrays. Text was saved as a pickle, and loading a pickle can otherwise run any code that is in it."""
    allowed = {(package, name) for package in ('numpy.core.multiarray', 'numpy._core.multiarray', 'numpy.core.numeric',
                                               'numpy._core.numeric', 'numpy')
               for name in ('_reconstruct', '_frombuffer', 'ndarray', 'dtype')}

    def find_class(self, module, name):
        if (module, name) not in self.allowed:
            raise pickle.UnpicklingError(f'This file contains {module}.{name}, which is not used in recordings.')
        if module.startswith(('numpy.core.', 'numpy._core.')):      # the name differs between NumPy 1 and 2
            module = ('numpy._core.' if hasattr(np, '_core') else 'numpy.core.') + module.rpartition('.')[2]
        return super().find_class(module, name)


def _table(group):
    """Read a table that was saved by pandas, as a dict of columns."""
    if 'shape' in group['axis1'].attrs:     # an empty table contains a row that does not count
        return {label.decode(): np.empty(0) for label in group['axis0'][()]}
    columns = {}
    for name in group:
        if match := re.fullmatch(r'block(\d+)_items', name):
            values = group[f'block{match[1]}_values']
            if values.dtype == object:
                values = _SafeUnpickler(io.BytesIO(values[0].tobytes())).load()
            else:
                values = values[()]
            columns |= {label.decode(): column for label, column in zip(group[name][()], values.T)}
    return columns


def _eye(table, eye):
    def xy(name):
        return np.column_stack([table[f'{eye}_{name}_{axis}'] for axis in 'xy']).astype(np.float32)
    return Struct(gaze_point=Struct(on_display_area=xy('gaze_point_on_display_area'), valid=table[f'{eye}_gaze_point_valid'] == 1),
                  pupil=Struct(diameter=table[f'{eye}_pupil_diameter'], valid=table[f'{eye}_pupil_valid'] == 1))


_EYES = ('left', 'right')
_COLUMNS = {'acc_1d': 'offset_{}_eye (deg)', 'rms_1d': 'RMS_S2S_{}_eye (deg)', 'std_1d': 'SD_{}_eye (deg)',
            'data_loss': 'Prop_data_loss_{}_eye'}


def _validations(table, messages, version, name):
    """One calibration, with an attempt for each row of the table with validation results."""
    logged = [text for _, text in messages if text.startswith('validation data quality')]
    attempts, selected = [], None
    for k, used in enumerate(table.get('Calibration used', [])):
        row = {key: np.array([table[column.format(eye)][k] for eye in _EYES], float) for key, column in _COLUMNS.items()}
        kind = _column_kind(row, logged, version, name)
        if kind == 'swapped':
            row['std_1d'], row['data_loss'] = row['data_loss'], row['std_1d']
        elif kind == 'proportion':
            row['data_loss'] = 100 * row['data_loss']
        # Data loss is only missing for an eye that was not calibrated. Accuracy also is if all data were lost
        eyes = ~np.isnan(row['data_loss'])
        if not eyes.any():
            eyes[:] = True
        val = Struct(status=1, validated_eyes=eyes, calibrated_eyes=eyes, **{key: v[eyes] for key, v in row.items()})
        attempts.append(Struct(eye='both' if eyes.all() else _EYES[int(eyes[1])], val=[val]))
        if used == 'used':
            selected = k + 1
    if not attempts:
        return []
    out = Struct(type='standard', attempt=attempts, was_skipped=False, selected_cal=np.nan if selected is None else selected)
    if selected:
        out.calibrated_eyes = attempts[selected - 1].val[0].calibrated_eyes
    return [out]


def _column_kind(row, logged, version, name):
    """What the columns for SD and data loss contain.

    Up to 2.0.4, data loss is a proportion ('proportion'), and later a percentage ('percentage'). From 2.0.5 to 2.1, the
    two columns are interchanged ('swapped'). The message about the same validation always has the right names.
    """
    expected = None
    if version:
        number = tuple(int(x) for x in re.findall(r'\d+', version)[:3])
        expected = 'proportion' if number < (2, 0, 5) else 'swapped' if number < (2, 2) else 'percentage'

    found = set()
    for text in logged:
        # For each quantity, the numbers of both eyes with as many decimals as they were written
        values = {}
        for label, number in re.findall(r'(\w+)_[LR]: ([-\d.]+|nan)', text):
            values.setdefault(label, []).append(number)

        def same(key, label):
            return all(np.isnan(value) if number == 'nan' else abs(value - float(number)) < .51 * 10. ** -len(number.partition('.')[2])
                       for value, number in zip(row[key], values[label]))
        if set(values) != {'Dev', 'RMS', 'SD', 'LOSS'} or not (same('acc_1d', 'Dev') and same('rms_1d', 'RMS')):
            continue
        if same('std_1d', 'SD') and same('data_loss', 'LOSS'):
            found.add('proportion' if list(values).index('SD') < list(values).index('LOSS') else 'percentage')
        if same('std_1d', 'LOSS') and same('data_loss', 'SD'):
            found.add('swapped')

    if expected in found or expected and not found:
        return expected
    if expected:
        warnings.warn(f'{name}: the columns with SD and data loss are not as expected for version {version}. '
                      'The names in the message about this validation were used instead.')
    elif not found:
        warnings.warn(f'{name}: it is not known which version of Titta saved this file. SD and data loss may be interchanged.')
    return next((kind for kind in ('proportion', 'percentage', 'swapped') if kind in found), 'percentage')
