"""Trials of a recording, found by the messages that were stored when a stimulus appeared and disappeared."""
import re
from dataclasses import dataclass

import numpy as np
import pandas as pd

from ..eyes import gaze_pixels, get_eye_changes, get_eyes_to_use
from ..quality import effective_frequency, round_half_up
from ..struct import Struct, get


@dataclass(frozen=True)
class TrialMessages:
    """How to recognize the messages of a trial.

    These are regular expressions, that have to match the whole message. The first group in
    ``start`` and ``end`` is the name of the stimulus. ``baseline`` is for a message before the
    stimulus, such as the start of a fixation point, and is optional.
    """
    start: str
    end: str
    baseline: str = None


#: The messages of the Titta demos, and those of the demos of version 2 of Titta for Python
KNOWN_MESSAGES = (TrialMessages(r'STIM ON:\s*(.+?)(?:\s+\[[-+.\d\s]+\])?', r'STIM OFF:\s*(.+)', 'FIX ON'),
                  # The LSL demo for MATLAB adds the search time to the last one
                  TrialMessages('onset_(.+)', r'offset_(.+?)(?:_\d+\.\d{3})?', 'fix on'))


@dataclass
class Trial:
    """One presentation of a stimulus. Several presentations of the same stimulus are separate trials.

    ``samples`` and ``fixations`` are pandas DataFrames, with times in ms from stimulus onset and
    positions in pixels from the top left of the screen.
    """
    subject: str
    run: int                        #: number of the trial in the recording, counted from 1
    name: str                       #: of the stimulus
    start: int                      #: stimulus onset, in microseconds
    end: int                        #: stimulus offset, in microseconds
    baseline_start: int = None      #: in microseconds, None without a baseline
    messages: list = None           #: pairs (time in microseconds, text), from the baseline to stimulus offset
    frequency: float = None         #: sampling frequency, in Hz
    resolution: tuple = None        #: width and height of the screen, in pixels
    screen_size: tuple = None       #: width and height of the screen, in mm
    stimulus: Struct = None         #: what the experiment stored about the stimulus, see :func:`titta.stimulus_info`
    eye_periods: list = None        #: (start, end, (left, right)): which eyes were calibrated
    samples: pd.DataFrame = None    #: gaze and pupil size, from the baseline to stimulus offset
    fixations: pd.DataFrame = None  #: see :func:`detect_fixations`

    @property
    def id(self):
        """A unique name, such as ``subj1_R003``."""
        return f'{self.subject}_R{self.run:03d}'

    @property
    def duration(self):
        """Duration of the stimulus, in ms."""
        return (self.end - self.start) / 1000

    @property
    def baseline(self):
        """Start of the baseline relative to stimulus onset, in ms: 0 or less."""
        return 0. if self.baseline_start is None else (self.baseline_start - self.start) / 1000

    @property
    def rect(self):
        """Where the stimulus was on the screen: left, top, right, bottom in pixels."""
        rect = get(self.stimulus, 'scr_rect')
        if rect is None:
            raise ValueError(f'The recording does not tell where {self.name} was on the screen.')
        return np.array(rect, float).reshape(4)

    def quality(self):
        """How many samples were received and are valid, for each calibrated eye.

        The expected number of samples follows from the duration of the stimulus. Samples that
        are missing at its start or end, or altogether, therefore also count as missing.
        """
        rows = []
        stimulus = self.samples[self.samples.time >= 0]
        for e, eye in enumerate(('left', 'right')):
            duration = sum(end - start for start, end, eyes in self.eye_periods if eyes[e]) / 1000
            if not duration:
                continue
            expected = max(1, round_half_up(duration * self.frequency / 1000))
            received = int(stimulus[f'{eye}_used'].sum())
            valid = int(stimulus[f'{eye}_x'].notna().sum())
            rows.append({
                'Eye': eye, 'DurationMs': duration, 'Frequency': self.frequency, 'ExpectedSamples': expected,
                'ReceivedSamples': received, 'ValidSamples': valid, 'MissingPct': 100 * max(0, 1 - received / expected),
                'InvalidPct': 100 * (1 - valid / received) if received else np.nan,
                'DataLossPct': 100 * max(0, 1 - valid / expected)})
        return pd.DataFrame(rows)


def find_trials(session, subject='', messages=None):
    """The trials of a recording, in the order in which they were presented.

    ``messages`` is a :class:`TrialMessages`, by default the one of :data:`KNOWN_MESSAGES` that
    occurs in the recording. Gaze is included if it was loaded. That needs the screen resolution, in
    ``session.expt.resolution``. The position of a stimulus on the screen comes from ``session.expt.stim``.
    """
    log = session.messages
    marks = _find_marks(log, messages)
    expt = get(session, 'expt', Struct())
    resolution = get(expt, 'resolution')
    resolution = None if resolution is None else tuple(np.ravel(resolution).tolist())
    area = get(get(session, 'geometry', Struct()), 'display_area')
    common = {
        'frequency': get_frequency(session), 'resolution': resolution,
        'screen_size': None if area is None else (float(area.width), float(area.height))}
    stimuli = get(expt, 'stim', [])
    stimuli = [stimuli] if isinstance(stimuli, Struct) else stimuli
    gaze = get(get(session, 'data', Struct()), 'gaze')
    changes = get_eye_changes(session)

    trials = []
    for run, (name, first, start, end) in enumerate(marks, 1):
        begin, onset, offset = (log[k][0] for k in (first, start, end))
        if offset <= onset:
            raise ValueError(f'Trial {run} ({name}) ends at or before its start.')
        info = [s for s in stimuli if s.f_info.name == name]
        if len(info) > 1:
            raise ValueError(f'Expected one stimulus called {name} in session.expt.stim, but there are {len(info)}.')
        edges = [onset, *changes[(changes > onset) & (changes < offset)].tolist(), offset]
        eyes = get_eyes_to_use(session, edges[:-1]).tolist()
        trials.append(Trial(
            subject, run, name, onset, offset, begin if first < start else None, log[first:end + 1],
            stimulus=info[0] if info else None, eye_periods=list(zip(edges, edges[1:], map(tuple, eyes))),
            samples=None if gaze is None else _samples(session, gaze, begin, onset, offset, resolution), **common))
    return trials


def get_frequency(session):
    """Expected gaze sampling rate of a recording in Hz.

    Uses ``session.settings.freq`` and identifies the tracker from ``session.system_info.model``,
    falling back to ``session.settings.tracker``. For the ``X2-30_Compact``, a recorded SDK
    setting of 40 Hz gives 30 Hz. Returns None if the frequency is missing.

    This rate comes from the recording metadata. Missing samples do not lower it.
    """
    return effective_frequency(get(session, 'settings'), get(get(session, 'system_info'), 'model'))


def _find_marks(log, messages):
    """Name of the stimulus, and the numbers of the messages at baseline, onset and offset of each trial."""
    texts = [text for _, text in log]
    if messages is None:
        messages = next((m for m in KNOWN_MESSAGES if any(re.fullmatch(m.start, text) for text in texts)), KNOWN_MESSAGES[0])
    marks, baseline, current = [], None, None
    for k, text in enumerate(texts):
        if start := re.fullmatch(messages.start, text):
            if current:
                raise ValueError(f'{text!r} started before the end of {current[0]!r}.')
            current = start[1], k if baseline is None else baseline, k
        elif end := re.fullmatch(messages.end, text):
            if not current or current[0] != end[1]:
                raise ValueError(f'{text!r} without a message for the start of this stimulus just before it.')
            marks.append((*current, k))
            current = baseline = None
        elif not current and messages.baseline and re.fullmatch(messages.baseline, text):
            baseline = k
    if current:
        raise ValueError(f'There is no message for the end of {current[0]!r}, the last stimulus.')
    return marks


def _samples(session, gaze, begin, onset, offset, resolution):
    if resolution is None:
        raise ValueError('The resolution of the screen is needed, in session.expt.resolution.')
    stamps = gaze.system_time_stamp
    select = np.flatnonzero((stamps >= begin) & (stamps < offset))
    part = Struct(system_time_stamp=stamps[select], **{
        eye: Struct(gaze_point=Struct(on_display_area=gaze[eye].gaze_point.on_display_area[select],
                                      valid=gaze[eye].gaze_point.valid[select])) for eye in ('left', 'right')})
    eyes = get_eyes_to_use(session, part.system_time_stamp)
    columns = {'system_time_stamp': part.system_time_stamp, 'time': (part.system_time_stamp - onset) / 1000}
    for eye, xy in zip(('left', 'right'), gaze_pixels(part, resolution, eyes)[1:]):
        columns[f'{eye}_x'], columns[f'{eye}_y'] = xy.T
    for eye in ('left', 'right'):
        # Measuring the pupil does not need a calibration
        pupil = get(gaze[eye], 'pupil')
        columns[f'{eye}_pupil'] = np.full(len(select), np.nan) if pupil is None else \
            np.where(np.asarray(pupil.valid[select], bool), pupil.diameter[select].astype(float), np.nan)
    columns['left_used'], columns['right_used'] = eyes.T
    return pd.DataFrame(columns)


def average_eyes(samples):
    """Gaze position (samples by 2), averaged over both eyes. If one eye is not usable, it is the position of the other."""
    return np.column_stack([samples[[f'left_{axis}', f'right_{axis}']].mean(axis=1) for axis in 'xy'])
