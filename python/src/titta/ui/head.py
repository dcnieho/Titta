"""Schematic head that shows the position and orientation of the participant."""
import math

import numpy as np

from ..eyes import eye_mask
from . import shapes

DIST_GAIN = 1.8             # how much the size of the head changes with distance
DIST_GAIN_GUIDE = 1         # the same, if only the position guide of the eye tracker is available
EYE_SIZE = .25              # the sizes below are relative to the radius of the head, or of the eye
EYE_MARGIN = .25
PUPIL_SIZE = .5
PUPIL_REFERENCE = 5         # mm
PUPIL_GAIN = 1.5
YAW_GAIN = 1.25             # exaggerated, to make it easier to see
# Half the size in cm of the volume in which a Spectrum tracks. It only determines how far the head moves
TRACK_BOX = (14, 11.25)
_CIRCLE = shapes.ellipse(101)[:-1]
_LID = shapes.ellipse(50, math.pi, 0)
_FLIPS = np.array([1, 1]), np.array([1, -1])
# Cross for an eye that is not calibrated, as two bars
_CROSS = [np.array([(-w, -h), (w, -h), (w, h), (-w, h)]) / 4 @ np.array([[1, -1], [1, 1]]) * math.sqrt(.5) for w, h in ((1, 4), (4, 1))]


def ref_circle(canvas, pos, radius, color, width=5):
    """The circle that the head should be on."""
    canvas.polyline(_CIRCLE * radius + pos, width, color, closed=True)


class Head:
    """``setup`` are the settings of a head display, such as ``settings.ui.setup``.

    ``ref_size`` is the radius of the head at the reference position, and ``area`` the
    size of the part of the screen over which it moves, both in pixels. ``ref_pos`` is
    where the head is if the participant is at ``reference_pos`` (x, y, z in cm), or None
    if there is no such position. The head is then where the eye tracker advises. The
    display is a mirror.
    """

    def __init__(self, canvas, setup, ref_size, area=None, reference_pos=None, offset=(0, 0), track_box=None, eye='both', scale=1):
        self.reference_pos = None if reference_pos is None or np.isnan(reference_pos).any() else np.asarray(reference_pos, float)
        self.set_eye(eye)
        self.x = self.y = self.distance = math.nan      # average of the eyes, in cm
        self.pos = None                 # on the screen, None if not known
        self._canvas = canvas
        self._setup = setup
        self.place(ref_size, canvas.size if area is None else area, offset, scale)
        self._track_box = TRACK_BOX if track_box is None else (track_box.half_width, track_box.half_height)
        self._eye_distance = 6.2        # cm, average so far
        self._eye_distance_count = 0
        self._eye_distance_guide = .1375    # typical value
        self._rotation = self._rotation_guide = np.eye(2)
        self._yaw = self._yaw_guide = 0
        self._dz = self._dz_guide = 0
        self._pitch = self._drawn_yaw = 0
        self._max_openness = 10         # mm, larger if a larger one is measured
        self._pupil = [None, None]
        self._openness = [None, None]
        self._have = self._have_pos = (False, False)
        self._size = ref_size

    def place(self, ref_size, area, offset, scale):
        """Put the display somewhere else, with another size."""
        self._ref_size, self._area, self._offset = ref_size, np.array(area, float), np.array(offset, float)
        self._edge_width = self._setup.head_circle_edge_width * scale

    def set_eye(self, eye):
        """Which eyes are calibrated: both, left or right. The other one gets a cross."""
        self._crossed = [not use for use in eye_mask(eye)]

    def update(self, gaze, guide=None, pitch=0):
        """Use the last sample of ``gaze``, and of the positioning stream (``guide``).

        Pitch, in degrees, cannot be computed from these.
        """
        self._pitch = math.radians(pitch)
        eyes = np.full((2, 3), np.nan)      # cm
        guides = np.full((2, 3), np.nan)
        have, have_pos = [], []
        for k, name in enumerate(('left', 'right')):
            eye = gaze[name]
            if _last(eye.gaze_origin.valid):
                eyes[k] = eye.gaze_origin.in_user_coords[-1] / 10
            if guide is not None and len(guide[name].user_position):
                guides[k] = guide[name].user_position[-1]
            have_pos.append(bool(_last(eye.gaze_origin.valid) or not np.isnan(guides[k]).any()))
            have.append(bool(have_pos[k] or _last(eye.pupil.valid) or _last(eye.eye_openness.valid)))
            if _last(eye.pupil.valid):
                self._pupil[k] = float(eye.pupil.diameter[-1])
            if _last(eye.eye_openness.valid):
                self._openness[k] = float(eye.eye_openness.diameter[-1])
        self._have, self._have_pos = have, have_pos

        if np.isfinite(eyes).all():
            dx, dy, self._dz = eyes[1] - eyes[0]
            self._yaw = math.atan2(self._dz, dx)
            self._rotation = _rotation(math.atan2(dy, dx))
            # Without the vertical distance, the display is more stable
            n = self._eye_distance_count = self._eye_distance_count + 1
            self._eye_distance = (self._eye_distance * (n - 1) + math.hypot(dx, self._dz)) / n
        # The distance between the eyes changes with that to the eye tracker in these
        # coordinates. This is not perfect, but better than nothing
        if not np.isnan(guides[:, 0]).any():
            dx, dy, self._dz_guide = guides[1] - guides[0]
            self._eye_distance_guide = (self._eye_distance_guide + math.hypot(dx, dy, self._dz_guide)) / 2
            self._yaw_guide = math.atan2(self._dz_guide, dx)
            self._rotation_guide = _rotation(math.atan2(dy, dx))
        # Guess the position of a missing eye, so that the head does not jump
        _complete(eyes, np.isnan(eyes[:, 0]), self._rotation, self._eye_distance, self._dz)
        _complete(guides, np.isnan(guides).any(1), self._rotation_guide, self._eye_distance_guide, self._dz_guide)

        self.x, self.y, self.distance = eyes[~np.isnan(eyes[:, 0])].mean(0) if not np.isnan(eyes[:, 0]).all() else (math.nan,) * 3
        if self.reference_pos is not None and math.isfinite(self.distance):
            x = (self.x - self.reference_pos[0]) / self._track_box[0] / 2 + .5
            y = .5 - (self.y - self.reference_pos[1]) / self._track_box[1] / 2     # upward is positive
            distance, gain, yaw = self.distance / self.reference_pos[2], DIST_GAIN, self._yaw
        else:
            known = guides[~np.isnan(guides[:, 0])]
            x, y, distance = known.mean(0) if len(known) else (math.nan,) * 3
            x, distance = 1 - x, distance + .5      # 1 is the ideal distance
            gain, yaw = DIST_GAIN_GUIDE, self._yaw_guide
        if self._setup.show_yaw:
            self._drawn_yaw = yaw
        if math.isfinite(distance) and math.isfinite(x) and math.isfinite(y):
            self._size = self._ref_size * (1 - (distance - 1) * gain)
            self.pos = np.array([x, y]) * self._area + self._offset
        else:
            self.pos = None

    def _project(self, points):
        """From positions relative to the head, to the screen. With a little perspective."""
        z = 5
        x, y = points[:, 0], points[:, 1]
        yaw, pitch = self._drawn_yaw * YAW_GAIN, self._pitch
        depth = 1 + (x * math.sin(yaw) + y * math.sin(pitch)) / z
        flat = points * (math.cos(yaw), math.cos(pitch)) / depth[:, None]
        return flat @ self._rotation.T * self._size + self.pos

    def draw(self):
        if self.pos is None:
            return
        canvas, setup, project = self._canvas, self._setup, self._project
        head = project(_CIRCLE)
        canvas.polygon(head, setup.head_circle_fill_clr)
        canvas.polyline(head, self._edge_width, setup.head_circle_edge_clr, closed=True)
        if not setup.show_eyes:
            return
        for k, side in enumerate((-1, 1)):
            center = np.array([side * EYE_MARGIN * 2, 0])   # sizes are radii
            if self._crossed[k]:
                for bar in _CROSS:
                    canvas.polygon(project(bar * EYE_SIZE + center), setup.cross_clr)
            elif self._have[k]:
                eye = project(_CIRCLE * EYE_SIZE + center)
                canvas.polygon(eye, setup.eye_clr if self._have_pos[k] else setup.eye_clr_pos_missing)
                canvas.polyline(eye, setup.eye_border_width, setup.eye_border_clr, closed=True)
                if setup.show_pupils and self._pupil[k] is not None:
                    size = (1 + (self._pupil[k] / PUPIL_REFERENCE - 1) * PUPIL_GAIN) * PUPIL_SIZE * EYE_SIZE
                    canvas.polygon(project(_CIRCLE * size + center), setup.pupil_clr)
                if setup.show_eye_lids:
                    self._draw_lids(k, center)
            else:
                # A bar for a missing eye, or a closed one if the eye tracker does not measure eye openness
                bar = np.array([(-1, -.2), (1, -.2), (1, .2), (-1, .2)])
                canvas.polygon(project(bar * EYE_SIZE + center), setup.eye_clr)

    def _draw_lids(self, k, center):
        openness = self._openness[k]
        if openness is None or math.isnan(openness):
            opening = 1
        else:
            self._max_openness = max(self._max_openness, openness)
            opening = openness / self._max_openness
        inner = _aperture(len(_LID), opening)
        for flip in _FLIPS:
            a, b = (self._project(line * flip * EYE_SIZE + center) for line in (inner, _LID))
            self._canvas.between(a, b, self._setup.eye_lid_clr)
            for line in (a, b):
                self._canvas.polyline(line, self._setup.eye_border_width, self._setup.eye_border_clr)


def _last(values):
    return bool(len(values) and values[-1])


def _rotation(angle):
    return np.array([[math.cos(angle), math.sin(angle)], [-math.sin(angle), math.cos(angle)]])


def _complete(eyes, missing, rotation, distance, dz):
    if missing.all() or not missing.any():
        return
    x, y = rotation @ [distance, 0]
    offset = np.array([x, -y, dz])
    if missing[0]:
        eyes[0] = eyes[1] - offset
    else:
        eyes[1] = eyes[0] + offset


def _aperture(count, opening):
    """Upper half of the opening between the eyelids, from left to right.

    Uses equation 2 of Mundilova & Wills (2018), Folding the Vesica Piscis, Proceedings of
    Bridges 2018, p. 535-538. This shape is like an ellipse, but with sharper corners. It is
    scaled so that its height is almost that of the eye if ``opening`` is 1.
    """
    if opening <= 0:
        return np.stack([np.linspace(-1, 1, count), np.zeros(count)], 1)
    u = .5
    s = np.linspace(-math.acos(-u), math.acos(-u), count)
    scale = 1 / math.sin(s[-1])
    t = opening / (np.cos(s) + u + opening) * scale
    height = (1 + u) / (2 + u) * scale
    # A small part of the lids is always visible
    return np.stack([np.sin(s) * t, (np.cos(s) + u) * t / height * .92], 1)
