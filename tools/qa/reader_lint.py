#!/usr/bin/env python3
"""Pin the screen readers against dumps the app really produced.

WHY THIS EXISTS
    The large-file and persistence rows read the app's own screen text: the status line
    ("read-only, first 1 of 14 MB"), the editor's text attribute, the tab strip's
    content-desc, the tab's modified marker. Those readers are string parsers, so a wording
    change in the app turns a PASS into a FAIL (or worse, into a silent wrong reading) and
    the first place anyone notices is a device run that takes ten minutes and an emulator.
    Run 49104647582's predecessor showed the shape: an absent status line read as "the app
    showed the whole file", because the parser returned empty and the row treated empty as a
    claim by the app.

    So the readers are pinned to a corpus of dumps the app produced, with the answer each
    reader must give on each one. A change in the app's rendering, or a change to a reader,
    reds here instead of on a device.

WHAT IT REFUSES
    - a reader whose answer on a corpus dump differs from the recorded answer
    - a reader named in the table that the rows script no longer defines (a rename is a
      change to the contract, not an implementation detail)
    - a corpus dump that is missing

USAGE
    tools/qa/reader_lint.py                  lint the readers against the corpus
    tools/qa/reader_lint.py --self-test      prove it goes red on a changed wording
    tools/qa/reader_lint.py --root DIR       run against another tree

    Exit 0 clean, 1 on any defect, 2 on a self-test failure.
"""
import os, re, shutil, subprocess, sys, tempfile

# THE TABLE NAMES THE FILE EACH READER LIVES IN, because a reader that moves is not a broken contract - fe3528aa moved
# tab_open into lib/dump.inc.sh and deleted the copy in bigfile_rows.sh, which was the point of that commit, and a single
# SCRIPT pin then reported the reader "gone" and took this lint red for a change it should have followed. A list of one
# file per reader is maintained by the same edit that moves the reader; a single pin is maintained by remembering.
SCRIPT = os.path.join('tools', 'qa', 'bigfile_rows.sh')
CORPUS = os.path.join('tools', 'qa', 'fixtures', 'dumps')

# (dump, reader, args, expected). The expected values are what the app's own dumps gave on
# 2026-12-13 with the readers at that commit: they are a record, not an aspiration.
EXPECT = [
    ('capped-big', 'status_line', [],
     'Plain text, no grammar for .txt  Ln 1, Col 1  read-only, first 1 of 14 MB  UTF-8  LF'),
    ('capped-big', 'status_fields', ['Plain text, no grammar for .txt  Ln 1, Col 1  read-only, first 1 of 14 MB  UTF-8  LF'],
     'readonly=yes\nloaded=1\nsize=14\nln=1\ncol=1\neol=LF\nbom=no\nmixed=no'),
    ('capped-big', 'tab_open', ['big-111737.txt'], 'yes'),
    ('capped-big', 'tab_modified', ['big-111737.txt'], 'no'),
    ('capped-big', 'editor_text', [], ''),
    ('persist-untitled', 'editor_text', [], 'persist-104936.txt'),
    ('persist-untitled', 'tab_modified', ['untitled.txt'], 'yes'),
    # A dump from a state where no document had focus carries no status line at all. This is
    # the answer the empty-line gate depends on, so it is pinned here.
    ('persist-untitled', 'status_line', [], ''),
    # Two dumps from run 49106352784, kept because each one caught a reader answering
    # plausibly and wrongly. In ctrl-key-tree-first the tree panel lists the file unmarked
    # BEFORE the tab lists it marked, so a first-match reader says "no" about a document the
    # app itself says is modified. scrolled-no-surfaces is a dump taken during the keyboard
    # transition: chrome and two tabs, no editor node, no status line - a state a reader must
    # not mistake for a document.
    ('ctrl-key-tree-first', 'tab_modified', ['ctrl-115958.txt'], 'yes'),
    ('ctrl-key-tree-first', 'editor_text', [], ''),
    ('ctrl-key-tree-first', 'status_line', [],
     'Plain text, no grammar for .txt  Ln 1, Col 2  UTF-8  LF'),
    ('scrolled-no-surfaces', 'status_line', [], ''),
]

READERS = ['status_line', 'status_fields', 'sfield', 'tab_open', 'tab_modified', 'editor_text']
# WHERE EACH READER LIVES. A name not listed here is looked for in SCRIPT, so the table stays one line per moved reader.
READER_FILE = {
    'tab_open': os.path.join('tools', 'qa', 'lib', 'dump.inc.sh'),
}


def _function(text, name):
    """The body of a shell function, from 'name() {' to the first line that is exactly '}'."""
    m = re.search(r'(?m)^' + re.escape(name) + r'\(\)\s*\{', text)
    if not m:
        return None
    lines = text[m.start():].split('\n')
    body = [lines[0]]
    for line in lines[1:]:
        body.append(line)
        if line == '}':
            break
    return '\n'.join(body)


def _runner(root, dump_dir, readers_src):
    """A bash file that defines the readers and answers one call per line of a request file."""
    return ('set -u\nOUT=%s\n%s\n'
            "while IFS=$'\\t' read -r fn dump arg; do\n"
            '  case "$fn" in\n'
            '    status_line) printf "%%s\\n" "$(status_line "$dump" | tr "\\n" "\\037")" ;;\n'
            '    editor_text) printf "%%s\\n" "$(editor_text "$dump" | tr "\\n" "\\037")" ;;\n'
            '    tab_open) if tab_open "$dump" "$arg"; then echo yes; else echo no; fi ;;\n'
            '    tab_modified) printf "%%s\\n" "$(tab_modified "$dump" "$arg" | tr "\\n" "\\037")" ;;\n'
            '    status_fields) printf "%%s\\n" "$(status_fields "$arg" | tr "\\n" "\\037")" ;;\n'
            '  esac\n'
            'done < "$1"\n') % (dump_dir, readers_src)


def lint(root='.', dump_dir=None):
    script = os.path.join(root, SCRIPT)
    corpus = dump_dir or os.path.join(root, CORPUS)
    if not os.path.exists(script):
        return ['%s: no such file, so no reader was checked' % SCRIPT]
    bad = []
    bodies = []
    for name in READERS:
        rel = READER_FILE.get(name, SCRIPT)
        path = os.path.join(root, rel)
        if not os.path.exists(path):
            bad.append('%s: the file the reader %r lives in is missing, so no reader was checked' % (rel, name))
            continue
        body = _function(open(path, encoding='utf-8', errors='replace').read(), name)
        if body is None:
            bad.append('%s: the reader %r is gone; a rename is a change to the contract the rows rely on' % (rel, name))
        else:
            bodies.append(body)
    if bad:
        return bad
    for dump, _r, _a, _e in EXPECT:
        p = os.path.join(corpus, dump + '.xml')
        if not os.path.exists(p):
            bad.append('%s: the corpus dump %s.xml is missing' % (CORPUS, dump))
    if bad:
        return bad
    tmp = tempfile.mkdtemp()
    try:
        req = os.path.join(tmp, 'requests.tsv')
        with open(req, 'w') as f:
            for dump, reader, args, _e in EXPECT:
                f.write('%s\t%s\t%s\n' % (reader, dump, args[0] if args else ''))
        run = os.path.join(tmp, 'run.sh')
        open(run, 'w').write(_runner(root, corpus, '\n'.join(bodies)))
        out = subprocess.run(['bash', run, req], capture_output=True, text=True)
        if out.returncode != 0:
            return ['the readers could not be run: %s' % (out.stderr.strip()[:400] or 'exit %d' % out.returncode)]
        got = [l.replace('\x1f', '\n') for l in out.stdout.split('\n')]
        for i, (dump, reader, args, want) in enumerate(EXPECT):
            have = (got[i] if i < len(got) else '<missing>').rstrip('\n')
            if have != want:
                bad.append('%s(%s%s): the reader answers %r, the corpus says %r'
                           % (reader, dump, ''.join(', ' + a for a in args), have, want))
    finally:
        shutil.rmtree(tmp)
    return bad


def self_test():
    """The corpus with one word changed must red. That is the whole point of pinning."""
    root = tempfile.mkdtemp()
    failed = 0
    try:
        os.makedirs(os.path.join(root, 'tools', 'qa', 'fixtures', 'dumps'))
        shutil.copy(SCRIPT, os.path.join(root, SCRIPT))
        for rel in sorted(set(READER_FILE.values())):
            os.makedirs(os.path.join(root, os.path.dirname(rel)), exist_ok=True)
            shutil.copy(rel, os.path.join(root, rel))
        for d in os.listdir(CORPUS):
            shutil.copy(os.path.join(CORPUS, d), os.path.join(root, CORPUS, d))
        clean = lint(root)
        print('%-46s %d defect(s) (expected 0)' % ('the corpus as recorded', len(clean)))
        if clean:
            failed += 1
        # One word of the status line changed, as a product edit would change it.
        p = os.path.join(root, CORPUS, 'capped-big.xml')
        s = open(p, encoding='utf-8', errors='replace').read()
        open(p, 'w', encoding='utf-8').write(s.replace('first 1 of 14 MB', 'first 1 of 14 MiB'))
        red = lint(root)
        ok = any('status_line' in d for d in red)
        print('%-46s %d defect(s) (expected at least one on status_line)' % ('one word of the status line changed', len(red)))
        if not ok:
            failed += 1
        # A reader renamed in the file it lives in is a contract change. tab_modified still lives in SCRIPT, so this case
        # keeps pointing there; a case for a moved reader would rename it in READER_FILE's entry.
        q = os.path.join(root, SCRIPT)
        t = open(q, encoding='utf-8', errors='replace').read()
        open(q, 'w', encoding='utf-8').write(t.replace('tab_modified()', 'tab_dirty()', 1))
        red2 = lint(root)
        ok2 = any('tab_modified' in d for d in red2)
        print('%-46s %d defect(s) (expected at least one on tab_modified)' % ('a reader renamed', len(red2)))
        if not ok2:
            failed += 1
    finally:
        shutil.rmtree(root)
    print('%d failed across the cases above' % failed)
    return 0 if failed == 0 else 2


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = '.'
    if '--root' in argv:
        root = argv[argv.index('--root') + 1]
    bad = lint(root)
    for d in bad:
        print(d)
    print('screen readers: %d defect(s) over %d pinned answers' % (len(bad), len(EXPECT)))
    return 0 if not bad else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
