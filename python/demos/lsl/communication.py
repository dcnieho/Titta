"""Messages between the computers of the networked experiment, through the Lab Streaming Layer (LSL).

Messages are text: a word that tells what it is about, and its contents after a comma. They are the same as those of the
MATLAB version of this experiment, so that computers with Python and with MATLAB can be mixed.
"""
import time

import pylsl
from psychopy.hardware import keyboard

_keyboard = None


def is_pressed(name):
    """Whether a key was pressed since the last time that this was asked. Also works in a terminal."""
    global _keyboard
    if _keyboard is None:
        _keyboard = keyboard.Keyboard()
    return bool(_keyboard.getKeys([name], waitRelease=False))


def check_wait(start, timeout, what):
    """Raise an error if waiting takes too long, or if escape is pressed. ``start`` is a time of ``time.monotonic()``."""
    if is_pressed('escape'):
        raise SystemExit(f'Stopped while waiting for {what}.')
    if time.monotonic() - start >= timeout:
        raise TimeoutError(f'Waited {timeout:g} seconds for {what}.')


def make_outlet(role, source_id):
    """Make a stream to send messages with. ``role`` is that of this computer, 'Wally_master' or 'Wally_client'."""
    return pylsl.StreamOutlet(pylsl.StreamInfo('Wally_finder', role, 1, 0, 'string', source_id), 1)


def receive(inlet, timeout=0.):
    """The next message, or None if there is none within ``timeout`` seconds."""
    sample, _ = inlet.pull_sample(timeout)
    return sample[0] if sample else None


def warm_up(outlet, inlet, timeout):
    """Send back and forth until both directions work, as the first messages can get lost."""
    start = time.monotonic()
    connected = False
    while not outlet.have_consumers():
        check_wait(start, timeout, 'a connection')
        outlet.push_sample(['warm up'])
        connected |= receive(inlet, .1) == 'connection established'
    outlet.push_sample(['connection established'])
    while not connected:
        check_wait(start, timeout, 'a connection')
        connected = receive(inlet, .1) == 'connection established'


def wait_for(message, inlets, timeout, stop_key=None, received=None):
    """Wait until this message came from all computers.

    ``inlets`` is a dict of the names of the computers and their streams. Returns a dict with the contents of the
    message for each computer from which it came. With ``stop_key``, the operator can press that key to continue without
    the others. ``received`` is a function that is called with the name of the computer, when its message arrives.
    """
    print(f'Waiting for "{message}"' + (f'. Press {stop_key} to continue without waiting longer' if stop_key else ''))
    start = time.monotonic()
    contents = {}
    while len(contents) < len(inlets):
        waiting = [name for name in inlets if name not in contents]
        for name in waiting:
            text = receive(inlets[name])
            if text is not None and (text == message or text.startswith(message + ',')):
                contents[name] = text[len(message) + 1:]
                if received:
                    received(name)
        if stop_key and is_pressed(stop_key):
            break
        check_wait(start, timeout, f'"{message}" from {", ".join(waiting)}')
        time.sleep(.01)
    return contents
