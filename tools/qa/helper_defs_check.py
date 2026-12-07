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
# A source line, whatever the target looks like: `. "$INC"` and `source $H` end in no *.sh, and a regex that
# demands one cannot see them.
SRCANY = re.compile(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*=[^\s;]*\s+)?(?:source|\.)\s+(.+)$', re.M)
ASSN = re.compile(r'^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(\S+)', re.M)
# The first character is not a slash: the path in `$(dirname "$0")/pred.sh` starts after the
# closing paren, and a class that accepts a leading slash captures `/pred.sh` and joins it to nothing.
SH = re.compile(r'([A-Za-z0-9_.][A-Za-z0-9_./-]*\.sh)')


def refs_of(text):
    """Relative paths a script sources, resolving a target that is held in a variable.

    verdict_selftest.sh:38 sets INC=tools/qa/proof.inc.sh and :66 sources it with `. "$INC"`. A pattern that
    only accepts a literal *.sh on the source line reads that as an include nothing sources, which is a
    defect report about a file that is sourced on every run. The variable is resolved from an assignment in
    the same file, which is where a QA script puts it.
    """
    vars = dict(ASSN.findall(text))
    out = []
    for target in SRCANY.findall(text):
        m = SH.search(target)
        if m:
            out.append(m.group(1))
            continue
        for v in re.findall(r'\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?', target):
            mv = SH.search(vars.get(v, ''))
            if mv:
                out.append(mv.group(1))
                break
    return out


def defs_of(path, seen=None):
    """Function names a script defines, plus those of every file it sources."""
    seen = seen if seen is not None else set()
    path = os.path.abspath(path)
    if path in seen or not os.path.isfile(path):
        return set()
    seen.add(path)
    text = open(path, errors='ignore').read()
    out = set(DEF.findall(text))
    for ref in refs_of(text):
        # The target is written relative to the script (`. "$(dirname "$0")/pred.sh"`) or to the repo root
        # (verdict_selftest.sh sets INC=tools/qa/proof.inc.sh and sources it from the root). Try both.
        cand = os.path.join(os.path.dirname(path), ref)
        out |= defs_of(cand if os.path.isfile(cand) else ref, seen)
    return out


INC = re.compile(r'\.inc\.sh$')


def files_of(scripts):
    """Every script under the directory, subdirectories included.

    Recursive on purpose: tools/qa/maestro/run_maestro.sh and tools/qa/lib/welcome.sh are row scripts too, and a
    glob that stops at the top level judges them not at all - a helper they never define is a row that is never
    written, with nothing in the tree to say so. The count is printed by main() so a narrowing glob shows up as a
    smaller number rather than as a quiet pass.
    """
    return sorted(glob.glob(os.path.join(scripts, '**', '*.sh'), recursive=True))


def scan(scripts):
    """[(script, kind, detail)] for every defect this check can see.

    kind is 'undefined' (detail is the sorted list of helpers called and never defined) or 'dead-include'
    (detail is empty: the file is a *.inc.sh fragment that no script sources, so nothing runs it).

    A *.inc.sh file is a fragment, not a runnable script: it is judged through the scripts that source it, and
    scanning it on its own would report every helper it legitimately borrows as missing. An include that no
    script sources is the opposite defect - code nothing runs - and it is a different sentence, not the same
    one with a placeholder in the name's place.
    """
    bad = []
    all_files = files_of(scripts)
    sourced = set()
    for f in all_files:
        for ref in refs_of(open(f, errors='ignore').read()):
            sourced.add(os.path.normpath(os.path.join(os.path.dirname(f), ref)))
            sourced.add(os.path.normpath(ref))
    for f in all_files:
        if INC.search(f):
            if os.path.normpath(f) not in sourced:
                bad.append((f, 'dead-include', []))
            continue
        have = defs_of(f)
        missing = sorted({c for c in CALL.findall(open(f, errors='ignore').read()) if c not in have})
        if missing:
            bad.append((f, 'undefined', missing))
    return bad


def describe(path, kind, detail):
    """The sentence a reader gets. A dead include says so; it does not borrow the helper sentence."""
    if kind == 'dead-include':
        return ('%s is an include that no script sources, so nothing runs it; source it from the script that '
                'needs it, or delete it' % path)
    return '%s calls %s with no definition in the file or in anything it sources' % (path, ', '.join(detail))


def self_test():
    cases = []
    d = tempfile.mkdtemp(prefix='helper-defs-')

    def fixture(name, files):
        p = os.path.join(d, name)
        os.makedirs(p, exist_ok=True)
        for fn, body in files.items():
            os.makedirs(os.path.dirname(os.path.join(p, fn)) or p, exist_ok=True)
            open(os.path.join(p, fn), 'w').write(body)
        return p

    def brief(files):
        return [(os.path.relpath(f, files), k) for f, k, _ in scan(files)]

    # 1. defined and called: clean
    f = fixture('clean', {'rows.sh': 'res() { :; }\nres A "d" 1 "e"\n'})
    cases.append(('defined helper passes', [], brief(f)))

    # 2. called, never defined: the ux2_rows.sh shape, a row that would never be written
    f = fixture('missing', {'rows.sh': 'resm() { :; }\nresm A "d" 1 "e"\nresn B "d" 1 "e"\n'})
    cases.append(('undefined helper is named', [('rows.sh', 'undefined')], brief(f)))

    # 3. defined in a plain-sourced file: clean
    f = fixture('sourced', {'rows.sh': '. "$(dirname "$0")/pred.sh"\nresn B "d" 1 "e"\n',
                            'pred.sh': 'resn() { :; }\n'})
    cases.append(('helper from a sourced file passes', [], brief(f)))

    # 4. the env-prefixed source form r12_kotlin_rows.sh uses: clean
    f = fixture('sourced-env', {'rows.sh': 'X=1 source "$(dirname "$0")/helpers.sh" "$A" "$B"\nres A "d" 1 "e"\n',
                                'helpers.sh': 'res() { :; }\n'})
    cases.append(('helper from an env-prefixed source passes', [], brief(f)))

    # 5. a commented-out call is not a call
    f = fixture('commented', {'rows.sh': 'res() { :; }\n# resn B "d" 1 "e"\nres A "d" 1 "e"\n'})
    cases.append(('a commented call does not count', [], brief(f)))

    # 6. a source target held in a variable: the definition behind it still counts. Without resolution the
    #    helper reads as undefined and a script that is correct is reported red.
    f = fixture('var-sourced', {'rows.sh': 'H=pred.sh\n. "$H"\nresn B "d" 1 "e"\n',
                                'pred.sh': 'resn() { :; }\n'})
    cases.append(('a source target held in a variable is followed', [], brief(f)))

    # 7. an include sourced through a variable is sourced: the verdict_selftest.sh:38/:66 shape.
    f = fixture('var-include', {'verdict_selftest.sh': 'INC=proof.inc.sh\n. "$INC"\nproof_ok marker M\n',
                                'proof.inc.sh': 'proof_ok() { :; }\n'})
    cases.append(('an include sourced through a variable is not a dead include', [], brief(f)))

    # 8. an include no script sources says so, in its own sentence. Before this case existed the reader got
    #    "proof.inc.sh calls <include sourced by no script> with no definition in the file", which is a
    #    placeholder where a name belongs, and dev B read it as noise.
    f = fixture('dead-include', {'orphan.inc.sh': 'proof_ok() { :; }\n'})
    got = scan(f)
    msg = describe(got[0][0], got[0][1], got[0][2]) if got else ''
    cases.append(('a dead include is reported as a dead include',
                  ([('orphan.inc.sh', 'dead-include')], True, False),
                  ([(os.path.basename(x), k) for x, k, _ in got],
                   'no script sources' in msg,
                   'calls ' in msg)))

    # 9. a row script one directory down is scanned. maestro/run_maestro.sh and lib/welcome.sh live there, and a
    #    top-level glob does not judge them at all: a helper it never defines would be a row that is never
    #    written, with nothing in the tree to say so.
    f = fixture('subdir', {'maestro/rows.sh': 'resn B "d" 1 "e"\n'})
    cases.append(('an undefined helper in a subdirectory script is named',
                  [('maestro/rows.sh', 'undefined')], brief(f)))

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
    for f, kind, detail in bad:
        print(describe(f, kind, detail))
    print('scanned %d scripts under %s; %d defect(s)' % (len(files_of(a.scripts)), a.scripts, len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
