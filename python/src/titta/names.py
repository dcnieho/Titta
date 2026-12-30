"""Names of fields in Python, in MATLAB and in session files.

Python and the files use the same snake_case names. The files also store the
MATLAB names, so that MATLAB gets back the names that it uses.
"""
import functools
import keyword
import re

# MATLAB names that do not follow from the Python name
_EXCEPTIONS = {
    'ui': 'UI', 'tobii_log': 'TobiiLog',
    'acc_1d': 'acc1D', 'acc_2d': 'acc2D', 'rms_1d': 'RMS1D', 'rms_2d': 'RMS2D', 'std_1d': 'STD1D', 'std_2d': 'STD2D',
    'camera_id': 'cameraID', 'region_id': 'regionID',
    'tobii_sdk_version': 'tobiiSDKVersion', 'lsl_version': 'LSLVersion',
    'sdk_version': 'SDKVersion', 'sdk_major_version': 'SDKMajorVersion', 'available_sdks': 'availableSDKs',
    'allow_sdk_fallback': 'allowSDKFallback', 'hard_exit_closes_ptb': 'hardExitClosesPTB',
}


@functools.lru_cache(4096)      # as this is used for each field of each sample that is read
def file_name(name):
    """The name in Python and in the file for a MATLAB name, as in ``tittaH5Names.m``."""
    name = re.sub(r'(\d+)D(?![a-z])', r'_\1d', name)
    name = re.sub(r'([A-Z]{2,})s(?![a-z])', r'\1S', name)
    name = re.sub(r'([A-Z]+)([A-Z][a-z])', r'\1_\2', name)
    name = re.sub(r'([a-z0-9])([A-Z])', r'\1_\2', name)
    name = re.sub(r'[^a-z0-9]+', '_', name.lower())
    return re.sub(r'^_|_$', '', name)


def matlab_name(name, path=''):
    """The MATLAB name for a field of Titta itself. Only used if it can be converted back."""
    if path == '/validation_summary':
        return name.upper() if name in ('rms', 'std') else ''.join(part.capitalize() for part in name.split('_'))
    if name in _EXCEPTIONS:
        return _EXCEPTIONS[name]
    first, *rest = name.split('_')
    camel = first + ''.join(part.capitalize() for part in rest)
    return camel if file_name(camel) == name else name


def valid_name(name):
    """Turn any text into a name that MATLAB accepts for a field."""
    name = re.sub(r'[^A-Za-z0-9_]+', '_', str(name))
    if not re.match(r'[A-Za-z]', name):
        name = 'x' + name
    return name[:63]


def attribute(name):
    """Attribute for a field. Reserved words of Python get an underscore (``continue_``)."""
    return name + '_' if keyword.iskeyword(name) else name


def field(name):
    """Field for an attribute, the reverse of :func:`attribute`."""
    return name[:-1] if name.endswith('_') and keyword.iskeyword(name[:-1]) else name
