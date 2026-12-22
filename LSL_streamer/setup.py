# to build, run python -m pip wheel .
# to install, run python -m pip install .
# add -v switch to see output during build

import nanobind
from setuptools import setup, Extension
from setuptools.command.build_ext import build_ext
import sys
import os
import platform

# detect platform
isOSX = sys.platform.startswith("darwin")
isAppleSilicon = isOSX and 'arm64' in platform.uname().version.lower()

nanobind_root = os.path.dirname(nanobind.source_dir())
nanobind_sources = [os.path.join(nanobind.source_dir(), 'nb_combined.cpp')]
nanobind_include_dirs = [
    nanobind.include_dir(),
    os.path.join(nanobind_root, 'ext', 'robin_map', 'include'),
]

def get_extension_def(sdk_version):
    return Extension(
        'TittaLSLPy_v%d' % sdk_version,
        ['../SDK_wrapper/src/Titta.cpp','../SDK_wrapper/src/types.cpp','../SDK_wrapper/src/utils.cpp','src/TittaLSL.cpp','TittaLSLPy/TittaLSLPy.cpp'] + nanobind_sources,
        depends=['../SDK_wrapper/TittaPy/titta_python_helpers.h', 'TittaLSL/binary.h', 'TittaLSL/eye_image.h', 'TittaLSL/notification.h', 'TittaLSL/TittaLSL.h'],
        include_dirs=nanobind_include_dirs + [
            '.',
            'deps/include',
            '../SDK_wrapper',
            '../SDK_wrapper/deps/include',
            '../SDK_wrapper/deps/include/SDKv%d' % sdk_version
        ],
        library_dirs=[
            'deps/lib',
            '../SDK_wrapper/deps/lib'
            ],
        language='c++'
    )

if isAppleSilicon:
    # only SDK v2 is supports Apple Silicon
    ext_modules = [get_extension_def(2)]
else:
    ext_modules = [
        get_extension_def(1),
        get_extension_def(2)
    ]


class BuildExt(build_ext):
    """A custom build extension for adding compiler-specific options."""
    c_opts = {
        'msvc': ['/DBUILD_FROM_SCRIPT','/DNDEBUG','/DNB_COMPACT_ASSERTIONS','/Zp8','/GR','/W3','/EHs','/nologo','/MD','/std:c++latest','/Gy','/Oi','/GL','/permissive-','/O2','/bigobj'],
        'unix': ['-DBUILD_FROM_SCRIPT','-DNDEBUG','-DNB_COMPACT_ASSERTIONS','-std=c++2a','-O3','-fvisibility=hidden','-ffunction-sections','-fdata-sections','-fno-strict-aliasing','-flto'],
    }
    l_opts = {
        'msvc': ['/LTCG','/OPT:REF','/OPT:ICF'],
        'unix': ['-flto', '-llsl'],
    }
    if isOSX:
        c_opts['unix'].append('-mmacosx-version-min=11')
        # set rpath so that delocate can find .dylib
        l_opts['unix'].extend(['-L./TittaLSLMex/+TittaLSL/+detail/', '-Wl,-rpath,''./LSL_streamer/TittaLSLMex/+TittaLSL/+detail/''','-dead_strip'])
    else:
        l_opts['unix'].extend(['-L./TittaLSLMex/+TittaLSL/+detail/', '-Wl,--gc-sections'])

    def build_extensions(self):
        ct = self.compiler.compiler_type
        opts = self.c_opts.get(ct, [])
        link_opts = self.l_opts.get(ct, [])
        if ct == 'msvc':
            opts.append('/DVERSION_INFO="%s"' % self.distribution.get_version())
        elif ct == 'unix':
            opts.append('-DVERSION_INFO="%s"' % self.distribution.get_version())
        for ext in self.extensions:
            this_opts      =      opts.copy()
            this_link_opts = link_opts.copy()
            sdk_version = int(ext.name[-1])
            if ct == 'msvc':
                this_opts.append('/DTOBII_SDK_MAJOR_VERSION=%d' % sdk_version)
                this_opts.append('/DNB_DOMAIN=titta_v%d' % sdk_version)
            elif ct == 'unix':
                this_opts.append('-DTOBII_SDK_MAJOR_VERSION=%d' % sdk_version)
                this_opts.append('-DNB_DOMAIN=titta_v%d' % sdk_version)
                if isOSX:
                    this_link_opts.append('-ltobii_research.%d' % sdk_version)
                else:
                    this_link_opts.append('-l:libtobii_research.so.%d' % sdk_version)
            ext.extra_compile_args.extend(this_opts)
            ext.extra_link_args.extend(this_link_opts)
        build_ext.build_extensions(self)

        # if OSX, fix up tobii_research load path for v1 so v2 is not picked up
        if isOSX:
            ext_path = None
            # find path to build extension for SDKv1
            for ext in self.extensions:
                if int(ext.name[-1])==1:
                    ext_path = os.path.abspath(self.get_ext_fullpath(ext.name))
                    print('patching: %s' % ext_path)
                    break
            # fix it up
            if ext_path is not None:
                os.system('install_name_tool -change @rpath/libtobii_research.dylib @rpath/libtobii_research.1.dylib ' + ext_path)

setup(
    ext_modules=ext_modules,
    cmdclass={'build_ext': BuildExt},
)
