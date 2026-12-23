#!/usr/bin/env python3
"""A row that used to pass on a device and is manual today needs a written reason.

WHY THIS EXISTS
    Four rows - SP10, FOLD-SCROLL, GIT-SCROLL and RT-MC - have "PASS on device" in PROGRESS.md with
    the run ids, and are emitted through resm today. Nothing recorded that a real PASS was replaced by
    a MANUAL, so the demotion was invisible. resm overwrites the previous verdict in the report and
    leaves no trace anywhere. This is the check for that, and the ledger is what makes it possible.

WHAT THE COUNT MEANS
    90 sites can emit a non-asserting verdict, 55 ids can only emit one, and the ledger is what says which
    branch ran on a given night. The number this script prints is distinct row ids that CAN emit one - resm
    and resn call sites, wrappers followed - so it is an upper bound on the surface that is not asserting,
    not a count of demoted rows: 25 of those ids also carry a real res assertion elsewhere and emit a
    non-asserting row only when their own setup or positive control failed. Read it as "ids that can emit a
    non-asserting row", never as "rows that are manual". Four different units have all been read as "how
    many" in one night: call sites, distinct ids, ids that can only emit one, and names in a baseline. None
    of them is the same question.

    THE TWO WRITERS ARE TWO STATES, AND BOTH ARE STILL THIS CHECK'S SUBJECT. resm writes MANUAL - a verdict a
    person has to make from a frame - and resn writes NO-SIGNAL, which it used to write as MANUAL with a
    NO-SIGNAL prefix. A row that PASSed on a device and now says either one has stopped asserting, which is
    what this check is for, so the population is unchanged and only the name of the constant moved.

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
    4. a row the ledger proves PASSed that no run can produce any more: either no script emits it at
       all (it was deleted while the proof stayed in the ledger) or every script that emits it is on
       tools/qa/unreachable_baseline.txt (it was moved from a manual row in an unrun script to an
       automated row in the same unrun script, so it reads as automated and produces nothing)

USAGE
    tools/qa/manual_guard.py --scripts tools/qa --ledger tools/qa/ledger.jsonl --reasons tools/qa/manual_reasons.json
    tools/qa/manual_guard.py --self-test

    Exit 0 clean, 1 on any defect, 2 on a self-test failure.
"""
import argparse, glob, json, os, re, sys

DEF = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)')
NOT_ASSERTING = ('resm', 'resn')   # the two states that are not assertions: MANUAL and NO-SIGNAL
ALL = ('res', 'resm', 'resn')
# A CALL IS AT A STATEMENT POSITION, AND A PARENTHESIS IS NOT ONE. The class used to hold a bare `(`, so a human
# sentence inside a row's own text - r12_rows.sh:394 writes "needs ssh + typescript-language-server (prereq failed)" -
# read as an emission of an id called `failed`, because `prereq` forwards to a writer and the reader took the prose
# after it for the id. That id never reached ROW_INDEX, so it was a census artifact rather than a phantom row, but the
# census is what decides which rows exist for the wiring population: an instrument that reads a shape resembling an
# emission is the same defect as an assertion that cannot fail. `$(` is kept, because a call inside a command
# substitution is a real emission and no script writes one today; a bare `(` is not.
CALL = r'(?:^|[;&|{]|\$\(|\bthen\b|\belse\b|\bdo\b)\s*%s\s+"?([A-Za-z][A-Za-z0-9_-]*)'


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


def manual_ids(scriptdir, writers=None):
    """Row ids emitted through resm/resn today, wrappers followed transitively.

    Pass writers=ALL to get every row a script emits, whatever its verdict, which is what
    unreachable_proofs needs to know whether a row can still be produced at all.
    """
    ids = {}
    for path in sorted(glob.glob(os.path.join(scriptdir, '*.sh'))):
        lines = open(path, encoding='utf-8', errors='replace').read().split('\n')
        defs = _defs(lines)
        writers = set(writers or NOT_ASSERTING)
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


def read_fail_workflows(path):
    """{(row, run): workflow} for every FAIL record, so a red can name where it was produced."""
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
        if (rec.get('verdict') or '').upper() == 'FAIL' and rec.get('row'):
            out[(rec['row'], rec.get('run', ''))] = rec.get('workflow') or 'unknown workflow'
    return out


def read_reasons(path):
    if not path or not os.path.exists(path):
        return {}
    try:
        return json.load(open(path, encoding='utf-8'))
    except ValueError as e:
        raise SystemExit('%s is not valid JSON: %s' % (path, e))


def read_baseline(path):
    if not path or not os.path.exists(path):
        return None
    return set(l.strip() for l in open(path, encoding='utf-8')
               if l.strip() and not l.strip().startswith('#'))


def read_retirements(path):
    """{row: {"retired": "YYYY-MM-DD", "reason": ..., "owner": ...}} - the rows a campaign deleted on purpose.

    A HISTORICAL PASS FOR A ROW THAT EXISTED IS HISTORY, NOT A DEFECT. The row campaigns deleted rows for days, and every
    deleted row's proof stayed in the ledger: on 2026-12-23 the guard read 922 of them as defects and had done so every
    night, into a job that writes nothing. This file is the retirement: it names the id, the day it left and why, so the
    guard expects the old PASS instead of reporting it, and a PASS written AFTER the retirement date is still a defect -
    a row cannot be asserted once it is gone.
    """
    try:
        with open(path, encoding='utf-8') as f:
            data = json.load(f)
    except OSError:
        return {}
    out = {}
    ceilings = {}
    for row, rec in (data or {}).items():
        if not isinstance(rec, dict):
            continue
        if str(row) == '__ceiling__':
            # THE RATCHET LIVES WITH THE RETIREMENTS, because they are two halves of one rule: the ceiling says how many
            # rows the ledger proves and no script emits, and a retirement is how that number comes down. A guard that is
            # red every night over a fixed set is a guard nobody reads - on 2026-12-23 it had been red every night with
            # 922 of them - so the count is debt with a number on it and only a RISE is a defect.
            # THREE CEILINGS, THREE KEYS, NEVER SUMMED: a retirement pays for a vanished row, not for an unexplained
            # manual, and a reason entry pays for neither - it takes a row out of manual_unexplained and leaves
            # no_signal_capable alone, because a NO-SIGNAL row's reason is the writer contract, not an entry.
            for key in ('vanished', 'manual_unexplained', 'no_signal_capable'):
                try:
                    ceilings[key] = int(rec.get(key))
                except (TypeError, ValueError):
                    pass
            # THE SET BESIDE THE NUMBER, because a total cannot see a swap. On 2026-12-23 these were three integers and
            # nothing else: any one of the 576 NO-SIGNAL-capable rows could regress while another retired, the total
            # would not move, and the gate would read green over a feature nothing measures. A ceiling that reports on a
            # population it does not enumerate is the same defect as a list of four ways a row can fail to see its
            # subject. Each recorded list is the population on the day the number was set; a key with no list keeps the
            # count rule alone, so an older file is read as it was written rather than as if it had enumerated anything.
            for key in ('vanished_rows', 'manual_unexplained_rows', 'no_signal_rows'):
                v = rec.get(key)
                if isinstance(v, list):
                    ceilings[key] = set(str(x) for x in v)
            continue
        out[str(row)] = {'retired': str(rec.get('retired') or ''), 'reason': str(rec.get('reason') or ''),
                         'owner': str(rec.get('owner') or '')}
    return out, ceilings


def unreachable_proofs(ledger, emitters, baseline, retirements=None):
    """Rows the ledger says passed that no run can produce any more.

    emitters is row -> ['script.sh:line', ...] for every row any script emits, whatever the verdict.
    A row is producible when at least one script that emits it is not on the unreachable baseline; the
    baseline is the reachability check's own list, so this reads a fact that check already proved
    rather than guessing reachability a second way. qa-host.yml runs the lint before this guard, so in
    CI the baseline is exact by the time it is read here.

    Two ways a proven row stops being producible, both silent before this: its only emitters are
    scripts nothing invokes (it was moved from a manual row in an unrun script to an automated row in
    the same unrun script, and reads as automated while producing nothing), or no script emits it at
    all (it was deleted while the ledger still records the PASS).
    """
    bad = []
    vanished = 0
    for row, recs in sorted(ledger.items()):
        if not any(v == 'PASS' for _, v, _, _ in recs):
            continue
        # THE LAST PASS IN FILE ORDER IS THE NEWEST WRITE. max() over (ts, verdict, run, source) broke a tie in
        # the same second by comparing the verdict, then the run id, then the source - so two records written in
        # one second were ordered by the alphabet, and the message could cite the earlier run as the proof. The
        # ledger is append-only and deduped on (run, job, row, verdict) (ledger_collect.py:64), so a later line is
        # a later write, and on 2026-12-21 all 70 double reports on the branch shared one ts to the second.
        ts, _, run, src = [r for r in recs if r[1] == 'PASS'][-1]
        where = emitters.get(row, [])
        retired = (retirements or {}).get(row)
        if not where:
            vanished += 1
            # A RETIRED ROW'S OLD PASS IS EXPECTED. The retirement names the day it left, and a PASS written after that
            # day is a defect: it says a run asserted a row that no longer exists, which cannot be true.
            if retired:
                if str(ts)[:10] <= retired['retired']:
                    continue
                bad.append('%s: retired on %s ("%s") but the ledger holds a device PASS at %s (run %s, %s) after that '
                           'date - a row cannot be asserted once it is gone'
                           % (row, retired['retired'], retired['reason'], ts, run, src))
                continue
            bad.append('%s: the ledger holds a device PASS at %s (run %s, %s) but no script emits it any '
                       'more - the row was deleted while its proof stayed in the ledger' % (row, ts, run, src))
            continue
        if retired:
            bad.append('%s: retired on %s ("%s") and a script still emits it - the retirement list can only shrink, so '
                       'this entry is stale' % (row, retired['retired'], retired['reason']))
            continue
        scripts = set(w.split(':')[0] for w in where)
        if baseline is not None and scripts and scripts <= baseline:
            bad.append('%s: the ledger holds a device PASS at %s (run %s, %s) but every script that emits '
                       'it is on the unreachable baseline (%s) - no run produces this row'
                       % (row, ts, run, src, ', '.join(sorted(scripts))))
    return bad, vanished


def defects(manual, ledger, reasons, emitters=None, baseline=None, retirements=None, ceilings=None,
            counts=None, nosig=None, fail_workflows=None):
    """Return a list of human-readable defects."""
    bad = []
    # A FAIL IS A FINDING, AND IT WAS NOT COLLECTED ANYWHERE. Only qa-gate runs on push, so a red row from qa-multi,
    # qa-matrix, qa-rows or qa-maestro could not block a merge - and nothing else read it either. A NO-SIGNAL there
    # moves a ceiling, but a FAIL moved nothing at all: the check ran, caught a product defect, and the record sat in
    # the ledger with no reader obliged to act on it. That is the same as not running the check.
    #
    # SO THE ROW'S NEWEST VERDICT DECIDES, whatever workflow wrote it. Newest rather than "ever", because the ledger is
    # append-only and a row that FAILed on Tuesday and PASSed on Wednesday is a row that is currently measured; the
    # same last-write rule the PASS citations above use. The workflow is named so a reader can tell a merge-blocking red
    # from a nightly one - neither is silent, and the provenance is what keeps them distinguishable.
    for row, recs in sorted(ledger.items()):
        if not recs:
            continue
        ts, verdict, run, _src = recs[-1]
        if (verdict or '').upper() != 'FAIL':
            continue
        where = (fail_workflows or {}).get((row, run)) or 'a workflow the ledger does not name'
        bad.append('%s: FAILed at %s in run %s (%s) and that is the newest record the ledger holds for it - a red '
                   'that no workflow is obliged to act on is the same as a check that never ran'
                   % (row, ts, run, where))
    ever_pass = {}
    for row, recs in ledger.items():
        passes = [(ts, run, src) for ts, v, run, src in recs if v == 'PASS']
        if passes:
            # Same reason as the citation above: the newest PASS is the last one written, not the alphabetically
            # largest (ts, run, source) tuple.
            ever_pass[row] = passes[-1]
    unexplained = []
    reasons = {k: v for k, v in (reasons or {}).items() if not k.startswith('_')}
    for row, where in sorted(manual.items()):
        if row in ever_pass and row not in reasons:
            ts, run, src = ever_pass[row]
            unexplained.append('%s: manual today (%s) but the ledger holds a device PASS at %s (run %s, %s) and no '
                               'reason is written for it' % (row, ', '.join(where[:3]), ts, run, src))
        elif row in ever_pass and row in reasons:
            since = str(reasons[row].get('since', ''))
            ts, run, src = ever_pass[row]
            if since and since < ts[:10]:
                bad.append('%s: the written reason is dated %s, older than the last device PASS at %s '
                           '(run %s, %s) - it was written before the row was proven and never revisited: %s'
                           % (row, since, ts, run, src, reasons[row].get('reason', '')))
    ceilings = ceilings or {}
    ceiling = ceilings.get('vanished')
    # THE SECOND CEILING, THE SAME IDIOM AND ITS OWN KEY. A row that is manual today while the ledger holds a device PASS
    # for it is a regression signal buried under history nobody can hand-write: 576 of them on 2026-12-23, and a guard red
    # at 576 every night is the wallpaper this whole change is meant to remove. At or below the ceiling they are debt and
    # print; above it a row lost its reason or its PASS went unrecorded and that is the night to catch. A written reason in
    # manual_reasons.json is how the number comes down.
    if counts is not None:
        counts['unexplained'] = len(unexplained)
        counts['unexplained_ceiling'] = ceilings.get('manual_unexplained')
    if ceilings.get('manual_unexplained') is None:
        bad.extend(unexplained)
    elif len(unexplained) > ceilings['manual_unexplained']:
        bad.append('unexplained manual rows rose from %d to %d: %d row(s) that a device PASSed and that measure nothing '
                   'today appeared with no written reason - a regression, or a reason somebody deleted'
                   % (ceilings['manual_unexplained'], len(unexplained),
                      len(unexplained) - ceilings['manual_unexplained']))
    # THE NO-SIGNAL POPULATION IS WATCHED, AND IT IS NOT A REASON DEBT. resn is the capture-never-judge emitter: a human
    # reads the capture later, and that reason is written once, in the writer (lib/rows.inc.sh, resn), not once per row.
    # The population is counted by the EMITTER, so the move from a MANUAL status column to a NO-SIGNAL one does not move
    # it - and a ledger written before that move is still counted, because the marker is what classifies the row. So it keeps a ceiling on the same ratchet - a script that starts reporting
    # NO-SIGNAL far more often than the tree did yesterday still reds, and a rise needs a named row and a reason - but the
    # number is a population, not a debt, and nothing in manual_reasons.json can bring it down.
    if nosig is not None:
        ns = sorted(row for row in nosig if row in ever_pass)
        ns_ceiling = ceilings.get('no_signal_capable')
        # A ROW THAT ENTERED THE POPULATION IS A DEFECT EVEN WHEN THE TOTAL DID NOT MOVE. One row regressing while
        # another retires leaves 576 where it was, and a count-only guard cannot see it. The recorded list is the
        # population on the day the ceiling was set, so membership is the question and the number is only the budget.
        ns_rows = ceilings.get('no_signal_rows')
        if ns_rows is not None:
            for row in ns:
                if row not in ns_rows:
                    bad.append('%s: can report NO-SIGNAL today and is not in the population the ceiling was set over '
                               '(%d row(s) then, %d now) - the total can stay where it is while one row regresses and '
                               'another retires, so the set is what this check has to read'
                               % (row, len(ns_rows), len(ns)))
        if counts is not None:
            counts['no_signal'] = len(ns)
            counts['no_signal_ceiling'] = ns_ceiling
        if ns_ceiling is None:
            # ONE DEFECT, NOT 576. The idiom above prints every row when its ceiling is unset, which is right for a
            # population small enough to name; here it would bury the rest of the report under a list nobody reads.
            bad.append('%d row(s) can report NO-SIGNAL and the ledger holds a device PASS for them, and no '
                       'no_signal_capable ceiling is recorded for that population in row_retirements.json'
                       % len(ns))
        elif len(ns) > ns_ceiling:
            bad.append('no-signal-capable rows with a device PASS rose from %d to %d: %d row(s) that capture and do not '
                       'judge appeared with nobody saying why the tree grew'
                       % (ns_ceiling, len(ns), len(ns) - ns_ceiling))
    if emitters is not None:
        found, vanished = unreachable_proofs(ledger, emitters, baseline, retirements)
        if counts is not None:
            counts['vanished'] = vanished
            counts['ceiling'] = ceiling
        # THE RATCHET: a fixed set of vanished rows is debt with a number on it, and only a RISE is a defect. Without this
        # the guard was red every night over the same 922 rows - a red nobody reads, which is worse than no guard.
        if ceiling is not None:
            # WITH A CEILING RECORDED, THE VANISHED ROWS ARE DEBT AND ONLY A RISE FAILS. Naming 922 ids by hand is a
            # decision nobody can make well, and forgiving "everything before today" would hide exactly the accidental
            # deletions this check exists for. The count prints, a retirement is how it comes down, and a row that
            # disappears without one raises the count and reds the night it happens.
            if vanished > ceiling:
                bad.append('vanished rows rose from %d to %d: %d row(s) the ledger proves and no script emits appeared '
                           'with no retirement - a row disappeared and nothing says it was meant to'
                           % (ceiling, vanished, vanished - ceiling))
        else:
            # NO CEILING, NO LENIENCY: every vanished row is a defect, which is the safe direction for a file that has
            # not been written yet.
            bad.extend(found)
    for row in sorted(reasons):
        if row not in manual:
            bad.append('%s: a reason is written for it but it is not a manual row today - drop the entry'
                       % row)
    return bad


def report(manual, ledger, reasons, emitters=None, baseline=None, retirements=None, ceilings=None, nosig=None,
           fail_workflows=None):
    counts = {}
    bad = defects(manual, ledger, reasons, emitters, baseline, retirements, ceilings, counts, nosig,
                  fail_workflows)
    if counts:
        print('vanished rows: %d of a recorded ceiling of %s - a PASS for a row no script emits any more, which a '
              'retirement entry is how to remove; only a rise is a defect'
              % (counts.get('vanished', 0), 'none' if (ceilings or {}).get('vanished') is None
                 else (ceilings or {})['vanished']))
        print('unexplained manual rows: %d of a recorded ceiling of %s - a resm row a human judges, with a device PASS '
              'in the ledger and no reason entry; a written reason in manual_reasons.json is how the number comes down, '
              'and only a rise is a defect. THE CEILING WAS 576 UNTIL 2026-12-23 AND THAT NUMBER WAS NEVER A COUNT OF '
              'MISSING REASONS: it counted this population and the NO-SIGNAL one below as one thing, because the reasons '
              'file it named had never existed. Read a red against this line, not against the old prose.'
              % (counts.get('unexplained', 0), 'none' if (ceilings or {}).get('manual_unexplained') is None
                 else (ceilings or {})['manual_unexplained']))
        print('no-signal-capable rows: %d of a recorded ceiling of %s - a row that captures and does not judge, with a '
              'device PASS in the ledger. Its reason is the writer contract in lib/rows.inc.sh, written once, not a '
              'per-row entry: this is a watched population, not debt, and only a rise is a defect'
              % (counts.get('no_signal', 0), 'none' if counts.get('no_signal_ceiling') is None
                 else counts.get('no_signal_ceiling')))
    for d in bad:
        print(d)
        row = d.split(':', 1)[0]
        if row in reasons and 'reason' in reasons[row]:
            print('    reason on file: %s' % reasons[row]['reason'])
    proven = sum(1 for recs in ledger.values() if any(v == 'PASS' for _, v, _, _ in recs))
    print('%d manual rows, %d ledger rows (%d with a PASS), %d reason entries, %d defect(s)'
          % (len(manual), len(ledger), proven, len([k for k in reasons if not k.startswith('_')]), len(bad)))
    return bad


def self_test():
    import tempfile
    ok = True

    def case(name, manual, ledger, reasons, want, emitters=None, baseline=None, retirements=None, ceiling=None,
             fails=None, rows=None, nosig=None, ns_count=None):
        nonlocal ok
        ceil = None if ceiling is None else {'vanished': ceiling}
        if rows is not None:
            ceil = ceil or {}
            ceil['no_signal_rows'] = rows
        if ns_count is not None:
            ceil = ceil or {}
            ceil['no_signal_capable'] = ns_count
        got = len(defects(manual, ledger, reasons, emitters, baseline, retirements, ceil, None, nosig, fails))
        good = got == want
        ok = ok and good
        print('%-58s %d defect(s), expected %d  %s' % (name, got, want, 'ok' if good else 'FAIL'))

    script = '#!/usr/bin/env bash\nresm() { echo "| $1 | $2 | MANUAL |" >> "$OUT/results.md"; }\nresm SP10 "split x git gutter"\n'
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, 'x_rows.sh'), 'w').write(script)
        found = manual_ids(d)
        print('%-58s %s' % ('scanner finds SP10', 'ok' if 'SP10' in found else 'FAIL'))
        ok = ok and 'SP10' in found

    # A PROSE PARENTHETICAL IS NOT AN EMISSION. This is the shape that produced an id called `failed` on the real tree:
    # a row's own text says "(prereq failed)", `prereq` forwards to a writer, and the reader took the next word for an id.
    prose = ('#!/usr/bin/env bash\n'
             'resm() { echo "| $1 | $2 | MANUAL |" >> "$OUT/results.md"; }\n'
             'prereq() { resm "$1" "$2"; }\n'
             'resm REAL1 "a row"\n'
             'resm R12PRE "needs ssh + the server (prereq failed)"\n')
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, 'p_rows.sh'), 'w').write(prose)
        got = set(manual_ids(d))
        good = 'REAL1' in got and 'R12PRE' in got and 'failed' not in got
        print('%-58s %s' % ('a prose parenthetical is not an emission',
                            'ok' if good else 'FAIL: %s' % sorted(got)))
        ok = ok and good

    # AND THE POSITIVE CONTROL: a call inside a command substitution is still an emission, so the fix above is narrow.
    subst = ('#!/usr/bin/env bash\n'
             'resm() { echo "| $1 | $2 | MANUAL |" >> "$OUT/results.md"; }\n'
             'resm SUB1 "a row"\n'
             'X=$(resm SUB2 "another")\n')
    with tempfile.TemporaryDirectory() as d:
        open(os.path.join(d, 's_rows.sh'), 'w').write(subst)
        got = set(manual_ids(d))
        good = 'SUB1' in got and 'SUB2' in got
        print('%-58s %s' % ('a call inside $( ) is still an emission',
                            'ok' if good else 'FAIL: %s' % sorted(got)))
        ok = ok and good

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
    # THE SWAP: one row enters the population while another leaves, so the total does not move. This is the case a count
    # cannot see, and the reason the recorded set exists beside it.
    case('a row that enters while another leaves is caught, total unchanged', {},
         {'SP10': [('2026-12-23T01:00:00Z', 'PASS', '3', 'artifact')],
          'SP11': [('2026-12-23T01:00:00Z', 'PASS', '3', 'artifact')]}, {}, 1,
         rows={'SP10': ['split_rows.sh:176']},
         nosig={'SP10': ['a.sh:1'], 'SP11': ['a.sh:2']}, ns_count=2)
    # A FAIL IS COLLECTED NOW, WHATEVER WORKFLOW WROTE IT. Only qa-gate runs on push, so a red from qa-multi, qa-matrix,
    # qa-rows or qa-maestro could not block a merge and nothing else read it: the check ran, caught a defect, and the
    # record sat in the ledger with no reader. These two cases are that rule and its boundary.
    case('a row whose newest record is a FAIL is collected', {},
         {'SP10': [('2026-12-23T01:00:00Z', 'FAIL', '2', 'artifact')]}, {}, 1,
         fails={('SP10', '2'): 'qa-rows'})
    case('and a later PASS clears it, because the newest record is what counts', {},
         {'SP10': [('2026-12-23T01:00:00Z', 'FAIL', '2', 'artifact'),
                   ('2026-12-23T02:00:00Z', 'PASS', '3', 'artifact')]}, {}, 0,
         {'SP10': ['split_rows.sh:176']}, fails={('SP10', '2'): 'qa-rows'})
    base = {'lsp_rows.sh'}
    em = {'R12-HOVER': ['lsp_rows.sh:116']}
    case('proven row whose only emitter is on the baseline', {}, ledger, {}, 1,
         {'SP10': ['lsp_rows.sh:116']}, base)
    case('proven row with a reachable emitter too', {}, ledger, {}, 0,
         {'SP10': ['lsp_rows.sh:116', 'split_rows.sh:176']}, base)
    case('proven row no script emits any more', {}, ledger, {}, 1, {}, base)
    # THE RETIREMENT PATH, BOTH DIRECTIONS. A deleted row's old PASS is history once the retirement names the day it left;
    # a retirement for a row a script still emits is a stale entry, and a PASS written after the retirement date is a row
    # asserted after it was gone. Without the first case the path could be dead and every night would still be red; without
    # the other two it could swallow anything.
    case('proven row retired before its PASS', {}, ledger, {}, 0, {},
         None, {'SP10': {'retired': '2026-12-02', 'reason': 'row deleted with its feature', 'owner': 'dev B'}})
    case('retirement older than the PASS', {}, ledger, {}, 1, {},
         None, {'SP10': {'retired': '2026-11-01', 'reason': 'row deleted with its feature', 'owner': 'dev B'}})
    case('retirement for a row a script still emits', {}, ledger, {}, 1,
         {'SP10': ['split_rows.sh:176']}, None,
         {'SP10': {'retired': '2026-12-02', 'reason': 'row deleted with its feature', 'owner': 'dev B'}})
    case('proven row on a reachable script', {}, ledger, {}, 0,
         {'SP10': ['lsp_rows.sh:116', 'split_rows.sh:176']}, base)
    # THE RATCHET, ALL THREE DIRECTIONS. At the ceiling the vanished rows are debt and print; above it a row disappeared
    # with no retirement, which is the night to catch; below it the ceiling is stale and can come down.
    case('vanished rows at the recorded ceiling', {}, ledger, {}, 0, {}, None, None, 1)
    case('vanished rows above the ceiling', {}, ledger, {}, 1, {}, None, None, 0)
    case('vanished rows below the ceiling, so it can come down', {}, ledger, {}, 0, {}, None, None, 5)
    # THE SECOND CEILING, THE SAME THREE DIRECTIONS, ITS OWN KEY. `case` builds only the vanished ceiling, so these pass
    # the dict directly: the point is that a retirement cannot pay for an unexplained manual and that the count is debt
    # until it rises.
    def case2(name, ceilings, want):
        nonlocal ok
        got = len(defects({'SP10': ['split_rows.sh:176']}, ledger, {}, None, None, None, ceilings))
        good = got == want
        ok = ok and good
        print('%-58s %d defect(s), expected %d  %s' % (name, got, want, 'ok' if good else 'FAIL'))
    case2('unexplained manual at its ceiling', {'manual_unexplained': 1}, 0)
    case2('unexplained manual above its ceiling', {'manual_unexplained': 0}, 1)
    case2('unexplained manual below its ceiling', {'manual_unexplained': 9}, 0)
    print('%s' % ('self-test passed' if ok else 'self-test FAILED'))
    return 0 if ok else 2


def enter_tree():
    """Make this script's own tree the working directory, so every path in this file means the same thing wherever the
    check is run from.

    WHY. Every default here was relative to the current directory, so a run from tools/qa - which is where every other
    self-test in that directory is run from - globbed tools/qa/tools/qa, found nothing, and printed "scanned 0 scripts
    ... 0 new" with exit status 0: an empty population and a clean one printed the same sentence, in the same words,
    with the same exit status. Run from anywhere else it judged whatever tree the caller happened to be standing in -
    a copy of tools/qa left under /tmp made one run read 124 scripts of a tree that is not this one and call it clean.

    tools/qa/apply_patch.sh compares a patched tree against a base tree by running these checks from two directories,
    and it compares their printed paths, so the answer has to be this script's tree AND the paths have to be written
    the way they were written before: relative to the tree root. Changing the working directory does both; rewriting
    the paths to absolute ones would have made every base-tree defect look new and refused every landing.
    """
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    if os.getcwd() != root:
        os.chdir(root)


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--ledger', default='tools/qa/ledger.jsonl')
    ap.add_argument('--reasons', default='tools/qa/manual_reasons.json')
    ap.add_argument('--baseline', default='tools/qa/unreachable_baseline.txt')
    ap.add_argument('--retirements', default='tools/qa/row_retirements.json')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--emit-ceiling', action='store_true',
                    help='print the population lists that belong beside the ceilings in row_retirements.json')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    enter_tree()
    # TWO POPULATIONS, TWO CEILINGS, ONE WORD FEWER. `manual` here is resm only - the writer whose contract says a
    # row needs a human or a screenshot judgement. resn, the capture-never-judge emitter, also writes MANUAL in the
    # status column, and counting the two together is what made this guard's 576 read as a count of missing reasons
    # when it was a count of NO-SIGNAL-capable rows: 576 of them, exactly the ceiling. They are judged apart from
    # here, each against its own ceiling, and the reasons file only ever answers for resm.
    # MIGRATION NOTE - READ THIS BEFORE RETIRING manual_ids INTO THE ONE CENSUS READER.
    #
    # "A row's verdict kind is a property of the emitter that wrote it, resolved statically from the script with includes
    # followed, never inferred from the ledger verdict - resm and resn both record MANUAL."
    #
    # That is the whole contract, and it is why the split above is not a manual_guard-local thing. In results.md and in the
    # ledger resm (row_cells.inc.sh:254) and resn (rows.inc.sh:41) are the same word, MANUAL, and resm also writes
    # NO-SIGNAL when a fresh start failed. A reader that starts from the artifact can therefore see one word for two things
    # and cannot tell a row a human must judge from one that captured and will be read later. Retire this function without
    # carrying the distinction and the two ceilings silently merge back into the single number they were split out of -
    # today's defect, reintroduced by a migration rather than by a person.
    #
    # THE READER ALREADY HAS THE MACHINERY, SO THE WORK IS SMALL. row_population_check.py:16 defines an emitter as any
    # function in the script whose body appends a ledger row into results.md, and emitter_names()/emitter_positions()
    # resolve that with includes followed. What the census does not carry is each emitter's verdict kind. That is ONE FIELD
    # ON THE EMITTER RECORD - assert / judge / capture - and every row that emitter writes inherits it. One field is a
    # day's work; a per-row computation is a rewrite, and it would have to redo the wrapper resolution this function does
    # by hand.
    #
    # THE NUMBERS ARE BRIDGES AND THE DISTINCTION IS NOT. 0 and 576 are dated facts about the ledger and will move as the
    # tree changes - that is what a ratchet is for. resm and resn meaning different things stays as long as both writers
    # exist. Key the two ceilings by writer kind, not by which module computed them, so the keys outlive this module; a
    # migrator who reads the ceilings as the contract will move the wrong thing.
    manual = manual_ids(a.scripts, ('resm',))
    nosig = manual_ids(a.scripts, ('resn',))
    if not manual:
        print('could not look: no manual rows under %s - the ledger is judged against the rows the scripts write, so '
              'an empty row set proves nothing about the ledger' % a.scripts, file=sys.stderr)
        return 2
    emitters = manual_ids(a.scripts, ALL)
    ledger = read_ledger(a.ledger)
    if a.emit_ceiling:
        # THE SET BESIDE THE NUMBER, PRINTED FOR THE FILE THAT HAS TO CARRY IT. The populations are ledger-dependent, so
        # they can only be computed where a ledger artifact is - which is the nightly job, not a clone. This prints the
        # block to paste into __ceiling__ rather than leaving whoever records it to write 576 ids by hand.
        ever = {row: recs for row, recs in ledger.items() if any(v == 'PASS' for _, v, _, _ in recs)}
        ns = sorted(row for row in nosig if row in ever)
        unexpl = sorted(row for row in manual if row in ever and row not in (reasons or {}))
        print(json.dumps({'no_signal_rows': ns, 'manual_unexplained_rows': unexpl}, indent=1))
        return 0
    reasons = read_reasons(a.reasons)
    retirements, ceiling = read_retirements(a.retirements)
    return 1 if report(manual, ledger, reasons, emitters, read_baseline(a.baseline), retirements, ceiling,
                       nosig, read_fail_workflows(a.ledger)) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
