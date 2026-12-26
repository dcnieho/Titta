"""Connections to the services of Tobii Pro Lab."""
import json
import socket
import time
from urllib.parse import urlsplit

from ..errors import ProLabError, ProLabTimeoutError

_STATUS = {
    100: 'Bad request',
    101: 'Invalid parameter',
    102: 'Operation was unsuccessful',
    103: 'Operation cannot be executed in current state',
    104: 'Access to the service is forbidden',
    105: 'Authorization during connection to a service has not been provided',
    201: 'Recording finalization failed',
}


class Client:
    """Sends requests to one service of Pro Lab, and waits for the response to each.

    ``connection`` has the methods ``send(text or bytes)``, ``recv(timeout)`` and ``close()``, as those
    of the package websockets. ``clock`` returns the time of this computer in microseconds.
    """

    def __init__(self, connection, clock):
        self.response_timeout = 30      # seconds
        self.arrival_time = None        # of the last response
        self._connection = connection
        self._clock = clock

    def request(self, operation, **fields):
        self.send(json.dumps({'operation': operation, **fields}, allow_nan=False), operation)
        return self.wait(operation)

    def send(self, data, operation):
        done = False
        try:
            self._connection.send(data)
            done = True
        except Exception as e:
            raise _lost(operation, e) from e
        finally:
            if not done:
                self.close()

    def wait(self, operation):
        """The response to the last request.

        If it does not come, or another one does, the connection is closed. A late response would
        otherwise be taken for the one to the next request.
        """
        response = None
        try:
            text = self._receive(operation)
            try:
                content = json.loads(text)
            except ValueError:
                content = None
            if not isinstance(content, dict) or content.get('operation') != operation or 'status_code' not in content:
                raise ProLabError(f'Expected the response of Pro Lab to {operation}, but received: {text}')
            response = content
        finally:
            if response is None:
                self.close()
        code = response['status_code']
        if code:
            reason = f': {response["reason"]}' if response.get('reason') else ''
            raise ProLabError(f'Pro Lab could not do {operation}. Error {code} ({_STATUS.get(code, "unknown code")}){reason}', code)
        return response

    def _receive(self, operation):
        end = time.monotonic() + self.response_timeout
        while True:
            left = end - time.monotonic()
            try:
                text = self._connection.recv(timeout=min(max(left, 0), .5))     # short, so that ctrl-C works on Windows
                break
            except TimeoutError:
                if left <= 0:
                    raise ProLabTimeoutError(f'Pro Lab did not respond to {operation}. Check in Pro Lab whether it was done '
                                             'before trying again. This needs a new connection.') from None
            except Exception as e:
                raise _lost(operation, e) from e
        self.arrival_time = self._clock()
        return text

    def close(self):
        self._connection.close()


def _lost(operation, error):
    return ProLabError(f'The connection to Pro Lab was lost or closed, during {operation}: {error}')


def connect(url):
    """Open a web socket."""
    try:
        from websockets.sync.client import connect
    except ImportError as e:
        raise ImportError('TalkToProLab needs the package websockets. Install it with: pip install titta[prolab]') from e
    # Pings keep the connection alive while there is nothing to send. Unanswered pings do not end it, as Pro Lab may be busy
    connection = connect(url, sock=_socket(url), compression=None, max_size=None, ping_interval=15, ping_timeout=None, close_timeout=2)
    return connection.__enter__()   # version 17 of websockets wants connect to be used in a with statement


def _socket(url):
    """Connect directly, also if this computer is set up to use a proxy.

    IPv4 comes first, as Windows otherwise waits 2 s for each connection to localhost if Pro Lab does not use IPv6.
    """
    parts = urlsplit(url)
    addresses = socket.getaddrinfo(parts.hostname, parts.port, type=socket.SOCK_STREAM)
    error = None
    for family, *_, address in sorted(addresses, key=lambda a: a[0] != socket.AF_INET):
        s = socket.socket(family, socket.SOCK_STREAM)
        try:
            s.settimeout(10)
            s.connect(address)
            s.settimeout(None)
            return s
        except OSError as e:
            s.close()
            error = error or e
    raise error
