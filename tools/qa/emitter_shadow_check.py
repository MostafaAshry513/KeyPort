#!/usr/bin/env python3
"""A script that sources a gated emitter and then defines its own has replaced the gate, silently.

WHY THIS EXISTS
  lib/row_cells.inc.sh's res/resm and lib/rows.inc.sh's resn are the emitters that check a row's evidence. Sixty-six
  scripts carry their own, and twenty-five of them SOURCE a gated lib first - so they look gated to anyone auditing the
  suite, and the local definition, which is later, wins. That is the crashed() defect one layer out: a copy in a script
  does not merely drift, it shadows, and nothing in the tree said a word. For the reader there was a baseline enumerating
  every copy; for the emitter there was no check at all, which is why the copies accumulated in silence.

WHAT IT COUNTS, and the distinction is the one the batch runs on
  A COPY is an UNCONDITIONAL TOP-LEVEL definition of res, resn or resm - the line starts at column 0. It shadows whatever
  the script sourced.
  A REDIRECT is a CONDITIONAL override, indented inside an `if`, that routes rows to the shared emitter - fold_rows.sh:221
  is the only one: `if [ "$FIXOK" != 1 ]; then res() { resn "$1" "$2" "$FIXWHY"; }; fi`. It is live in both branches and
  deleting it would turn "nothing was measured" back into a verdict about a screen that was never on screen. Never a
  finding.
  A FIXTURE EMITTER is a definition inside a quoted heredoc body in a named self-test - host_gate_selftest.sh,
  table_selftest.sh, row_window_selftest.sh. A list rather than a heuristic: a heuristic that guesses which heredoc is open
  flags the wrong files when one file carries several.

THE LIST ONLY SHRINKS. A shadowed pair that is not on the baseline reds; a baselined pair that is gone reds too, so the
list cannot outlive the work.

USAGE
  python3 tools/qa/emitter_shadow_check.py [--scripts tools/qa] [--baseline PATH] [--list] [--self-test]
"""
import glob
import os
import re
import shutil
import sys
import tempfile

EMITTERS = ('res', 'resn', 'resm')
GATED = ('lib/row_cells.inc.sh', 'lib/rows.inc.sh')
FIXTURES = ('host_gate_selftest.sh', 'table_selftest.sh', 'row_window_selftest.sh')
DEFAULT_BASELINE = 'emitter_shadow_baseline.txt'
TOP_LEVEL = re.compile(r'^(res|resn|resm)\(\)\s*\{')


def heredoc_lines(lines):
    inside, tag, out = False, None, set()
    for n, line in enumerate(lines, 1):
        if inside:
            if line.strip() == tag:
                inside, tag = False, None
            else:
                out.add(n)
            continue
        m = re.search(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?", line)
        if m:
            inside, tag = True, m.group(1)
    return out


def scan(qa):
    """{(file, emitter): line} for every copy in a script that sources a gated emitter."""
    found = {}
    for path in sorted(glob.glob(os.path.join(qa, '**', '*.sh'), recursive=True)):
        rel = os.path.relpath(path, qa)
        if rel.startswith('lib' + os.sep) or os.path.basename(rel) in FIXTURES:
            continue
        text = open(path, errors='replace').read()
        lines = text.split('\n')
        if not any(g in text for g in GATED):
            continue
        body = heredoc_lines(lines)
        for n, line in enumerate(lines, 1):
            m = TOP_LEVEL.match(line)
            if m and n not in body:
                found[(rel, m.group(1))] = n
    return found


def load_baseline(path):
    out = {}
    if not os.path.isfile(path):
        return out
    for line in open(path, errors='replace'):
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) < 2:
            raise SystemExit('%s: an entry is "<file> <emitter> [what moves it]"' % path)
        out[(parts[0], parts[1])] = ' '.join(parts[2:])
    return out


def run(qa, baseline_path, list_only=False):
    found = scan(qa)
    base = load_baseline(baseline_path)
    new = sorted(k for k in found if k not in base)
    stale = sorted(k for k in base if k not in found)
    if list_only:
        for (f, e), n in sorted(found.items()):
            print('%-34s %-5s :%d%s' % (f, e, n, '' if (f, e) in base else '   NEW'))
        print('%d shadowed pair(s) in %d file(s), %d baselined' % (len(found), len({f for f, _ in found}), len(base)))
        return 0
    for f, e in new:
        print('::error file=tools/qa/%s,line=%d::defines its own %s() after sourcing a gated emitter, so the local '
              'definition wins and the evidence gate never runs in this script' % (f, found[(f, e)], e))
    for f, e in stale:
        print('::error file=tools/qa/%s::is on the shadow baseline for %s() and no longer shadows it - take the line out, '
              'the list only shrinks' % (f, e))
    if new or stale:
        print('emitter shadow: %d pair(s) in %d file(s), %d new, %d baseline entr(ies) that no longer match'
              % (len(found), len({f for f, _ in found}), len(new), len(stale)))
        return 1
    print('emitter shadow: %d pair(s) in %d file(s), every one a named entry in the baseline; no new one'
          % (len(found), len({f for f, _ in found})))
    return 0


def self_test():
    root = tempfile.mkdtemp()
    cases = []

    def build(files, baseline=''):
        shutil.rmtree(root, ignore_errors=True)
        qa = os.path.join(root, 'tools', 'qa')
        os.makedirs(os.path.join(qa, 'lib'))
        for name, body in files.items():
            with open(os.path.join(qa, name), 'w') as f:
                f.write(body)
        b = os.path.join(qa, DEFAULT_BASELINE)
        with open(b, 'w') as f:
            f.write(baseline)
        return b, qa

    gated = '. "$(dirname "$0")/lib/row_cells.inc.sh"\n'
    shadow = gated + 'res() { echo hi; }\n'
    redirect = gated + 'if [ "$FIXOK" != 1 ]; then\n  res() { resn "$1"; }\nfi\n'
    plain = 'res() { echo hi; }\n'

    b, q = build({'a_rows.sh': shadow})
    cases.append((run(q, b) == 1, 'a shadowed copy reds'))
    b, q = build({'a_rows.sh': shadow}, 'a_rows.sh res  # rides the batch\n')
    cases.append((run(q, b) == 0, 'the same copy, baselined, is clean'))
    b, q = build({'a_rows.sh': redirect})
    cases.append((run(q, b) == 0, 'a conditional redirect is not a finding'))
    b, q = build({'a_rows.sh': plain})
    cases.append((run(q, b) == 0, 'a copy in a script that sources no gated lib is not this check\'s finding'))
    b, q = build({'a_rows.sh': gated}, 'a_rows.sh res  # gone now\n')
    cases.append((run(q, b) == 1, 'a baselined pair that no longer exists reds, so the list only shrinks'))
    b, q = build({'row_window_selftest.sh': shadow})
    cases.append((run(q, b) == 0, 'a named fixture self-test is exempt'))
    shutil.rmtree(root, ignore_errors=True)
    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('emitter shadow self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = 'tools/qa'
    if '--scripts' in argv:
        root = argv[argv.index('--scripts') + 1]
    baseline = os.path.join(root, DEFAULT_BASELINE)
    if '--baseline' in argv:
        baseline = argv[argv.index('--baseline') + 1]
    return run(root, baseline, '--list' in argv)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
