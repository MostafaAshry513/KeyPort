#!/usr/bin/env python3
"""A line at the start of the collection and a line at the end, so a night that died is not a night that never fired.

WHY THIS EXISTS, STATED PLAINLY BECAUSE IT WAS ASSUMED FOR TOO LONG
    A collection that never fires and a collection that fires and dies look identical from outside: no new records, no
    commit, nothing on the branch. On 21 Dec the pipeline was read as stopped for a day on exactly that evidence, and the
    first thing that could be said about it was that the two cases could not be told apart. This file is the smallest
    thing that tells them apart, and it has to be written BEFORE the collect step: a heartbeat written after a
    successful collection is a heartbeat that is absent in precisely the case it exists for.

WHAT IT WRITES, ONE JSON OBJECT PER LINE, APPENDED AND NEVER REWRITTEN
    {"event": "start", "run": "<id>", "ts": "<utc>", "sha": "<commit>", "days": N}
    {"event": "phase", "run": "<id>", "ts": "<utc>", "phase": "<name>", "outcome": "success|failure|skipped"}
    {"event": "end",   "run": "<id>", "ts": "<utc>", "outcome": "success|failed|stopped", "records": N, "phases": "a,b"}
    A start with no end for the same run is a night that died, and the last line before the stop says how far it got.
    A PHASE LINE PER PHASE, because the end line recorded the COLLECT step's outcome and nothing else: on 22 Dec the
    collection succeeded and the guard behind it failed, so the branch carried {"outcome": "success"} for a night that
    collected nothing useful and a red run. The end line names the phases the run will attempt, and a phase it names with
    no phase line of its own is a hole rather than a silence - the absence is asserted, which is the only thing that makes
    an absence a signal.
    A date with no start at all is a schedule that did not fire. Both, plus a row commit, is a normal night.

USAGE
    ledger_heartbeat.py start --file F --run R [--sha S] [--days N]
    ledger_heartbeat.py phase --file F --run R --phase NAME --outcome O
    ledger_heartbeat.py end   --file F --run R --outcome O [--records N] [--phases a,b]
    ledger_heartbeat.py read  --file F          the nights, as the reader sees them
    ledger_heartbeat.py --self-test
"""
import datetime
import json
import os
import sys


def append(path, event, run, ts=None, **extra):
    """One line, appended and flushed: a process killed after this call leaves the line on disk."""
    rec = {"event": event, "run": str(run), "ts": ts or datetime.datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")}
    for k, v in extra.items():
        if v is not None:
            rec[k] = v
    os.makedirs(os.path.dirname(os.path.abspath(path)) or ".", exist_ok=True)
    with open(path, "a", encoding="utf-8") as f:
        f.write(json.dumps(rec, sort_keys=True) + "\n")
        f.flush()
        os.fsync(f.fileno())
    return rec


def read(path):
    """Every heartbeat line, in file order. A line that is not JSON is kept as {'event': 'unreadable'}."""
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            line = line.strip()
            if not line:
                continue
            try:
                out.append(json.loads(line))
            except ValueError:
                out.append({"event": "unreadable", "raw": line[:120]})
    return out


def nights(lines):
    """[(date, [start lines], [end lines])] in file order, one entry per date any line names."""
    order, by = [], {}
    for rec in lines:
        ts = str(rec.get("ts") or "")
        day = ts[:10]
        if day not in by:
            by[day] = ([], [])
            order.append(day)
        if rec.get("event") == "start":
            by[day][0].append(rec)
        elif rec.get("event") == "end":
            by[day][1].append(rec)
    return [(d, by[d][0], by[d][1]) for d in order]


def phases_of(lines, run):
    """{phase: [lines]} for one run, so a phase the end line names can be looked for rather than assumed."""
    out = {}
    for rec in lines:
        if rec.get("event") == "phase" and str(rec.get("run")) == str(run):
            out.setdefault(str(rec.get("phase") or "?"), []).append(rec)
    return out


def ended(start, ends):
    """Whether this run's start line has an end line - the whole property, in one comparison.

    The file exists to tell a collection that did not fire from one that fired and died, and this is the line that does
    it. Written as a comparison so the mutation harness can invert it: inverted, every start counts as ended, a night
    that died reads as a normal night, and the self-test's "started and never ended" case goes red - which is the only
    thing that shows this property can fail.
    """
    return len([e for e in ends if e.get("run") == start.get("run")]) != 0


def problems(lines):
    """What the heartbeat says is wrong, one sentence each. Empty means every night it names started and ended."""
    out = []
    for day, starts, ends in nights(lines):
        if not starts:
            out.append("%s has an end line and no start line: a collection that finished without recording that it "
                       "began cannot be told from one that never ran" % day)
            continue
        started = {s.get("run") for s in starts}
        ended_runs = {e.get("run") for e in ends}
        for start in starts:
            if ended(start, ends):
                continue
            run = start.get("run")
            last = start
            out.append("%s run %s started at %s and never ended: the collection died after it began, which is the "
                       "case a heartbeat written at the end cannot report" % (day, run, last.get("ts")))
        for run in sorted(ended_runs - started):
            out.append("%s run %s ended without a start line" % (day, run))
        # A PHASE THE END LINE NAMES AND NOTHING RECORDED IS A HOLE. This is the line that would have caught 22 Dec: the
        # end line said success because it carried the collect step's outcome, and the guard behind it failed with
        # nothing on the branch to say so.
        for end in ends:
            named = str(end.get("phases") or "")
            if not named:
                continue
            got = phases_of(lines, end.get("run"))
            for want in [p.strip() for p in named.split(",") if p.strip()]:
                if want not in got:
                    out.append("%s run %s names phase %r and recorded no phase line for it: that phase did not report, "
                               "and an unreported phase reads as success unless it is asserted"
                               % (day, end.get("run"), want))
    return out


def self_test():
    import tempfile
    d = tempfile.mkdtemp()
    p = os.path.join(d, "hb.jsonl")
    cases = []
    append(p, "start", "1", ts="2026-12-21T02:23:00Z", days=2)
    append(p, "end", "1", ts="2026-12-21T02:31:00Z", outcome="success", records=3241)
    cases.append(("a night with a start and an end has nothing wrong", problems(read(p)), []))
    append(p, "start", "2", ts="2026-12-22T02:23:00Z")
    got = problems(read(p))
    cases.append(("a start with no end is a collection that died",
                  bool(got) and "died after it began" in got[0], True))
    append(p, "end", "3", ts="2026-12-23T02:31:00Z", outcome="success", records=1)
    got = problems(read(p))
    cases.append(("an end with no start is reported", any("no start line" in g for g in got), True))
    # THE POINT OF WRITING THE START LINE FIRST: the process is killed between the two appends, and what survives is
    # still evidence that it began.
    p2 = os.path.join(d, "killed.jsonl")
    append(p2, "start", "9", ts="2026-12-24T02:23:00Z")
    cases.append(("a collection killed after the start line still says it began",
                  "9" in " ".join(problems(read(p2))), True))
    # A PHASE THE END LINE NAMES AND NOTHING RECORDED IS THE 22 DEC SHAPE: collection succeeded, the guard behind it
    # failed, and the branch said success. Both directions are held here - the phase line present is clean, absent is a
    # hole - because a rule that only ever sees its passing case cannot show it can fail.
    p3 = os.path.join(d, "phase.jsonl")
    append(p3, "start", "10", ts="2026-12-25T02:23:00Z")
    append(p3, "phase", "10", ts="2026-12-25T02:24:00Z", phase="collect", outcome="success")
    append(p3, "phase", "10", ts="2026-12-25T02:25:00Z", phase="guard", outcome="failure")
    append(p3, "end", "10", ts="2026-12-25T02:26:00Z", outcome="success", phases="collect,guard")
    cases.append(("every phase the end line names has its own line, so nothing is missing",
                  problems(read(p3)), []))
    p4 = os.path.join(d, "phase-hole.jsonl")
    append(p4, "start", "11", ts="2026-12-26T02:23:00Z")
    append(p4, "phase", "11", ts="2026-12-26T02:24:00Z", phase="collect", outcome="success")
    append(p4, "end", "11", ts="2026-12-26T02:26:00Z", outcome="success", phases="collect,guard")
    got = problems(read(p4))
    cases.append(("a named phase with no line is a hole, and it is named",
                  any("names phase 'guard'" in g for g in got), True))

    bad = 0
    for name, got, want in cases:
        if got == want:
            print("  ok   %s" % name)
        else:
            print("  FAIL %s (got %r, want %r)" % (name, got, want))
            bad += 1
    print("ledger heartbeat self-test: %d passed, %d failed" % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if "--self-test" in argv:
        return self_test()
    if not argv:
        print("ledger_heartbeat: a command is required (start, end, read)", file=sys.stderr)
        return 2

    def opt(name, default=None):
        return argv[argv.index(name) + 1] if name in argv and argv.index(name) + 1 < len(argv) else default

    cmd, path, run = argv[0], opt("--file"), opt("--run")
    if cmd in ("start", "end") and (not path or not run):
        print("ledger_heartbeat: %s needs --file and --run" % cmd, file=sys.stderr)
        return 2
    if cmd == "start":
        append(path, "start", run, sha=opt("--sha"), days=opt("--days"))
        print("ledger heartbeat: started, run %s" % run)
        return 0
    if cmd == "phase":
        name = opt("--phase")
        if not name:
            print("ledger_heartbeat: phase needs --phase NAME", file=sys.stderr)
            return 2
        append(path, "phase", run, phase=name, outcome=opt("--outcome", "success"))
        print("ledger heartbeat: phase %s ended, run %s" % (name, run))
        return 0
    if cmd == "end":
        append(path, "end", run, outcome=opt("--outcome", "success"), records=opt("--records"),
               phases=opt("--phases"))
        print("ledger heartbeat: ended, run %s" % run)
        return 0
    if cmd == "read":
        if not path:
            print("ledger_heartbeat: read needs --file", file=sys.stderr)
            return 2
        lines = read(path)
        for day, starts, ends in nights(lines):
            print("%s  %d start(s)  %d end(s)" % (day, len(starts), len(ends)))
        bad = problems(lines)
        for b in bad:
            print("  RED %s" % b)
        print("ledger heartbeat: %d night(s), %d problem(s)" % (len(nights(lines)), len(bad)))
        return 1 if bad else 0
    print("ledger_heartbeat: unknown command %s" % cmd, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
