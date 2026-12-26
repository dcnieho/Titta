r"""Text with formatting, as in Psychtoolbox's DrawFormattedText2.

``<i>``, ``<b>`` and ``<u>`` switch italic, bold and underline on and off.
``<color=ff0000>``, ``<font=Arial>`` and ``<size=20>`` change the text after them, and
``<color>``, ``<font>`` and ``<size>`` go back to what it was before. A new line is a line
end or ``\n`` as two characters. ``\<`` is a normal <.
"""
import re
from typing import NamedTuple

_TAG = re.compile(r'\\<|\\n|\r\n?|\n|<(?P<switch>[ibu])>|<(?P<name>color|font|size)(?:=(?P<value>[^<>]*))?>')


class Run(NamedTuple):
    """A piece of text with one format."""
    text: str
    font: str
    size: float
    bold: bool
    italic: bool
    underline: bool
    color: tuple


def parse(text, font, size, style=0, color=(0, 0, 0, 255), wrap_at=None):
    """Lines of text, each a list of :class:`Run`. Empty lines have a run without text.

    ``style`` adds up: 1 bold, 2 italic, 4 underline. ``wrap_at`` is the largest number of
    characters on a line.
    """
    switches = {'b': bool(style & 1), 'i': bool(style & 2), 'u': bool(style & 4)}
    values = {'font': [font], 'size': [size], 'color': [tuple(color)]}
    lines = [[]]

    def add(string):
        run = Run(string, values['font'][-1], values['size'][-1], switches['b'], switches['i'], switches['u'], values['color'][-1])
        if string or not lines[-1]:
            lines[-1].append(run)

    end = 0
    for m in _TAG.finditer(text):
        if m.start() > end:
            add(text[end:m.start()])
        end = m.end()
        if m['switch']:
            switches[m['switch']] = not switches[m['switch']]
        elif m['name']:
            stack = values[m['name']]
            if m['value']:
                stack.append(_value(m['name'], m['value'], color))
            elif len(stack) > 1:
                stack.pop()
        elif m[0] == r'\<':
            add('<')
        else:
            add('')
            lines.append([])
    add(text[end:])
    lines = [[r for r in line if r.text] or line[:1] for line in lines]
    return [part for line in lines for part in _wrap(line, wrap_at)] if wrap_at else lines


def _value(name, value, color):
    if name == 'size':
        return float(value)
    if name == 'color':
        rgb = bytes.fromhex(value)
        if len(rgb) not in (3, 4):
            raise ValueError(f'Not a colour: {value}')
        return (*rgb, color[3])[:4] if len(rgb) == 3 else tuple(rgb)
    return value


def _wrap(line, wrap_at):
    """Split a line at spaces."""
    text = ''.join(r.text for r in line)
    out = []
    start = 0
    while len(text) - start > wrap_at:
        space = text.rfind(' ', start, start + wrap_at + 1)
        if space <= start:
            space = text.find(' ', start + wrap_at)     # a word that is too long
            if space < 0:
                break
        out.append(_cut(line, start, space))
        start = space + 1
    out.append(_cut(line, start, len(text)))
    return out


def _cut(line, start, end):
    out, at = [], 0
    for run in line:
        text = run.text[max(start - at, 0):max(end - at, 0)]
        if text:
            out.append(run._replace(text=text))
        at += len(run.text)
    return out or [line[0]._replace(text='')]
