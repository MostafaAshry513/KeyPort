# text_attrs.inc.sh - the one reader of a uiautomator dump's text, and what it says about where the text came from.
#
# WHY THIS EXISTS. pty_rows.sh read dumps with `grep -o 'text="[^"]*"'` and nothing else, so a node that publishes its
# content in content-desc and leaves text="" read as empty. TerminalPane is that node: run 48951416345's own PTY0b.xml
# carries the whole visible shell screen in content-desc, echoed command included, and the reader saw nothing. A screen
# reader reads content-desc, so the terminal was never unreadable to accessibility - the harness was.
#
# WHAT IT REFUSES TO DO. It does not pick a winner when a node carries both attributes with different values. That node is
# recorded as DISAGREE in the sidecar and both values are kept, because which one is right is a question about the product,
# and a reader that silently prefers one is a reader that hides it. The order it emits in is tap_text's order: text first,
# then content-desc, so a row that greps the stream sees the same value tap_text would have tapped.
#
# MODES. `both` (default) emits a node's text when it has one and its content-desc when it does not - for reading a surface
# that may publish either. `text` emits text only - for a claim about what a node DISPLAYS, where a description that says
# the same thing is not the claim.
#
# THE SIDECAR IS THE CELL'S EVIDENCE. <dump>.textsrc.txt records the mode, how many lines came from each attribute, how many
# nodes carried both, and every disagreement, so a cell can say which attribute its text came from instead of implying it.

text_attrs_read() { # xml sidecar [text|both]
  python3 - "$1" "$2" "${3:-both}" <<'PYX'
# A NODE'S ATTRIBUTES CAN CONTAIN '>' AND USUALLY DO: a terminal screen holds shell redirects, so `<node [^>]*>` stops
# inside content-desc and the node parses as if it had none. Attribute values are quoted, so the match allows any
# '>' inside quotes. The same pattern is copied into dozens of scripts in this tree; those are a separate item.
NODE = "<node(?:[^>\"\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
import html, re, sys
# A NODE'S ATTRIBUTES CAN CONTAIN '>' AND USUALLY DO: a terminal screen holds shell redirects, so `<node [^>]*>` stops
# inside content-desc and the node parses as if it had none. Every attribute value is quoted, so the match allows any
# '>' that sits inside quotes. The same pattern is copied into dozens of scripts in this tree; those are a separate item.
x = open(sys.argv[1], errors='ignore').read()
mode = sys.argv[3]
out, dis, absent, resolved = [], [], [], []
nt = nd = nb = 0
for i, m in enumerate(re.finditer(NODE, x)):
    n = m.group(0)
    cls = re.search(r'class="([^"]*)"', n)
    cls = cls.group(1) if cls else '?'
    tm = re.search(r' text="([^"]*)"', n); dm = re.search(r'content-desc="([^"]*)"', n)
    t = html.unescape(tm.group(1)) if tm else ''
    d = html.unescape(dm.group(1)) if dm else ''
    # ABSENT AND EMPTY ARE DIFFERENT FINDINGS. A node with no text attribute at all says the screen never published one;
    # a node with text="" says it published an empty one. A reader that prints nothing for both cannot tell them apart.
    if not tm:
        absent.append((i, cls, 'text'))
    if t and d:
        nb += 1
        if t != d:
            dis.append((t, d))
    if t:
        out.append(t); nt += 1
    elif d and mode == 'both':
        out.append(d); nd += 1; resolved.append((i, cls, len(d)))
print('\n'.join(out))
with open(sys.argv[2], 'w') as f:
    f.write('mode=%s text=%d content-desc=%d both_populated=%d disagreements=%d absent_text=%d resolved_by_content_desc=%d\n'
            % (mode, nt, nd, nb, len(dis), len(absent), len(resolved)))
    for i, cls, a in absent:
        f.write('ABSENT-TEXT node=%d class=%s attr=%s\n' % (i, cls, a))
    for i, cls, n in resolved:
        f.write('RESOLVED-BY content-desc node=%d class=%s chars=%d\n' % (i, cls, n))
    for t, d in dis:
        f.write('DISAGREE text=%r content-desc=%r\n' % (t, d))
PYX
}

# ONE NODE, BY CLASS: the terminal pane's own screen, and which attribute it came from.
# TerminalPane publishes the visible rows in content-desc and leaves text="" (run 48951416345's PTY0b.xml), so a reader that
# takes only `text` reports a terminal that drew nothing. This returns the node's value - text when it has one, content-desc
# otherwise - writes the attribute it used to $3 for the cell, and returns 1 when no node of that class is on the screen, so
# a caller can say NO-SIGNAL rather than "the shell printed nothing".
# THE TAP READER IS THE SAME READER. rotate_rows.sh's tap_text carried its own copy of the node parse, and it stopped at
# the first '>' - the pattern this library exists to replace. A node's centre is a question about the same node a text
# read is about, so it is answered here, with the quote-aware match, and the caller keeps only what is its own: which dump
# to read (a certified one) and what to do with the answer.
text_attrs_tap() { # xml ERE -> "x y" of the first node whose UNESCAPED text or content-desc matches, nothing when none does
  python3 - "$1" "$2" <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"'\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
x = open(sys.argv[1], errors='ignore').read()
pat = re.compile(sys.argv[2])
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n); d = re.search(r'content-desc="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    # THE LABEL IS COMPARED THE WAY THE SCREEN SHOWS IT. A dump escapes '>' as '-&gt;', so a pattern written against the
    # escaping fails silently: the tap does not happen and the row reports NO-SIGNAL about a screen it never touched.
    tt = html.unescape(t.group(1)) if t else None
    dd = html.unescape(d.group(1)) if d else None
    if b and ((tt and pat.search(tt)) or (dd and pat.search(dd))):
        a = list(map(int, b.groups())); print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2); sys.exit(0)
sys.exit(1)
PYX
}

text_attrs_enclosing() { # xml ERE -> "l t r b" of the smallest node that ENCLOSES the one whose text or description matches
  python3 - "$1" "$2" <<'PYX'
# THE SAME QUOTE-AWARE NODE PATTERN AS THE READERS ABOVE, and for the same reason: `<node [^>]*>` stops at the first '>'
# inside a content-desc, so a node whose description carries a shell redirect reads as a node with no bounds.
NODE = "<node(?:[^>\"\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
pat = re.compile(sys.argv[2])
def box(n):
    m = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    return tuple(map(int, m.groups())) if m else None
nodes = []
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n); d = re.search(r'content-desc="([^"]*)"', n)
    tt = html.unescape(t.group(1)) if t else ''
    dd = html.unescape(d.group(1)) if d else ''
    nodes.append((n, tt, dd, box(n)))
# TWO MATCHES IS NOT A READING. Picking one of two nodes that carry the same label reports a box nobody can justify, and
# the caller would print it as a measurement - so an ambiguous label answers nothing and the row names it NO-SIGNAL.
hits = [(n, b) for (n, tt, dd, b) in nodes if b and ((tt and pat.search(tt)) or (dd and pat.search(dd)))]
if len(hits) != 1:
    sys.exit(1)
target = hits[0][1]
outer = [b for (_n, _tt, _dd, b) in nodes if b and b != target
         and b[0] <= target[0] and b[1] <= target[1] and b[2] >= target[2] and b[3] >= target[3]]
if not outer:
    sys.exit(1)
b = sorted(outer, key=lambda q: (q[2] - q[0]) * (q[3] - q[1]))[0]
print(b[0], b[1], b[2], b[3])
PYX
}

text_attrs_node() { # xml class [attr-file]
  python3 - "$1" "$2" "${3:-}" <<'PYX'
# A NODE'S ATTRIBUTES CAN CONTAIN '>' AND USUALLY DO: a terminal screen holds shell redirects, so `<node [^>]*>` stops
# inside content-desc and the node parses as if it had none. Attribute values are quoted, so the match allows any
# '>' inside quotes. The same pattern is copied into dozens of scripts in this tree; those are a separate item.
NODE = "<node(?:[^>\"\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
cls = sys.argv[2]
for m in re.finditer(NODE, x):
    n = m.group(0)
    c = re.search(r'class="([^"]*)"', n)
    if not c or c.group(1) != cls:
        continue
    tm = re.search(r' text="([^"]*)"', n); dm = re.search(r'content-desc="([^"]*)"', n)
    t = html.unescape(tm.group(1)) if tm else ''
    d = html.unescape(dm.group(1)) if dm else ''
    # WHICH ATTRIBUTE ANSWERED, and `absent` when neither exists: the node was on the screen and published nothing, which
    # is a different thing from a node that published an empty string.
    if t:
        val, attr = t, 'text'
    elif d:
        val, attr = d, 'content-desc'
    else:
        val, attr = '', ('text-empty' if tm else ('content-desc-empty' if dm else 'absent'))
    print(val)
    if sys.argv[3]:
        with open(sys.argv[3], 'w') as f:
            f.write('%s\n' % attr)
    sys.exit(0)
sys.exit(1)
PYX
}

# ONE NODE'S TEXT OR BOUNDS, BY CLASS, AND THE CENTER OF THE NODE THAT MATCHES A PATTERN. Four row scripts carried their
# own copy of the first two: a python that walked `<node [^>]*>` looking for the TerminalPane node and printing its `text`,
# and one that read the same node's bounds. That pattern stops at the first '>' inside a quoted attribute, which is exactly
# what a terminal screen holds, so the node parsed as if it carried nothing - and the copy read `text` only, while the pane
# publishes its screen in content-desc (see the header above). The pattern and the attribute order have one home now, and
# these three ask it.
text_attrs_node_text() { # xml sidecar class-substring [text|both] : that node's text, one line per line
  python3 - "$1" "${2:-}" "${3:-both}" "$4" <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
side, want, mode = sys.argv[2], sys.argv[3], (sys.argv[4] or 'both')
for m in re.finditer(NODE, x):
    n = m.group(0)
    if want not in n:
        continue
    tm = re.search(r' text="([^"]*)"', n); dm = re.search(r'content-desc="([^"]*)"', n)
    t = html.unescape(tm.group(1)) if tm else ''
    d = html.unescape(dm.group(1)) if dm else ''
    val = t if (t or mode == 'text') else d
    if side:
        with open(side, 'w') as f:
            f.write('mode=%s attr=%s\n' % (mode, 'text' if t else ('content-desc' if d else 'absent')))
    sys.stdout.write(val.replace('\\n', chr(10)) + chr(10))
    sys.exit(0)
sys.exit(1)
PYX
}

text_attrs_bounds() { # xml class-substring : "x1 y1 x2 y2" of that node
  python3 - "$1" "$2" <<'PYX'
import re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(NODE, x):
    n = m.group(0)
    if sys.argv[2] not in n:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if b:
        print(' '.join(b.groups()))
        sys.exit(0)
sys.exit(1)
PYX
}

# EVERY NODE'S BOX, IN THE ORDER THE DUMP WRITES THEM: one "l t r b" line per node that carries bounds, and nothing for a
# node that does not. A row that wants the screen's own height, or the box of the node carrying a marker, answered it with
# its own copy of `<node [^>]*>` - the same defect the readers above exist to replace, asked about a box instead of a text:
# a node whose content-desc holds a '>' parsed as a node with no bounds at all. The arithmetic stays with the caller (a
# maximum, the root's width, an inside-the-display test); what is here is the pattern and the parse, which have one home.
text_attrs_boxes() { # xml : "l t r b", one line per node that carries bounds
  python3 - "$1" <<'PYX'
import re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(NODE, x):
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', m.group(0))
    if b:
        print(' '.join(b.groups()))
PYX
}

# EVERY NODE, AS THE DUMP WROTE IT, ONE PER LINE IN A FILE THE CALLER NAMES. The questions above are the ones this library
# names; a caller that asks a question it does not name - "which node carries this marker", "how tall is the window", "what
# encloses this label" - still has to read nodes, and the two rows below answered with their own copy of `<node [^>]*>` and
# so lost every node whose text or content-desc held a '>'. A node written whole is not a pattern: the boundary is the
# library's, and the caller keeps what is its own, which attribute it reads and what it computes from it. A file and not
# stdout because the callers' readers are heredocs, and a heredoc has already taken stdin.
text_attrs_nodes() { # xml outfile : one complete node per line, written to outfile
  python3 - "$1" "$2" <<'PYX'
import re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
with open(sys.argv[2], 'w') as f:
    for m in re.finditer(NODE, x):
        f.write(m.group(0) + '\n')
PYX
}

text_attrs_count() { # xml python-regex [text|both] : how many NODES have a line of that value matching the regex
  # THE UNIT IS A NODE, NOT A LINE OF OUTPUT. `texts | grep -c PATTERN` counts LINES of the reader's stream, and the two
  # agree only while no node's value holds a newline - and they do: a terminal pane publishes its whole visible screen in
  # one node's content-desc, and a preview or an editor buffer publishes a multi-line value the same way. Then one node
  # contributes many lines, and a row that meant "how many nodes carry this" gets a number about something else. It bites
  # both ways: an unanchored pattern reads one three-line node as three nodes (a false PASS on a "one or more" test), and
  # an anchored one cannot match a value embedded in a longer line (a false FAIL).
  #
  # This counts each node once when ANY of its lines matches, which is what a row asking "is a node carrying this on
  # screen" means. The node pattern is the library's quote-aware one, so a value holding '>' parses whole.
  python3 - "$1" "$2" "${3:-both}" <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
pat = re.compile(sys.argv[2])
mode = sys.argv[3]
n = 0
for m in re.finditer(NODE, x):
    tag = m.group(0)
    t = re.search(r'\btext="([^"]*)"', tag)
    d = re.search(r'\bcontent-desc="([^"]*)"', tag)
    vals = []
    if t:
        vals.append(html.unescape(t.group(1)))
    if mode != 'text' and d:
        vals.append(html.unescape(d.group(1)))
    if any(pat.search(line) for v in vals for line in v.split('\n')):
        n += 1
print(n)
PYX
}

text_attrs_center() { # xml python-regex : "x y" of the first node whose text or content-desc matches
  python3 - "$1" "$2" <<'PYX'
import html, re, sys
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
x = open(sys.argv[1], errors='ignore').read()
pat = re.compile(sys.argv[2])
for m in re.finditer(NODE, x):
    n = m.group(0)
    tm = re.search(r' text="([^"]*)"', n); dm = re.search(r'content-desc="([^"]*)"', n)
    t = html.unescape(tm.group(1)) if tm else ''
    d = html.unescape(dm.group(1)) if dm else ''
    if not (pat.search(t) or pat.search(d)):
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b:
        continue
    a = [int(g) for g in b.groups()]
    print('%d %d' % ((a[0] + a[2]) // 2, (a[1] + a[3]) // 2))
    sys.exit(0)
sys.exit(1)
PYX
}

# A ROW THAT READS THE PANE SAYS SO WHEN THE PANE PUBLISHED NOTHING. The pane is a canvas-backed view whose text arrives
# through its accessibility node, so an empty read is a fact about the node and not a verdict about the app: written as a
# pass it would be a green on a screen nobody read, and written as a FAIL it would be a product finding about a surface the
# row never saw. NO-SIGNAL is the only status that says that, and it is what this writes. The verdict the row computed is
# discarded on purpose when there was no text to compute it from.
# THE WRITERS ARE CALLED WITH THE CALLER'S OWN PARAMETERS, "$1" "$2" "$3" "$4", AND NOT WITH LOCALS. That is what lets the
# population reader see the call sites of this helper at all: emitter_positions() derives a wrapper's id position from the
# bare positional it forwards into an emitter's id position, so a body that passes named locals declares nothing and every
# row written through it disappears from the index. Measured on this very helper: with locals the tree's id count fell 883
# to 875 - the eight rows of the three term scripts - and nothing failed, which is the shape the reader was widened for.
text_attrs_row() { # id feature verdict evidence text... : NO-SIGNAL when any of the texts is empty
  local empty="" n=$#
  [ "$n" -ge 5 ] || empty=1
  while [ "$n" -ge 5 ]; do [ -n "${!n}" ] || empty=1; n=$((n - 1)); done
  if [ -n "$empty" ]; then
    resn "$1" "$2" "the pane node published no text in $4, so nothing about this row's subject was measured"
  else
    res "$1" "$2" "$3" "$4"
  fi
}
