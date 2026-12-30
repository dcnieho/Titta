"""Giving rewards, for the controllers of the advanced calibration and for your own experiment.

A reward provider is any object with the methods ``start()``, ``stop()`` and ``tick()``, where
``tick()`` is called often, such as in each frame.
"""
import math
import time


class RewardProvider:
    """Base class for reward providers. By itself it only prints what it does, to try an experiment without a device.

    To use a device of your own, make a class based on this one and replace :meth:`dispense`.

    ``duty_cycle`` gives the reward in pulses: on for this many milliseconds, then off for as
    many, and so on. That needs regular calls of :meth:`tick`. By default the reward is on
    from :meth:`start` to :meth:`stop`. ``verbose`` prints when the reward changes.
    """

    def __init__(self, duty_cycle=None, verbose=True):
        self.duty_cycle = duty_cycle
        self.verbose = verbose
        self.is_on = False              # from start() to stop()
        self.is_dispensing = False      # off between pulses
        self._start = None

    def dispense(self, on):
        """Switch the device on or off."""

    def start(self):
        """Start giving a reward. Does nothing if it is already on."""
        if not self.is_on:
            self._start = time.perf_counter()
            self.is_on = True
            self._switch(True, 'start')

    def stop(self):
        """Stop giving a reward."""
        if self.is_on:
            self._switch(False, 'stop')
            self.is_on = False      # not if that failed, so that it is tried again the next time

    def tick(self):
        """Start or end a pulse if it is time to."""
        if self.is_on:
            elapsed = time.perf_counter() - self._start
            on = not self.duty_cycle or math.floor(elapsed * 1000 / self.duty_cycle) % 2 == 0
            if on != self.is_dispensing:
                self._switch(on, f'pulse {"on" if on else "off"} {elapsed:.3f}')

    def close(self):
        """Stop the reward, and release the device."""
        self.stop()

    def _switch(self, on, what):
        self.dispense(on)
        self.is_dispensing = on
        if self.verbose:
            print(f'{type(self).__name__}: {what}')


class JuicePumper(RewardProvider):
    """Controls a juice pump that is switched by a USB relay of type LCUS-1 (SMAKN), through a serial port.

    ``port`` is the name of the serial port, see :meth:`get_ports`. Needs the package pyserial.
    """

    def __init__(self, port, baud_rate=9600, duty_cycle=None, verbose=False):
        super().__init__(duty_cycle, verbose)
        self._serial = None
        import serial
        self._serial = serial.Serial(port, baud_rate)

    @staticmethod
    def get_ports():
        """Names of the serial ports of this computer."""
        from serial.tools import list_ports
        return [p.device for p in list_ports.comports()]

    def dispense(self, on):
        self._serial.write(bytes([160, 1, on, 161 + on]))

    def close(self):
        """Stop the pump and close the port."""
        if self._serial is not None:
            try:
                self.stop()
            finally:
                self._serial.close()
                self._serial = None

    def __del__(self):
        self.close()
