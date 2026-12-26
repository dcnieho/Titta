"""Records of what happened during calibration, as they are stored in a session."""
import datetime

import numpy as np

from ..struct import Struct

# What the operator chose, as it is stored in the records
CONTINUE, SKIP, RESTART, REVALIDATE, SETUP, RESULTS, EXIT = 1, 2, -1, -2, -3, -4, -5


def _no_point():
    return np.full(5, np.nan)


_FIELDS = {
    # An element of session.attempt of Titta.calibrate, its cal, and an element of its val
    'standard_attempt': {'timestamp': '', 'device': '', 'eye': '', 'setup_status': np.nan, 'cal': None, 'val': list,
                         'status': np.nan, 'val_review_status': np.nan},
    'standard_cal': {'status': 1, 'point_status': list, 'flips': None, 'point_pos': None, 'point_ts': None, 'result': None,
                     'computed_cal': None, 'calibrated_eyes': None, 'data': None, 'timestamp': ''},
    'standard_val': {'status': 1, 'gaze_data': None, 'flips': None, 'point_pos': None, 'point_ts': None, 'all_data': None,
                     'timestamp': ''},
    # An element of session.attempt of Titta.calibrate_advanced, and elements of its cal and val: one for each time that a
    # point was collected or discarded. point is its number, x and y in pixels, and x and y as fraction of the screen
    'advanced_attempt': {'timestamp': '', 'device': '', 'eye': '', 'cal': list, 'val': list, 'loaded_from': None},
    'advanced_cal': {'point': _no_point, 'timestamp': '', 'was_cancelled': False, 'was_discarded': False, 'collect_status': None,
                     'discard_status': None, 'compute_result': None, 'computed_cal': None, 'calibrated_eyes': None},
    'advanced_val': {'point': _no_point, 'timestamp': '', 'which_cal': 0, 'was_cancelled': False, 'was_discarded': False,
                     'gaze_data': None, 'all_points': None},
}


def new_record(kind):
    """A record with all its fields. Those that are not filled in (yet) are empty, or NaN for a status."""
    return Struct({name: value() if callable(value) else value for name, value in _FIELDS[kind].items()})


def timestamp():
    """The current time of day as text, as MATLAB stores it."""
    return datetime.datetime.now().isoformat(' ', 'milliseconds')


def eye_label(eye):
    return 'both eyes' if eye == 'both' else f'{eye} eye'
