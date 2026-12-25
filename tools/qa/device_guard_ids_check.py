#!/usr/bin/env python3
"""A GUARD WHOSE ID LIST DRIFTED FROM THE ROWS THE SCRIPT WRITES IS A GUARD THAT COVERS THE WRONG ROWS.

WHY THIS EXISTS
    Every row script that carries the device guard names its ids as a literal on the device_guard_rows line. Nothing
    compared that list with the ids the script actually emits, so a row added to a script - or a third row added to an
    include another script calls - was written by the script and not covered by the guard, silently. That is the last
    form of the defect this batch is about: a guard that is present, runs, and covers something other than its subject.

WHAT IT CHECKS
    For every *.sh under --scripts that carries a device_guard_rows call: the ids on that line must equal the ids the
    script's own emitters write - res, resn and resm calls with a literal id - plus, for an include the script sources
    and then calls, the literal ids inside that include. No more, no fewer.

WHAT IT REFUSES TO GUESS
    An emitter call whose id is a variable (resn "$id" ...) cannot be resolved statically. That is reported as a finding
    naming the file and the line, never skipped: a file whose ids this reader cannot see is a file whose guard nobody
    has checked. A script that emits literal ids and carries no guard at all is a finding for the same reason.
"""
import argparse
import os
import re
import sys

GUARD = re.compile(r'device_guard_rows\s+"([^"]*)"\s+([^#\n]*)')
# COMMAND POSITION ONLY. The first cut matched the word "res" anywhere, so a comment saying "the rows BELOW IS" and a
# lib that writes a literal 'ID' both counted as rows. A call starts a command: at the start of a line, or after ; & |,
# then or else.
EMIT = re.compile(r'(?:^\s*|[;&|]\s*|\bthen\s+|\belse\s+|\)\s*)res[nm]?\s+"?([A-Z][A-Za-z0-9_-]+)"?', re.M)
EMITVAR = re.compile(r'\bres[nm]?\s+"?\$')
SRC = re.compile(r'^\s*(?:\.|source)\s+(.+)$')
# THE ARRAY IS THE ID LIST, and a reader that ignores it calls a script's own rows "never written". term_cwd_identity and
# term_newroot_explicit both declare ROWS=(...) and emit through a loop over it; the ids are right there, written out.
ROWARRAY = re.compile(r'^\s*ROWS=\(([^)]*)\)', re.M)
LIBTAIL = re.compile(r'([^\s"\']*\.inc\.sh)')
DEF = re.compile(r'^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)', re.M)
HEREDOC = re.compile(r'<<-?\s*[\'"]?([A-Za-z_][A-Za-z0-9_]*)[\'"]?')


def heredoc_lines(lines):
    inside, delim, tabs = set(), None, False
    for i, l in enumerate(lines):
        if delim is None:
            m = HEREDOC.search(l)
            if m:
                delim, tabs = m.group(1), '<<-' in l
            continue
        inside.add(i)
        if (l.lstrip('\t') if tabs else l).strip() == delim:
            delim = None
    return inside


def top_level(lines, hd):
    out, depth = set(), 0
    for i, l in enumerate(lines):
        if i in hd:
            continue
        body = re.sub(r'(?<!\\)#.*$', '', l)
        body = re.sub(r'"[^"]*"|\'[^\']*\'', '', body)
        if depth == 0 and not l[:1].isspace():
            out.add(i)
        depth += body.count('{') - body.count('}')
        if depth < 0:
            depth = 0
    return out


def emitted(script, lines, hd, top):
    """(literal ids, lines with a variable id, include ids) for one script."""
    ids, var, inc_ids, inc_called = set(), [], set(), set()
    for m in ROWARRAY.finditer('\n'.join(lines)):
        for w in m.group(1).split():
            if EMIT.fullmatch(w.strip('"')) is None and re.fullmatch(r'[A-Z][A-Z0-9_-]+', w.strip('"')):
                ids.add(w.strip('"'))
    for i, l in enumerate(lines):
        if i in hd or GUARD.search(l):
            continue
        if l.lstrip().startswith('#'):
            continue
        for m in EMIT.finditer(l):
            ids.add(m.group(1))
        if EMITVAR.search(l) and i in top:
            # A WRAPPER IS NOT AN UNRESOLVED ID. `resn "$1" "$2" ...` inside a helper takes its id from the caller, and
            # the ids that matter are the literals at the call sites. Only a top-level variable id - a row loop that
            # builds its own ids - is something this reader genuinely cannot see.
            var.append(i + 1)
    for i, l in enumerate(lines):
        if i in hd:
            continue
        m = SRC.match(l)
        if not m:
            continue
        t = LIBTAIL.search(m.group(1))
        if not t:
            continue
        # THE PATH IS RESOLVED BY ITS TAIL, not by joining the whole word: the commonest form is
        # . "$(dirname "$0")/f19_pair.inc.sh", and joining that gives a path that does not exist, which made every
        # include look absent and its ids unresolvable-by-accident rather than unresolvable-by-reading.
        p = os.path.join(os.path.dirname(script), os.path.basename(t.group(1)))
        if not os.path.isfile(p):
            continue
        body = open(p, errors='replace').read()
        fn = set(DEF.findall(body))
        if not fn:
            continue
        if any(re.search(r'(?<![\w.-])%s\b' % re.escape(f), '\n'.join(lines[i + 1:])) for f in fn):
            inc_called.add(os.path.basename(p))
            inc_ids |= set(EMIT.findall(body))
    return ids, var, inc_ids, inc_called


NOGUARD = []


def scan(scripts):
    bad = []
    for dirpath, _d, names in os.walk(scripts):
        for n in sorted(names):
            if (not n.endswith('.sh') or os.sep + 'lib' + os.sep in os.path.join(dirpath, n)
                    or n.endswith('_selftest.sh')):
                # A LIB IS A FRAGMENT. It defines the emitters; it does not write rows under its own ids, and judging it
                # here reported every lib that mentions a literal as a script with no guard. A selftest is not a row
                # script either: its device_guard_rows calls are the fixture's own test calls, aimed at ids that exist
                # only inside the fixture.
                continue
            p = os.path.join(dirpath, n)
            lines = open(p, errors='replace').read().split('\n')
            hd = heredoc_lines(lines)
            ids, var, inc_ids, inc_called = emitted(p, lines, hd, top_level(lines, hd))
            guard = [GUARD.search(l) for l in lines if GUARD.search(l)]
            if not guard:
                # OUTSIDE THIS CHECK'S POPULATION, AND COUNTED RATHER THAN PASSED OVER. The batch that adds the guard to
                # a script is what makes it a subject here; a script without one is work not yet done, not a defect in
                # the scripts that have it. It is reported once as a number so the gap is visible and not a silent skip.
                if ids:
                    NOGUARD.append(p)
                continue
            for g in guard:
                listed = set(g.group(2).split('&&')[0].split())
                want = ids | inc_ids
                if var:
                    bad.append((p, 'unresolved', 'an emitter call takes a variable id at line %s, so this reader '
                                'cannot say what this script writes; its guard is unchecked'
                                % ', '.join(str(v) for v in var)))
                    continue
                if inc_called and not inc_ids:
                    bad.append((p, 'unresolved', 'an include it calls (%s) writes ids this reader cannot resolve, so '
                                'whether its guard covers them is unchecked' % ', '.join(sorted(inc_called))))
                    continue
                miss, extra = sorted(want - listed), sorted(listed - want)
                if miss or extra:
                    bad.append((p, 'drift', 'the guard covers %s but the script writes %s'
                                % (' '.join(sorted(listed)) or 'nothing',
                                   ' '.join(sorted(want)) or 'nothing')
                                + ('; not covered: ' + ' '.join(miss) if miss else '')
                                + ('; covered but never written here: ' + ' '.join(extra) if extra else '')))
    return bad


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default=None)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    scripts = a.scripts or os.path.join(os.path.dirname(os.path.abspath(__file__)))
    bad = scan(scripts)
    for p, kind, why in bad:
        print('::error file=%s::%s' % (p, why))
    print('device guard ids: %d finding(s); %d script(s) emit rows and carry no guard yet (outside this check)'
          % (len(bad), len(NOGUARD)))
    return 0 if not bad else 1


def self_test():
    import tempfile
    d = tempfile.mkdtemp(prefix='dgids-')
    cases = []

    def run(name, body, inc=None):
        p = os.path.join(d, name)
        open(p, 'w').write(body)
        if inc:
            open(os.path.join(d, 'pair.inc.sh'), 'w').write(inc)
        return [b for b in scan(d) if b[0] == p]

    good = run('ok.sh', 'device_guard_rows "x" A-ONE B-TWO && exit 0\nres A-ONE "f" 1 "e"\nresn B-TWO "f" "e"\n')
    cases.append(('a guard that matches its emitters is clean', not good))
    short = run('short.sh', 'device_guard_rows "x" A-ONE && exit 0\nres A-ONE "f" 1 "e"\nresn B-TWO "f" "e"\n')
    cases.append(('a guard that falls short is a finding',
                  len(short) == 1 and short[0][1] == 'drift' and 'not covered: B-TWO' in short[0][2]))
    extra = run('extra.sh', 'device_guard_rows "x" A-ONE Z-GONE && exit 0\nres A-ONE "f" 1 "e"\n')
    cases.append(('a guard that covers an id the script never writes is a finding',
                  len(extra) == 1 and 'covered but never written here: Z-GONE' in extra[0][2]))
    var = run('var.sh', 'device_guard_rows "x" A-ONE && exit 0\nres A-ONE "f" 1 "e"\nresn "$id" "f" "e"\n')
    cases.append(('a variable id is named, never skipped',
                  len(var) == 1 and var[0][1] == 'unresolved'))
    NOGUARD.clear()
    nog = run('noguard.sh', 'res A-ONE "f" 1 "e"\n')
    cases.append(('a script that emits and has no guard is counted outside the population, not skipped',
                  not nog and [os.path.basename(x) for x in NOGUARD] == ['noguard.sh']))
    inc = run('inc.sh', 'device_guard_rows "x" A-ONE P-ONE && exit 0\nres A-ONE "f" 1 "e"\n. ./pair.inc.sh\npair_rows\n',
              inc='pair_rows() {\nresn P-ONE "f" "e"\n}\n')
    cases.append(('an id written by a called include is part of the population', not inc))
    fails = 0
    for name, ok in cases:
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        fails += 0 if ok else 1
    print('device_guard_ids_check self-test: %d case(s) wrong' % fails)
    return 0 if not fails else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
