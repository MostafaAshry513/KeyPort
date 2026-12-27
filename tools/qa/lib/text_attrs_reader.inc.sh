# text_attrs_reader.inc.sh - the node reader on its own, so a library that needs to find a node does not drag a row writer.
#
# WHY THIS IS A SEPARATE FILE. lib/text_attrs.inc.sh reads a dump AND writes rows: its text_attrs_row() calls res() and
# resn(), which belong to whatever driver is writing. Two checkers said so from opposite directions on 2026-12-25.
# lib_closure_check refused a driver that sourced text_attrs.inc.sh through lib/openfile.inc.sh - "diff_frames.sh sources
# lib/text_attrs.inc.sh, which calls resn(), and resn() is defined nowhere in that driver's closure" - and window_lint
# refused the obvious alternative of a private reader inside openfile.inc.sh, because a `<node [^>]*>` parse stops at the
# first '>' and a node's text can hold one. Both were right, so the reader moved here: this file parses nodes and writes
# nothing, text_attrs.inc.sh sources it so every existing consumer is unchanged, and openfile.inc.sh sources it directly.
#
# THE PARSE IS THE POINT. `<node(?:[^>"']|"[^"]*"|'[^']*')*>` skips over quoted attribute values, so a '>' inside a node's
# text does not end the node early - the defect window_lint exists for, and the reason this reader is shared rather than
# copied.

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

text_attrs_box() { # xml python-regex : "left top right bottom" of the first node whose text or content-desc matches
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
    print(' '.join(b.groups()))
    sys.exit(0)
sys.exit(1)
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
