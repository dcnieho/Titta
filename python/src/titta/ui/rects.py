"""Rectangles are (left, top, right, bottom)."""
import numpy as np


def inside(pos, rects):
    """For each rectangle, whether the position is in it. The edges belong to it."""
    rects = np.asarray(rects, np.float64).reshape(-1, 4)
    x, y = pos
    return (x >= rects[:, 0]) & (y >= rects[:, 1]) & (x <= rects[:, 2]) & (y <= rects[:, 3])


def centered(size, center):
    (w, h), (x, y) = size, center
    return x - w / 2, y - h / 2, x + w / 2, y + h / 2


def center(rect):
    return (rect[0] + rect[2]) / 2, (rect[1] + rect[3]) / 2


def size(rect):
    return rect[2] - rect[0], rect[3] - rect[1]


def offset(rect, dx, dy):
    return rect[0] + dx, rect[1] + dy, rect[2] + dx, rect[3] + dy


def grow(rect, margin):
    return rect[0] - margin, rect[1] - margin, rect[2] + margin, rect[3] + margin
