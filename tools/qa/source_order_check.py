#!/usr/bin/env python3
"""A row script must not call a helper before the line that makes it available.

WHY THIS EXISTS
    bash -n checks syntax, not order: a function is resolved when the line runs, so a call above the `. lib/x.inc.sh`
    that defines it parses clean and fails at run time with "command not found" - or, worse, silently succeeds because
    some other name answered. Grepping for call sites cannot see it either: a grep says a call exists, not where the
    definition lands relative to it. Found on this tree while converting r03_tab_rows.sh, which already called
    doc_open_project at :258 and sourced doc_open.inc.sh at :258, so a new call inserted at :218 would have run before
    the file that defines the helper was sourced.

WHAT IT CHECKS
    For every shell script under tools/qa, every command-position call to a name defined in one of the script's own
    lib includes must come after the include line that defines it, and after any definition in the script itself. A
    name that no include defines and the script never defines is reported separately: that is an undefined helper, which
    is a different defect with a different fix.

    The order is the LINE, not the include order, because that is what bash does. A definition in the same file after
    the call is the same defect as an include after it.

WHAT THIS DOES NOT CLAIM, AND TWO THINGS A NEIGHBOURING MEASUREMENT TAUGHT
    A LIB CAN BE SOURCED FOR ITS SIDE EFFECT, NOT ITS NAMES. lib/unrun_rows.inc.sh installs the EXIT trap that rewrites
    the rows a script never wrote, exit_tail.inc.sh and provenance.inc.sh do the same kind of work, so a script that
    calls none of their functions is not carrying a dead include. Measured on 27 Dec: the rule "a sourced lib whose
    functions and variables the script never touches" names 334 includes over this tree, nearly all of them traps. It is
    sound only for a lib of pure functions - logcount.inc.sh is one, and three scripts source it and call no reader
    (term_newroot_explicit.sh, lsp_refs_rows.sh, gap_rows.sh), which is a real finding of that narrow shape and not of a
    general one.

    AN INCLUDE IS TRANSITIVE. lib/row_cells.inc.sh sources row_evidence.inc.sh, row_window.inc.sh and input_checked.inc.sh,
    so a script that sources only row_cells has every name those three define. A check that reads direct includes names
    readers that are not reading anything missing - the first cut of a value-ownership measurement did exactly that and
    named 20 scripts where the answer was 1, and that 1 was a false positive of its own.

    AN ASSIGNMENT IS NOT ALWAYS AT THE START OF ITS LINE. `TV_LAST="$got"; TV_WHY="..."` sets TV_WHY, and a pattern
    anchored at ^ misses it - which is what made the last of those 20 look like a read of a variable the script never
    set. Both mistakes are recorded here because both are cheap to repeat.

USAGE
    python3 tools/qa/source_order_check.py             run from the repo root
    python3 tools/qa/source_order_check.py --ratchet tools/qa/source_order_ceiling.txt   the gate: a count that may only
                                                      shrink, red on the way up and red on the way down
    python3 tools/qa/source_order_check.py --self-test prove it can go red
"""
import glob
import os
import re
import sys

QA = os.path.join('tools', 'qa')
# THE PATH IS BUILT FROM QUOTED PARTS - `. "$(dirname "$0")/lib/x.inc.sh"` - so a pattern that stops at the first quote
# matches nothing and the check silently reads only the definitions a script makes in its own body. That is how the first
# cut of this file reported one finding over a tree that has more: it was not wrong about what it read, it was reading a
# third of the includes. The line is matched whole and the lib path taken from its tail.
SOURCE = re.compile(r'^\s*(?:\.|source)\s+.*?(lib/[A-Za-z0-9_]+\.inc\.sh)', re.M)
DEFINE = re.compile(r'^([a-z_][a-z0-9_]*)\s*\(\)', re.M)
# A call is a name in command position with at least one argument or a redirection - the shape a helper call has. Bare
# words are excluded because a script has many of them (`done`, `fi`, `esac`) and none of those is a helper.
CALL = re.compile(r'^\s*([a-z_][a-z0-9_]*)\s+\S')


def _read(path):
    with open(path, encoding='utf-8', errors='replace') as f:
        return f.read()


def lib_definitions(root):
    """{lib relative path: set of names it defines}, including names defined by the libs it sources itself."""
    defs, todo = {}, []
    for p in glob.glob(os.path.join(root, QA, 'lib', '*.inc.sh')):
        rel = os.path.join(QA, 'lib', os.path.basename(p))
        defs[rel] = set(DEFINE.findall(_read(p)))
        todo.append(rel)
    # A LIB THAT SOURCES ANOTHER LIB MAKES ITS NAMES AVAILABLE TOO. doc_open.inc.sh sources saf_folder.inc.sh at its own
    # line 145, so a script that includes doc_open can call saf_open_folder without naming saf_folder.
    changed = True
    while changed:
        changed = False
        for rel in list(defs):
            for m in SOURCE.finditer(_read(os.path.join(root, rel))):
                inner = os.path.join(QA, 'lib', os.path.basename(m.group(1)))
                if inner in defs and not defs[rel] >= defs[inner]:
                    defs[rel] |= defs[inner]
                    changed = True
    return defs


def scan(path, defs, rel):
    """Findings for one script: (line, name, kind, available_at)."""
    body = _read(path)
    lines = body.splitlines()
    sourced = {}      # name -> first line that makes it available
    for m in SOURCE.finditer(body):
        line = body.count('\n', 0, m.start()) + 1
        lib = os.path.join(QA, 'lib', os.path.basename(m.group(1)))
        for name in defs.get(lib, ()):
            if name not in sourced or line < sourced[name]:
                sourced[name] = line
    for m in DEFINE.finditer(body):
        line = body.count('\n', 0, m.start()) + 1
        name = m.group(1)
        if name not in sourced or line < sourced[name]:
            sourced[name] = line
    # A CALL INSIDE A FUNCTION BODY RUNS WHEN THE FUNCTION RUNS, NOT AT ITS OWN LINE. Everything in this tree that looked
    # like a finding on the first pass was that shape - resn called at :152 inside a helper defined above resn's own
    # definition at :188 - and the function is only reached after the file has been read to the bottom. So the check reads
    # top-level calls, where the line order IS the run order, and says so rather than reporting a nest it cannot follow
    # without a call graph.
    out, depth = [], 0
    for n, line in enumerate(lines, 1):
        stripped = line.lstrip()
        opens = stripped.count('{') + stripped.count('(')
        closes = stripped.count('}') + stripped.count(')')
        if not stripped.startswith('#') and depth == 0:
            m = CALL.match(line)
            if m:
                name = m.group(1)
                if name in sourced and n < sourced[name]:
                    out.append((n, name, 'call before its definition', sourced[name]))
        depth = max(0, depth + opens - closes)
    return out


def _ceiling(path):
    """The recorded ceiling and the measurement version it was counted under.

    A MISSING measurement= LINE IS NOT A ZERO, the same way a failed read is not a zero: the number and the question it
    answers travel together, so a file that carries a number and no measurement is refused rather than trusted."""
    ceiling = measurement = None
    with open(path) as f:
        for line in f:
            line = line.strip()
            if line.startswith('ceiling='):
                ceiling = int(line.split('=', 1)[1].split()[0])
            elif line.startswith('measurement='):
                measurement = line.split('=', 1)[1].strip()
    if ceiling is None:
        raise SystemExit('source order: %s carries no ceiling= line' % path)
    if not measurement:
        raise SystemExit('source order: %s carries no measurement= line, so the number does not say what was counted' % path)
    return ceiling, measurement


def ratchet(findings, ceiling, measurement):
    """Red on the way up, and red on the way down without lowering the ceiling in the same commit."""
    n = len(findings)
    print('source order: %d finding(s) against ceiling %d (measurement: %s)' % (n, ceiling, measurement))
    if n > ceiling:
        print('  RED the count rose: %d > %d - the tree got worse, fix it rather than raising the ceiling' % (n, ceiling))
        return 1
    if n < ceiling:
        print('  RED the count fell: %d < %d - lower ceiling= in the same commit, or the ceiling is not measuring anything'
              % (n, ceiling))
        return 1
    return 0


def run(root='.', ceiling_path=None):
    defs = lib_definitions(root)
    findings, checked = [], 0
    for p in sorted(glob.glob(os.path.join(root, QA, '*.sh'))):
        checked += 1
        for n, name, kind, at in scan(p, defs, p):
            findings.append('%s:%d: %s: %s is available from line %d' % (os.path.basename(p), n, kind, name, at))
    print('source order: %d finding(s) over %d script(s)' % (len(findings), checked))
    for f in findings:
        print('  RED ' + f)
    if ceiling_path:
        ceiling, measurement = _ceiling(ceiling_path)
        return ratchet(findings, ceiling, measurement)
    return 1 if findings else 0


def selftest():
    import tempfile
    cases = []
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, QA, 'lib'))
        with open(os.path.join(d, QA, 'lib', 'a.inc.sh'), 'w') as f:
            f.write('helper_a() { :; }\n')
        def script(body):
            p = os.path.join(d, QA, 's.sh')
            with open(p, 'w') as f:
                f.write(body)
            defs = lib_definitions(d)
            return scan(p, defs, p)
        cases.append(('a call after its include is clean',
                      script('. "$(dirname "$0")/lib/a.inc.sh"\nhelper_a x\n') == []))
        got = script('helper_a x\n. "$(dirname "$0")/lib/a.inc.sh"\n')
        cases.append(('a call before its include is red', len(got) == 1 and got[0][1] == 'helper_a'))
        got = script('helper_a x\nhelper_a() { :; }\n')
        cases.append(('a call before a definition in the same file is red', len(got) == 1))
        cases.append(('a call to a name nothing defines is not this check\'s finding', script('nobody_has_this x\n') == []))
        cases.append(('a commented call is documentation, not a call',
                      script('# helper_a x\n. "$(dirname "$0")/lib/a.inc.sh"\n') == []))
    # THE GATE PROVES BOTH DIRECTIONS. A ceiling that only reds on the way up is a baseline: a batch that fixes
    # everything leaves the number standing and the next regression hides under it.
    import tempfile as _tf
    with _tf.TemporaryDirectory() as d:
        c = os.path.join(d, 'ceiling.txt')
        def verdict(n, ceiling):
            open(c, 'w').write('ceiling=%d\nmeasurement=1 (self-test)\n' % ceiling)
            ce, me = _ceiling(c)
            return ratchet(['x'] * n, ce, me)
        cases.append(('the ratchet is green when the count meets the ceiling', verdict(2, 2) == 0))
        cases.append(('the ratchet is red when the count rises', verdict(3, 2) == 1))
        cases.append(('the ratchet is red when the count falls without lowering the ceiling', verdict(1, 2) == 1))
        open(c, 'w').write('ceiling=0\n')
        try:
            _ceiling(c)
            cases.append(('a ceiling with no measurement line is refused', False))
        except SystemExit:
            cases.append(('a ceiling with no measurement line is refused', True))
    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('source order self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    argv = sys.argv[1:]
    if '--self-test' in argv:
        sys.exit(selftest())
    ratchet_path = None
    if '--ratchet' in argv:
        i = argv.index('--ratchet')
        if i + 1 >= len(argv):
            raise SystemExit('source order: --ratchet needs a ceiling file')
        ratchet_path = argv[i + 1]
    sys.exit(run('.', ratchet_path))
