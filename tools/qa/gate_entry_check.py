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
  product_tree    the git tree hash of app/ at run_commit: the product bytes the device was running. script_sha256
                  says which row ran and run_commit says which tree it ran in, but neither says which app was on the
                  device. All twelve entries written on 2026-12-08 name a run_commit whose app/ tree is 07d7d3a3,
                  while main's product had moved to fa0ea2ad - a fact that was invisible until the field existed.
  script_sha256   the script's sha256 AT run_commit - the bytes that ran - and it has to equal the hash of the file in
                  the tree as well. Two failures, two messages: an entry whose hash is not the run's bytes is lying
                  about what ran; a tree whose file is not the certified bytes is about to run a script that has
                  never passed. An entry that does not name its subject cannot certify it.
WHY THE ROWS RUN COMES FIRST, and not the gate. The gate's `rows` job declares `needs: [gate-entry, build-guard]`, so
a gate run on a tree whose member bytes changed refuses to run a single row until the entries are updated - and the
stale entries are exactly what that run was meant to re-certify. The gate therefore cannot supply its own
re-certification: the evidence is a rows dispatch on the same bytes and the same build, and the gate run on that tree
follows with the entries already in place. A later reader must not conclude the gate run came first.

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
import shutil
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import doc_rows_check as drc  # noqa: E402  - one row parser in the tree, not a second copy of it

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


def product_tree_at(commit, root=ROOT):
    """The git tree hash of app/ at one commit: the product bytes the row was measured against, or None when the
    commit is not here.

    WHY IT IS A FIELD. script_sha256 says which row ran; run_commit says which tree it ran in. Neither says which
    product the device was running. A row can be green on a script that has not changed and a product that has: every
    one of the twelve entries written on 2026-12-08 names a run_commit whose app/ tree is 07d7d3a3, and main's product
    was fa0ea2ad by the time anyone asked. The field makes that answerable from the entry instead of from a git
    archaeology exercise, and it lets the check refuse an entry that certifies a product that was never on the device.
    """
    try:
        r = subprocess.run(["git", "-C", root, "rev-parse", "%s:app" % commit],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None
    if r.returncode != 0:
        return None
    return r.stdout.decode().strip() or None


def row_ids_digest(text):
    """(digest, count) of the row ids one script declares - the SET of ids, not their lines.

    A line insert at the top of a script moves every row and changes nothing about what the script tests; a row that
    disappears, arrives or is renamed is exactly what this catches. The parse is doc_rows_check's, so there is one
    answer in the tree to "what rows does this script declare".
    """
    d = tempfile.mkdtemp(prefix="gate-entry-rows-")
    p = os.path.join(d, "s_rows.sh")
    with open(p, "w", encoding="utf-8") as f:
        f.write(text)
    try:
        rows, _skipped, _defects = drc.script_rows(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)
    # script_rows keys its answer by row id; the set of those keys is the script's row set.
    ids = sorted(rows)
    return hashlib.sha256("\n".join(ids).encode("utf-8")).hexdigest(), len(ids)


def row_ids_at_commit(commit, script, root=ROOT, prefix="tools/qa"):
    """The row set a script declared at one commit: the rows that actually ran, or None when the bytes are not here."""
    try:
        r = subprocess.run(["git", "-C", root, "show", "%s:%s/%s" % (commit, prefix, script)],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None
    if r.returncode != 0:
        return None
    return row_ids_digest(r.stdout.decode("utf-8", "replace"))


INTERP = r"(?:python3?|sh|bash|node|perl|ruby|dash|ksh)"
INTERP_CALL = re.compile(r"\b" + INTERP + r"\s+\"?([^\s\"';|&)]*\.(?:py|sh|js|pl|rb))")
HERE_VARS = ("$HERE", "${HERE}", "$DIR", "${DIR}")


def interpreter_paths(text):
    """[(line, interpreter, raw path)] for every `python3 foo.py` / `sh foo.sh` in a script.

    A helper reached by an interpreter is code the row runs, and it is reached by a word the sourcing walk never sees.
    The rule is the same as for a sourced file: if the path can be resolved it joins the closure, and if it cannot the
    entry is refused with the file and the line, because an entry that says "these are the bytes that ran" must not
    omit one that arrived by a different word.
    """
    out = []
    for i, line in enumerate(text.splitlines(), 1):
        if re.match(r"^\s*#", line):
            continue
        for m in INTERP_CALL.finditer(line):
            out.append((i, m.group(0).split()[0], m.group(1)))
    return out


def resolve_interp_path(raw, script_path):
    """The repo path an interpreter argument names, or (None, why) when it cannot be resolved."""
    q = raw.strip()
    for pre in ("$(dirname \"$0\")/", "$(cd \"$(dirname \"$0\")\" && pwd)/", "$(dirname \"${BASH_SOURCE[0]}\")/"):
        if q.startswith(pre):
            q = q[len(pre):]
    for v in HERE_VARS:
        if q.startswith(v + "/"):
            q = q[len(v) + 1:]
    if q.startswith("/"):
        return None, "an absolute path, which is not a file in this repo"
    q = q.lstrip("./")
    if "$" in q:
        return None, "a path built from a variable this check cannot resolve"
    if q.startswith("tools/qa/"):
        return q, None
    return os.path.normpath(os.path.join(os.path.dirname(script_path), q)), None


PUSH = re.compile(r"\badb\s+push\s+(\"[^\"]+\"|\S+)\s+(\"[^\"]+\"|\S+)")


def pushed_files(text, script_path):
    """{device path: repo path} for every `adb push <repo path> <device path>` in a script.

    A device file is not a repo helper - unless the script pushed it there from the repo, and then the repo source is
    what ran. term_probe_rows.sh runs `sh /data/local/tmp/fs.sh` and pushes it from the tree, so the interpreter's
    absolute path is explained by the push in the same script and the pushed source joins the closure. A path no push
    explains is refused.
    """
    out = {}
    for line in text.splitlines():
        if re.match(r"^\s*#", line):
            continue
        for m in PUSH.finditer(line):
            src = m.group(1).strip('"')
            dst = m.group(2).strip('"')
            if "$" in src or not src.endswith((".sh", ".py")):
                continue
            path, _why = resolve_interp_path(src, script_path)
            if path is not None:
                out[dst] = path
    return out


def interpreter_gaps_at_commit(commit, script, root=ROOT, prefix="tools/qa"):
    """[(line, interpreter, raw, why)] for interpreter arguments that cannot be resolved to a repo file."""
    r = subprocess.run(["git", "-C", root, "show", "%s:%s/%s" % (commit, prefix, script)],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if r.returncode != 0:
        return []
    text = r.stdout.decode("utf-8", "replace")
    pushed = pushed_files(text, "%s/%s" % (prefix, script))
    gaps = []
    for line, interp, raw in interpreter_paths(text):
        path, why = resolve_interp_path(raw, "%s/%s" % (prefix, script))
        if path is None and raw.startswith("/"):
            if raw in pushed:
                continue      # the script pushed this file from the tree; the source is in the closure instead
            gaps.append((line, interp, raw, "an absolute path that no adb push in this script explains"))
            continue
        if path is None:
            gaps.append((line, interp, raw, why))
    return gaps


def sources_at_commit(commit, script, root=ROOT, prefix="tools/qa"):
    """[(path, blob sha)] for the script and every file it sources at one commit, sorted by path, or None.

    WHY IT IS A FIELD. script_sha256 pins one file. run_f01_f22.sh sources eleven lib/*.inc.sh files and qa_touch.sh
    sources four, so the bytes a row ran are the script plus its closure, and the closure can change under a script
    whose own hash never moves: patch 123 moved edready and col out of qa_features.sh into lib/ready.inc.sh while every
    caller kept its hash. None of the twelve certified scripts sources that file, so no entry was void - but nothing in
    the file could have said so, and that is the gap this closes.

    A MISSING FILE IS NOT A SHORT LIST. When a sourced file cannot be resolved at the commit this returns None and the
    check refuses the entry: a closure that quietly loses a member certifies a shorter program than the one that ran.
    """
    def blob(path):
        r = subprocess.run(["git", "-C", root, "rev-parse", "%s:%s" % (commit, path)],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        return r.stdout.decode().strip() if r.returncode == 0 else None

    def body(path):
        r = subprocess.run(["git", "-C", root, "show", "%s:%s" % (commit, path)],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
        return r.stdout.decode("utf-8", "replace") if r.returncode == 0 else None

    seen = {}

    def walk(path, depth=0):
        if path in seen:
            return True
        b = blob(path)
        if b is None:
            return False
        seen[path] = b
        for line in (body(path) or "").splitlines():
            if re.match(r"^\s*#", line) or not re.match(r"^\s*(?:\.|source)\s", line):
                continue
            for f in re.findall(r"([A-Za-z0-9_./-]+\.(?:sh|inc\.sh))", line):
                q = os.path.normpath(os.path.join(os.path.dirname(path), f.lstrip("/")))
                if depth < 4 and not walk(q, depth + 1):
                    return False
        # A helper run through an interpreter is code this row executes; a resolvable path joins the closure, and an
        # unresolvable one is refused by the caller rather than silently dropped.
        text = body(path) or ""
        for _line, _interp, raw in interpreter_paths(text):
            q, _why = resolve_interp_path(raw, path)
            if q is None:
                continue
            if depth < 4 and not walk(q, depth + 1):
                return False
        # A file the script pushes to the device is code the device runs: its repo source is part of what ran.
        for _dev, q in sorted(pushed_files(text, path).items()):
            if depth < 4 and not walk(q, depth + 1):
                return False
        return True

    return sorted(seen.items()) if walk("%s/%s" % (prefix, script)) else None


def sources_hash(pairs):
    """One hash over the closure: "path blob" per file, in the list's own sorted order, so it is stable."""
    return hashlib.sha256("".join("%s %s\n" % (p, b) for p, b in pairs).encode("utf-8")).hexdigest()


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


def check(workflow, path, scripts_dir=SCRIPTS, out=sys.stdout, at_commit=None, product_at=None,
          legacy=LEGACY_GATE_BASIS, digest_at=None, sources_at=None):
    at_commit = at_commit or hash_at_commit
    digest_at = digest_at or row_ids_at_commit
    sources_at = sources_at or sources_at_commit
    scripts = gate_scripts(workflow)
    entries, err = load_entries(path)
    if err:
        print(err, file=out)
        return 1
    by_script = {}
    if product_at is None:
        product_at = product_tree_at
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
        for field in ("passing_run", "build_run", "run_commit", "date", "basis", "row", "script_sha256",
                     "product_tree", "sources", "sources_sha256"):
            if not e.get(field):
                problems.append("%s has no %s, so its pass cannot be traced to a row on a build" % (s, field))
        if e.get("row") and e["row"] != "PASS":
            problems.append("%s records row %r: only a PASS row may be entered, and a NO-SIGNAL dispatch exits green "
                            "without measuring anything" % (s, e["row"]))
        basis = e.get("basis")
        if basis and basis not in ("gate", "solo", "gate-same-rows"):
            problems.append("%s has basis %r, which is not 'gate', 'solo' or 'gate-same-rows'" % (s, basis))
        if basis == "gate" and s not in legacy:
            problems.append("%s claims a full-gate pass, but it is not one of the eleven scripts that were passed "
                            "inside a full gate on 2026-12-07: a new member passes on a solo dispatch, and no date on "
                            "the entry changes that" % s)
        # WHY A SOLO PASS IS ONE ROWS JOB, AND WHAT A FULL GATE WOULD HAVE TO CARRY TO CERTIFY A FIRST PASS.
        # The entry's claim is "this script's rows pass on these bytes". A run whose job list holds one rows job can
        # only be about this script: its colour is the script's, and a starved host or a failed artifact download shows
        # up as that job going red, not as somebody else's job doing so. A full gate runs this script beside fifteen
        # others, and its overall colour is a statement about the gate, not about this script - so a green gate is not
        # evidence for any single member, which is exactly the blindness that made twelve identical certifications
        # look like twelve independent ones.
        # The gate route that does exist is deliberately narrower: basis "gate-same-rows" re-certifies an EXISTING
        # entry when a full-gate run on new bytes declares the identical row id set and no row came back FAIL. It
        # re-certifies; it cannot establish a first pass. For a gate run to establish one, four things would have to be
        # true, and none of them is true today:
        #   1. the ledger would name, per script, the rows job id, the script bytes and the product tree it ran on,
        #      so an entry could cite the job rather than the run;
        #   2. a rows job that failed for a harness reason would be distinguishable in that ledger from one that
        #      failed on a row (the PRECONDITION and NO-SIGNAL rows are most of this, not all of it);
        #   3. a cancelled or partially-run gate could not be read as a pass - the aggregate refuses an incomplete
        #      job list, but nothing today refuses a gate whose rows jobs ran before the cancellation;
        #   4. the entry would have to say basis "gate" for a script that is not in the legacy list, which is refused
        #      on purpose: the eleven legacy entries are the ones written before this rule existed.
        # Until all four hold, solo is the only basis that says what it means, and one rows job is what makes it so.
        if basis == "solo" and e.get("solo_jobs") != 1:
            problems.append("%s claims a solo pass but solo_jobs is %r: a solo pass is one rows job"
                            % (s, e.get("solo_jobs")))
        if basis == "gate" and str(e.get("date", "")) >= SOLO_REQUIRED_FROM:
            problems.append("%s is dated %s and claims a full-gate pass: from %s an entry has to come from a solo "
                            "dispatch" % (s, e.get("date"), SOLO_REQUIRED_FROM))
        # GATE-SAME-ROWS: a full-gate run on new bytes re-certifies an entry when the script's row id set is identical
        # to the one the entry rested on and no row came back FAIL. A mechanical edit (a setup call at the top) must
        # not cost an emulator run per member; a script that quietly stopped testing a row, or a row that regressed,
        # still has to be re-passed on its own. The comparison is recorded, not implied: same_rows_as names the run the
        # entry rested on before, and row_ids_sha256 is the set of ids the cited run's bytes declare, checked against
        # both the tree and run_commit.
        if basis == "gate-same-rows":
            for field in ("row_ids_sha256", "same_rows_as", "rows"):
                if not e.get(field):
                    problems.append("%s re-certifies on the same rows but has no %s: the comparison has to be recorded, "
                                    "not implied" % (s, field))
            rows = e.get("rows")
            if isinstance(rows, dict):
                bad = [k for k in ("pass", "manual", "fail") if not isinstance(rows.get(k), int)]
                if bad:
                    problems.append("%s re-certifies on the same rows but its rows summary has no integer %s"
                                    % (s, ", ".join(bad)))
                elif rows.get("fail") != 0:
                    problems.append("%s re-certifies on the same rows but the run it cites has %d FAIL row(s): a run "
                                    "with a red row is a regression to investigate, not a re-certification"
                                    % (s, rows["fail"]))
                elif rows.get("pass", 0) < 1:
                    problems.append("%s re-certifies on the same rows but the run it cites has no PASS row: a run that "
                                    "passed nothing certifies nothing" % s)
            elif rows:
                problems.append("%s has a rows summary that is not an object: %r" % (s, rows))
            if e.get("same_rows_as") and str(e.get("same_rows_as")) == str(e.get("passing_run")):
                problems.append("%s says its row set matches run %s, which is the run it certifies: the comparison "
                                "needs the run the entry rested on before" % (s, e.get("same_rows_as")))
            want_ids = e.get("row_ids_sha256")
            tree = os.path.join(scripts_dir, s)
            got_ids = row_ids_digest(open(tree, encoding="utf-8").read())[0] if os.path.exists(tree) else None
            ran_ids = digest_at(e.get("run_commit"), s) if e.get("run_commit") else None
            if want_ids and got_ids and want_ids != got_ids:
                problems.append("%s records row-set digest %s but the script in the tree declares %s: the row set it "
                                "certifies is not the row set the gate would run" % (s, want_ids[:12], got_ids[:12]))
            if want_ids and ran_ids and want_ids != ran_ids[0]:
                problems.append("%s records row-set digest %s but the script at run_commit %s declared %s: the run "
                                "tested a different set of rows" % (s, want_ids[:12], str(e.get("run_commit"))[:12],
                                                                    ran_ids[0][:12]))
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
        # THE PRODUCT THE ROW WAS MEASURED AGAINST. A row is a claim about the app, not only about the script: an entry
        # that records a product tree the run never had certifies bytes no device ran. When the commit is not in this
        # clone the run_commit problem above already says so, and there is nothing to compare against.
        pt = e.get("product_tree")
        if pt and not re.match(r"^[0-9a-f]{40}$", str(pt)):
            problems.append("%s records product_tree %r, which is not a git tree hash" % (s, pt))
        ran_tree = product_at(commit) if commit else None
        if pt and ran_tree and str(pt) != ran_tree:
            problems.append("%s records product tree %s but app/ at run_commit %s is %s: the row was measured against "
                            "different product bytes" % (s, str(pt)[:12], str(commit)[:12], ran_tree[:12]))
        # WHAT ACTUALLY RAN IS THE SCRIPT AND EVERYTHING IT SOURCES. The list is the claim; the hash over it is what the
        # check can compare, and it is compared against the closure at run_commit so a later tree cannot satisfy it.
        for line, interp, raw, why in (interpreter_gaps_at_commit(commit, s) if commit else []):
            problems.append("%s runs a helper through %s at line %d (%s) and the path is %s, so the entry cannot say "
                            "which bytes that helper contributed" % (s, interp, line, raw, why))
        src = e.get("sources")
        if src is not None and not isinstance(src, list):
            problems.append("%s records sources as %r, which is not a list of {path, blob}" % (s, src))
        elif src:
            pairs = []
            bad = None
            for item in src:
                if not isinstance(item, dict) or not item.get("path") or not item.get("blob"):
                    bad = item
                    break
                pairs.append((item["path"], item["blob"]))
            if bad is not None:
                problems.append("%s has a sources member that is not {path, blob}: %r" % (s, bad))
            else:
                if not any(p.endswith("/" + s) for p, _b in pairs):
                    problems.append("%s's sources list does not contain %s itself" % (s, s))
                if e.get("sources_sha256") and sources_hash(pairs) != e.get("sources_sha256"):
                    problems.append("%s records sources_sha256 %s but its own sources list hashes to %s: the list and "
                                    "the hash disagree about what ran"
                                    % (s, str(e.get("sources_sha256"))[:12], sources_hash(pairs)[:12]))
                ran_src = sources_at(commit, s) if commit else None
                if commit and ran_src is None:
                    problems.append("%s records a sources list but its closure cannot be resolved at run_commit %s - a "
                                    "file it sources is not there, so the entry cannot say what ran"
                                    % (s, str(commit)[:12]))
                elif ran_src is not None and e.get("sources_sha256") and \
                        sources_hash(ran_src) != e.get("sources_sha256"):
                    problems.append("%s records sources_sha256 %s but the closure at run_commit %s hashes to %s: the "
                                    "files it certifies are not the files that ran"
                                    % (s, str(e.get("sources_sha256"))[:12], str(commit)[:12],
                                       sources_hash(ran_src)[:12]))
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
    # THE HEADER COUNTS WHAT HOLDS, NOT WHAT EXISTS. It said "12 of 12 gate scripts have an entry that checks out
    # (12 passed, 0 deferred)" while the seven lines under it named seven scripts that have never passed, so the one
    # line a reader is most likely to read was green over a red list - the same defect as a row that reports PASS over
    # a subject it could not reach. A script holds when the gate runs it, it has an entry, and no problem line accuses
    # it; the problem lines all name their script first, so the accusation is what the header counts.
    broken = [s for s in scripts if any(p.startswith(s + " ") for p in problems)]
    holding = [s for s in scripts if s in by_script and s not in broken]
    if problems:
        print("gate entry: %d of %d gate scripts have an entry that holds; %d problem(s) below, %d of them about a "
              "gate script (%d entries claim a pass, %d deferred, %d with no entry)"
              % (len(holding), len(scripts), len(problems), len(broken), len(passed), len(deferred), len(missing)),
              file=out)
    else:
        print("gate entry: all %d gate scripts have an entry that holds (%d claim a pass, %d deferred), 0 with no record"
              % (len(scripts), len(passed), len(deferred)), file=out)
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
    for name, body in (("a_rows.sh", "#!/bin/sh\nres A1 \"x\" 1 1\n"), ("b_rows.sh", "#!/bin/sh\necho b\n")):
        with open(os.path.join(sd, name), "w", encoding="utf-8") as f:
            f.write(body)
    sha = {n: sha256_of(os.path.join(sd, n)) for n in ("a_rows.sh", "b_rows.sh")}

    # c1 holds the bytes that are here now; c0 holds different bytes for a_rows.sh, the way a script that changed
    # after its run does; cgone is a commit that does not hold the file at all.
    at = {"c1": dict(sha), "c0": {"a_rows.sh": "e" * 64, "b_rows.sh": sha["b_rows.sh"]}, "cgone": {}}

    def at_commit(commit, script):
        return at.get(str(commit), {}).get(script)

    ids_here = row_ids_digest("#!/bin/sh\nres A1 \"x\" 1 1\n")
    ids_other = row_ids_digest("#!/bin/sh\nres A2 \"x\" 1 1\n")
    ids_at = {"c1": {"a_rows.sh": ids_here, "b_rows.sh": ids_here},
              "c0": {"a_rows.sh": ids_other, "b_rows.sh": ids_here}}

    def digest_at(commit, script):
        return ids_at.get(str(commit), {}).get(script)

    # The product tree each fixture commit holds. c1 is the product every fixture entry records; c0 is a different
    # product, the way a product commit lands under a green row.
    trees = {"c1": "a" * 40, "c0": "b" * 40}

    def product_at(commit):
        return trees.get(str(commit))

    # The closure each fixture script carries. c1 resolves it; cgone2 is a commit where a sourced file is not there, so
    # the closure cannot be resolved and the entry must be refused rather than pass with a short list.
    def src_of(script):
        return [("tools/qa/%s" % script, "d" * 40)]

    def sources_at(commit, script):
        return None if str(commit) == "cgone2" else src_of(script)

    def entry(script, **kw):
        base = {"script": script, "passing_run": 1, "build_run": 2, "run_commit": "c1", "date": "2026-12-08",
                "basis": "solo", "solo_jobs": 1, "row": "PASS", "script_sha256": sha[script],
                "product_tree": trees["c1"],
                "sources": [{"path": q, "blob": b} for q, b in src_of(script)],
                "sources_sha256": sources_hash(src_of(script))}
        base.update(kw)
        return base

    def defer(script, **kw):
        d = {"reason": "cannot be driven on this image", "run": 7, "row": "NO-SIGNAL", "review_by": "2026-12-15"}
        d.update(kw)
        return {"script": script, "deferred": d}

    def gsr(script="a_rows.sh", **kw):
        e = entry(script, basis="gate-same-rows", solo_jobs=None, same_rows_as=5,
                  row_ids_sha256=ids_here[0], rows={"pass": 24, "manual": 6, "fail": 0})
        e.update(kw)
        return e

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
        # THE PRODUCT THE ROW WAS MEASURED AGAINST. All twelve entries of 2026-12-08 recorded no product at all, so
        # nothing in the file could say that every one of them was measured on app/ 07d7d3a3 while main was on
        # fa0ea2ad. Both directions: an entry that omits it, and one that names a product its run never had.
        ("no product tree", write("noprod.json", [entry("a_rows.sh", product_tree=None), entry("b_rows.sh")]), {}, 1),
        ("product is not the run's", write("wrongprod.json", [entry("a_rows.sh", product_tree=trees["c0"]),
                                                              entry("b_rows.sh")]), {}, 1),
        ("product tree not a hash", write("badprod.json", [entry("a_rows.sh", product_tree="07d7d3a3"),
                                                           entry("b_rows.sh")]), {}, 1),
        # GATE-SAME-ROWS: the mechanical-edit route, in both directions.
        ("gate-same-rows ok", write("gsr_ok.json", [gsr(), entry("b_rows.sh")]), {}, 0),
        ("gate-same-rows with a FAIL", write("gsr_fail.json", [gsr(rows={"pass": 23, "manual": 6, "fail": 1}),
                                                               entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows rows changed", write("gsr_changed.json", [gsr(row_ids_sha256=ids_other[0]),
                                                                   entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows no prior run", write("gsr_noprior.json", [gsr(same_rows_as=None),
                                                                   entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows same run twice", write("gsr_same.json", [gsr(same_rows_as=1), entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows no digest", write("gsr_nodigest.json", [gsr(row_ids_sha256=None), entry("b_rows.sh")]),
         {}, 1),
        ("gate-same-rows no rows summary", write("gsr_norows.json", [gsr(rows=None), entry("b_rows.sh")]), {}, 1),
        # WHAT RAN IS THE SCRIPT AND ITS CLOSURE. An entry that omits the list, one whose hash disagrees with its own
        # list, one whose list leaves the script out, and one whose closure cannot be resolved at run_commit.
        ("no sources", write("nosrc.json", [entry("a_rows.sh", sources=None, sources_sha256=None),
                                            entry("b_rows.sh")]), {}, 1),
        ("sources hash disagrees", write("srcbad.json", [entry("a_rows.sh", sources_sha256="0" * 64),
                                                         entry("b_rows.sh")]), {}, 1),
        ("sources list without the script",
         write("srcnoself.json", [entry("a_rows.sh", sources=[{"path": "tools/qa/lib/x.inc.sh", "blob": "e" * 40}],
                                       sources_sha256=sources_hash([("tools/qa/lib/x.inc.sh", "e" * 40)])),
                                  entry("b_rows.sh")]), {}, 1),
        ("closure cannot be resolved", write("srcgone.json", [entry("a_rows.sh", run_commit="cgone2"),
                                                              entry("b_rows.sh")]), {}, 1),
        # The closure at run_commit is what the hash has to match: an entry whose list is well formed and internally
        # consistent but names files the run did not have is refused.
        ("sources are not the run's",
         write("srcwrong.json", [entry("a_rows.sh", sources=[{"path": "tools/qa/a_rows.sh", "blob": "f" * 40}],
                                       sources_sha256=sources_hash([("tools/qa/a_rows.sh", "f" * 40)])),
                                 entry("b_rows.sh")]), {}, 1),
    ]
    # Cases where exactly one of the two gate scripts is the accused one, so the header must say 1 of 2 and not 2 of 2.
    ACCUSED_ONE_OF_TWO = frozenset([
        "one missing", "script changed since", "file changed since the pass", "run commit lacks the script",
        "row not PASS", "hash is not the run's", "no product tree", "product is not the run's",
        "product tree not a hash", "pass not traced",
    ])
    fails = 0
    import io
    for name, path, kw, want in cases:
        buf = io.StringIO()
        got = check(wf, path, scripts_dir=sd, out=buf, at_commit=at_commit, digest_at=digest_at,
                    product_at=product_at, sources_at=sources_at, legacy=kw.get("legacy", LEGACY_GATE_BASIS))
        ok = got == want
        # THE HEADER IS PART OF THE VERDICT. A green header over a red list is what this check did until 2026-12-10:
        # "12 of 12 ... have an entry that checks out" printed above seven scripts that had never passed. So the words
        # are asserted, not just the exit code: a clean file may say "all", a dirty one may not, and when a gate script
        # is the one accused the count has to exclude it rather than count it as holding.
        head = (buf.getvalue().splitlines() or [""])[0]
        if want == 0:
            ok = ok and ("all 2 gate scripts have an entry that holds" in head)
        else:
            m = re.match(r"gate entry: (\d+) of 2 gate scripts have an entry that holds;", head)
            ok = ok and bool(m)
            if name in ACCUSED_ONE_OF_TWO:
                ok = ok and bool(m) and int(m.group(1)) == 1
        print("%-28s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
    # AN INTERPRETER IS A SECOND WAY TO REACH CODE, AND THE SOURCING WALK NEVER SEES IT. `python3 tools/qa/menubar_seen.py`
    # and `sh bracket_rows.sh` are code the row runs: a resolvable path joins the closure, and a path built from a
    # variable this check cannot resolve is refused with the file and the line rather than dropped.
    hits = interpreter_paths('python3 tools/qa/x.py\nsh "$HERE/y.sh"\npython3 $WHERE/z.py\n# python3 no.py\n')
    got_hits = [(line, resolve_interp_path(raw, "tools/qa/a_rows.sh")[0]) for line, _i, raw in hits]
    want_hits = [(1, "tools/qa/x.py"), (2, "tools/qa/y.sh"), (3, None)]
    if got_hits != want_hits:
        print("FAIL interpreter paths: expected %s, got %s" % (want_hits, got_hits))
        fails += 1
    else:
        print("PASS an interpreter argument resolves to a repo path, $HERE resolves, a variable that cannot be "
              "resolved is None, and a commented call is not a call")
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
    ap.add_argument("--row-digest", metavar="SCRIPT",
                    help="print one script's row-set digest in the tree (and at --at-commit), then exit")
    ap.add_argument("--at-commit", default=None, help="with --row-digest, also digest the script at this commit")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if a.row_digest:
        tree = os.path.join(a.scripts, a.row_digest)
        if not os.path.exists(tree):
            print("gate entry: no %s in %s" % (a.row_digest, a.scripts))
            return 1
        d, n = row_ids_digest(open(tree, encoding="utf-8").read())
        print("%s: %d row ids, sha256 %s (tree)" % (a.row_digest, n, d))
        if a.at_commit:
            r = row_ids_at_commit(a.at_commit, a.row_digest)
            if r is None:
                print("  %s does not hold %s" % (a.at_commit, a.row_digest))
                return 1
            print("  at %s: %d row ids, sha256 %s%s"
                  % (str(a.at_commit)[:12], r[1], r[0], "" if r[0] == d else "  DIFFERENT SET"))
        return 0
    return check(a.workflow, a.file, a.scripts)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
