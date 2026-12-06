#!/usr/bin/env python3
"""A row that used to pass on a device and is manual today needs a written reason.

WHY THIS EXISTS
    Four rows - SP10, FOLD-SCROLL, GIT-SCROLL and RT-MC - have "PASS on device" in PROGRESS.md with
    the run ids, and are emitted through resm today. Nothing recorded that a real PASS was replaced by
    a MANUAL, so the demotion was invisible. resm overwrites the previous verdict in the report and
    leaves no trace anywhere. This is the check for that, and the ledger is what makes it possible.

INPUTS
    --scripts DIR    tools/qa, scanned for the rows that are manual today (resm and resn call sites,
                     with wrappers that forward their arguments to them)
    --ledger FILE    JSONL, one object per row per run that reported it:
                     {"ts": "...", "row": "SP10", "verdict": "PASS", "run": "...", "sha": "...",
                      "workflow": "...", "job": "...", "source": "artifact",
                      "apk_sha256": "..." (optional)}
                     Every verdict is recorded, not only PASS, so a demotion is a transition in the
                     ledger rather than an absence from it.
                     source says where the record came from: "artifact" when the nightly job derived it
                     from that run's own results.md, "seed:PROGRESS.md" when a person entered it from a
                     document. A seeded PASS is still evidence that the row was once proven, so it
                     counts, and every message this check prints says which kind it was - the
                     distinction belongs in the ledger, not in a commit message.
    --reasons FILE   JSON {"id": {"reason": "...", "since": "YYYY-MM-DD", "owner": "..."}} - a field,
                     not a comment, so this check can print the reason next to the row and a reader
                     can disagree with the reason rather than with a flag.

DEFECTS
    1. manual today, ever PASSed on a device, and no reason entry
    2. a reason entry for an id that is not manual today (or no longer exists) - the list can only
       shrink, the same rule that keeps tools/qa/unreachable_baseline.txt honest
    3. a reason entry older than the last ledger PASS for that id - someone wrote "cannot assert
       this" and then it was asserted, and nobody removed the reason

USAGE
    tools/qa/manual_guard.py --scripts tools/qa --ledger tools/qa/ledger.jsonl --reasons tools/qa/manual_reasons.json
    tools/qa/manual_guard.py --self-test

    Exit 0 clean, 1 on any defect, 2 on a self-test failure.
"""
import argparse, glob, json, os, re, sys

DEF = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)')
MANUAL = ('resm', 'resn')
CALL = r'(?:^|[;&|{(]|\bthen\b|\belse\b|\bdo\b)\s*%s\s+"?([A-Za-z][A-Za-z0-9_-]*)'


def _defs(lines):
    """name -> (start, end) line indexes, by brace balance with quoted spans stripped."""
    out = {}
    for k, ln in enumerate(lines):
        m = DEF.match(ln)
        if not m:
            continue
        s = re.sub(r"'[^']*'", "''", ln)
        s = re.sub(r'"[^"]*"', '""', s)
        bal = s.count('{') - s.count('}')
        j = k
        while bal > 0 and j + 1 < len(lines):
            j += 1
            t = re.sub(r"'[^']*'", "''", lines[j])
            t = re.sub(r'"[^"]*"', '""', t)
            bal += t.count('{') - t.count('}')
        out[m.group(1)] = (k, j)
    return out


def manual_ids(scriptdir):
    """Row ids emitted through resm/resn today, wrappers followed transitively."""
    ids = {}
    for path in sorted(glob.glob(os.path.join(scriptdir, '*.sh'))):
        lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
        defs = _defs(lines)
        writers = set(MANUAL)
        changed = True
        while changed:
            changed = False
            for name, (s, e) in defs.items():
                if name in writers:
                    continue
                body = '\n'.join(lines[s:e + 1])
                for w in list(writers):
                    if re.search(r'\b' + re.escape(w) + r'\s+"?\$[@1]', body):
                        writers.add(name)
                        changed = True
                        break
        alt = '|'.join(map(re.escape, sorted(writers, key=len, reverse=True)))
        pat = re.compile(CALL % ('(?:' + alt + ')'))
        for n, ln in enumerate(lines, 1):
            if DEF.match(ln):
                continue
            m = pat.search(ln)
            if m:
                ids.setdefault(m.group(1), []).append('%s:%d' % (os.path.basename(path), n))
    return ids


def read_ledger(path):
    """row -> list of (ts, verdict, run, source)."""
    out = {}
    if not path or not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.strip()
        if not line:
            continue
        try:
            rec = json.loads(line)
        except ValueError:
            continue
        row = rec.get('row')
        if row:
            out.setdefault(row, []).append((rec.get('ts', ''), rec.get('verdict', ''),
                                            rec.get('run', ''), rec.get('source', 'artifact')))
    return out


def read_reasons(path):
    if not path or not os.path.exists(path):
        return {}
    try:
        return json.load(open(path, encoding='utf-8'))
    except ValueError as e:
        raise SystemExit('%s is not valid JSON: %s' % (path, e))


def defects(manual, ledger, reasons):
    """Return a list of human-readable defects."""
    bad = []
    ever_pass = {}
    for row, recs in ledger.items():
        passes = [(ts, run, src) for ts, v, run, src in recs if v == 'PASS']
        if passes:
            ever_pass[row] = max(passes)
    for row, where in sorted(manual.items()):
        if row in ever_pass and row not in reasons:
            ts, run, src = ever_pass[row]
            bad.append('%s: manual today (%s) but the ledger holds a device PASS at %s (run %s, %s) and no '
                       'reason is written for it' % (row, ', '.join(where[:3]), ts, run, src))
        elif row in ever_pass and row in reasons:
            since = str(reasons[row].get('since', ''))
            ts, run, src = ever_pass[row]
            if since and since < ts[:10]:
                bad.append('%s: the written reason is dated %s, older than the last device PASS at %s '
                           '(run %s, %s) - it was written before the row was proven and never revisited: %s'
                           % (row, since, ts, run, src, reasons[row].get('reason', '')))
    for row in sorted(reasons):
        if row not in manual:
            bad.append('%s: a reason is written for it but it is not a manual row today - drop the entry'
                       % row)
    return bad


def report(manual, ledger, reasons):
    bad = defects(manual, ledger, reasons)
    for d in bad:
        print(d)
        row = d.split(':', 1)[0]
        if row in reasons and 'reason' in reasons[row]:
            print('    reason on file: %s' % reasons[row]['reason'])
    print('%d manual rows, %d ledger rows, %d reason entries, %d defect(s)'
          % (len(manual), len(ledger), len(reasons), len(bad)))
    return bad


def self_test():
    import tempfile
    ok = True

    def case(name, manual, ledger, reasons, want):
        nonlocal ok
        got = len(defects(manual, ledger, reasons))
        good = got == want
        ok = ok and good
        print('%-58s %d defect(s), expected %d  %s' % (name, got, want, 'ok' if good else 'FAIL'))

    script = '#!/usr/bin/env bash\nresm() { echo "| $1 | $2 | MANUAL |" >> "$OUT/results.md"; }\nresm SP10 "split x git gutter"\n'
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, 'x_rows.sh'), 'w').write(script)
        found = manual_ids(d)
        print('%-58s %s' % ('scanner finds SP10', 'ok' if 'SP10' in found else 'FAIL'))
        ok = ok and 'SP10' in found

    ledger = {'SP10': [('2026-12-01T00:19:03Z', 'PASS', '46917344532', 'artifact')]}
    case('demoted row, no reason', {'SP10': ['split_rows.sh:176']}, ledger, {}, 1)
    case('demoted row, reason dated after the PASS', {'SP10': ['split_rows.sh:176']}, ledger,
         {'SP10': {'reason': 'canvas overlay not measurable by uiautomator', 'since': '2026-12-02'}}, 0)
    case('demoted row, reason dated before the PASS', {'SP10': ['split_rows.sh:176']}, ledger,
         {'SP10': {'reason': 'cannot assert', 'since': '2026-11-01'}}, 1)
    case('reason for a row that is not manual', {'SP10': ['split_rows.sh:176']}, {},
         {'GIT-SCROLL': {'reason': 'x', 'since': '2026-12-02'}}, 1)
    case('manual row never proven on a device', {'FOLD-SCROLL': ['fold_mc_rows.sh:214']}, ledger, {}, 0)
    case('ledger holds only MANUAL, so nothing was demoted', {'SP10': ['split_rows.sh:176']},
         {'SP10': [('2026-12-01T00:00:00Z', 'MANUAL', '1', 'artifact')]}, {}, 0)
    case('seeded PASS still counts as evidence', {'SP10': ['split_rows.sh:176']},
         {'SP10': [('2026-12-01T00:19:03Z', 'PASS', '46917344532', 'seed:PROGRESS.md')]}, {}, 1)
    print('%s' % ('self-test passed' if ok else 'self-test FAILED'))
    return 0 if ok else 2


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--ledger', default='tools/qa/ledger.jsonl')
    ap.add_argument('--reasons', default='tools/qa/manual_reasons.json')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    manual = manual_ids(a.scripts)
    ledger = read_ledger(a.ledger)
    reasons = read_reasons(a.reasons)
    return 1 if report(manual, ledger, reasons) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
