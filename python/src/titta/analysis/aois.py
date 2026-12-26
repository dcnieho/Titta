"""Areas of interest."""
import re
from pathlib import Path

import numpy as np
import pandas as pd
from PIL import Image

COLORS = ((230, 25, 75), (245, 130, 49), (67, 99, 216), (255, 225, 25), (60, 180, 75), (128, 0, 0), (66, 212, 244),
          (240, 50, 230), (169, 169, 169))


def load_aois(folder, threshold=.8):
    """Read the areas of interest of a stimulus: a dict of names and masks (height by width, boolean).

    Each PNG file in the folder is one area, with the size of the stimulus, and white inside the area.
    Pixels belong to it if they are brighter than ``threshold``, from 0 (black) to 1 (white). Only the red
    channel of color images is used.
    """
    if not 0 <= threshold < 1:
        raise ValueError('The threshold should be at least 0 and less than 1.')
    files = sorted((f for f in Path(folder).iterdir() if f.suffix.lower() == '.png'), key=lambda f: natural_order(f.name))
    return {f.stem: _load_mask(f, threshold) for f in files}


def _load_mask(file, threshold):
    with Image.open(file) as image:
        if image.mode == '1':
            return np.array(image)
        values = np.asarray(image if image.mode.startswith('I') or image.mode == 'L' else image.convert('RGB'))
        maximum = 65535 if image.mode.startswith('I') else 255
    return (values if values.ndim == 2 else values[..., 0]) / maximum > threshold


def natural_order(name):
    """Key for sorting names, with numbers in them in numerical order."""
    return [(0, int(part), '') if part.isdigit() else (1, 0, part.lower()) for part in re.split(r'(\d+)', name) if part]


def find_aois(x, y, resolution, rect, aois):
    """In which areas of interest positions on the screen are.

    ``x`` and ``y`` are in pixels, ``rect`` is where the stimulus was (left, top, right, bottom). Returns a table
    with the number of the position (``index``, counted from 0), and the number and name of the area. If areas
    overlap, a position in several of them has a row for each. Areas are counted from 1. Other numbers
    are 0 (``other``: on the stimulus, but in none of the areas), -1 (``off stimulus``) and -2 (``off screen``).
    """
    x, y = np.atleast_1d(x), np.atleast_1d(y)
    left, top, right, bottom = rect
    # The left and top edge belong to an area, the right and bottom edge do not
    on_screen = (x >= 0) & (y >= 0) & (x < resolution[0]) & (y < resolution[1])
    on_stimulus = on_screen & (x >= left) & (y >= top) & (x < right) & (y < bottom)
    hits = np.zeros((len(x), len(aois)), bool)
    for k, mask in enumerate(aois.values()):
        height, width = mask.shape
        column = np.floor((x[on_stimulus] - left) * width / (right - left)).astype(int)
        row = np.floor((y[on_stimulus] - top) * height / (bottom - top)).astype(int)
        hits[on_stimulus, k] = mask[np.minimum(row, height - 1), np.minimum(column, width - 1)]
    names, rows = list(aois), []
    for k in range(len(x)):
        if hits[k].any():
            rows += [(k, n + 1, names[n]) for n in np.flatnonzero(hits[k])]
        else:
            rows.append((k, 0, 'other') if on_stimulus[k] else (k, -1, 'off stimulus') if on_screen[k] else (k, -2, 'off screen'))
    return pd.DataFrame(rows, columns=['index', 'AOINr', 'AOIName'])


def outline(mask):
    """The pixels at the edge of an area."""
    padded = np.pad(mask, 1)
    inside = np.ones_like(mask)
    for dy in range(3):
        for dx in range(3):
            inside &= padded[dy:dy + mask.shape[0], dx:dx + mask.shape[1]]
    return mask & ~inside


def draw_aois(image, aois, colors=COLORS, opacity=.35, outline_opacity=.9):
    """A copy of an image with areas of interest drawn on it."""
    image = image.copy()
    for k, (name, mask) in enumerate(aois.items()):
        if mask.shape != image.shape[:2]:
            raise ValueError(f'The area of interest {name!r} and the image differ in size.')
        edge = outline(mask)
        for part, alpha in ((mask & ~edge, opacity), (edge, outline_opacity)):
            image[part] = np.rint(image[part] * (1 - alpha) + np.array(colors[k % len(colors)]) * alpha)
    return image
