"""Titta: experiments with Tobii eye trackers in PsychoPy."""
from .calibration.controller import Controller, PointEvent
from .errors import (CalibrationAborted, ClosedError, SampleTimeoutError, SessionFileError, TittaError,
                     TrackerNotFoundError)
from .eyes import gaze_pixels, get_eye_changes, get_eyes_to_use, get_gaze_duration_in_area
from .io import Session, load_session
from .quality import get_cal_val_points, get_validation_quality_message, get_validation_summary, validation_quality
from .settings import Settings
from .stimuli import stimulus_info
from .struct import Messages, Struct, Table
from .tracker import Titta

__version__ = '3.0.0'
__all__ = ['CalibrationAborted', 'ClosedError', 'Controller', 'Messages', 'PointEvent', 'SampleTimeoutError', 'Session', 'SessionFileError',
           'Settings', 'Struct', 'Table', 'Titta', 'TittaError', 'TrackerNotFoundError', 'gaze_pixels', 'get_cal_val_points',
           'get_eye_changes', 'get_eyes_to_use', 'get_gaze_duration_in_area', 'get_validation_quality_message', 'get_validation_summary',
           'load_session', 'stimulus_info', 'validation_quality']
