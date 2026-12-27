#!/usr/bin/env python3
"""Which row scripts can reach a device, resolved per script instead of by a global table of names.

WHY THIS EXISTS
    Twice in one day a population was counted by the shape of a call rather than its meaning. The first count grepped
    the argv of the checks for the word adb and found 3 of 190; the rows reach adb through helpers (tapt, rd, dump,
    kpin, pressre) that never appear in an argv. The second count built one table of names across the tree and found
    84 of 85 - for the wrong reason: `CE()` is `adb shell input keycombination` in f19_pair_rows.sh:183,
    restore_enc_rows.sh:223 and run_f01_f22.sh:1754, while `L()` in bracket_selftest.sh:17 is an echo into the log,
    `R()` in r04_rows.sh:88 is `test` on a path, and `DOM()` in r16_rows.sh:366 is an image tool. One name, four
    meanings, and a global table mixes them.

WHAT IT DOES
    For each row script: the closure of files it can read - itself plus the lib includes it sources, transitively -
    then the functions those files define, with the script's own definitions winning because they are read last. A
    function touches a device when its body runs adb or $ADB, and a function that calls a touching function touches it
    too, resolved inside that closure only. An `exec` wrapper is followed to the script it execs, which is how
    r11a_hunk_control_rows.sh reaches a device through a single line that starts with an assignment.

    It prints the verdict per script and the helper that carried it, so a reader can see why rather than trust a count.

USAGE
    python3 tools/qa/device_reach_check.py             the split, per script
    python3 tools/qa/device_reach_check.py --self-test prove the four cases that decide it
"""
import glob
import os
import re
import sys

DEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{?', re.M)
SRC = re.compile(r'^\s*(?:\.|source)\s+.*?(lib/[A-Za-z0-9_]+\.inc\.sh)', re.M)
# A CALL IS ALSO THE ONE AFTER A BRACE OR A PAREN - `wrap() { tapt; }` is the ordinary way a helper is chained, and a
# pattern that only knows `;` and `&&` reads that body as calling nothing, which made the first cut of this file report
# every chained helper as device-free.
CALL = re.compile(r'(?:^|[;&|{]\s*|\bthen\s+|\bdo\s+|\belse\s+|\bif\s+|\bwhile\s+|\btime\s+|\beval\s+|\!\s*)'
                  r'([A-Za-z_][A-Za-z0-9_]{2,})\b', re.M)
ADB = re.compile(r'(?:^|[;&|(\s])(adb|\$ADB|\$\{ADB\})(?:\s|$)')
EXEC = re.compile(r'\bexec\s+(?:bash|sh)\s+.*?/([A-Za-z0-9_]+\.sh)')


def _read(path):
    with open(path, errors='replace') as f:
        return f.read()


def definitions(text):
    lines = text.split('\n')
    idx = [(i, m.group(1)) for i, l in enumerate(lines) for m in [DEF.match(l)] if m]
    out = {}
    for k, (i, name) in enumerate(idx):
        end = idx[k + 1][0] if k + 1 < len(idx) else len(lines)
        out[name] = '\n'.join(lines[i:end])
    return out


def resolve(path, root):
    """The path a script names, looked up beside itself and then under lib/ - the two places this tree keeps them."""
    for cand in (path, os.path.join(root, 'lib', os.path.basename(path))):
        if os.path.exists(cand):
            return cand
    return None


def closure(script, root):
    """Every file whose definitions the script can read, itself first."""
    seen, order, queue = set(), [], [script]
    while queue:
        f = queue.pop(0)
        real = resolve(f, root)
        if real is None or real in seen:
            continue
        seen.add(real)
        order.append(real)
        text = _read(real)
        queue.extend(os.path.basename(m) for m in SRC.findall(text))
        # AN EXEC WRAPPER IS THE SAME ROW. r11a_hunk_control_rows.sh is one line starting with EXPECT=stub, so it has
        # no call to find and looked device-free until the exec target was followed.
        for target in EXEC.findall(text):
            queue.append(os.path.join(os.path.dirname(real), target))
    return order


def reach(script, root):
    """(touches_device, the helper that carried it)."""
    files = closure(script, root)
    defs = {}
    for f in files:
        defs.update(definitions(_read(f)))   # the script's own definitions win: it is read after its libs
    own = _read(script)
    if ADB.search(own):
        return True, 'adb at top level'
    dev = {n for n, b in defs.items() if ADB.search(b)}
    carried = {n: n for n in dev}
    for _ in range(20):
        add = {}
        for n, b in defs.items():
            if n in dev:
                continue
            for c in CALL.findall(b):
                if c in dev:
                    add[n] = c
                    break
        if not add:
            break
        dev |= set(add)
        carried.update(add)
    hit = [c for c in CALL.findall(own) if c in dev]
    if hit:
        name = sorted(set(hit))[0]
        return True, '%s -> %s' % (name, carried.get(name, name))
    # AN EXEC WRAPPER DOES NOT CALL THE ROW, IT BECOMES IT: the wrapper's own text has no device call and no helper call,
    # and its verdict is the verdict of the script it execs.
    for target in EXEC.findall(own):
        t = os.path.join(os.path.dirname(script), target)
        if os.path.exists(t):
            ok, why = reach(t, root)
            if ok:
                return True, 'exec -> %s%s' % (target, (' (%s)' % why) if why else '')
    return False, ''


def run(root='.'):
    # THE TREE IS NAMED FROM THE REPO ROOT, NOT FROM THE CWD. Run from the root - which is where host_all runs - a glob of
    # `*.sh` finds no row script and this printed "0 row script(s), 0 can reach a device" as if that were the answer.
    qa = os.path.join(root, 'tools', 'qa')
    scripts = sorted(glob.glob(os.path.join(qa, '*.sh')))
    scripts = [s for s in scripts if s.endswith('_rows.sh')]
    tree, device = [], []
    for s in scripts:
        ok, why = reach(s, qa)
        (device if ok else tree).append((os.path.basename(s), why))
    print('device reach: %d row script(s), %d can reach a device, %d cannot'
          % (len(scripts), len(device), len(tree)))
    for name, why in device:
        print('  DEVICE  %-44s %s' % (name, why))
    # A ROW SCRIPT THAT CANNOT REACH A DEVICE MEASURES NOTHING, so it is the finding. It is not a category of row: every
    # script here drives the app on a device and writes a ledger about what it saw, and one that reaches no device either
    # reports on a screen it never looked at or abstains everywhere. If a tree-only row is ever wanted it needs a named
    # exception in this file with its reason, not a silent green.
    for name, _ in tree:
        print('  RED     %-44s no adb and no helper that reaches one: this row measures nothing' % name)
    if not scripts:
        print('  RED     no row script found under %s - a zero from a read that found nothing is not a verdict' % qa)
        return 1
    return 1 if tree else 0


def selftest():
    import tempfile
    cases = []
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, 'lib'))
        open(os.path.join(d, 'lib', 'dev.inc.sh'), 'w').write(
            'tapt() { adb shell input tap 1 1; }\nwrap() { tapt; }\n')
        def row(name, body):
            p = os.path.join(d, name)
            open(p, 'w').write(body)
            return p
        # a helper that calls a helper: one hop is not enough, and the chain must be followed
        p = row('chain_rows.sh', '. "$(dirname "$0")/lib/dev.inc.sh"\nwrap\n')
        cases.append(('a helper that reaches the device through another helper is device', reach(p, d) == (True, 'wrap -> tapt')))
        # a name defined in the script wins over the lib's meaning of the same name
        p = row('shadow_rows.sh', '. "$(dirname "$0")/lib/dev.inc.sh"\nCE() { echo hi; }\nCE\n')
        cases.append(('a script definition shadows the lib name of the same meaning', reach(p, d)[0] is False))
        # the exec wrapper
        row('real_rows.sh', '. "$(dirname "$0")/lib/dev.inc.sh"\ntapt\n')
        p = row('ctl_rows.sh', 'EXPECT=stub exec bash "$(dirname "$0")/real_rows.sh" "$@"\n')
        cases.append(('an exec wrapper reaches what it execs', reach(p, d)[0] is True))
        # a row that measures nothing on a device
        p = row('pure_rows.sh', 'printf "tree only\\n"\n')
        cases.append(('a row with no device call is tree', reach(p, d) == (False, '')))
        # and the collision itself: the same name in two files, only one of them a device
        open(os.path.join(d, 'lib', 'other.inc.sh'), 'w').write('L() { echo log; }\n')
        p = row('log_rows.sh', '. "$(dirname "$0")/lib/other.inc.sh"\nL hi\n')
        cases.append(('a log helper named like nothing device stays tree', reach(p, d)[0] is False))
    # THE ZERO FROM A FAILED READ, AS A CASE RATHER THAN A NOTE. The first cut globbed `*.sh` in the cwd, so run from the
    # repo root it printed "0 row script(s), 0 can reach a device" and exited 0 - the exact shape this file exists to
    # catch, found in itself on its first run from the place host_all runs it.
    import contextlib
    import io as _io
    with tempfile.TemporaryDirectory() as d:
        os.makedirs(os.path.join(d, 'tools', 'qa'))
        open(os.path.join(d, 'tools', 'qa', 'one_rows.sh'), 'w').write('adb shell true\n')
        elsewhere = tempfile.mkdtemp()
        cwd = os.getcwd()
        try:
            os.chdir(elsewhere)
            buf = _io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = run(d)
        finally:
            os.chdir(cwd)
        cases.append(('the tree is named from the root, not the cwd', '1 row script(s), 1 can reach a device' in buf.getvalue()))
        with tempfile.TemporaryDirectory() as empty:
            buf = _io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = run(empty)
            cases.append(('an empty tree is red, not a green zero', rc == 1 and 'is not a verdict' in buf.getvalue()))
        with tempfile.TemporaryDirectory() as d2:
            os.makedirs(os.path.join(d2, 'tools', 'qa'))
            open(os.path.join(d2, 'tools', 'qa', 'pure_rows.sh'), 'w').write('printf hi\n')
            buf = _io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = run(d2)
            cases.append(('a row script that reaches no device is red', rc == 1 and 'measures nothing' in buf.getvalue()))
    bad = 0
    for name, ok in cases:
        print('  %s  %s' % ('ok  ' if ok else 'FAIL', name))
        bad += 0 if ok else 1
    print('device reach self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    if '--self-test' in sys.argv[1:]:
        sys.exit(selftest())
    sys.exit(run('.'))
