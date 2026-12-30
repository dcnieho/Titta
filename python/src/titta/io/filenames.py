"""Numbered file names."""
import os
import re
from pathlib import Path


def get_filename(filename, append_version=False, ext='h5', ignore_suffix=False, add_ext=True):
    """Complete a file name, and number it if that is wanted.

    With ``append_version``, a file name that is already in use gets ``_1``,
    ``_2`` and so on, one more than the highest number that is present. With
    ``ignore_suffix``, files such as ``subj1_gaze.tsv`` count as a version of
    ``subj1``. An extension other than ``ext`` stays part of the name.

    The file name needs a folder, so that it is clear where the file goes. Use for
    example ``'./subj1'`` for the current folder.
    """
    if not os.path.dirname(os.fspath(filename)):
        raise ValueError(f"Provide the folder too, for example 'recordings/{filename}', or './{filename}' for the current "
                         'folder (as text, as a Path leaves out the dot).')
    path = Path(filename)
    name = path.name
    if not name:
        raise ValueError(f'No file name in: {filename}')
    if path.suffix.lower() == f'.{ext}'.lower():
        name = path.stem
    if append_version:
        pattern = re.compile(re.escape(name) + r'(_\d+)?' + ('(?:_.*)?' if ignore_suffix else '')
                             + re.escape(f'.{ext}'), re.IGNORECASE if os.name == 'nt' else 0)
        hits = [pattern.fullmatch(f.name) for f in path.parent.iterdir() if f.is_file()]
        # A name without a number counts as version 0
        versions = [int(m[1][1:]) if m[1] else 0 for m in hits if m]
        if versions:
            name = f'{name}_{max(versions) + 1}'
    if add_ext:
        name = f'{name}.{ext}'
    out = path.parent / name
    if append_version and add_ext and out.exists():
        raise FileExistsError(f'Destination already exists: {out}')
    return out
