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
  run_commit      the commit the passing run checked out. A hash means nothing without it: four of the eleven entries
                  written on 2026-12-07 (gap_rows, pty_rows, tablet_rows, qa_touch) carried the hash of a file that
                  changed after that run, so they certified bytes that never ran.
  script_sha256   the script's sha256 AT run_commit - the bytes that ran - and it has to equal the hash of the file in
                  the tree as well. Two failures, two messages: an entry whose hash is not the run's bytes is lying
                  about what ran; a tree whose file is not the certified bytes is about to run a script that has
                  never passed. An entry that does not name its subject cannot certify it.
  deferred        the other state: {row: "NO-SIGNAL", reason, run, review_by}, the run that proved the row cannot be
                  driven on this image. A FAIL is not proof a row cannot be driven - it is a row that measured
                  something and did not like it - so only a NO-SIGNAL row may be deferred, and it carries the date the
                  deferral has to be revisited. The check prints it - `deferred: <script> - <reason>, run <id>, review
                  by <date>` - so the gap is visible in every gate colour instead of being a row someone deleted to
                  get a green.

WHAT IT ENFORCES, in both directions so the file cannot drift:
  - every script in the workflow's matrix has an entry (a new gate member with neither pass nor deferral fails, named);
  - every entry names a script the gate actually runs (an entry for a script that left the gate fails, named);
  - a passed entry has all of the fields above, with basis/row/run_commit/script_sha256 that hold;
  - basis "gate" belongs to the eleven names that were passed inside a full gate on 2026-12-07 and to nothing else:
    a backdated date on a new script cannot buy a skip of the solo rule;
  - a deferred entry has a reason and the run that proved it, and is not also claiming a pass.

Usage: gate_entry_check.py [--workflow PATH] [--file PATH] [--scripts DIR] [--self-test]
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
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

# The only scripts that may ever claim a full-gate pass: the eleven that were in the gate at run 47805820304 and whose
# entry says so. Without this list the rule is a date, and a date can be typed: a new script entered today with
# date "2026-12-07" would skip the solo requirement that exists to stop exactly that.
LEGACY_GATE_BASIS = frozenset([
    "gate_walk.sh", "gap_rows.sh", "bracket_rows.sh", "bar_clipboard_rows.sh", "pal_rail_rows.sh",
    "merged_flip_rows.sh", "completion_ime_rows.sh", "pty_rows.sh", "arabic_ime_rows.sh", "tablet_rows.sh",
    "qa_touch.sh",
])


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


def hash_at_commit(commit, script, root=ROOT, prefix="tools/qa"):
    """The script's sha256 as of one commit: the bytes the run actually executed, or None when they are not here."""
    try:
        r = subprocess.run(["git", "-C", root, "show", "%s:%s/%s" % (commit, prefix, script)],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None
    if r.returncode != 0:
        return None
    return hashlib.sha256(r.stdout).hexdigest()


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


def check(workflow, path, scripts_dir=SCRIPTS, out=sys.stdout, at_commit=None,
          legacy=LEGACY_GATE_BASIS):
    at_commit = at_commit or hash_at_commit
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
            elif d.get("row") != "NO-SIGNAL":
                # A FAIL is a row that measured something. It is not proof the row cannot be driven on this image, and
                # deferring it would file a red as a permanent excuse instead of a bug to fix.
                problems.append("%s is deferred on row %r: only a NO-SIGNAL row may be deferred, because a FAIL is not "
                                "proof that a row cannot be driven" % (s, d.get("row")))
            elif not re.match(r"^\d{4}-\d{2}-\d{2}$", str(d.get("review_by") or "")):
                problems.append("%s is deferred with no review-by date: a deferral that nobody revisits is a deleted "
                                "row with extra steps" % s)
            continue
        # A PASSED ENTRY: every field has to hold, and the row's own text is the evidence, not the run's colour.
        for field in ("passing_run", "build_run", "run_commit", "date", "basis", "row", "script_sha256"):
            if not e.get(field):
                problems.append("%s has no %s, so its pass cannot be traced to a row on a build" % (s, field))
        if e.get("row") and e["row"] != "PASS":
            problems.append("%s records row %r: only a PASS row may be entered, and a NO-SIGNAL dispatch exits green "
                            "without measuring anything" % (s, e["row"]))
        basis = e.get("basis")
        if basis and basis not in ("gate", "solo"):
            problems.append("%s has basis %r, which is neither 'gate' nor 'solo'" % (s, basis))
        if basis == "gate" and s not in legacy:
            problems.append("%s claims a full-gate pass, but it is not one of the eleven scripts that were passed "
                            "inside a full gate on 2026-12-07: a new member passes on a solo dispatch, and no date on "
                            "the entry changes that" % s)
        if basis == "solo" and e.get("solo_jobs") != 1:
            problems.append("%s claims a solo pass but solo_jobs is %r: a solo pass is one rows job"
                            % (s, e.get("solo_jobs")))
        if basis == "gate" and str(e.get("date", "")) >= SOLO_REQUIRED_FROM:
            problems.append("%s is dated %s and claims a full-gate pass: from %s an entry has to come from a solo "
                            "dispatch" % (s, e.get("date"), SOLO_REQUIRED_FROM))
        want = e.get("script_sha256")
        got = sha256_of(os.path.join(scripts_dir, s))
        if want and got is None:
            problems.append("%s has an entry but no such script in %s" % (s, scripts_dir))
        # The entry has to name the bytes that ran, at the commit the run checked out, and the tree has to still hold
        # them. Those are two different failures: a lie about the past, and a member whose current file has no pass.
        commit = e.get("run_commit")
        ran = at_commit(commit, s) if commit else None
        if commit and ran is None:
            problems.append("%s cites run_commit %s, which is not a commit here that holds %s: the entry cannot say "
                            "which bytes ran" % (s, str(commit)[:12], s))
        elif want and ran and want != ran:
            problems.append("%s records sha256 %s but the file at run_commit %s is %s: the entry certifies bytes that "
                            "never ran" % (s, str(want)[:12], str(commit)[:12], ran[:12]))
        if want and got and want != got:
            problems.append("%s is %s in the tree but %s passed: the gate would run a file that has never passed, so "
                            "re-pass it on a solo dispatch and record that run" % (s, got[:12], str(want)[:12]))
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
        print("  deferred: %s - %s, run %s, review by %s"
              % (s, d.get("reason"), d.get("run"), d.get("review_by") or "unset"), file=out)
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

    # c1 holds the bytes that are here now; c0 holds different bytes for a_rows.sh, the way a script that changed
    # after its run does; cgone is a commit that does not hold the file at all.
    at = {"c1": dict(sha), "c0": {"a_rows.sh": "e" * 64, "b_rows.sh": sha["b_rows.sh"]}, "cgone": {}}

    def at_commit(commit, script):
        return at.get(str(commit), {}).get(script)

    def entry(script, **kw):
        base = {"script": script, "passing_run": 1, "build_run": 2, "run_commit": "c1", "date": "2026-12-08",
                "basis": "solo", "solo_jobs": 1, "row": "PASS", "script_sha256": sha[script]}
        base.update(kw)
        return base

    def defer(script, **kw):
        d = {"reason": "cannot be driven on this image", "run": 7, "row": "NO-SIGNAL", "review_by": "2026-12-15"}
        d.update(kw)
        return {"script": script, "deferred": d}

    def write(name, entries):
        p = os.path.join(d, name)
        with open(p, "w", encoding="utf-8") as f:
            json.dump({"entries": entries}, f)
        return p

    cases = [
        ("complete", write("full.json", [entry("a_rows.sh"), entry("b_rows.sh")]), {}, 0),
        ("one missing", write("short.json", [entry("a_rows.sh")]), {}, 1),
        ("stale entry", write("stale.json", [entry("a_rows.sh"), entry("b_rows.sh"),
                                             {"script": "gone_rows.sh", "passing_run": 1, "build_run": 2,
                                              "date": "2026-12-07", "basis": "gate", "row": "PASS",
                                              "script_sha256": "0" * 64}]), {}, 1),
        ("pass not traced", write("notrace.json", [entry("a_rows.sh", passing_run=None),
                                                   entry("b_rows.sh")]), {}, 1),
        ("deferred ok", write("defer_ok.json", [entry("a_rows.sh"), defer("b_rows.sh")]), {}, 0),
        ("deferred and passed", write("defer_both.json", [entry("a_rows.sh"),
                                                          entry("b_rows.sh", deferred=defer("b_rows.sh")["deferred"])]),
          {}, 1),
        ("deferred without run", write("defer_bare.json", [entry("a_rows.sh"), defer("b_rows.sh", run=None)]), {}, 1),
        ("deferred on a FAIL row", write("defer_fail.json", [entry("a_rows.sh"), defer("b_rows.sh", row="FAIL")]),
         {}, 1),
        ("deferred without review-by", write("defer_noreview.json", [entry("a_rows.sh"),
                                                                     defer("b_rows.sh", review_by=None)]), {}, 1),
        ("row not PASS", write("rowfail.json", [entry("a_rows.sh"), entry("b_rows.sh", row="NO-SIGNAL")]), {}, 1),
        ("gate basis dated today", write("gatebasis.json", [entry("a_rows.sh", basis="gate", solo_jobs=None),
                                                            entry("b_rows.sh")]), {}, 1),
        ("solo with two jobs", write("solotwo.json", [entry("a_rows.sh", solo_jobs=2), entry("b_rows.sh")]), {}, 1),
        ("script changed since", write("chg.json", [entry("a_rows.sh", script_sha256="1" * 64),
                                                    entry("b_rows.sh")]), {}, 1),
        ("gate basis from yesterday", write("oldgate.json", [entry("a_rows.sh", basis="gate", solo_jobs=None,
                                                                   date="2026-12-07"), entry("b_rows.sh")]),
         {"legacy": frozenset(["a_rows.sh"])}, 0),
        # The rule the eleven legacy names exist for: a new script with a backdated date does not get the exemption.
        ("backdated new script", write("backdate.json", [entry("a_rows.sh"), entry("b_rows.sh", basis="gate",
                                                                                  solo_jobs=None, date="2026-12-07")]),
         {"legacy": frozenset(["a_rows.sh"])}, 1),
        # The hash is the bytes at run_commit, not the bytes in the tree: an entry that carries the tree's hash for a
        # run that executed different bytes certifies something that never ran.
        ("hash is not the run's", write("notrun.json", [entry("a_rows.sh", script_sha256="2" * 64),
                                                        entry("b_rows.sh")]), {}, 1),
        ("file changed since the pass", write("since.json", [entry("a_rows.sh", run_commit="c0",
                                                                   script_sha256="e" * 64),
                                                             entry("b_rows.sh")]), {}, 1),
        ("run commit lacks the script", write("nocommit.json", [entry("a_rows.sh", run_commit="cgone"),
                                                                entry("b_rows.sh")]), {}, 1),
    ]
    fails = 0
    import io
    for name, path, kw, want in cases:
        buf = io.StringIO()
        got = check(wf, path, scripts_dir=sd, out=buf, at_commit=at_commit,
                    legacy=kw.get("legacy", LEGACY_GATE_BASIS))
        ok = got == want
        print("%-28s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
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
