#!/usr/bin/env python3
"""Which top-menu group names appear across a set of uiautomator dumps.

The menu bar scrolls horizontally, so one dump is only what fits on the screen: on a 1080-wide portrait screen the
bar shows eight groups and the rest are off to the right. The union across dumps taken while swiping along the bar
is what the bar holds. This prints that union and names the groups it never saw, so a row can say which ones were
missing instead of a bare count.

  --bar-y   print the y of the first node whose text is one of the expected groups, so a caller can swipe along the
            bar instead of guessing a coordinate below it (the old MB1 swiped at y=165, which is under the bar, so
            both dumps were identical and the row could only ever report 9 of 11).

Usage: menubar_seen.py --expect File,Settings,... [--bar-y] dump1.xml [dump2.xml ...]
Exit 0 when every expected group was seen in some dump, 1 when one is missing, 2 on bad usage.
"""
import re
import sys

# THE QUOTE-AWARE PATTERN, the same one lib/text_attrs.inc.sh carries: a node attribute can hold a '>' (a shell
# redirect in a menu label is ordinary text), and the plain `<node [^>]*>` stops there, so that node arrives truncated.
NODE = re.compile(r'''<node(?:[^>"']|"[^"]*"|'[^']*')*>''')
TEXT = re.compile(r' text="([^"]*)"')
BOUNDS = re.compile(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"')


def nodes(path):
    try:
        x = open(path, errors='ignore').read()
    except OSError:
        return []
    out = []
    for m in NODE.finditer(x):
        n = m.group(0)
        t = TEXT.search(n)
        b = BOUNDS.search(n)
        if t and b:
            a = [int(v) for v in b.groups()]
            out.append((t.group(1), a[0], a[1]))
    return out


def main(argv):
    expect, files, bar_y = [], [], False
    i = 1
    while i < len(argv):
        a = argv[i]
        if a == '--expect' and i + 1 < len(argv):
            expect = argv[i + 1].split(','); i += 2; continue
        if a == '--bar-y':
            bar_y = True; i += 1; continue
        files.append(a); i += 1
    if not expect or not files:
        print('usage: menubar_seen.py --expect A,B [--bar-y] dump.xml ...')
        return 2
    want = set(expect)
    if bar_y:
        # The bar is the line that holds the most expected names, not simply the first match: a welcome screen
        # carries a 'Search' field far below the bar, and taking the first match swiped at that field's y.
        rows = {}
        for name, x, y in nodes(files[0]):
            if name in want:
                rows[y] = rows.get(y, 0) + 1
        if not rows:
            return 1
        print(max(rows.items(), key=lambda kv: (kv[1], -kv[0]))[0])
        return 0
    got = set()
    for f in files:
        for name, x, y in nodes(f):
            if name in want:
                got.add(name)
    missing = [e for e in expect if e not in got]
    print('found %d/%d groups across %d dump(s)%s' % (
        len(expect) - len(missing), len(expect), len(files),
        '' if not missing else '; missing: ' + ' '.join(missing)))
    return 0 if not missing else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
