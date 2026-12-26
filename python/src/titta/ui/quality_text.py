"""Texts with the quality of a validation, with the formatting of ``titta.ui.markup``."""
import numpy as np

from ..eyes import eye_mask
from ..struct import get

DEG = '\N{DEGREE SIGN}'
HEADER = '<u>Validation<u>  <i>offset   SD    RMS-S2S  loss<i>'


def hex_color(color):
    return ''.join(f'{round(c):02x}' for c in color[:3])


def _per_eye(eye, colors, val):
    """For each validated eye its name, a function that gives text its colour, and a function that gives a measure."""
    eyes = get(val, 'validated_eyes')
    eyes = eye_mask(eye) if eyes is None else np.asarray(eyes, bool).reshape(2)
    names = [k for k in (0, 1) if eyes[k]]
    return [(('Left', 'Right')[k], lambda text, k=k: f'<color={hex_color(colors[k])}>{text}<color>',
             lambda name, i=i: float(np.atleast_1d(val[name])[i])) for i, k in enumerate(names)]


def average_text(eye, colors, val):
    """Averages for the top of the results screen."""
    lines = [HEADER]
    for name, colored, get_ in _per_eye(eye, colors, val):
        acc, std, rms, loss = map(get_, ('acc_1d', 'std_1d', 'rms_1d', 'data_loss'))
        label = {'Left': ' ', 'Right': ''}[name] + colored(f'{name} eye')
        lines.append(f'{label}:  {acc:.2f}{DEG}   {std:.2f}{DEG}   {rms:.2f}{DEG}  {loss:3.0f}%')
    return '\n'.join(lines)


def menu_text(eye, colors, val):
    """One line for in a menu."""
    return 'val: ' + ', '.join(f'{colored(name)}: {get_("acc_1d"):.2f}{DEG} (loss {get_("data_loss"):.0f}%)'
                               for name, colored, get_ in _per_eye(eye, colors, val))


def point_text(colors, quality):
    """Quality for one point."""
    columns = [[], [], [], []]
    for k, eye in enumerate(('left', 'right')):
        if eye not in quality:
            continue
        q = quality[eye]
        x, y = np.ravel(q.acc_2d)
        offset = f'{q.acc_1d:.2f}{DEG}, ({x:.2f}{DEG},{y:.2f}{DEG})'
        for column, text in zip(columns, (offset, f'{q.std_1d:.2f}{DEG}', f'{q.rms_1d:.2f}{DEG}', f'{q.data_loss:3.0f}%')):
            column.append((f'<color={hex_color(colors[k])}>', text))
    lines = []
    for label, column in zip(('Offset:', 'Precision SD:', 'Precision RMS:', 'Data loss:'), columns):
        # The column of the right eye starts at the same place in each line
        widths = [len(text) for _, text in columns[0]]
        cells = [f'{color}{text}<color>' + ', ' * (label == 'Offset:' and k == 0 and len(column) == 2)
                 + ' ' * (0 if k == len(column) - 1 else width - len(text) + 2 * (label != 'Offset:'))
                 for k, ((color, text), width) in enumerate(zip(column, widths))]
        # Align the numbers below the first one of the offset
        lines.append(f'{label:<15}' + ''.join(cells))
    return '\n'.join(lines)
