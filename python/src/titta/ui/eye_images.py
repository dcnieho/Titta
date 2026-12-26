"""Live images of the eyes.

There are four places, two for each camera: ``2 * camera_id + region_id``. The right
camera and the right eye are 0. The images are shown as in a mirror.
"""

from . import rects

FULL = 'TOBII_RESEARCH_EYE_IMAGE_TYPE_FULL'
_VALID, _INVALID = (0, 120, 0, 255), (150, 0, 0, 255)


def latest(images):
    """Index of the newest image for each place (None if there is none), and for which cameras older images are outdated."""
    samples = [None] * 4
    reset = [False, False]
    for p in reversed(range(len(images.camera_id))):    # from the newest
        camera = int(images.camera_id[p])
        if reset[camera]:
            continue
        slot = 2 * camera + int(images.region_id[p])
        if images.type[p] == FULL:
            # Older images of this camera are outdated. Show this one only if there are no newer parts
            reset[camera] = True
            if samples[2 * camera] is not None or samples[2 * camera + 1] is not None:
                continue
        if samples[slot] is None:
            samples[slot] = p
        if None not in samples:
            break
    return samples, reset


class EyeImages:
    """Shows the images of the ``eye_image`` stream.

    ``area`` is the size of the area for each camera, for eye trackers that deliver parts
    of the camera image. The images are left and right of ``center_x``. Provide either
    ``bottom`` or ``center_y`` for the vertical position.
    """

    def __init__(self, canvas, center_x, margin, area=None, bottom=None, center_y=None):
        self._canvas = canvas
        self._area = area
        self._place = center_x, margin, bottom, center_y
        self._images = [canvas.image() for _ in range(4)]
        self._on_sensor = [None] * 4    # position of the part on the sensor, None for a full image
        self.rects = [None] * 4         # where each image is on the screen, None if there is no image

    def update(self, images):
        """Use new images of the stream, if there are any."""
        samples, reset = latest(images)
        for camera in (0, 1):
            if reset[camera]:
                self._clear(2 * camera)
                self._clear(2 * camera + 1)
        for slot, p in enumerate(samples):
            if p is None:
                continue
            other = slot ^ 1    # other region of the same camera
            if self.rects[other] is not None and self._on_sensor[other] is None:
                self._clear(other)      # a full image does not go together with a part
            self._images[slot].update(images.image[p])
            self._on_sensor[slot] = None if images.type[p] == FULL else (float(images.region_left[p]), float(images.region_top[p]))
            self.rects[slot] = ()       # follows below
        for camera in (0, 1):
            self._layout(camera)

    def _clear(self, slot):
        self._images[slot].close()
        self._on_sensor[slot] = self.rects[slot] = None

    def _layout(self, camera):
        slots = [s for s in (2 * camera, 2 * camera + 1) if self.rects[s] is not None]
        if not slots:
            return
        # The image of a camera, from left to right as on the sensor
        parts = {s: rects.offset((0, 0, *self._images[s].size), *(self._on_sensor[s] if len(slots) > 1 else (0, 0))) for s in slots}
        l, t = (min(r[k] for r in parts.values()) for k in (0, 1))
        r, b = (max(r[k] for r in parts.values()) for k in (2, 3))
        width, height = self._area or (r - l, b - t)
        center_x, margin, bottom, center_y = self._place
        # With an area per camera, the left camera is on the left. Without, the first camera is.
        left = camera == 1 if self._area else camera == 0
        x = center_x - margin / 2 - width / 2 if left else center_x + margin / 2 + width / 2
        y = bottom - margin - height / 2 if bottom is not None else center_y
        for s, part in parts.items():
            # Mirrored around the middle
            self.rects[s] = rects.offset((l + r - part[2], part[1], l + r - part[0], part[3]), x - (l + r) / 2, y - (t + b) / 2)

    def draw(self, gaze=None):
        """Show the images. If there is an area per camera, their edge shows whether each eye is tracked in ``gaze``."""
        slots = [s for s in range(4) if self.rects[s] is not None]
        if self._area and gaze is not None:
            for s in slots:
                valid = gaze['left' if s % 2 else 'right'].gaze_origin.valid
                self._canvas.rects(rects.grow(self.rects[s], 3), _VALID if len(valid) and valid[-1] else _INVALID)
        for s in slots:
            self._images[s].draw(self.rects[s], mirror=True)

    def close(self):
        for slot in range(4):
            self._clear(slot)
