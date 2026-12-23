# to build, run python -m pip wheel .
# to install, run python -m pip install .
# add -v switch to see output during build

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_wrapper import build

build(
    'TittaPy',
    ['src/Titta.cpp','src/types.cpp','src/utils.cpp','TittaPy/TittaPy.cpp'],
    depends=['../SDK/Titta/buffer_defaults.h', '../SDK/Titta/stream_dispatch.h', 'TittaPy/titta_python_helpers.h'],
    include_dirs=[
        '.',
        'deps/include',
        'deps/include/SDKv{}'
    ],
    library_dirs=[
        'deps/lib'
    ],
)
