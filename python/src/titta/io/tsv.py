"""Export to text files."""
import csv
import re

import numpy as np

from ..struct import flatten
from .filenames import get_filename


def save(session, filename, append_version=False, message_mode='truncate'):
    """Save gaze to ``<filename>_gaze.tsv`` and messages to ``<filename>_messages.tsv``.

    Tabs in messages become ``\\t``. Of messages with more than one line only
    the first is stored, or, if ``message_mode`` is ``'replace'``, line ends
    become ``\\n``. Returns the file name without the endings above.
    """
    if message_mode not in ('truncate', 'replace'):
        raise ValueError(f"message_mode is 'truncate' or 'replace', not {message_mode!r}")
    columns = dict(flatten(session.data.gaze))
    rows = []
    for time, text in session.messages:
        text = text.replace('\t', '\\t')
        if message_mode == 'truncate':
            text = re.split(r'[\r\n]', text, maxsplit=1)[0]
        else:
            text = re.sub(r'\r\n?|\n', r'\\n', text)
        rows.append((time, text))
    base = get_filename(filename, append_version, 'tsv', ignore_suffix=True, add_ext=False)
    _write(f'{base}_gaze.tsv', columns, zip(*map(_format, columns.values())))
    _write(f'{base}_messages.tsv', ('timestamp', 'message'), rows)
    return base


def _format(column):
    column = np.asarray(column)
    if column.dtype == bool:
        column = column.astype(np.uint8)
    if column.dtype.kind == 'f':
        return ['NaN' if np.isnan(x) else str(x) for x in column]
    return column.tolist()


def _write(filename, header, rows):
    with open(filename, 'w', newline='', encoding='utf-8') as f:
        writer = csv.writer(f, delimiter='\t', lineterminator='\n')
        writer.writerow(header)
        writer.writerows(rows)
