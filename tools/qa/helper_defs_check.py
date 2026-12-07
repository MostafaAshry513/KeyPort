#!/usr/bin/env python3
"""Every row helper a QA script calls must be defined in that script or in a file it sources.

A helper that is called but never defined does not produce a FAIL: the shell prints
"command not found", the row is never written, and the run looks shorter instead of
wrong. Nothing else in the tree can see a row that was never written, which is why this
is a static check over the scripts rather than a row of its own.

Usage: helper_defs_check.py [--scripts tools/qa] [--self-test]
"""
import argparse
import glob
import os
import re
import sys
import tempfile

DEF = re.compile(r'^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)', re.M)
CALL = re.compile(r'^\s*(res|resm|resn|resl|resp|[a-z][a-z0-9_]*_ok)\s+\S', re.M)
# `. file.sh` and `source file.sh`, with or without a VAR=1 prefix and with or without
# quotes, which is how r12_kotlin_rows.sh pulls helpers in: R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh".
SRC = re.compile(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*=[^\s;]*\s+)?(?:source|\.)\s+(.+?\.sh)', re.M)


def defs_of(path, seen=None):
    """Function names a script defines, plus those of every file it sources."""
    seen = seen if seen is not None else set()
    path = os.path.abspath(path)
    if path in seen or not os.path.isfile(path):
        return set()
    seen.add(path)
    text = open(path, errors='ignore').read()
    out = set(DEF.findall(text))
    for ref in SRC.findall(text):
        # The reference can be "$(dirname "$0")/pred.sh": take the last .sh token in it, not the
        # whole string, or a nested pair of quotes hides the file from this check.
        m = re.search(r'([A-Za-z0-9_.-]+\.sh)', ref)
        if m:
            out |= defs_of(os.path.join(os.path.dirname(path), m.group(1)), seen)
    return out


INC = re.compile(r'\.inc\.sh$')


def scan(scripts):
    """[(script, [undefined helpers])] for every script that calls a helper it never defines.

    A *.inc.sh file is a fragment, not a runnable script: it is judged through the scripts that source it, and
    scanning it on its own would report every helper it legitimately borrows as missing. An include that no
    script sources is the opposite defect - code nothing runs - so it is reported by name instead.
    """
    bad = []
    all_files = sorted(glob.glob(os.path.join(scripts, '*.sh')))
    sourced = set()
    for f in all_files:
        for ref in SRC.findall(open(f, errors='ignore').read()):
            m = re.search(r'([A-Za-z0-9_.-]+\.sh)', ref)
            if m:
                sourced.add(os.path.join(os.path.dirname(f), m.group(1)))
    for f in all_files:
        if INC.search(f):
            if f not in sourced:
                bad.append((f, ['<include sourced by no script>']))
            continue
        have = defs_of(f)
        missing = sorted({c for c in CALL.findall(open(f, errors='ignore').read()) if c not in have})
        if missing:
            bad.append((f, missing))
    return bad


def self_test():
    cases = []
    d = tempfile.mkdtemp(prefix='helper-defs-')

    def fixture(name, files):
        p = os.path.join(d, name)
        os.makedirs(p, exist_ok=True)
        for fn, body in files.items():
            open(os.path.join(p, fn), 'w').write(body)
        return p

    # 1. defined and called: clean
    f = fixture('clean', {'rows.sh': 'res() { :; }\nres A "d" 1 "e"\n'})
    cases.append(('defined helper passes', [], scan(f)))

    # 2. called, never defined: the ux2_rows.sh shape, a row that would never be written
    f = fixture('missing', {'rows.sh': 'resm() { :; }\nresm A "d" 1 "e"\nresn B "d" 1 "e"\n'})
    cases.append(('undefined helper is named', [('rows.sh', ['resn'])],
                  [(os.path.basename(x), m) for x, m in scan(f)]))

    # 3. defined in a plain-sourced file: clean
    f = fixture('sourced', {'rows.sh': '. "$(dirname "$0")/pred.sh"\nresn B "d" 1 "e"\n',
                            'pred.sh': 'resn() { :; }\n'})
    cases.append(('helper from a sourced file passes', [], scan(f)))

    # 4. the env-prefixed source form r12_kotlin_rows.sh uses: clean
    f = fixture('sourced-env', {'rows.sh': 'X=1 source "$(dirname "$0")/helpers.sh" "$A" "$B"\nres A "d" 1 "e"\n',
                                'helpers.sh': 'res() { :; }\n'})
    cases.append(('helper from an env-prefixed source passes', [], scan(f)))

    # 5. a commented-out call is not a call
    f = fixture('commented', {'rows.sh': 'res() { :; }\n# resn B "d" 1 "e"\nres A "d" 1 "e"\n'})
    cases.append(('a commented call does not count', [], scan(f)))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('helper_defs_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    bad = scan(a.scripts)
    for f, missing in bad:
        print('%s calls %s with no definition in the file or in anything it sources'
              % (f, ', '.join(missing)))
    print('scripts that call an undefined row helper: %d' % len(bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
