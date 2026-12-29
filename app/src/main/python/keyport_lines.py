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

# A POSITION OUTSIDE THE SOURCE IS NOT A POSITION TO MOVE. The editor sends a position into the source it also sends,
# and jedi raises for a position outside the line it names - the caller turns that into a fallback, so the popup closes.
# Clamping into range keeps the popup, but it answers for a position the user is not at, and that answer looks exactly
# like a right one: same popup, same shape, no exception, nothing in the log. For an off-by-one on the caret's own line
# that is the right trade. It is the wrong trade for a source shorter than the buffer, where the clamped answer belongs
# to a different line entirely.
#
# So the decision is a fact and not a distance: when the caller knows the source it sent is shorter than the buffer the
# user is looking at, nothing is answered. Otherwise one line past the end is allowed only when the source ends with a
# line break, because that empty line is where the caret legitimately sits after a newline; further than that cannot be
# a caret inside this text at all.
CLAMP_LOST_TAIL = "the source is shorter than the buffer this request came from, so no position in it is the caret"
CLAMP_PAST_END = "the position is past the end of the source and the source does not end with a line break"


def clamp_position(lines, line, column, source_shorter=False):
    """(line, column, why) for jedi, clamped only where clamping still names the caret.

    why is "" when the position can be answered, and a sentence when it cannot - in which case the caller answers
    nothing rather than answering for a nearby position.
    """
    rows = lines or [""]
    if source_shorter:
        return 0, 0, CLAMP_LOST_TAIL
    ln = line if line >= 1 else 1
    if ln > len(rows):
        # ONE PAST THE END IS THE EMPTY LAST LINE, AND ONLY AFTER A LINE BREAK. lines_of() drops a trailing empty line,
        # so a caret after a final newline arrives as len(rows) + 1; the source itself says whether that line exists.
        ends_with_break = rows[-1].endswith("\n") or rows[-1].endswith("\r")
        if ln > len(rows) + 1 or not ends_with_break:
            return 0, 0, CLAMP_PAST_END
        ln = len(rows)
    text = rows[ln - 1]
    col = column if column >= 0 else 0
    if col > len(text):
        col = len(text)
    return ln, col, ""
