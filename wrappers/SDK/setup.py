# to build, run python -m pip wheel .
# to install, run python -m pip install .
# add -v switch to see output during build

from pathlib import Path
import sys

folder = Path(__file__).resolve().parent
# in a source distribution, shared files are in the _shared folder
sys.path.insert(0, str(folder / '_shared' if (folder / '_shared').is_dir() else folder.parent))
from build_wrapper import build

build(
    'TittaPy',
    ['src/Titta.cpp','src/types.cpp','src/utils.cpp','TittaPy/TittaPy.cpp'],
    depends=['Titta/buffer_defaults.h', 'Titta/sample_buffer.h', 'Titta/stream_dispatch.h', 'Titta/Titta.h', 'TittaPy/titta_python_helpers.h'],
    include_dirs=[
        '.',
        'deps/include',
        'deps/include/SDKv{}'
    ],
    library_dirs=[
        'deps/lib'
    ],
)
