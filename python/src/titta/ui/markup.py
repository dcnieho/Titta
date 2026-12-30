r"""Text with formatting, as in Psychtoolbox's DrawFormattedText2.

``<i>``, ``<b>`` and ``<u>`` switch italic, bold and underline on and off.
``<color=ff0000>``, ``<font=Arial>`` and ``<size=20>`` change the text after them, and
``<color>``, ``<font>`` and ``<size>`` go back to what it was before. Colours are 1, 2 (both
grey), 6 or 8 hexadecimal digits, or 1, 3 or 4 fractions with a decimal point, such as
``<color=1.,0.,0.>``. A new line is a line end or ``\n`` as two characters. A slash before a tag
shows the tag itself, as in ``/<i>``. For a slash followed by a tag that works, use two.
"""
import re
from typing import NamedTuple

_ANY = '<(?:[ibu]|(?:color|font|size)(?:=[^<>]+)?)>'
_TAG = re.compile(rf'(?<!/)/(?P<literal>{_ANY})|/(?P<slash>/)(?={_ANY})|\\n|\r\n?|\n|<(?P<switch>[ibu])>|'
                  r'<(?P<name>color|font|size)(?:=(?P<value>[^<>]+))?>', re.IGNORECASE)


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
            name = m['switch'].lower()
            switches[name] = not switches[name]
        elif m['name']:
            name = m['name'].lower()
            stack = values[name]
            if m['value']:
                stack.append(_value(name, m['value'], color))
            elif len(stack) > 1:
                stack.pop()
        elif m['literal'] or m['slash']:
            add(m['literal'] or m['slash'])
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
        if '.' in value or ',' in value:
            parts = [int(float(x) * 255 + .5) for x in value.rstrip(',').split(',')]
        elif len(value) in (1, 2, 6, 8):
            parts = [16 * int(value, 16)] if len(value) == 1 else list(bytes.fromhex(value))
        else:
            parts = []
        if len(parts) not in (1, 3, 4):
            raise ValueError(f'Not a colour: {value}')
        return (*(parts * 3 if len(parts) == 1 else parts), color[3])[:4]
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
