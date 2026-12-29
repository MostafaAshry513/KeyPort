#!/usr/bin/env python3
"""A READ THAT FAILED IS NOT A ZERO AND NOT AN EMPTY LIST.

`X=$(grep -c ... || true)` cannot report failure: the `|| true` makes a failed read look like the
value the read would have produced on an empty file. That is only a defect when the value then
reaches a verdict - a `res`/`resn` call, or a numeric comparison - with nothing in between testing
whether the read succeeded. Then the cell grades the product on a number it never measured, and the
run that should have abstained passes.

This finds exactly that shape: assignment from a command substitution with `|| true`, then a use of
the variable in a verdict, and no success test of that variable in between. A bare `|| true` is not a
finding: measured on b6d04346 the suite has 155 of those and a check that reds 155 times is a check
people learn to skip.

TWO RATCHETS, because a baseline that may only grow turns into a list of sites everyone has agreed to
ignore:
  - a finding whose key is not in the baseline is a defect (a new site of the shape);
  - a baseline line whose key is no longer a finding is stale ("the line is paid, so remove it").
The baseline may shrink and may never sit still.

KEYS ARE TEXT, NOT LINE NUMBERS. A key is <path>|<var>|<sha1 of the verdict line, stripped>, so an
edit above a site that shifts its line number does not invalidate the entry, and an edit that changes
what the site says does - which is the edit that should be re-read.
"""
import argparse
import hashlib
import os
import re
import sys

# A STATEMENT IS NOT A LINE. `local n; n=$(printf ... | grep -c . || true)` is a read on the same line as a
# declaration, and a rule anchored at the start of the line reported site 447 as clean. The patterns therefore find
# the assignment anywhere a statement can begin, at the start or after a semicolon.
ASSIGN = re.compile(r'(?:^|;\s*)([A-Za-z_][A-Za-z0-9_]*)=\$\((.*)$')
# A TRANSFER IS ANY ASSIGNMENT WHOSE VALUE NAMES THE VARIABLE, command substitution or plain string. `WHY="the app
# never opened lib.py: ${TABWHY}"` is a third hop, and it was the hop that hid sites 799 and 809: the value reached
# the row inside a message built by a plain assignment, not through `$( )`.
# TRANSFER STAYS ANCHORED. Widening it to `(?:^|;)` with .search() cost two sites instead of adding one: a transfer
# matched anywhere on a line picks up variables from unrelated statements and the walk follows the wrong one. The
# semicolon fix belongs on the assignment that STARTS the read (447), not on every line the value passes through.
# AND A USE ON THE SAME LINE AS ITS OWN ASSIGNMENT IS STILL INVISIBLE, which is the gap this file records rather than
# closes. `X=$(... || true); res ID "f" "${X:-0}" "s"` is one statement, and the walk looks for the use on the lines
# AFTER the assignment, so that shape reports clean - measured 2026-12-28 on a two-line fixture: the same site written
# across two lines is found (1 new), written on one line it is not (0). Recorded and not fixed: a widened rule needs a
# case that fails first, and dev C's 447 is not that case - its input is an in-memory variable, grep -c can only exit 0
# or 1, and the number reaches a message string rather than a verdict.
TRANSFER = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)=.*$')
VERDICT = re.compile(r'\b(res|resn|resn_sel|res_sel|res_ok|ck)\b')
FUNC = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)')
NUMCMP = re.compile(r'(-eq|-ne|-lt|-le|-gt|-ge)\b')
# A success test of the variable: the run asked whether the read worked before using its value.
# A SUCCESS TEST IS AN EMPTINESS TEST, NOT A COMPARISON. `[ "$N" -gt 3 ]` is a use of the value - the
# very verdict this check is about - and reading it as a guard made the numeric case invisible. What a run
# can actually ask is whether the read produced anything at all: -n, -z, or a case on the empty string.
TEST_OF = r'(-n|-z)'


def helper_bodies(lines):
    """name -> body, for every function defined in the file.

    A SPAN RUNS TO THE NEXT DEFINITION, NOT TO THE NEXT COLUMN-0 `}`. The brace rule lost tab_is and wait_new
    entirely - both are long, their bodies contain other definitions, and the first column-0 `}` did not arrive
    where this expected it - so the two helpers that decide every TABFO cell were invisible and the check reported
    zero sites in the one file it was written for. Over-capturing a body costs a false "this function writes a row";
    under-capturing costs the whole file.
    """
    out = {}
    starts = []
    for i, line in enumerate(lines):
        m = FUNC.match(line)
        if m:
            starts.append((i, m.group(1)))
    for k, (i, name) in enumerate(starts):
        end = starts[k + 1][0] if k + 1 < len(starts) else len(lines)
        out[name] = '\n'.join(lines[i:end])
    return out


def outside_single_quotes(line, var):
    """Does the token appear outside a single-quoted region? A comparison handed to `check` as a string argument
    is data being tested, not a read reaching a verdict, and a checker that reds its own harness gets dropped."""
    tok = re.compile(r'\$\{?' + re.escape(var) + r'\}?\b')
    parts = line.split("'")
    return any(tok.search(seg) for i, seg in enumerate(parts) if i % 2 == 0)


def uses(var, line, verdict_helpers=()):
    """(is a verdict use, is a success test of this variable) for one line."""
    tok = re.compile(r'\$\{?' + re.escape(var) + r'\}?\b')
    if not tok.search(line):
        return (False, False)
    # THE SAME QUESTION, ASKED NEGATIVELY. `[ ! -n "$N" ]` and `[ ! -z "$N" ]` ask whether the read produced anything;
    # `if ! printf %s "$N" | grep -q .` asks it of the value itself. All three are guards, and none was recognised - the
    # walk reported a row that abstains correctly as a row that grades a read it never made, which is the finding that
    # teaches people to ignore the checker.
    tested = bool(re.search(r'\[\s*' + TEST_OF + r'\s+"?\$\{?' + re.escape(var) + r'\}?"?\s*\]', line)) \
        or bool(re.search(r'\[\s*"?\$\{?' + re.escape(var) + r'\}?"?\s+' + TEST_OF + r'\s', line)) \
        or bool(re.search(r'\[\s*!\s*' + TEST_OF + r'\s+"?\$\{?' + re.escape(var) + r'\}?"?\s*\]', line)) \
        or bool(re.search(r'\[\s*"?\$\{?' + re.escape(var) + r'\}?"?\s*!\s*' + TEST_OF + r'\s', line)) \
        or bool(re.search(r'\b(if|elif|while)\s+![^;]*\$\{?' + re.escape(var) + r'\}?\b', line)) \
        or bool(re.search(r'case\s+"?\$\{?' + re.escape(var) + r'\}?"?', line))
    if not outside_single_quotes(line, var):
        return (False, tested)
    # THE HELPER SHAPE IS THE ONE THIS FILE'S OWN SITES HAVE: the value is not handed to res, it is handed to a
    # function defined here - tab_is, wait_new - and THAT decides. A definition that only looked for res and for
    # comparisons found 33 sites across the suite and not one of the fourteen it was written for.
    helper_call = any(re.search(r'\b' + re.escape(h) + r'\b', line) for h in verdict_helpers)
    verdict = bool(VERDICT.search(line)) or bool(NUMCMP.search(line)) or helper_call
    return (verdict, tested)


def findings_for(path, rel):
    """Every swallowed read in one file that reaches a verdict, following the value through the variables it is
    handed to on the way.

    TWO HOPS ARE THE NORMAL SHAPE HERE, NOT THE EXCEPTION. `TABFO=$(grep -c ... || true)` is not used by a row
    directly: it goes into `tab_is`, whose answer lands in `TABWHY`, and the row is written from `$TABWHY` forty
    lines later. A definition that followed one hop found 4 of this file's 14 sites and reported the other 10 as
    clean. So the walk carries a set of variables: the read's own, plus every variable a command substitution
    assigns from one already in the set.

    THE SWALLOW CAN ALSO BE IN THE CALLEE. `tabsig() { cat ... || true; }` carries the `|| true` inside the body
    while the call `$(tabsig)` carries none, so a rule that only looks at the assignment line cannot see it.
    """
    try:
        lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
    except OSError:
        return []
    bodies = helper_bodies(lines)
    verdict_helpers = [n for n, b in bodies.items()
                       if re.search(r'\bres(n|_sel)?\b|\bresn_sel\b|\bres_sel\b', b)]
    # A FUNCTION THAT SWALLOWS ITS OWN READ: its body ends a read in `|| true` and it never returns a failure status.
    swallow_fn = [n for n, b in bodies.items()
                  if '|| true' in b and not re.search(r'\breturn\s+[1-9]', b) and not re.search(r'\bexit\s+[1-9]', b)]
    out = []
    for i, line in enumerate(lines):
        m = ASSIGN.search(line)
        if not m:
            continue
        var = m.group(1)
        # THE SWALLOW HAS TO BE THE ASSIGNMENT'S OWN. On a line holding several statements, a `|| true` before the
        # assignment belongs to the statement before it: only the text from the assignment onward can swallow this read.
        after = line[m.start():]
        swallows = '|| true' in after and not re.search(r'\|\|\s*(exit|return)', after)
        if not swallows:
            rhs = line.split('=', 1)[1]
            swallows = any(re.search(r'\b' + re.escape(f) + r'\b', rhs) for f in swallow_fn)
        if not swallows:
            continue
        # THE FILE THE READ READS, for the guard that tests the source instead of the value.
        src_files = {os.path.basename(t.strip('"\'')) for t in
                     re.findall(r'[^\s"\'|;)]+\.(?:txt|xml|json|log|ts|py|md)', line)}
        seen = {var}
        for j in range(i + 1, len(lines)):
            lj = lines[j]
            # THE GUARD ON THE SOURCE IS TESTED BEFORE THE VALUE IS FOLLOWED, because a line that asks whether the file can
            # be read does not mention the variable the read put its answer in - `if [ ! -s "$OUT/winch.txt" ]` is about
            # the file, and the walk skipped it for having no live variable and then recorded the row three lines later.
            if any(f in lj for f in src_files) and re.search(r'\[\s*!?\s*(-s|-f|-r|-e)\s', lj):
                break
            live = [v for v in seen if re.search(r'\$\{?' + re.escape(v) + r'\}?\b', lj)]
            if not live:
                continue
            # ONLY A TEST OF THE READ'S OWN VARIABLE IS A GUARD. `[ -n "$TABWHY" ]` asks whether the helper produced
            # an answer, not whether the read worked, and counting it as a guard stopped the walk at the existing
            # abstention branch - the branch this whole item is about. That is why the two-hop fixture passed while
            # the six real sites stayed invisible.
            if uses(var, lj)[1]:
                break
            # A HELPER THAT COMPUTES IS NOT A HELPER THAT WRITES THE ROW. A call to a function whose body holds no res is a
            # value changing hands, not the verdict: termresize_ok() returns a code and the row is written three lines
            # later, after the row has asked whether the file those counts came from could be read at all. Stopping at the
            # hand-off listed four correct rows. The walk now continues past a computer, and the TRANSFER below carries the
            # value into the variable the call assigned - so the shape with no file test still ends at its res and reds.
            _writes_row = any(re.search(r'\b' + re.escape(h) + r'\b', lj) for h in verdict_helpers)
            if any(uses(v, lj, verdict_helpers)[0] for v in live) \
                    and (re.search(VERDICT, lj) or re.search(NUMCMP, lj) or _writes_row):
                # THE KEY CARRIES THE READ'S LINE, BECAUSE THAT IS THE SITE A PERSON FIXES. Keyed on the verdict
                # line, six reads that all reach the same row collapsed into one entry and the count lied low.
                key = '%s|%s|%d|%s' % (rel, var, i + 1, hashlib.sha1(lj.strip().encode()).hexdigest()[:12])
                out.append((key, i + 1, lj.strip()[:110]))
                break
            mt = TRANSFER.search(lj)
            if mt:
                seen.add(mt.group(1))      # the value changed hands; keep following it
    return out


def scan(scripts):
    out = []
    for d, dirs, files in os.walk(scripts):
        dirs.sort()
        for f in sorted(files):
            if f.endswith('.sh'):
                p = os.path.join(d, f)
                rel = os.path.relpath(p, os.path.dirname(scripts))
                out.extend(findings_for(p, rel))
    return out


def load_baseline(path):
    if not path or not os.path.exists(path):
        return set()
    return set(l.split()[0] for l in open(path, encoding='utf-8') if l.strip() and not l.startswith('#'))


def selftest():
    import tempfile
    ok = 0
    bad = 0

    def ck(what, want, got):
        nonlocal ok, bad
        if want == got:
            ok += 1
            print('  ok   %s (%s)' % (what, got))
        else:
            bad += 1
            print('  FAIL %s: wanted %s, got %s' % (what, want, got))

    d = tempfile.mkdtemp()
    with open(os.path.join(d, 'swallow.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nresn R1 "the app opened" "$N"\n')
    with open(os.path.join(d, 'guarded.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nif [ -z "$N" ]; then\n  resn R2 "no count" "the read failed"\nfi\nresn R2 "the app opened" "$N"\n')
    with open(os.path.join(d, 'noverdict.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\necho "$N"\n')
    with open(os.path.join(d, 'cmp.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nif [ "$N" -gt 3 ]; then echo yes; fi\n')
    got = scan(d)
    ck('a swallowed read that reaches resn is a finding', 1, len([g for g in got if 'swallow.sh' in g[0]]))
    ck('a read whose value is tested first is not', 0, len([g for g in got if 'guarded.sh' in g[0]]))
    ck('a read whose value is only printed is not', 0, len([g for g in got if 'noverdict.sh' in g[0]]))
    ck('a read whose value reaches a numeric comparison is', 1, len([g for g in got if 'cmp.sh' in g[0]]))
    # A `|| true` BEFORE THE ASSIGNMENT BELONGS TO AN EARLIER COMMAND. `fresh; dismiss_welcome 04w || true; B=$(sha)` is
    # two statements: the swallow is dismiss_welcome's and B's read never failed into it. Read line-wide, the swallow was
    # attributed to the assignment and caret_rows.sh:513 was reported for a `|| true` eight characters to its left.
    with open(os.path.join(d, 'earlier.sh'), 'w') as fh:
        fh.write('true || true; B=$(sha); res R3 "the app opened" "$B"\n')
    got2 = scan(d)
    ck('a swallow earlier on the line is not this read\'s', 0, len([g for g in got2 if 'earlier.sh' in g[0]]))
    with open(os.path.join(d, 'helper.sh'), 'w') as fh:
        fh.write('tab_is() {\n  [ "$1" = "$2" ] && res TABOK "the tab"\n}\n'
                 'TABFO=$(grep -c "file.open name=" "$F" || true)\ntab_is app1 app.py "${TABFO:-0}"\n')
    with open(os.path.join(d, 'quoted.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\ncheck "the count" \'[ "${N:-0}" = 2 ]\'\n')
    got = scan(d)
    ck('a value handed to a helper that writes a row is a finding', 1,
       len([g for g in got if 'helper.sh' in g[0]]))
    ck('a value inside a quoted comparison handed to check is not', 0,
       len([g for g in got if 'quoted.sh' in g[0]]))
    with open(os.path.join(d, 'twohop.sh'), 'w') as fh:
        fh.write('tab_is() {\n  echo "$1"\n}\n'
                 'resn_sel() { echo row; }\n'
                 'TABFO=$(grep -c "file.open name=" "$F" || true)\n'
                 'TABWHY=$(tab_is app1 "${TABFO:-0}")\n'
                 'resn_sel R1 "the app opened app.py" "$TABWHY"\n')
    with open(os.path.join(d, 'callee.sh'), 'w') as fh:
        fh.write('tabsig() { cat "$OUT/tab-signal.txt" 2>/dev/null || true; }\n'
                 'SIG=$(tabsig)\nresn R2 "the tab" "$SIG"\n')
    got = scan(d)
    ck('a value that reaches the row two hops later is a finding', 1,
       len([g for g in got if 'twohop.sh' in g[0]]))
    ck('a swallow inside the callee is a finding', 1,
       len([g for g in got if 'callee.sh' in g[0]]))
    # AN `if !` GUARD IS A GUARD, AND THE READER DID NOT MODEL IT. The run asks whether the read produced anything and
    # inverts the answer - `[ ! -n "$N" ]`, `[ ! -z "$N" ]`, or `if ! printf %s "$N" | grep -q .` - which is the same
    # question the un-negated forms ask. Only those were recognised, so a row that abstains correctly was listed as a
    # site that grades a read it never made. A checker that lists a correct row teaches people to ignore it, and the row
    # must not be reshaped around the reader's blind spot.
    with open(os.path.join(d, 'bang-in.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nif [ ! -n "$N" ]; then\n  resn R4 "no count" "the read failed"\nfi\n'
                 'resn R4 "the app opened" "$N"\n')
    with open(os.path.join(d, 'bang-z.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nif [ ! -z "$N" ]; then :; fi\nresn R5 "the app opened" "$N"\n')
    with open(os.path.join(d, 'bang-cmd.sh'), 'w') as fh:
        fh.write('N=$(grep -c x f || true)\nif ! printf %s "$N" | grep -q .; then :; fi\n'
                 'resn R6 "the app opened" "$N"\n')
    got3 = scan(d)
    ck('a guard written [ ! -n "$N" ] is a guard', 0, len([g for g in got3 if 'bang-in.sh' in g[0]]))
    ck('a guard written [ ! -z "$N" ] is a guard', 0, len([g for g in got3 if 'bang-z.sh' in g[0]]))
    ck('a guard written if ! <command on "$N"> is a guard', 0, len([g for g in got3 if 'bang-cmd.sh' in g[0]]))
    # A GUARD ON THE FILE THE READ READS IS A GUARD, even though the read's own variable is never tested. accept_rows.sh
    # asks `[ ! -s /home/qa/foo.ts ]` between its greps and its row, and writes a NO-SIGNAL when the host copy is not
    # there - which is the same protection a test of the variable gives, one level up. The walk only looked for a test of
    # the variable, so a row that already abstains was listed as one that grades a read it never made.
    with open(os.path.join(d, 'fileguard.sh'), 'w') as fh:
        fh.write('N=$(grep -c x /tmp/never-there.txt || true)\n'
                 'if [ ! -s /tmp/never-there.txt ]; then resn R7 "no file" "the host copy is not there"; '
                 'else res R7 "the app opened" "$N"; fi\n')
    # The positive form, with the verdict INSIDE the guard: a test that runs either way is not a guard, and the first
    # version of this case asserted that it was - which the reader was right to refuse.
    with open(os.path.join(d, 'fileguard-live.sh'), 'w') as fh:
        fh.write('N=$(grep -c x /tmp/never-there.txt || true)\n'
                 'if [ -s /tmp/never-there.txt ]; then resn R8 "the app opened" "$N"; '
                 'else resn R8 "no file" "the host copy is not there"; fi\n')
    got4 = scan(d)
    ck('a file test on the read\'s own source, before the verdict, is a guard', 0,
       len([g for g in got4 if 'fileguard.sh' in g[0]]))
    ck('the same file test with the verdict inside it is a guard too', 0,
       len([g for g in got4 if 'fileguard-live.sh' in g[0]]))
    # A HELPER THAT COMPUTES IS NOT A HELPER THAT WRITES THE ROW. termresize_ok() takes the counts and returns a code; the
    # row is written three lines later, after the row has asked whether the file those counts came from can be read at all.
    # The walk treated the hand-off as the verdict and stopped above the guard, so four rows that abstain correctly were
    # listed. It now continues past a computer - and STILL STOPS on the same shape without a file test, which is the case
    # that must not be excused.
    with open(os.path.join(d, 'compute-guarded.sh'), 'w') as fh:
        fh.write('N=$(grep -c x /tmp/never-there.txt || true)\n'
                 'code() {\n  [ "$1" -ge 1 ] && echo 1 || echo 2\n}\n'
                 'unused() {\n  :\n}\n'
                 'RV=$(code "$N")\n'
                 'if [ ! -s /tmp/never-there.txt ]; then resn R9 "no file" "the host copy is not there"; '
                 'else resn R9 "the app opened" "$RV"; fi\n')
    with open(os.path.join(d, 'compute-unguarded.sh'), 'w') as fh:
        fh.write('N=$(grep -c x /tmp/never-there.txt || true)\n'
                 'code() {\n  [ "$1" -ge 1 ] && echo 1 || echo 2\n}\n'
                 'unused() {\n  :\n}\n'
                 'RV=$(code "$N")\nresn R10 "the app opened" "$RV"\n')
    got5 = scan(d)
    ck('a computer call, then a file test on the source, then the row: guarded', 0,
       len([g for g in got5 if 'compute-guarded.sh' in g[0]]))
    ck('the same computer call with no file test before the row: still a finding', 1,
       len([g for g in got5 if 'compute-unguarded.sh' in g[0]]))
    base = os.path.join(d, 'base.txt')
    open(base, 'w').write('tools/qa/gone.sh|X|deadbeef\n')
    stale = load_baseline(base) - set(g[0] for g in got)
    ck('a baseline line whose site is gone is stale', 1, len(stale))
    print('selftest: %d passed, %d failed' % (ok, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument('--baseline', default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                       'read_swallow_check_baseline.txt'))
    ap.add_argument('--emit-baseline', action='store_true')
    ap.add_argument('--only', action='append', default=[],
                    help='restrict the scan to these files; the ratchet runs on the files its baseline was built '
                         'for, not on every script in the suite')
    ap.add_argument('--selftest', action='store_true')
    ap.add_argument('--quiet', action='store_true')
    a = ap.parse_args()
    if a.selftest:
        return selftest()
    got = scan(a.scripts)
    if a.only:
        only = set(os.path.basename(x) for x in a.only)
        got = [g for g in got if os.path.basename(g[0].split('|')[0]) in only]
    if a.emit_baseline:
        with open(a.baseline, 'w', encoding='utf-8') as fh:
            fh.write('# sites where a failed read reaches a verdict with no success test: %d\n' % len(got))
            for key, ln, text in got:
                fh.write('%s  # %s\n' % (key, text))
        print('wrote %s: %d site(s)' % (a.baseline, len(got)))
        return 0
    base = load_baseline(a.baseline)
    keys = set(g[0] for g in got)
    new = [g for g in got if g[0] not in base]
    stale = sorted(base - keys)
    for key, ln, text in new:
        print('swallowed read: %s:%d  %s' % (key.split('|')[0], ln, text))
    for key in stale:
        print('the line is paid, so remove it: %s' % key)
    if not a.quiet:
        print('read_swallow_check: %d site(s) in the baseline, %d new, %d stale'
              % (len(base), len(new), len(stale)))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main())
