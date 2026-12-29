#!/usr/bin/env python3
"""A ratchet on what each document emitter costs, so a 13x arrives as a red rather than as a slow landing.

WHY THIS EXISTS. The guard-provenance change (kp-243) re-resolved each row's guard on every row, and index emission
went 0.74s -> 19.84s on the same tree with the same 759 rows. Nothing noticed: the host set has no opinion about how
long an emitter takes, so the cost was paid by every landing, every prepush regeneration and every doc check until a
person happened to time it. A duration nobody sees is discovered by a killed landing.

WHAT IT DOES. Measures each emitter in EMITTERS, compares it with the last ACCEPTED duration for that name, and reds
when the new one exceeds it by FACTOR. Not an absolute threshold in seconds - that reds on a loaded box and teaches
everyone to ignore it - and not a device-timing assertion, which is a different and worse thing. A ratchet against
the last accepted number only catches regressions, and it moves with the machine when the baseline is re-accepted on
the machine that runs it.

  --check     measure, compare, print, exit 1 on a red or on an emitter with no accepted duration
  --accept    measure and write the accepted durations (say in the commit why, when it is not a new emitter)
  --self-test the compare function on worlds whose answer is known

THE ROW COUNT IS PRINTED WITH EVERY DURATION. A time without its population is the number that lies: the same tool on
a bigger tree is slower for a reason that is not a regression, and the accepted line carries the row count it was
measured at.

THE ROW COUNT IS NOT IN THE BUDGET, AND THAT IS A KNOWN GAP RATHER THAN AN OVERSIGHT. The budget is the accepted
seconds scaled by the control and by nothing else, so a tree with more rows reads a higher ratio for a reason that is
not a regression: on 2026-12-28 a tree of 1118 rows measured 6.17s against an accepted 3.85s at 1095 rows, ratio 1.55.
Twenty-three rows at the accepted per-row cost is about 80 ms, a twentieth of that ratio, so the rows explain almost
none of it. Scaling the budget by rows was considered and rejected for now: it would hide a real per-row regression
behind a bigger tree, which is the failure this file exists to catch.

AND THE REST OF THAT RATIO IS NOT THE EMITTER'S OWN WORK EITHER. This paragraph used to end by saying it was, and on
2026-12-29 that was measured and it was wrong. b8749636 (1095 rows) read 3.102s and 7924cc90 (1126 rows) read 5.522s,
interleaved on one box: x1.78 in seconds, x1.73 in ms per row, x1.03 for the row count. The same scripts directory
through both trees' emitters, and the reverse, put the emitter's own code within noise of itself - 3.06s against 3.26s
on the same input - while swapping the scripts moved 2.8s. Per script, with the reader held fixed, the 40 new scripts
are 154 ms of a +2124 ms rise in the scripts that were already there: 30-37 ms more each, on x1.087 the bytes, 546 ->
953 ms per MB. The mechanism is what a script pulls in rather than what it contains. term_probe_rows.sh got smaller
(15602 -> 13669 bytes) and 3.2x more expensive (16.9 -> 53.8 ms) because it sources four more lib/*.inc.sh, and this
reader follows sources per script: _sourced_files 36 -> 98 calls on that one file, emitter_positions 18 -> 49 as it
recurses into each sourced file. Corpus-wide, 1329 -> 1585 source lines and 389798 -> 478882 bytes of lib. So the
figure that tracks this emitter's cost is ms per script with the bytes read beside it, which is what the line now
leads with; the row count stays because it is the population, not because it is the unit.

WHAT THE FACTOR CAN AND CANNOT CATCH. It catches the 13x this file was written for. It cannot catch anything under
3x - a 2.9x regression is a pass, and before the watch word it was a silent one. The size of the band belongs to
whoever owns the number, not to this file; what this file guarantees is that the ratio is printed on every run,
pass or fail, with the distance to the band when it is inside it, so nobody has to recompute the figure to see how
close a run came.

THE CONTROL READS THE SAME FILES FROM THE SAME TREE, AND THAT IS THE 2026-12-26 FIX. The control used to be 400k rows
of string arithmetic in memory: no file opened, no subprocess started. The emitter walks tools/qa and reads every .sh
in the tree. So the factor between them was a factor between a CPU and a filesystem, and it moved with the mount rather
than with the code: measured on the same tree 12cd356b, /workspace (fuse.rclone over S3) read 3.94s against main's
3.60s, while a clean worktree of the same tree on ext4 read 3.54s against main's 3.57s - converged. A slow mount was
redding clean code. The control now walks the same tree and reads the same .sh files, so the mount slows both numbers
and the ratio between them stays about 1.

THE FACTOR IS BIDIRECTIONAL. It used to be max(1.0, control_now/control_base): it could widen the budget and never
tighten it, so a box faster than the one that accepted the baseline kept a budget too generous for its speed and slow
code passed on it. A budget that can only widen is a budget that cannot fail on a quick machine.

THE BASELINE IS A MEDIAN OF FIVE WITH ITS IQR. The minimum of three was the sample least contaminated by other load,
but it is also the sample that hides a distribution: one lucky run sets the number. The median says what the emitter
usually costs and the IQR says how much the readings moved, and the IQR is printed and recorded, so a reading that is
mostly noise is visible as one instead of being quoted as a fact.

EVERY REPORT LINE NAMES THE MOUNT IT WAS MEASURED ON. Two boxes are not two machines here, they are two filesystems:
the same tree reads 3.5s on ext4 and 3.9s or worse on the S3-backed mount, and a report that does not name the mount
invites a comparison between numbers taken on different ones. The seconds are recorded in the report; the JUDGMENT is
the ratio of measured to budget, which is the only figure that means the same thing on both.

THE LINE LEADS WITH MILLISECONDS PER SCRIPT, NOT SECONDS PER ROW, AND THAT IS A UNIT CHANGE RATHER THAN A RESTYLE. A row
is not a unit of this emitter's work: a row can be declared in a library, and a library can be sourced by ten scripts,
so the row count does not move when the reading does. Measured on 2026-12-29 across two trees, the row count rose x1.03
while the reading rose 1.73x per row, and feeding the same scripts to both trees' emitters showed the emitter's own
code within noise of itself: the cost was the corpus. So the primary figure is ms per script, the bytes read are
printed beside it - each script's own text plus every file it sources, counted once per sourcing script, because that
is how many times the reader opens it - and the row count stays on the line so the old denominator is not lost. The
verdict is still computed on the TOTAL seconds against the accepted total, because the total is what a landing pays;
the two new figures are what say whether the total moved with the corpus or with the emitter.
"""
import argparse
import os
import re
import subprocess
import sys
import tempfile
import time

FACTOR = 3.0
BASE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'emit_cost_baseline.txt')
TREE = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RUNS = 5


def emitters(tmpdir, tree):
    """The emitters this ratchet covers, as (name, argv). Each writes into a temp path, never into the tree."""
    return [('index emission', [sys.executable, os.path.join(tree, 'tools/qa/doc_rows_check.py'),
                                '--scripts', os.path.join(tree, 'tools/qa'),
                                '--emit-index', os.path.join(tmpdir, 'ROW_INDEX.md')])]


def tree_scripts(tree):
    """Every .sh the emitter reads, in the same walk order, so the control and the emitter touch the same inodes."""
    out = []
    for d, dirs, files in os.walk(os.path.join(tree, 'tools', 'qa')):
        dirs.sort()
        for f in sorted(files):
            if f.endswith('.sh'):
                out.append(os.path.join(d, f))
    return out


# THE CONTROL: THE SAME FILES FROM THE SAME TREE, WITH THE SAME MIXTURE OF READ AND PARSE, AND NO PART OF THE
# EMITTER'S OWN CODE.
# It used to be 400k rows of string arithmetic in memory - no file opened, no subprocess - while the emitter walks
# tools/qa and reads every .sh. The two measured different things, so the factor between them was a factor between a
# CPU and a filesystem and it moved with the mount rather than with the code: on the same tree 12cd356b, /workspace
# (fuse.rclone over S3) read 3.94s against main's 3.60s, while a clean worktree of the same tree on ext4 read 3.54s
# against main's 3.57s. A slow mount was redding clean code.
# Reading the files alone is not enough either: on ext4 here, reading all 265 scripts costs 0.003s and the emission
# costs 3.9s, so a read-only control would tighten the budget by a thousand and red every clean tree. The control
# therefore reads every script on the tree's own mount and runs a fixed number of regex passes over the same bytes:
# the reads move with the mount, the passes move with the interpreter, and neither moves when the emitter's code
# changes. THAT LAST PART IS THE POINT - a control made of the emitter itself would slow down with it and the ratio
# would stay at 1 while the tree got slower, which is the failure this ratchet exists to catch.
CONTROL_PASSES = 200


def control_once(tree):
    t0 = time.monotonic()
    total = 0
    for p in tree_scripts(tree):
        try:
            b = open(p, 'rb').read()
        except OSError:
            continue
        for _ in range(CONTROL_PASSES):
            total += len(re.findall(rb'\|[^|]*\|', b))
    return time.monotonic() - t0, total


def median_iqr(xs):
    """The median and the interquartile range, without assuming a library that may not be there.

    THE MEDIAN, NOT THE MINIMUM. The minimum is the luckiest run; the median is what the emitter usually costs. The IQR
    is printed beside it because a median with a wide IQR is a reading about the box, and a reader has to be able to see
    that rather than infer it from one number."""
    s = sorted(xs)
    n = len(s)
    if not n:
        return None, None
    mid = n // 2
    med = s[mid] if n % 2 else (s[mid - 1] + s[mid]) / 2.0

    def q(p):
        if n == 1:
            return s[0]
        i = (n - 1) * p
        lo = int(i)
        hi = min(lo + 1, n - 1)
        return s[lo] + (s[hi] - s[lo]) * (i - lo)

    return med, q(0.75) - q(0.25)


def measure_control(tree, runs=None):
    """(median, iqr) of RUNS control passes - the same statistic as the emitter, so the two are comparable."""
    runs = RUNS if runs is None else runs
    xs = [control_once(tree)[0] for _ in range(runs)]
    return median_iqr(xs)


def scaled_budget(base, control_now, control_base):
    """The accepted duration, scaled by how much slower or faster this box is than the box that accepted it.

    BOTH DIRECTIONS. A slower box widens the budget; a faster box tightens it, because a budget that can only widen
    passes slow code on a quick machine - the same noise as redding clean code, with the opposite sign and worse
    consequences. The ratio is returned as it is measured, with no clamp: clamping is what made the old factor
    one-sided, and a clamp at 1.0 is indistinguishable from "the box is never faster than the reference"."""
    if base is None:
        return None
    if not control_base or control_base <= 0 or not control_now or control_now <= 0:
        return base
    return base * (control_now / control_base)


def verdict(measured, budget, factor=FACTOR):
    """Three words, not two, because the band is 3x and most of it is a place regressions can hide.

    'ok' at or under the budget, 'watch' over the budget but still inside the factor, 'red' over it, 'no-baseline'
    when nothing has been accepted for this emitter - which is a red too, because an emitter with no accepted
    duration is an emitter nobody is watching.

    THE WATCH ZONE IS NOT A NEW THRESHOLD, IT IS THE OLD ONE SAID OUT LOUD. The boundary between ok and watch is the
    accepted figure itself, scaled for the machine: no number was invented for it. A run at 1.55x the budget used to
    print OK and nothing else, and the only way anyone learned the emitter had got half again slower was to read the
    ratio while investigating something else."""
    if budget is None:
        return 'no-baseline'
    if measured > budget * factor:
        return 'red'
    return 'watch' if measured > budget else 'ok'


def measured_verdict(rc, dt, budget):
    """'red' when the emitter exited non-zero, whatever it took.

    THE EXIT CODE WAS READ AND NEVER USED. An emitter that refuses, crashes or is not there finishes in hundredths of
    a second, and the check printed OK with a ratio of x0.01 - a green verdict about an emitter that never ran. That
    is the same defect as a read whose failure becomes a zero: the number is real, the thing it describes is not.
    """
    if rc:
        return 'red'
    return verdict(dt, budget)


_READER = {}


def reader_module(tree):
    """The tree's own row reader, loaded from that tree by path.

    BY PATH, NOT BY NAME: this check's own tools/qa is first on sys.path, so a plain `import row_population_check` would
    hand back THIS tree's reader while the numbers on the line describe another one. Only the include resolution is
    taken from it, and it is taken rather than re-written because a second implementation of "what does this script
    source" would drift from the one that does the reading, and the byte figure would then describe a reader nobody
    runs.
    """
    path = os.path.join(tree, 'tools', 'qa', 'row_population_check.py')
    got = _READER.get(path)
    if got is None:
        import importlib.util
        spec = importlib.util.spec_from_file_location('_kp_reader_%d' % len(_READER), path)
        got = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(got)
        _READER[path] = got
    return got


def read_work(tree):
    """(scripts, own bytes, bytes read): the population the emitter walks, and how much of it the reader opens.

    THE BYTES ARE COUNTED THE WAY THE READER OPENS THEM. Every .sh under tools/qa is read on its own pass, and each
    script's sourced files are read again for that script, so a library sourced by ten scripts is counted eleven times.
    That is not a rounding choice: it is the work, and it is the reason a corpus can grow in cost while its own byte
    total barely moves - on 2026-12-29 a tree 8.7% bigger in bytes read 1.75x the milliseconds per megabyte.
    """
    scripts = tree_scripts(tree)
    mod = reader_module(tree)
    own = read = 0
    for p in scripts:
        try:
            b = open(p, 'rb').read()
        except OSError:
            continue
        own += len(b)
        read += len(b)
        for q in mod._sourced_files(b.decode('utf-8', 'ignore').split('\n'), p):
            try:
                read += os.path.getsize(q)
            except OSError:
                pass
    return len(scripts), own, read


def report_line(name, dt, iqr, rows, scripts, own, read_bytes, was, budget, ratio, v):
    """The one line a reader sees for an emitter. A FUNCTION, SO THE SELF-TEST CAN RUN IT.

    It was an inline print until a NameError in it - a name that does not exist in main()'s scope - shipped green:
    the self-test exercised verdict() and never this line, so the arithmetic was tested and the path a person
    actually reads was not. The test asserted the calculation; the check itself was dead.
    """
    return ('%-16s %8.2f ms/script  read %5.2f MB (%4.2f MB in %d scripts + %4.2f MB sourced)  %4d rows  '
            'total %5.2fs (IQR %.2fs)  accepted %s  budget %s  ratio %s  %s'
            % (name, (dt * 1000.0 / scripts) if scripts else float('nan'),
               read_bytes / 1e6, own / 1e6, scripts, (read_bytes - own) / 1e6, rows, dt, iqr,
               ('%.2fs' % was) if was is not None else 'none',
               ('%.2fs' % budget) if budget is not None else 'none',
               ('x%.2f' % ratio) if ratio is not None else 'none',
               v.upper() + ((' - %.2fx under the %.1fx band, so it passes and it is not free'
                             % (FACTOR - ratio, FACTOR)) if v == 'watch' and ratio is not None else '')))


def read_base(path):
    out = {}
    if not os.path.exists(path):
        return out
    for line in open(path, errors='ignore'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split('\t')
        if len(parts) < 2:
            continue
        try:
            out[parts[0]] = float(parts[1])
        except ValueError:
            continue
    return out


def mount_of(path):
    """The mount point, filesystem type and source the tree actually lives on, as the kernel sees them.

    THE LONGEST PREFIX, not the first match: /workspace is a mount of its own inside /, and a walk over /proc/mounts
    in order would answer "/" for every path on this box. Two numbers taken on different mounts are not comparable, so
    the line that prints a duration says which mount it belongs to."""
    path = os.path.realpath(path)
    best = None
    try:
        for line in open('/proc/mounts', errors='ignore'):
            parts = line.split()
            if len(parts) < 3:
                continue
            src, mnt, fstype = parts[0], parts[1].replace('\\040', ' '), parts[2]
            if path == mnt or path.startswith(mnt.rstrip('/') + '/'):
                if best is None or len(mnt) > len(best[0]):
                    best = (mnt, fstype, src)
    except OSError:
        return ('?', '?', '?')
    return best or ('?', '?', '?')


def tree_sha(tree):
    try:
        p = subprocess.run(['git', '-C', tree, 'rev-parse', '--short=8', 'HEAD'],
                           capture_output=True, text=True)
        return (p.stdout or '').strip() or '?'
    except OSError:
        return '?'


def measure_once(argv, cwd):
    t0 = time.monotonic()
    p = subprocess.run(argv, capture_output=True, text=True, cwd=cwd)
    dt = time.monotonic() - t0
    rows = 0
    m = re.search(r'(\d+) rows', p.stdout or '')
    if m:
        rows = int(m.group(1))
    return dt, rows, p.returncode


def measure(argv, cwd, runs=None):
    """Run one emitter RUNS times and return (median, iqr, rows, returncode, all durations).

    THE MEDIAN OF FIVE, NOT THE MINIMUM OF THREE. The minimum is the least contaminated sample, but it is also a
    single lucky run: it hides a distribution and it cannot say how noisy the reading was. Five readings with their
    IQR say both, and the IQR is printed and recorded so a reading that is mostly noise is visible as one. The row
    count is read from the emitter's own line, so a duration is never quoted without the population it was measured
    on."""
    runs = RUNS if runs is None else runs
    xs = []
    rows = rc = 0
    for _ in range(runs):
        dt, rows, rc = measure_once(argv, cwd)
        xs.append(dt)
    med, iqr = median_iqr(xs)
    return med, iqr, rows, rc, xs


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--accept', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--base', default=BASE)
    ap.add_argument('--tree', default=TREE, help='the tree to measure (default: this checkout)')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if not (a.check or a.accept):
        ap.error('one of --check, --accept, --self-test is required')
    tree = os.path.abspath(a.tree)
    base = read_base(a.base)
    bad = 0
    mnt, fstype, src = mount_of(tree)
    lines = ['# Accepted durations for the document emitters, one per line: name <TAB> seconds <TAB> rows <TAB> iqr.',
             '# Measured by tools/qa/emit_cost_check.py --accept: the median of %d runs, with its interquartile range.'
             % RUNS,
             '# emit_cost_check.py --check reds when an emitter exceeds its accepted duration by 3x, after the control',
             '# (the same files read from the same tree) scales the budget in either direction.']
    with tempfile.TemporaryDirectory() as td:
        try:
            load1, load5, load15 = os.getloadavg()
        except OSError:
            load1 = load5 = load15 = float('nan')
        print('# measured on %s (%s, %s) at tree %s; box load %.2f %.2f %.2f (1/5/15 min); median of %d runs, IQR shown'
              % (mnt, fstype, src, tree_sha(tree), load1, load5, load15, RUNS))
        ctrl, ctrl_iqr = measure_control(tree)
        ctrl_base = base.get('control')
        scale = scaled_budget(1.0, ctrl, ctrl_base)
        print('control: %.3fs (IQR %.3fs)  accepted %s  factor x%.2f%s'
              % (ctrl, ctrl_iqr, ('%.3fs' % ctrl_base) if ctrl_base else 'none', scale,
                 '' if ctrl_base else ' - NO CONTROL ACCEPTED, so every duration below is unscaled and cannot tell slow '
                                      'code from a slow box'))
        if not ctrl_base:
            bad = 1
        # COUNTED ONCE, OUTSIDE THE LOOP: every emitter in this list reads the same scripts directory. An emitter with
        # its own root would need its figures taken beside the argv that names the root.
        scripts, own_bytes, read_bytes = read_work(tree)
        for name, argv in emitters(td, tree):
            dt, iqr, rows, rc, runs = measure(argv, tree)
            was = base.get(name)
            budget = scaled_budget(was, ctrl, ctrl_base)
            v = measured_verdict(rc, dt, budget)
            ratio = (dt / budget) if budget else None
            print(report_line(name, dt, iqr, rows, scripts, own_bytes, read_bytes, was, budget, ratio, v))
            print('  samples: %s (median %.2fs, IQR %.2fs)'
                  % (', '.join('%.2fs' % r for r in runs), dt, iqr))
            if v in ('red', 'no-baseline'):
                bad = 1
                if v == 'no-baseline':
                    print('  no accepted duration for %r: run --accept and say in the commit why' % name)
                elif rc:
                    print('  the emitter exited %d, so its %.2fs is not a measurement of it and nothing below is'
                          ' a statement about its cost' % (rc, dt))
                else:
                    print('  %.2fs is x%.2f the budget of %.2fs (accepted %.2fs, control x%.2f on %s) - a regression,'
                          ' not a slower mount: the control reads the same files on the same mount' %
                          (dt, ratio, budget, was, scale, mnt))
            lines.append('%s\t%.2f\t%d\t%.2f' % (name, dt, rows, iqr))
    if a.accept:
        lines.append('control\t%.3f\t0\t%.3f' % (ctrl, ctrl_iqr))
        lines.append('# accepted on %s (%s) at tree %s' % (mnt, fstype, tree_sha(tree)))
        open(a.base, 'w').write('\n'.join(lines) + '\n')
        print('accepted: %s' % a.base)
        return 0
    return bad


def self_test():
    """The compare function on worlds whose answer is known. SABOTAGE=1 makes it pass everything, and the last case
    has to catch that."""
    cases = []

    def ck(name, want, got):
        cases.append((want == got, '%s (want %s, got %s)' % (name, want, got)))

    def v(measured, base):
        if os.environ.get('SABOTAGE') == '1':
            return 'ok'                                   # the sabotage: everything is within the factor
        return verdict(measured, base)

    # THE THREE WORDS, AND THE BOUNDARY THAT COST NOTHING TO DEFINE: ok is at or under the budget, watch is over it
    # and inside the factor, red is over it. The 1.55 case is in here because it is the reading that found this.
    ck('at the budget is ok', 'ok', v(1.0, 1.0))
    ck('under the budget is ok', 'ok', v(0.9, 1.0))
    ck('inside the factor but over the budget is a watch, not an ok', 'watch', v(1.5, 1.0))
    ck('the 1.55 that started this is a watch', 'watch', v(6.17, 3.99))
    ck('exactly at the factor is still a watch, not a red', 'watch', v(3.0, 1.0))
    # THE REPORTING PATH, WHICH IS THE ONE A PERSON READS. It was untested and a NameError in it shipped green.
    # THE FIGURES ARE THE ONES MEASURED ON 2026-12-29, so the case and the corpus it describes agree.
    line = report_line('index emission', 6.17, 0.02, 1118, 305, 4637851, 5042747, 3.85, 3.99, 6.17 / 3.99,
                       v(6.17, 3.99))
    ck('a watch line says WATCH', True, ' WATCH' in line)
    ck('and how far under the band it is', True, 'under the 3.0x band' in line)
    ck('and the ratio it saw', True, 'x1.55' in line)
    # THE UNIT, WHICH IS THE THING THIS LINE IS FOR. ms per script is the total over the scripts read, and the bytes
    # read are printed beside it with the sourced share separated from the scripts' own text.
    ck('the line leads with ms per script', True, '20.23 ms/script' in line)
    ck('and the bytes it read beside it', True, '5.04 MB' in line)
    ck('and the sourced bytes apart from the scripts own text', True, '0.40 MB sourced' in line)
    ck('and the row count is still on the line', True, '1118 rows' in line)
    ck('a tree with no scripts reads nan rather than dividing by zero', True,
       'nan ms/script' in report_line('index emission', 1.0, 0.0, 0, 0, 0, 0, 1.0, 1.0, 1.0, 'ok'))
    ok_line = report_line('index emission', 3.80, 0.02, 1118, 305, 4637851, 5042747, 3.85, 3.85, 3.80 / 3.85,
                          v(3.80, 3.85))
    ck('an ok line says OK and no distance', True, ok_line.rstrip().endswith('OK'))
    red_line = report_line('index emission', 12.0, 0.02, 1118, 305, 4637851, 5042747, 3.85, 3.85, 12.0 / 3.85,
                           v(12.0, 3.85))
    ck('a red line says RED', True, ' RED' in red_line)
    ck('an emitter that exited non-zero is red however fast it was', 'red', measured_verdict(2, 0.02, 3.99))
    ck('and an emitter that exited 0 is judged on its time', 'watch', measured_verdict(0, 6.17, 3.99))
    ck('just over the factor', 'red', v(3.1, 1.0))
    ck('the 13x that started this', 'red', v(19.84, 0.74))
    ck('an emitter nobody accepted', 'no-baseline', v(1.0, None))
    ck('the sabotage itself is caught', 'red', v(3.1, 1.0))
    # THE SCALING, ON WORLDS WHOSE ANSWER IS KNOWN. A slower box widens the budget; a FASTER box tightens it, because a
    # budget that can only widen passes slow code on a quick machine. The third case is the one this fix exists for: a
    # slow mount moves the control and the emitter together, so the budget does not move and clean code stays green.
    ck('a box twice as slow gets twice the budget', 2.50, round(scaled_budget(1.25, 0.80, 0.40), 2))
    ck('a faster box tightens the budget', 0.625, round(scaled_budget(1.25, 0.20, 0.40), 3))
    ck('a slow mount that moves both numbers leaves the budget alone', 1.25,
       round(scaled_budget(1.25, 1.20, 1.20), 2))
    ck('no accepted control leaves the budget unscaled', 1.25, scaled_budget(1.25, 0.40, None))
    ck('no accepted duration has no budget', None, scaled_budget(None, 0.40, 0.40))
    ck('the scaled budget turns a 3x reading green on a 3x box', 'ok', verdict(3.0, scaled_budget(1.25, 1.20, 0.40)))
    ck('and a reading over the factor red on the box that accepted it', 'red',
       verdict(3.9, scaled_budget(1.25, 0.40, 0.40)))
    # A SLOW MOUNT ON A CLEAN TREE IS THE FAILURE THIS FIX IS ABOUT: control and emitter both at 3x, budget scaled by
    # the same 3x, and the tree reads green. The same reading on the mount that accepted it is a red.
    slow_mount = scaled_budget(1.25, 1.20, 0.40)
    ck('clean code on a slow mount is green', 'ok', verdict(3.7, slow_mount))
    ck('the same reading on the accepting mount is red', 'red', verdict(4.0, scaled_budget(1.25, 0.40, 0.40)))
    # THE STATISTIC ITSELF. A median of five with one outlier stays on the body of the readings, and the IQR says how
    # wide they were; a minimum of five would have reported the outlier's opposite.
    med, iqr = median_iqr([1.0, 2.0, 3.0, 4.0, 100.0])
    ck('the median ignores one lucky or unlucky run', 3.0, med)
    ck('and the IQR reports how wide the readings were', 2.0, iqr)
    bad = [n for ok, n in cases if not ok]
    for ok, n in cases:
        print('  %s %s' % ('ok  ' if ok else 'FAIL', n))
    print('self-test: %d passed, %d failed' % (len(cases) - len(bad), len(bad)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
