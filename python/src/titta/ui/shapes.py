"""Shapes as triangles, with smooth edges. Nothing here draws.

Each function returns a :class:`Mesh`, which :meth:`titta.ui.canvas.Canvas.draw` shows.
Edges are smoothed by a rim, one pixel wide, in which the shape fades out. This works in
all windows, also in those that are opened without multisampling.

These run many times per frame. That is why corners are combined to triangles with
tables of indices, and not by stacking arrays.
"""
import math
from typing import NamedTuple

import numpy as np

_RECT = np.array([0, 1, 2, 1, 2, 3, 0, 1, 0, 3, 2, 3])  # x and y of the corners of two triangles
_QUAD = np.array([0, 1, 2, 0, 2, 3])
# A ribbon has 4 lines along it, each with a start and an end: 0 to 3 and 4 to 7
_BAND = np.array([[k, k + 4, k + 5, k, k + 5, k + 1] for k in range(3)])
# For polygons: the middle, then the rim (inner and outer), then the same for the next point
_FAN = np.array([0, 1, 3, 1, 2, 4, 1, 4, 3])
_FAN_OPACITY = np.array([1, 1, 1, 1, 0, 0, 1, 0, 1], np.float32)


class Mesh(NamedTuple):
    points: np.ndarray      # three points per triangle, by (x, y)
    colors: np.ndarray      # for each point, 0 to 255


def join(meshes):
    return Mesh(np.concatenate([m.points for m in meshes]), np.concatenate([m.colors for m in meshes]))


def _mesh(points, colors, opacity=None):
    """``points`` are shapes by points by (x, y). ``opacity`` is that of each point, relative to that of its shape."""
    shapes, count = points.shape[:2]
    colors = np.asarray(colors, np.float32)
    out = np.empty((shapes, count, 4), np.uint8)
    out[:] = np.rint(colors) if colors.ndim == 1 else np.rint(colors)[:, None]
    if opacity is not None:
        out[..., 3] = np.rint(opacity * colors[..., 3:])
    return Mesh(points.reshape(-1, 2).astype(np.float32), out.reshape(-1, 4))


def rects(rects, colors):
    """Filled rectangles, with one colour or one for each."""
    rects = np.asarray(rects, np.float32).reshape(-1, 4)
    return _mesh(rects[:, _RECT].reshape(len(rects), 6, 2), colors)


def frame(rect, color, width):
    """Outline of a rectangle, drawn inside it."""
    l, t, r, b = rect
    return rects([(l, t, r, t + width), (l, b - width, r, b), (l, t + width, l + width, b - width),
                  (r - width, t + width, r, b - width)], color)


def discs(centers, diameter, colors):
    """Filled circles of the same size, with one colour or one for each."""
    centers = np.asarray(centers, np.float32).reshape(-1, 1, 2)
    return _mesh(centers + _disc(diameter), colors, _disc_opacity(diameter))


_discs = {}


def _disc(diameter):
    """Triangles of one disc. Few sizes are used, so keep them."""
    if diameter not in _discs:
        radius = diameter / 2
        # The polygon deviates at most 0.1 pixel from the circle
        n = min(max(math.ceil(math.pi / math.acos(1 - .1 / max(radius, .2))), 8), 200)
        circle = ellipse(n + 1)
        a, b = circle[:-1], circle[1:]
        inner, outer = max(radius - .5, 0), radius + .5
        corners = np.stack([np.zeros_like(a), a * inner, a * outer, b * inner, b * outer], 1)
        if len(_discs) > 100:
            _discs.clear()
        _discs[diameter] = corners[:, _FAN].reshape(-1, 2).astype(np.float32)
    return _discs[diameter]


def _disc_opacity(diameter):
    return np.tile(_FAN_OPACITY, len(_disc(diameter)) // 9) * min(diameter, 1)


def lines(points, width, colors):
    """Separate lines: lines by (start, end) by (x, y). Those with a missing coordinate are left out."""
    points = np.asarray(points, np.float64).reshape(-1, 2, 2)
    colors = np.asarray(colors)
    along = points[:, 1] - points[:, 0]
    length = np.hypot(along[:, 0], along[:, 1])
    use = np.isfinite(length) & (length > 0)
    if colors.ndim == 2:
        colors = colors[use]
    points = points[use]
    normal = along[use][:, ::-1] / length[use, None] * [-1, 1]
    return _ribbon(points[:, 0], points[:, 1], normal, normal, width, colors)


def polyline(points, width, color, closed=False):
    """A line through points, without gaps at the corners."""
    points = np.asarray(points, np.float64)
    normals = _normals(points, closed)
    if closed:
        points, normals = _close(points), _close(normals)
    return _ribbon(points[:-1], points[1:], normals[:-1], normals[1:], width, color)


def polygon(points, color):
    """A filled convex polygon."""
    points = np.asarray(points, np.float64)
    following = _close(points)[1:]
    clockwise = np.dot(points[:, 0], following[:, 1]) > np.dot(following[:, 0], points[:, 1])
    out = _normals(points, True) * (-.5 if clockwise else .5)
    corners = np.empty((len(points), 5, 2))
    corners[:, 0] = points.sum(0) / len(points)
    corners[:, 1], corners[:, 2] = points - out, points + out
    corners[:-1, 3:], corners[-1, 3:] = corners[1:, 1:3], corners[0, 1:3]
    return _mesh(corners[:, _FAN], color, _FAN_OPACITY)


def between(a, b, color):
    """The area between two lines with the same number of points."""
    corners = np.empty((len(a) - 1, 4, 2))
    corners[:, 0], corners[:, 1], corners[:, 2], corners[:, 3] = a[:-1], a[1:], b[1:], b[:-1]
    return _mesh(corners[:, _QUAD], color)


def ellipse(count, start=0, end=2 * math.pi):
    """Points on a circle with radius 1."""
    angle = np.linspace(start, end, count)
    return np.stack([np.cos(angle), np.sin(angle)], 1)


def _close(points):
    return np.concatenate((points, points[:1]))


def _normals(points, closed):
    """Direction in which each point moves when the line through them gets wider."""
    along = np.diff(_close(points) if closed else points, axis=0)
    length = np.hypot(along[:, 0], along[:, 1])
    length[length == 0] = 1
    normal = along[:, ::-1] / length[:, None]
    normal[:, 0] *= -1
    # Average of the lines before and after each point
    mean = np.empty_like(points)
    mean[1:] = normal[:len(points) - 1]
    mean[0] = normal[-1] if closed else normal[0]
    mean[:len(normal)] += normal
    if not closed:
        mean[-1] += normal[-1]
    mean /= 2
    # Longer at corners, but not without limit
    return mean / np.maximum(mean[:, 0] ** 2 + mean[:, 1] ** 2, .25)[:, None]


def _ribbon(starts, ends, start_normals, end_normals, width, colors):
    # Lines thinner than a pixel are as wide as one, but fainter
    core, edge = max(width / 2 - .5, 0), max(width, 1) / 2 + .5
    offsets = np.array([-edge, -core, core, edge])[:, None]
    corners = np.empty((len(starts), 8, 2))
    corners[:, :4] = starts[:, None] + start_normals[:, None] * offsets
    corners[:, 4:] = ends[:, None] + end_normals[:, None] * offsets
    index = (_BAND if core else _BAND[[0, 2]]).ravel()
    opacity = (np.array([0, 1, 1, 0, 0, 1, 1, 0], np.float32) * min(width, 1))[index]
    return _mesh(corners[:, index], colors, opacity)
