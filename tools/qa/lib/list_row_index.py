#!/usr/bin/env python3
"""How many rows sit above a named row in an app list dump - so a leg drives by the row's text, not by its position.

WHY THIS EXISTS
  subfolder_restart_dirty.sh drove the app's own list with one DOWN and one ENTER, which was right while the list at /sub had
  two rows. SUB-BACK landed and the list grew a third ("Back to project root: /KpFlow") ABOVE the child, so the DOWN reached
  the middle row, the ENTER asked to switch to the granted root, and the app refused - correctly, because the tab was dirty.
  The row read that refusal as a missing list row and reded a product that had behaved. A positional drive cannot tell the
  difference between "the child is the second row" and "the child is the third row", so the leg asks the dump where the row
  is instead of assuming.

WHAT COUNTS AS A ROW
  A node whose text is a list row: "Use this folder: ...", "Back to project root: ...", or a folder name ending in "/". The
  app's list draws its rows in document order and the keyboard moves one row per DOWN, so the count of rows above the target
  is the number of DOWNs. Anything else in the dump (a header, a status line) is not counted, which is the part a naive
  "how many nodes precede it" would get wrong.

USAGE
  list_row_index.py DUMP.xml 'sub2/'        prints the DOWN count, exits 0
  list_row_index.py DUMP.xml 'sub2/' --texts prints every row text it found, one per line
  list_row_index.py --self-test
"""
import html
import re
import sys

NODE = re.compile(r"<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>")


def row_texts(xml):
    """Every list-row text in document order."""
    out = []
    for m in NODE.finditer(xml):
        t = re.search(r' text="([^"]*)"', m.group(0))
        if not t:
            continue
        t = html.unescape(t.group(1))
        if t.startswith('Use this folder:') or t.startswith('Back to project root:') or t.endswith('/'):
            out.append(t)
    return out


def index_of(xml, want):
    """The number of rows above `want`, or None when the dump carries no such row."""
    rows = row_texts(xml)
    return rows.index(want) if want in rows else None


def self_test():
    ok = fail = 0

    def ck(name, want, got):
        nonlocal ok, fail
        if want == got:
            print('  ok   %s (%r)' % (name, got))
            ok += 1
        else:
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
            fail += 1

    def node(t):
        return '<node index="0" text="%s" bounds="[0,0][1,1]" />' % t

    two = node('Use this folder: /sub') + node('sub2/')
    three = node('Use this folder: /sub') + node('Back to project root: /KpFlow') + node('sub2/')
    ck('two rows, the child is second -> one DOWN', 1, index_of(two, 'sub2/'))
    ck('three rows, the child is third -> two DOWNs', 2, index_of(three, 'sub2/'))
    ck('a dump without the row answers None rather than a wrong count', None, index_of(two, 'sub3/'))
    ck('a header node is not counted as a row', 1,
       index_of('<node text="Files" />' + two, 'sub2/'))
    ck('the command rows are rows', ['Use this folder: /sub', 'Back to project root: /KpFlow'],
       row_texts(node('Use this folder: /sub') + node('Back to project root: /KpFlow')))
    ck('an entity-escaped name is unescaped before it is compared', 0,
       index_of(node('a &amp; b/'), 'a & b/'))
    # THE INPUT CONTRACT, WHICH THE ROWS ABOVE DO NOT TOUCH. A row that reads this helper's status needs it to answer
    # non-zero for an input it could not read, and "no row matched" (1) is a different answer from "nothing was read" (2).
    import os, subprocess, tempfile
    here = os.path.dirname(os.path.abspath(__file__))
    tool = os.path.join(here, 'list_row_index.py')
    missing = os.path.join(tempfile.mkdtemp(), 'not-there.xml')
    empty = tempfile.NamedTemporaryFile('w', suffix='.xml', delete=False); empty.close()
    notxml = tempfile.NamedTemporaryFile('w', suffix='.xml', delete=False); notxml.write('this is not a dump'); notxml.close()
    ck('a dump that does not exist is 2, not a no-match', 2,
       subprocess.run([sys.executable, tool, missing, 'sub2/'], capture_output=True).returncode)
    ck('an empty file is 2: nothing was read', 2,
       subprocess.run([sys.executable, tool, empty.name, 'sub2/'], capture_output=True).returncode)
    ck('a file that is not a dump is 2, not a no-match', 2,
       subprocess.run([sys.executable, tool, notxml.name, 'sub2/'], capture_output=True).returncode)
    print('list row index self-test: %d passed, %d failed' % (ok, fail))
    return 0 if fail == 0 else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if len(argv) < 2:
        print(__doc__.strip().splitlines()[-3].strip(), file=sys.stderr)
        return 2
    path, want = argv[0], argv[1]
    try:
        xml = open(path, errors='ignore').read()
    except OSError as e:
        print('list_row_index: cannot read %s (%s)' % (path, e), file=sys.stderr)
        return 2
    # A FILE WITH NO NODE IN IT IS NOT A DUMP WITH NO ROWS. An empty write and a file that is not a uiautomator dump are both
    # "nothing was read" (2); 1 stays for a real dump whose rows simply do not include the one asked for. A caller that reads
    # this status cannot otherwise tell "the app drew no such row" from "the reader never had a screen".
    if '<node' not in xml:
        print('list_row_index: %s carries no <node, so it is not a dump' % path, file=sys.stderr)
        return 2
    if '--texts' in argv:
        for t in row_texts(xml):
            print(t)
        return 0
    i = index_of(xml, want)
    if i is None:
        print('list_row_index: no row whose text is %r; rows: %s' % (want, '|'.join(row_texts(xml))), file=sys.stderr)
        return 1
    print(i)
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
