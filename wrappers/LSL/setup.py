# to build, run python -m pip wheel .
# to install, run python -m pip install .
# add -v switch to see output during build

from pathlib import Path
import sys

folder = Path(__file__).resolve().parent
# in a source distribution, shared files are in the _shared folder
sys.path.insert(0, str(folder / '_shared' if (folder / '_shared').is_dir() else folder.parent))
from build_wrapper import build, SDK_dir

build(
    'TittaLSLPy',
    [f'{SDK_dir}/src/Titta.cpp',f'{SDK_dir}/src/types.cpp',f'{SDK_dir}/src/utils.cpp','src/TittaLSL.cpp','TittaLSLPy/TittaLSLPy.cpp'],
    depends=[f'{SDK_dir}/Titta/buffer_defaults.h', f'{SDK_dir}/Titta/sample_buffer.h', f'{SDK_dir}/Titta/stream_dispatch.h', f'{SDK_dir}/TittaPy/titta_python_helpers.h', 'TittaLSL/binary.h', 'TittaLSL/clock.h', 'TittaLSL/eye_image.h', 'TittaLSL/notification.h', 'TittaLSL/TittaLSL.h'],
    include_dirs=[
        '.',
        'deps/include',
        SDK_dir,
        f'{SDK_dir}/deps/include',
        f'{SDK_dir}/deps/include/SDKv{{}}'
    ],
    library_dirs=[
        'deps/lib',
        f'{SDK_dir}/deps/lib'
    ],
)
