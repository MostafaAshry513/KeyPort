#!/usr/bin/env python3
"""Every script the full gate runs has passed once on a targeted dispatch, recorded in gate_entry.json.

WHY. IM-OVERLAY joined the full gate at 6c9a77c (2026-12-07 17:22) and its first ever execution was inside a gate
(run 47963927077 on main 2d8989a), where it failed on a precondition it never established. A red in a gate reads as a
regression: it costs a night of everyone's trust in the colour and sends the search after a product bug that does not
exist. A row that has never passed on its own cannot be in the gate, because the gate's job is to say whether the tree
regressed, and a member with no prior pass has no baseline to regress from.

WHAT IT ENFORCES, in both directions so the file cannot drift:
  - every script in the workflow's matrix has an entry (a new gate member without a pass fails, named);
  - every entry names a script the gate actually runs (an entry for a script that left the gate fails, named);
  - every entry carries the passing run id, the build run id it was proven on, and the date.

A member that cannot be driven on this image is DEFERRED rather than absent: its entry names the run that proved it
cannot be driven and the reason, and the gate prints it in its own output (`deferred: <script> - <reason>, run <id>`)
so the coverage gap is visible in every gate colour instead of being a row someone quietly deleted to get a green.
A deferred row that later passes must drop the deferral and carry its passing run; both at once is a contradiction.

The record is written when a targeted dispatch passes, and it names the run so the claim is checkable: `passing_run`
is the workflow run that passed and `build_run` is the APK it was passed against.

Usage: gate_entry_check.py [--workflow PATH] [--file PATH] [--self-test]
"""
import argparse
import json
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
WORKFLOW = os.path.join(ROOT, ".github/workflows/qa-full-gate.yml")
ENTRIES = os.path.join(HERE, "gate_entry.json")


def gate_scripts(workflow):
    """The script list the gate's matrix declares, read from the workflow itself, never from a copy."""
    with open(workflow, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r"^\s*script:\s*\[(.*?)\]\s*$", text, re.M)
    if not m:
        raise SystemExit("gate entry: %s has no `script: [...]` matrix line to read" % workflow)
    return [s.strip() for s in m.group(1).split(",") if s.strip()]


def load_entries(path):
    if not os.path.exists(path):
        return None, "gate entry: %s does not exist, so no gate member has a recorded passing run" % path
    try:
        with open(path, encoding="utf-8") as f:
            doc = json.load(f)
    except ValueError as e:
        return None, "gate entry: %s is not JSON (%s)" % (path, e)
    entries = doc.get("entries")
    if not isinstance(entries, list):
        return None, "gate entry: %s has no entries list" % path
    return entries, None


def check(workflow, path, out=sys.stdout):
    scripts = gate_scripts(workflow)
    entries, err = load_entries(path)
    if err:
        print(err, file=out)
        return 1
    by_script = {}
    problems = []
    for e in entries:
        if not isinstance(e, dict):
            problems.append("an entry is not an object: %r" % (e,))
            continue
        s = e.get("script")
        if not s:
            problems.append("an entry names no script: %r" % (e,))
            continue
        d = e.get("deferred")
        if d is not None:
            if e.get("passing_run") or e.get("build_run"):
                problems.append("%s is marked deferred and also claims a passing run: a row is one or the other"
                                % s)
            if not isinstance(d, dict) or not d.get("reason") or not d.get("run"):
                problems.append("%s is deferred without the reason and the run that proved it cannot be driven"
                                % s)
            by_script[s] = e
            continue
        for field in ("passing_run", "build_run", "date"):
            if not e.get(field):
                problems.append("%s has no %s, so its pass cannot be traced to a run" % (s, field))
        by_script[s] = e
    missing = [s for s in scripts if s not in by_script]
    stale = [s for s in by_script if s not in scripts]
    for s in missing:
        problems.append("%s is in the gate and has no recorded passing run: dispatch it on its own on a known build "
                        "first, then add its entry to tools/qa/gate_entry.json" % s)
    for s in stale:
        problems.append("%s has a recorded passing run but the gate does not run it any more: remove its entry or "
                        "put the script back in the gate" % s)
    passed = [s for s in scripts if s in by_script and by_script[s].get("deferred") is None]
    deferred = [s for s in scripts if s in by_script and by_script[s].get("deferred") is not None]
    print("gate entry: %d of %d gate scripts have a recorded passing run, %d deferred, %d with no record"
          % (len(passed), len(scripts), len(deferred), len(missing)), file=out)
    for s in deferred:
        d = by_script[s]["deferred"]
        print("  deferred: %s - %s, run %s" % (s, d.get("reason"), d.get("run")), file=out)
    for p in problems:
        print("  " + p, file=out)
    return 1 if problems else 0


SELFTEST_WF = """jobs:
  rows:
    strategy:
      matrix:
        script: [a_rows.sh, b_rows.sh]
    runs-on: ubuntu-latest
"""


def self_test():
    d = tempfile.mkdtemp(prefix="gate-entry-selftest-")
    wf = os.path.join(d, "wf.yml")
    with open(wf, "w", encoding="utf-8") as f:
        f.write(SELFTEST_WF)
    full = os.path.join(d, "full.json")
    with open(full, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "passing_run": 3, "build_run": 2, "date": "2026-12-08"}]}, f)
    short = os.path.join(d, "short.json")
    with open(short, "w", encoding="utf-8") as f:
        json.dump({"entries": [{"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"}]}, f)
    stale = os.path.join(d, "stale.json")
    with open(stale, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "passing_run": 3, "build_run": 2, "date": "2026-12-08"},
            {"script": "gone_rows.sh", "passing_run": 4, "build_run": 2, "date": "2026-12-08"}]}, f)
    notrace = os.path.join(d, "notrace.json")
    with open(notrace, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "passing_run": 3, "build_run": 2, "date": "2026-12-08"}]}, f)
    defer_ok = os.path.join(d, "defer_ok.json")
    with open(defer_ok, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "deferred": {"reason": "cannot be driven on this image", "run": 7,
                                                 "date": "2026-12-08"}}]}, f)
    defer_both = os.path.join(d, "defer_both.json")
    with open(defer_both, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "passing_run": 3, "build_run": 2, "date": "2026-12-08",
             "deferred": {"reason": "x", "run": 7}}]}, f)
    defer_bare = os.path.join(d, "defer_bare.json")
    with open(defer_bare, "w", encoding="utf-8") as f:
        json.dump({"entries": [
            {"script": "a_rows.sh", "passing_run": 1, "build_run": 2, "date": "2026-12-08"},
            {"script": "b_rows.sh", "deferred": {"reason": "no run named"}}]}, f)
    fails = 0
    import io
    for name, path, want in (("complete", full, 0), ("one missing", short, 1), ("stale entry", stale, 1),
                             ("pass not traced", notrace, 1), ("deferred ok", defer_ok, 0),
                             ("deferred and passed", defer_both, 1), ("deferred without run", defer_bare, 1)):
        buf = io.StringIO()
        got = check(wf, path, out=buf)
        ok = got == want
        print("%-16s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
        if not ok:
            fails += 1
            print(buf.getvalue())
    if fails:
        print("gate_entry_check self-test: %d case(s) wrong" % fails)
        return 1
    print("gate_entry_check self-test: 7 of 7 cases as expected")
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--workflow", default=WORKFLOW)
    ap.add_argument("--file", default=ENTRIES)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return check(a.workflow, a.file)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
