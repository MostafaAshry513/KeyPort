#!/usr/bin/env python3
"""Every script the full gate runs has an entry that checks out: passed, or deferred with the run that proved it.

WHY. IM-OVERLAY joined the full gate at 6c9a77c (2026-12-07 17:22) and its first ever execution was inside a gate
(run 47963927077 on main 2d8989a), where it failed on a precondition it never established. A red in a gate reads as a
regression: it costs a night of everyone's trust in the colour and sends the search after a product bug that does not
exist. A row that has never passed on its own cannot be in the gate, because the gate's job is to say whether the tree
regressed, and a member with no prior pass has no baseline to regress from.

WHAT AN ENTRY HAS TO CARRY, and why each field is there rather than trusting a run's conclusion:
  script          the gate script the entry is about, and it must be one the gate actually runs.
  basis           "solo" = the cited run's job list was a single rows job for this script; "gate" = the pass came from
                  a full-gate run, which is what the eleven entries written on 2026-12-07 record. Entries dated from
                  2026-12-08 on must be "solo": the field then says what its name says.
  solo_jobs       for a solo entry, 1. A solo pass that ran more than one rows job is not a solo pass.
  row             "PASS", taken from the row text. A run's colour is not evidence: GATE_STRICT counts only `| FAIL |`
                  lines, so a dispatch whose row came back NO-SIGNAL exits green and would otherwise mint an entry for
                  a row that measured nothing.
  passing_run     the workflow run that passed the row.
  build_run       the APK build that run was passed against.
  script_sha256   the script as it stood when the entry was written. An entry that does not name its subject cannot
                  certify it: ime_overlay_rows.sh is rewritten in the very commit that adds its entry.
  deferred        the other state: {reason, run, date}, the run that proved the row cannot be driven on this image.
                  The check prints it - `deferred: <script> - <reason>, run <id>` - so the gap is visible in every
                  gate colour instead of being a row someone deleted to get a green.

WHAT IT ENFORCES, in both directions so the file cannot drift:
  - every script in the workflow's matrix has an entry (a new gate member with neither pass nor deferral fails, named);
  - every entry names a script the gate actually runs (an entry for a script that left the gate fails, named);
  - a passed entry has all of the fields above, with basis/row/script_sha256 that hold;
  - a deferred entry has a reason and the run that proved it, and is not also claiming a pass.

Usage: gate_entry_check.py [--workflow PATH] [--file PATH] [--scripts DIR] [--self-test]
"""
import argparse
import hashlib
import json
import os
import re
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
WORKFLOW = os.path.join(ROOT, ".github/workflows/qa-full-gate.yml")
ENTRIES = os.path.join(HERE, "gate_entry.json")
SCRIPTS = HERE

# From this date an entry may not call a full-gate pass a solo one. The eleven written on 2026-12-07 say "gate" and are
# true about themselves; relabelling history would take eleven dispatches and teach nothing.
SOLO_REQUIRED_FROM = "2026-12-08"


def gate_scripts(workflow):
    """The script list the gate's matrix declares, read from the workflow itself, never from a copy."""
    with open(workflow, encoding="utf-8") as f:
        text = f.read()
    m = re.search(r"^\s*script:\s*\[(.*?)\]\s*$", text, re.M)
    if not m:
        raise SystemExit("gate entry: %s has no `script: [...]` matrix line to read" % workflow)
    return [s.strip() for s in m.group(1).split(",") if s.strip()]


def sha256_of(path):
    try:
        with open(path, "rb") as f:
            return hashlib.sha256(f.read()).hexdigest()
    except OSError:
        return None


def load_entries(path):
    if not os.path.exists(path):
        return None, "gate entry: %s does not exist, so no gate member has an entry" % path
    try:
        with open(path, encoding="utf-8") as f:
            doc = json.load(f)
    except ValueError as e:
        return None, "gate entry: %s is not JSON (%s)" % (path, e)
    entries = doc.get("entries")
    if not isinstance(entries, list):
        return None, "gate entry: %s has no entries list" % path
    return entries, None


def check(workflow, path, scripts_dir=SCRIPTS, out=sys.stdout):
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
        by_script[s] = e
        d = e.get("deferred")
        if d is not None:
            if e.get("passing_run") or e.get("build_run"):
                problems.append("%s is marked deferred and also claims a passing run: a row is one or the other" % s)
            if not isinstance(d, dict) or not d.get("reason") or not d.get("run"):
                problems.append("%s is deferred without the reason and the run that proved it cannot be driven" % s)
            continue
        # A PASSED ENTRY: every field has to hold, and the row's own text is the evidence, not the run's colour.
        for field in ("passing_run", "build_run", "date", "basis", "row", "script_sha256"):
            if not e.get(field):
                problems.append("%s has no %s, so its pass cannot be traced to a row on a build" % (s, field))
        if e.get("row") and e["row"] != "PASS":
            problems.append("%s records row %r: only a PASS row may be entered, and a NO-SIGNAL dispatch exits green "
                            "without measuring anything" % (s, e["row"]))
        basis = e.get("basis")
        if basis and basis not in ("gate", "solo"):
            problems.append("%s has basis %r, which is neither 'gate' nor 'solo'" % (s, basis))
        if basis == "solo" and e.get("solo_jobs") != 1:
            problems.append("%s claims a solo pass but solo_jobs is %r: a solo pass is one rows job"
                            % (s, e.get("solo_jobs")))
        if basis == "gate" and str(e.get("date", "")) >= SOLO_REQUIRED_FROM:
            problems.append("%s is dated %s and claims a full-gate pass: from %s an entry has to come from a solo "
                            "dispatch" % (s, e.get("date"), SOLO_REQUIRED_FROM))
        want = e.get("script_sha256")
        got = sha256_of(os.path.join(scripts_dir, s))
        if want and got and want != got:
            problems.append("%s changed after its entry was recorded (%s now, %s in the entry): the entry certifies a "
                            "file that is not here any more" % (s, got[:12], str(want)[:12]))
        if want and got is None:
            problems.append("%s has an entry but no such script in %s" % (s, scripts_dir))
    missing = [s for s in scripts if s not in by_script]
    stale = [s for s in by_script if s not in scripts]
    for s in missing:
        problems.append("%s is in the gate and has no entry: pass it on a solo dispatch on a known build, or record "
                        "it deferred with the run that showed it cannot be driven" % s)
    for s in stale:
        problems.append("%s has an entry but the gate does not run it any more: remove its entry or put the script "
                        "back in the gate" % s)
    passed = [s for s in scripts if s in by_script and by_script[s].get("deferred") is None]
    deferred = [s for s in scripts if s in by_script and by_script[s].get("deferred") is not None]
    print("gate entry: %d of %d gate scripts have an entry that checks out (%d passed, %d deferred), %d with no record"
          % (len(passed) + len(deferred), len(scripts), len(passed), len(deferred), len(missing)), file=out)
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
    # The self-test needs real files to hash, so it writes its own two scripts.
    sd = os.path.join(d, "scripts")
    os.makedirs(sd)
    for name, body in (("a_rows.sh", "#!/bin/sh\necho a\n"), ("b_rows.sh", "#!/bin/sh\necho b\n")):
        with open(os.path.join(sd, name), "w", encoding="utf-8") as f:
            f.write(body)
    sha = {n: sha256_of(os.path.join(sd, n)) for n in ("a_rows.sh", "b_rows.sh")}

    def entry(script, **kw):
        base = {"script": script, "passing_run": 1, "build_run": 2, "date": "2026-12-08", "basis": "solo",
                "solo_jobs": 1, "row": "PASS", "script_sha256": sha[script]}
        base.update(kw)
        return base

    def write(name, entries):
        p = os.path.join(d, name)
        with open(p, "w", encoding="utf-8") as f:
            json.dump({"entries": entries}, f)
        return p

    cases = [
        ("complete", write("full.json", [entry("a_rows.sh"), entry("b_rows.sh")]), 0),
        ("one missing", write("short.json", [entry("a_rows.sh")]), 1),
        ("stale entry", write("stale.json", [entry("a_rows.sh"), entry("b_rows.sh"),
                                             {"script": "gone_rows.sh", "passing_run": 1, "build_run": 2,
                                              "date": "2026-12-07", "basis": "gate", "row": "PASS",
                                              "script_sha256": "0" * 64}]), 1),
        ("pass not traced", write("notrace.json", [entry("a_rows.sh", passing_run=None),
                                                   entry("b_rows.sh")]), 1),
        ("deferred ok", write("defer_ok.json", [entry("a_rows.sh"),
                                                {"script": "b_rows.sh", "deferred": {"reason": "not drivable",
                                                                                     "run": 7,
                                                                                     "date": "2026-12-08"}}]), 0),
        ("deferred and passed", write("defer_both.json", [entry("a_rows.sh"),
                                                          entry("b_rows.sh", deferred={"reason": "x", "run": 7})]), 1),
        ("deferred without run", write("defer_bare.json", [entry("a_rows.sh"),
                                                           {"script": "b_rows.sh",
                                                            "deferred": {"reason": "no run named"}}]), 1),
        ("row not PASS", write("rowfail.json", [entry("a_rows.sh"), entry("b_rows.sh", row="NO-SIGNAL")]), 1),
        ("gate basis dated today", write("gatebasis.json", [entry("a_rows.sh", basis="gate", solo_jobs=None),
                                                            entry("b_rows.sh")]), 1),
        ("solo with two jobs", write("solotwo.json", [entry("a_rows.sh", solo_jobs=2), entry("b_rows.sh")]), 1),
        ("script changed since", write("chg.json", [entry("a_rows.sh", script_sha256="1" * 64),
                                                    entry("b_rows.sh")]), 1),
        ("gate basis from yesterday", write("oldgate.json", [entry("a_rows.sh", basis="gate", solo_jobs=None,
                                                                   date="2026-12-07"), entry("b_rows.sh")]), 0),
    ]
    fails = 0
    import io
    for name, path, want in cases:
        buf = io.StringIO()
        got = check(wf, path, scripts_dir=sd, out=buf)
        ok = got == want
        print("%-26s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
        if not ok:
            fails += 1
            print(buf.getvalue())
    if fails:
        print("gate_entry_check self-test: %d of %d case(s) wrong" % (fails, len(cases)))
        return 1
    print("gate_entry_check self-test: %d of %d cases as expected" % (len(cases), len(cases)))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--workflow", default=WORKFLOW)
    ap.add_argument("--file", default=ENTRIES)
    ap.add_argument("--scripts", default=SCRIPTS)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    return check(a.workflow, a.file, a.scripts)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
