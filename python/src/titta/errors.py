"""Exceptions of Titta."""


class TittaError(Exception):
    """Base class of the errors that Titta raises for its own conditions."""


class TrackerNotFoundError(TittaError):
    """No eye tracker matches the settings, or connecting to it failed."""


class ClosedError(TittaError):
    """An eye tracker connection is used after it was closed."""


class SampleTimeoutError(TittaError, TimeoutError):
    """No sample arrived in time."""


class SessionFileError(TittaError):
    """A session cannot be stored in or read from a file."""


class CalibrationAborted(TittaError):
    """The operator pressed the key combination that ends the experiment.

    It is raised after the eye tracker and the windows have been restored.
    """


class ProLabError(TittaError):
    """Tobii Pro Lab refused a request, or the connection to it was lost.

    ``status_code`` is the code with which Pro Lab refused the request, or None.
    """

    def __init__(self, message, status_code=None):
        super().__init__(message)
        self.status_code = status_code


class ProLabTimeoutError(ProLabError, TimeoutError):
    """Tobii Pro Lab did not answer in time."""
