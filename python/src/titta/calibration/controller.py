"""What tells users what happens during calibration, and the interface of controllers."""
from typing import Any, NamedTuple


class PointEvent(NamedTuple):
    """What a ``point_notify_function`` receives.

    The standard calibration has the events ``cal_collect_done`` and ``val_collect_done``. The
    advanced one also has the others, which are sent to the function in the settings of the
    stage that the event is about, and all of them to the controller:

    - ``<stage>_collect_started``: the point is about to be shown
    - ``<stage>_collect_cancelled``: it is no longer shown, and its data were not collected
    - ``<stage>_collect_done``. For calibration, ``result`` is that of the eye tracker, and its
      ``status`` is 0 if collecting succeeded. For validation it is the record
    - ``<stage>_discard``: data of the point were discarded
    - ``cal_compute_and_apply``: a computation ended. It was successful if ``result.status`` is
      0 and ``result.calibration_result.status`` starts with ``'success'``. The samples of each
      point are only those of the eyes that are calibrated
    - ``cal_load``: a stored calibration was loaded
    - ``cal_cleared``: the calibration was cleared, also when changing the eye
    - ``<stage>_enter``: the interface changed to this stage. Sent to the function of the previous one
    - ``<stage>_activate``, ``<stage>_deactivate``: the controller was switched on or off
    - ``<stage>_finished``: the interface closes. ``result`` is what the calibration returns

    ``point_id`` and the positions are None for an event that is not about a point.
    """
    tracker: Any        # the Titta object
    type: str           # what happened
    stage: str          # what the interface is doing, 'cal' or 'val'
    point_id: int       # row of the point in the settings, counted from 1
    pos_norm: tuple     # position on the screen, as in the settings
    pos_pix: tuple      # position in PsychoPy pixels, as draw_function gets it
    result: Any         # None for most events


class Controller:
    """Calibrates or validates automatically, when the operator switches it on in the advanced calibration interface.

    Provide an object of your own class as ``controller`` to ``Titta.calibrate_advanced``. The
    class can be based on this one, but does not need to be. It then needs all these methods.

    In each frame, Titta calls :meth:`tick`, :meth:`status_text` and :meth:`draw`, also when the
    controller is switched off. The commands that ``tick`` returns are carried out after the
    frame is shown. What happened is told by calls of :meth:`receive_update`.
    """
    visible_with_point = True       # see draw(). Optional

    def can_control(self, stage):
        """Whether this can do the stage: ``'cal'`` for calibration, ``'val'`` for validation."""
        return True

    def tick(self):
        """Decide what to do. Returns a list of commands, which can be empty.

        - ``(stage, 'collect_point', point_id, (x, y))``: show the point and collect data for
          it. Ignored if the point is already queued or shown
        - ``(stage, 'discard_point', point_id, (x, y))``: cancel the point if it is queued or
          shown, and discard its data. Always answered by a ``<stage>_discard`` event
        - ``('cal', 'compute_and_apply')``: compute a calibration. If nothing changed since the
          last time, that result is sent again
        - ``('cal', 'clear')``: clear the calibration
        - ``(stage, 'disable_controller')``: switch this controller off

        Point IDs and positions are those of the settings. Commands for a stage other than the
        current one are ignored. Those that are not possible yet, as the eye tracker is busy, are
        carried out later. So give a command only once, and wait for the event that answers it.
        """
        return []

    def status_text(self, force):
        """Text for the operator. None if it did not change. With ``force``, return it anyway."""
        return None

    def draw(self, win, operator_win, tick, scale):
        """Draw in the window of the participant, and on top of the interface in that of the operator.

        While a plot covers the interface, ``operator_win`` is None. ``scale`` converts a
        position in the window of the participant to one in that of the operator, both in
        PsychoPy pixels. After a ``collect_point`` command, Titta itself shows the point
        from the next frame until the ``<stage>_collect_done`` or ``<stage>_collect_cancelled`` event.
        What the controller draws for the participant is not visible in these frames if
        ``visible_with_point`` is False, or if the display that shows the point has ``covers_window``.
        """

    def receive_update(self, event):
        """Something happened, see :class:`titta.PointEvent`. All events are sent, also those caused by the operator."""

    def shutdown(self):
        """The interface closes, possibly because of an error."""
