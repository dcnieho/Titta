"""Drawing in a PsychoPy window, in pixels with (0, 0) at the top left.

This is the only module that uses OpenGL and PsychoPy's internals. All shapes since the
last text or image are sent to the graphics card at once, which is many times faster than
one PsychoPy stimulus per shape. Text is drawn by pyglet, which PsychoPy uses too.
"""
import ctypes
import datetime
import sys
from pathlib import Path

import numpy as np
import pyglet
from pyglet import gl

from . import shapes
from .markup import parse


def _fix_pyglet_text():
    """pyglet 1.x cannot draw text on Windows with Python 3.12 or later: it passes an array
    of ``c_byte`` where it declared ``wintypes.BYTE``, which is no longer the same type.
    Accept any pointer instead. This also fixes the text of PsychoPy."""
    if sys.platform == 'win32' and pyglet.version.startswith('1.'):
        from pyglet.image.codecs.gdiplus import gdiplus
        function = gdiplus.GdipCreateBitmapFromScan0
        function.argtypes = [*function.argtypes[:4], ctypes.c_void_p, *function.argtypes[5:]]


_fix_pyglet_text()


class Canvas:
    """Draws in one window. Call :meth:`release` before anything else draws in it, or before a flip."""

    def __init__(self, win):
        if getattr(win, 'winType', None) != 'pyglet':
            raise ValueError("Titta needs PsychoPy windows of the type 'pyglet'.")
        self.win = win
        self.size = tuple(float(x) for x in win.size)
        self._meshes = []
        self._active = False

    @property
    def center(self):
        return self.size[0] / 2, self.size[1] / 2

    # ---- shapes ----

    def draw(self, mesh):
        """Draw what a function in ``titta.ui.shapes`` made."""
        if len(mesh.points):
            self._meshes.append(mesh)

    def fill(self, color):
        self.rects((0, 0, *self.size), color)

    def rects(self, rects, colors):
        self.draw(shapes.rects(rects, colors))

    def frame(self, rect, color, width):
        self.draw(shapes.frame(rect, color, width))

    def discs(self, centers, diameter, colors):
        self.draw(shapes.discs(centers, diameter, colors))

    def lines(self, points, width, colors):
        self.draw(shapes.lines(points, width, colors))

    def polyline(self, points, width, color, closed=False):
        self.draw(shapes.polyline(points, width, color, closed))

    def polygon(self, points, color):
        self.draw(shapes.polygon(points, color))

    def between(self, a, b, color):
        self.draw(shapes.between(a, b, color))

    # ---- text and images ----

    def text(self, text, style, color=None, **layout):
        """Prepare text, to draw repeatedly. ``style`` is a text style of the settings. See :class:`Text`."""
        return Text(self, text, style, color, **layout)

    def image(self):
        """An image whose content can be replaced. See :class:`Image`."""
        return Image(self)

    # ---- OpenGL ----

    def activate(self):
        """Make this the window in which OpenGL draws."""
        self.win._setCurrent()

    def flush(self):
        """Draw the shapes so far, so that what comes next is on top of them."""
        self.activate()
        if not self._active:
            self._begin()
        if not self._meshes:
            return
        meshes, self._meshes = self._meshes, []
        points, colors = shapes.join(meshes)    # copies, so the meshes can be used again
        points[:, 1] = self.size[1] - points[:, 1]
        gl.glBindBuffer(gl.GL_ARRAY_BUFFER, 0)
        gl.glEnableClientState(gl.GL_VERTEX_ARRAY)
        gl.glEnableClientState(gl.GL_COLOR_ARRAY)
        gl.glVertexPointer(2, gl.GL_FLOAT, 0, points.ctypes.data)
        gl.glColorPointer(4, gl.GL_UNSIGNED_BYTE, 0, colors.ctypes.data)
        gl.glDrawArrays(gl.GL_TRIANGLES, 0, len(points))
        gl.glDisableClientState(gl.GL_COLOR_ARRAY)
        gl.glDisableClientState(gl.GL_VERTEX_ARRAY)

    def release(self):
        """Draw what is waiting, and leave OpenGL as PsychoPy expects it."""
        if self._meshes:
            self.flush()
        if self._active:
            self.activate()
            for matrix in (gl.GL_PROJECTION, gl.GL_MODELVIEW):
                gl.glMatrixMode(matrix)
                gl.glPopMatrix()
            gl.glPopClientAttrib()
            gl.glPopAttrib()
            self._active = False

    def _begin(self):
        gl.glPushAttrib(gl.GL_ALL_ATTRIB_BITS)
        gl.glPushClientAttrib(gl.GL_CLIENT_ALL_ATTRIB_BITS)
        gl.glUseProgram(0)
        for unit in (gl.GL_TEXTURE1, gl.GL_TEXTURE0):
            gl.glActiveTexture(unit)
            gl.glDisable(gl.GL_TEXTURE_2D)
        gl.glDisable(gl.GL_DEPTH_TEST)
        gl.glDisable(gl.GL_STENCIL_TEST)
        gl.glDisable(gl.GL_SCISSOR_TEST)
        gl.glDisable(gl.GL_CULL_FACE)
        gl.glPolygonMode(gl.GL_FRONT_AND_BACK, gl.GL_FILL)
        gl.glEnable(gl.GL_BLEND)
        gl.glBlendFunc(gl.GL_SRC_ALPHA, gl.GL_ONE_MINUS_SRC_ALPHA)
        gl.glMatrixMode(gl.GL_PROJECTION)
        gl.glPushMatrix()
        gl.glLoadIdentity()
        gl.glOrtho(0, self.size[0], 0, self.size[1], -1, 1)
        gl.glMatrixMode(gl.GL_MODELVIEW)
        gl.glPushMatrix()
        gl.glLoadIdentity()
        self._active = True

    def screenshot(self, folder='.'):
        """Save what the window shows to a PNG file. Returns the file name."""
        self.release()
        self.activate()
        time = datetime.datetime.now()
        file = Path(folder) / f'{time:%Y-%m-%d %H.%M.%S}.{time.microsecond // 1000:03d}.png'
        self.win._getFrame(buffer='front').save(file)
        return file

    def pixels(self):
        """What has been drawn since the last flip, as rows by columns by (red, green, blue)."""
        self.release()
        self.activate()
        return np.array(self.win._getFrame(buffer='back').convert('RGB'))


class Text:
    """Text at a position, with the formatting of :mod:`titta.ui.markup`.

    ``x_align`` (left, center, right) and ``y_align`` (top, center, bottom) tell which part
    of the text is at the position that is given to :meth:`move`. ``x_layout`` (left,
    center, right) aligns the lines to each other. ``angle`` is 0 or -90, for text that
    reads upward.
    """

    def __init__(self, canvas, text, style, color=None, x_align='center', y_align='center', x_layout='left',
                 v_spacing=1, wrap_at=None, angle=0):
        if angle not in (0, -90):
            raise ValueError('The angle of text is 0 or -90.')
        self._canvas = canvas
        self._align = {'left': 0, 'center': .5, 'right': 1}[x_align], {'top': 0, 'center': .5, 'bottom': 1}[y_align]
        self._angle = angle
        self._batch = pyglet.graphics.Batch()
        color = style.color if color is None else color
        lines = parse(text, style.font, style.size, style.style, color, wrap_at)
        canvas.activate()
        layouts = [self._line(line) for line in lines]
        width = max(x.content_width for x in layouts)
        y = 0
        for k, layout in enumerate(layouts):
            layout.x = round((width - layout.content_width) * {'left': 0, 'center': .5, 'right': 1}[x_layout])
            layout.y = -round(y)
            last = k == len(layouts) - 1
            y += layout.content_height * (1 if last else v_spacing)
        self._layouts = layouts
        self.size = (y, width) if angle else (width, y)
        self.move(0, 0)

    def _line(self, runs):
        document = pyglet.text.document.FormattedDocument(''.join(r.text for r in runs) or ' ')
        at = 0
        for r in runs:
            end = at + max(len(r.text), 1)
            color = tuple(round(c) for c in r.color)
            document.set_style(at, end, {'font_name': r.font, 'font_size': r.size, 'bold': r.bold, 'italic': r.italic,
                                         'color': color, 'underline': color if r.underline else None})
            at = end
        # At 72 dots per inch, the size is in pixels
        layout = pyglet.text.layout.TextLayout(document, dpi=72, batch=self._batch)
        layout.anchor_x, layout.anchor_y = 'left', 'top'
        return layout

    def move(self, x, y):
        """Put the text at a position. Returns the text."""
        w, h = self.size
        left, top = x - w * self._align[0], y - h * self._align[1]
        self.rect = left, top, left + w, top + h
        return self

    def center_on(self, x, y):
        """Put the middle of the text at a position, whatever its alignment is."""
        return self.move(x + (self._align[0] - .5) * self.size[0], y + (self._align[1] - .5) * self.size[1])

    def draw(self, dx=0, dy=0):
        canvas = self._canvas
        canvas.flush()
        left, top, _, bottom = self.rect
        gl.glPushMatrix()
        # Whole pixels, for sharp letters
        gl.glTranslatef(round(left + dx), round(canvas.size[1] - (bottom if self._angle else top) - dy), 0)
        if self._angle:
            gl.glRotatef(90, 0, 0, 1)
        self._batch.draw()
        gl.glPopMatrix()


class Image:
    """An image of which the content can be replaced, which is faster than making a new one."""

    def __init__(self, canvas):
        self._canvas = canvas
        self._id = None
        self._shape = None
        self.size = (0, 0)

    def update(self, pixels):
        """``pixels`` are rows by columns, optionally by 3 (colour) or 4 (with opacity), of type uint8."""
        pixels = np.ascontiguousarray(pixels)
        if pixels.dtype != np.uint8 or pixels.ndim not in (2, 3) or pixels.ndim == 3 and pixels.shape[2] not in (3, 4):
            raise ValueError('An image is an array of uint8, rows by columns, optionally by 3 or 4 colours.')
        h, w = pixels.shape[:2]
        kind = gl.GL_LUMINANCE if pixels.ndim == 2 else gl.GL_RGB if pixels.shape[2] == 3 else gl.GL_RGBA
        self._canvas.activate()
        # PsychoPy does not reset these
        gl.glPushClientAttrib(gl.GL_CLIENT_PIXEL_STORE_BIT)
        gl.glPushAttrib(gl.GL_TEXTURE_BIT)
        gl.glPixelStorei(gl.GL_UNPACK_ALIGNMENT, 1)
        gl.glPixelStorei(gl.GL_UNPACK_ROW_LENGTH, 0)
        gl.glBindBuffer(gl.GL_PIXEL_UNPACK_BUFFER, 0)
        if self._id is None:
            self._id = gl.GLuint()
            gl.glGenTextures(1, ctypes.byref(self._id))
        gl.glBindTexture(gl.GL_TEXTURE_2D, self._id)
        data = ctypes.c_void_p(pixels.ctypes.data)
        if self._shape == pixels.shape:
            gl.glTexSubImage2D(gl.GL_TEXTURE_2D, 0, 0, 0, w, h, kind, gl.GL_UNSIGNED_BYTE, data)
        else:
            for name, value in ((gl.GL_TEXTURE_MIN_FILTER, gl.GL_LINEAR), (gl.GL_TEXTURE_MAG_FILTER, gl.GL_LINEAR),
                                (gl.GL_TEXTURE_WRAP_S, gl.GL_CLAMP_TO_EDGE), (gl.GL_TEXTURE_WRAP_T, gl.GL_CLAMP_TO_EDGE)):
                gl.glTexParameteri(gl.GL_TEXTURE_2D, name, value)
            gl.glTexImage2D(gl.GL_TEXTURE_2D, 0, kind, w, h, 0, kind, gl.GL_UNSIGNED_BYTE, data)
        gl.glPopAttrib()
        gl.glPopClientAttrib()
        self._shape = pixels.shape
        self.size = (w, h)
        return self

    def draw(self, rect, mirror=False):
        """Show the image in a rectangle, optionally with left and right exchanged."""
        if self._id is None:
            return
        canvas = self._canvas
        canvas.flush()
        l, t, r, b = rect
        height = canvas.size[1]
        gl.glEnable(gl.GL_TEXTURE_2D)
        gl.glBindTexture(gl.GL_TEXTURE_2D, self._id)
        gl.glTexEnvi(gl.GL_TEXTURE_ENV, gl.GL_TEXTURE_ENV_MODE, gl.GL_MODULATE)
        gl.glColor4f(1, 1, 1, 1)
        gl.glBegin(gl.GL_QUADS)
        for x, y, u, v in ((l, t, 0, 0), (r, t, 1, 0), (r, b, 1, 1), (l, b, 0, 1)):
            gl.glTexCoord2f(1 - u if mirror else u, v)
            gl.glVertex2f(x, height - y)
        gl.glEnd()
        gl.glBindTexture(gl.GL_TEXTURE_2D, 0)
        gl.glDisable(gl.GL_TEXTURE_2D)

    def close(self):
        """Free the memory of the graphics card. The image can be used again after an update."""
        if self._id is not None:
            self._canvas.activate()
            gl.glDeleteTextures(1, ctypes.byref(self._id))
            self._id = self._shape = None
            self.size = (0, 0)
