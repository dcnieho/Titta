# to build, run python -m pip wheel .
# to install, run python -m pip install .
# add -v switch to see output during build

from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from build_wrapper import build

build(
    'TittaLSLPy',
    ['../SDK/src/Titta.cpp','../SDK/src/types.cpp','../SDK/src/utils.cpp','src/TittaLSL.cpp','TittaLSLPy/TittaLSLPy.cpp'],
    depends=['../SDK/Titta/buffer_defaults.h', '../SDK/Titta/stream_dispatch.h', '../SDK/TittaPy/titta_python_helpers.h', 'TittaLSL/binary.h', 'TittaLSL/eye_image.h', 'TittaLSL/notification.h', 'TittaLSL/TittaLSL.h'],
    include_dirs=[
        '.',
        'deps/include',
        '../SDK',
        '../SDK/deps/include',
        '../SDK/deps/include/SDKv{}'
    ],
    library_dirs=[
        'deps/lib',
        '../SDK/deps/lib'
    ],
)
