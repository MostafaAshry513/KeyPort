"""WHAT A LINE IS, ON THE PYTHON SIDE OF THE BRIDGE.

THE EDITOR COUNTS LINES BY '\\n' AND SO DOES EVERY POSITION IT SENDS. str.splitlines() and parso do not: they also break on
a stray '\\r', on '\\x0b', '\\x0c', '\\x1c'-'\\x1e', '\\x85', '\\u2028' and '\\u2029'. A single stray '\\r' anywhere in the
buffer therefore made every line number one higher on this side of the bridge, and a request about line N was answered for
line N-1 - clamped into range, so it did not fail: it answered about the wrong line, which looks like a plausible list of
globals instead of the members after a dot. Measured with jedi 0.19.2: a clean buffer at line 11 gave 40 members; the same
buffer with one stray '\\r' on line 2 gave 80 items (A, abs, all ...).

The editor's numbering is the reference, because it is what the user sees and what is transmitted. So the text is
normalised to the editor's line breaks before it reaches jedi or a clamp, and a break the editor does not recognise becomes
a SPACE of the same width rather than being dropped - a column measured on the editor's line has to keep pointing at the
same character here.
"""

BREAKS = ('\x0b', '\x0c', '\x1c', '\x1d', '\x1e', '\x85', '\u2028', '\u2029')


def one_line_break(text):
    """The same text in the editor's line breaks: '\\r\\n' -> '\\n', and any other break -> a space.

    Character-for-character otherwise: no line is joined, no line is added, and every column keeps its meaning.
    """
    if not text:
        return text
    if '\r' not in text and not any(b in text for b in BREAKS):
        return text
    out = []
    i = 0
    n = len(text)
    while i < n:
        ch = text[i]
        if ch == '\r':
            if i + 1 < n and text[i + 1] == '\n':
                # A CRLF IS TWO CHARACTERS AND ONE BREAK, so it becomes a space and a break: collapsing it to a single
                # '\n' would shorten every line by one and move every column after the carriage return, and the editor
                # measured those columns on the text it has. A trailing space is invisible to python and keeps the
                # arithmetic.
                out.append(' ')
                out.append('\n')
                i += 2
                continue
            out.append(' ')
            i += 1
            continue
        if ch in BREAKS:
            out.append(' ')
            i += 1
            continue
        out.append(ch)
        i += 1
    return ''.join(out)


def lines_of(text):
    """The lines the editor counts: split on '\\n' only, after one_line_break has normalised the rest."""
    return one_line_break(text).split('\n')
