"""Shared build options for the two nanobind wrappers.

Both wrappers use files from outside their own folder: this file, the libraries
in +Titta/+mex, and for TittaLSLPy also the sources in wrappers/SDK. A source
distribution can only contain files in its own folder, so these files are put
in its _shared folder. In a repository checkout that folder doesn't exist.
"""
import nanobind
from setuptools import setup, Extension
from setuptools.command.build_ext import build_ext
from setuptools.command.sdist import sdist
from pathlib import Path
import shutil
import sys
import subprocess
import os
import platform

shared = Path(__file__).resolve().parent
is_sdist = shared.name == '_shared'
# paths relative to the folder of setup.py
SDK_dir = '_shared/SDK' if is_sdist else '../SDK'
mex_dir = '_shared/mex' if is_sdist else '../../+Titta/+mex'

# detect platform
isOSX = sys.platform.startswith("darwin")
isAppleSilicon = isOSX and platform.machine().lower() == 'arm64'

nanobind_root = os.path.dirname(nanobind.source_dir())
nanobind_sources = [os.path.join(nanobind.source_dir(), 'nb_combined.cpp')]
nanobind_include_dirs = [
    nanobind.include_dir(),
    os.path.join(nanobind_root, 'ext', 'robin_map', 'include'),
]

class BuildExt(build_ext):
    """A custom build extension for adding compiler-specific options."""
    c_opts = {
        'msvc': ['/DBUILD_FROM_SCRIPT','/DNDEBUG','/DNB_COMPACT_ASSERTIONS','/Zp8','/GR','/W3','/EHs','/nologo','/MD','/std:c++latest','/Gy','/Oi','/GL','/permissive-','/O2','/bigobj'],
        'unix': ['-DBUILD_FROM_SCRIPT','-DNDEBUG','-DNB_COMPACT_ASSERTIONS','-std=c++2a','-O3','-fvisibility=hidden','-ffunction-sections','-fdata-sections','-fno-strict-aliasing','-flto'],
    }
    l_opts = {
        'msvc': ['/LTCG','/OPT:REF','/OPT:ICF'],
        'unix': ['-flto'],
    }
    if isOSX:
        c_opts['unix'].append('-mmacosx-version-min=11')
        # set rpath so that delocate can find .dylib
        l_opts['unix'].extend([f'-L{mex_dir}/', '-Wl,-rpath,./+Titta/+mex/', '-dead_strip'])
    else:
        l_opts['unix'].extend([f'-L{mex_dir}/', '-Wl,--gc-sections'])

    def build_extensions(self):
        ct = self.compiler.compiler_type
        opts = self.c_opts.get(ct, []).copy()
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
                if ext.name.startswith('TittaLSLPy'):
                    this_link_opts.append('-llsl')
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
                subprocess.run([
                    'install_name_tool', '-change', '@rpath/libtobii_research.dylib',
                    '@rpath/libtobii_research.1.dylib', ext_path,
                ], check=True)


class SDist(sdist):
    """Add the shared files to the source distribution."""
    def make_release_tree(self, base_dir, files):
        # files outside the project folder are handled below, nanobind is a build requirement
        root = Path.cwd().resolve()
        super().make_release_tree(base_dir, [f for f in files if Path(f).resolve().is_relative_to(root)])

        target = Path(base_dir) / '_shared'
        if is_sdist:    # making a source distribution from an unpacked source distribution
            shutil.copytree(shared, target, dirs_exist_ok=True, ignore=shutil.ignore_patterns('__pycache__'))
            return
        target.mkdir(parents=True)
        shutil.copy2(__file__, target / 'build_wrapper.py')
        libraries = ['libtobii_research.so.?', 'libtobii_research.?.dylib']
        if self.distribution.get_name() == 'TittaLSLPy':
            libraries += ['liblsl.so', 'liblsl.so.?', 'liblsl.dylib', 'liblsl.?.dylib']
            for folder in ['Titta', 'src', 'deps']:
                shutil.copytree(shared / 'SDK' / folder, target / 'SDK' / folder, ignore=shutil.ignore_patterns('.git', 'tests', 'benchmarks', '*.egg-info'))
            (target / 'SDK/TittaPy').mkdir()
            shutil.copy2(shared / 'SDK/TittaPy/titta_python_helpers.h', target / 'SDK/TittaPy')
        (target / 'mex').mkdir()
        for pattern in libraries:
            for library in (shared.parent / '+Titta/+mex').glob(pattern):
                shutil.copy2(library, target / 'mex')


def build(name, sources, depends, include_dirs, library_dirs):
    modules = []
    # The v1 SDK has no Apple Silicon build.
    for major in ([2] if isAppleSilicon else [1, 2]):
        modules.append(Extension(
            f'{name}_v{major}', sources + nanobind_sources,
            depends=['pyproject.toml', str(shared / 'build_wrapper.py')] + depends,
            include_dirs=nanobind_include_dirs + [p.format(major) for p in include_dirs],
            library_dirs=library_dirs, language='c++',
        ))
    setup(ext_modules=modules, cmdclass={'build_ext': BuildExt, 'sdist': SDist})
