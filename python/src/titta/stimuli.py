"""Description of stimuli, for storing with a recording."""
from pathlib import Path

import numpy as np

from .struct import Struct


def screen_rect(stimulus):
    """Where a PsychoPy stimulus is on the screen: left, top, right, bottom in pixels from the top left."""
    x, y = np.asarray(stimulus.verticesPix, float).T
    width, height = stimulus.win.size
    return np.array([width / 2 + x.min(), height / 2 - y.max(), width / 2 + x.max(), height / 2 - y.min()])


def stimulus_info(stimulus, file=None):
    """Describe a PsychoPy image, so that an analysis can find gaze on it.

    ``stimulus`` is an ``ImageStim`` or another stimulus with corners, which has the position and size that it has in
    the experiment. ``file`` is its file, by default the one from which the image was loaded. Store the result with the
    recording, together with the resolution of the screen::

        session.expt = {'resolution': win.size, 'stim': [stimulus_info(image) for image in images]}

    The example analyses for Python and MATLAB use this to find the image file and where it was on the screen.
    """
    if file is None:
        file = stimulus.image
        if not isinstance(file, (str, Path)):
            raise ValueError('Provide the file of this stimulus, as it was not loaded from one.')
    file = Path(file).absolute()
    rect = np.round(screen_rect(stimulus), 3)
    from PIL import Image
    try:
        with Image.open(file) as image:
            width, height = image.size
    except OSError:     # not an image, such as a video
        width, height = rect[2:] - rect[:2]
    return Struct({
        'fInfo': Struct({'name': file.name, 'folder': str(file.parent), 'fname': file.stem}),
        'size': np.array([height, width], float),               # as in MATLAB, height first
        'scaleFac': np.array([(rect[2] - rect[0]) / width, (rect[3] - rect[1]) / height]),
        'scrRect': rect})
