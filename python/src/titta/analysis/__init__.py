"""Functions for analyzing recordings. The scripts in ``python/demo_analysis`` show how to use them.

These need ``pip install titta[analysis]``.
"""
try:
    import pandas
    import PIL.Image
except ImportError as e:
    raise ImportError('Analyzing recordings needs some more packages. Install them with: pip install titta[analysis]') from e
del pandas, PIL

from .aois import COLORS, draw_aois, find_aois, load_aois, natural_order
from .drawing import (draw_dot, draw_label, draw_line, gaze_video, load_image, resize_image, save_image, stimulus_file, trial_image,
                      write_video)
from .fixations import FIXATION_COLUMNS, detect_fixations
from .heatmaps import Heatmap, gaussian_map, overlay
from .plots import add_gaze_button, plot_trial
from .trials import KNOWN_MESSAGES, Trial, TrialMessages, average_eyes, find_trials, get_frequency
from .validation import plot_calibration, plot_validation, recording_metrics, saved_calibrations, saved_validations

__all__ = ['COLORS', 'FIXATION_COLUMNS', 'Heatmap', 'KNOWN_MESSAGES', 'Trial', 'TrialMessages', 'add_gaze_button', 'average_eyes',
           'detect_fixations', 'draw_aois', 'draw_dot', 'draw_label', 'draw_line', 'find_aois', 'find_trials', 'gaussian_map',
           'gaze_video', 'get_frequency', 'load_aois', 'load_image', 'natural_order', 'overlay', 'plot_calibration', 'plot_trial',
           'plot_validation', 'recording_metrics', 'resize_image', 'save_image', 'saved_calibrations', 'saved_validations',
           'stimulus_file', 'trial_image', 'write_video']
