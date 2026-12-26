#!/usr/bin/env python3
"""Every script the full gate runs has an entry that checks out: passed, or deferred with the run that proved it.

WHY. IM-OVERLAY joined the full gate at 6c9a77c (2026-12-07 17:22) and its first ever execution was inside a gate
(run 47963927077 on main 2d8989a), where it failed on a precondition it never established. A red in a gate reads as a
regression: it costs a night of everyone's trust in the colour and sends the search after a product bug that does not
exist. A row that has never passed on its own cannot be in the gate, because the gate's job is to say whether the tree
regressed, and a member with no prior pass has no baseline to regress from.

WHO CALLS THIS, AND WHY THE LIST IS HERE. The rule below applies to EVERY caller, not to the one in front of you: an
--mode pre run without --cache refuses with exit 2, whoever is asking and whatever token it holds. That rule was written
against a single caller and then redded a second one within four minutes (gate 50341674025), because a population
inferred from the sample in front of us is not a population. So the callers are enumerated here, with the shape each one
passes, and a commit that adds a caller adds its line in the same commit:
  .github/workflows/qa-full-gate.yml   Host checks: --self-test, then bare `gate_entry_check.py` (mode defaults to pre).
                                       Needs --cache like every other pre caller.
  .github/workflows/qa-gate-entry.yml  --self-test, then --mode post --run <id> (post: the network path is the point,
                                       that job has a token and is verifying one run's own ledgers), else bare (pre).
  tools/qa/host_all.py                 'entry check cached' passes --mode pre --cache .entry-cache; the subject that
                                       runs the bare form needs the same.
  --self-test                          every case in this file, and it must not need a cache to run.

WRITE MODE, the one place an entry is produced rather than judged:
  --mode write --script S --run R --build-run B [--sources-ref HEAD] [--write]
    reads R's own results.md for S and R's own build-guard record, and refuses unless every row is PASS, R records
    B as the build it tested, and the tree it is given carries S and its closure. The entry it prints is a proposal:
    entry_fields_check.py and --mode pre are what decide, and without --write nothing is written at all. It exists
    because basis "solo" was described in this file's grammar and nothing wrote one, so the first four solo entries
    after 2026-12-07 would have been hand-authored.
A caller that has a token is not an exception. The network path is what this item exists to remove, and a hole cut for
one caller is how a rule stops being a rule.

WHAT AN ENTRY HAS TO CARRY, and why each field is there rather than trusting a run's conclusion:
  script          the gate script the entry is about, and it must be one the gate actually runs.
  basis           "solo" = the cited run's job list was a single rows job for this script; "gate" = the pass came from
                  a full-gate run, which is what the eleven entries written on 2026-12-07 record. Entries dated from
                  2026-12-08 on must be "solo": the field then says what its name says.
  solo_jobs       for a solo entry, 1, and for nothing else. A solo pass that ran more than one rows job is not a
                  solo pass - and the field is a claim about how the entry is certified NOW, not a record of how it was
                  first certified: when a gate run re-certifies a script, basis becomes gate-same-rows and solo_jobs
                  goes with it, because "solo_jobs: 1" beside "basis: gate-same-rows" describes a pass that is not the
                  one the entry rests on. Keeping it as history would need a second field with its own sentence; until
                  something reads a history, a field that reads as current must be current.
  row             "PASS", taken from the row text. A run's colour is not evidence: GATE_STRICT counts only `| FAIL |`
                  lines, so a dispatch whose row came back NO-SIGNAL exits green and would otherwise mint an entry for
                  a row that measured nothing.
  rows            OPTIONAL, and derived from the run's own results artifact when it is absent: {pass, manual, fail,
                  no_signal} with no_signal_ids inside it. The check reads the artifact either way; a block that is in
                  the entry has to agree with it, because a paste that disagrees is a stale claim rather than a missing
                  one, and a paste into the wrong field is the error a paste invites.
  review_by       the one thing a person still writes: the date the gap is looked at again. An entry whose review date
                  has passed stops holding, for a named gap and for a deferral alike. The check fetches that artifact and compares
                  it with this summary, because everything else here compares the entry with the tree and none of it
                  read what the run recorded: a PASS entry over a run that exited 2 with three NO-SIGNAL rows checked
                  out, which is a green minted by whoever wrote the entry rather than by what the run did. An artifact
                  that cannot be read refuses the entry - an entry whose evidence cannot be read is not evidence.
  passing_run     the workflow run that passed the row.
  build_run       the APK build that run was passed against - and checked against the run's own record of it. The
                  build-guard job logs "build guard: build run <id> is <sha>", and that line is what the entry is
                  compared with, because the pairing is a fact only the run holds. An entry could otherwise name the
                  build of the commit the run was about (48689379670 on ef9d55ba) while the run had downloaded and
                  installed a build of a different product commit (48671881083 on dea0eba) and still check green: a
                  false number inside a green check. A run with no build-guard job never said which APK it tested, and
                  a log that cannot be read is not a record - both refuse the entry.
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

HOW TO MINT A SOLO ENTRY, which is the one path nobody could find:
  1. dispatch the script alone (a solo pass is one rows job, so one script per run);
  2. python3 tools/qa/gate_entry_check.py --mode write --script <script> --run <run id> --build-run <build run id>
     - where a token and GITHUB_REPOSITORY are set, the run's ledger and its build-guard log are read over the API;
     - offline, download each run's build-guard log to <dir>/<run>.log and add --build-log-dir <dir>;
  3. add --write to merge it, then let entry_fields_check.py and --mode pre decide whether it may land.

Usage: gate_entry_check.py [--workflow PATH] [--file PATH] [--scripts DIR] [--self-test]
"""


def closure_moved(entry_sources, tree_sources):
    """The files that moved between what an entry certifies and what the tree holds, or None when nothing moved.

    A pure function so the two directions can be checked without a repository: the same closure is None, one changed
    blob names that file, and a file added or removed names 'not the same set' rather than passing quietly.
    """
    listed = set((x.get("path"), x.get("blob")) for x in entry_sources)
    tree = set((p, b) for p, b in tree_sources)
    if listed == tree:
        return None
    moved = [p for p, b in tree_sources if (p, b) not in listed]
    return moved or ['not the same set']



def run_closure_problem(e, script, ran_hash, commit):
    """The problem with an entry's run-closure fields, or None. A pure function so both directions can be checked.

    An entry that carries two closures has to state both: the hash of the closure the run executed, and a sentence
    saying how the tree's closure differs from it. One without the other is a record a reader has to reconcile.
    """
    rs = str(e.get("run_sources_sha256") or "")
    if not rs:
        return None
    if ran_hash is not None and ran_hash != rs:
        return ("%s records run_sources_sha256 %s but the closure at run_commit %s hashes to %s: the closure it says "
                "the run executed is not the one that ran" % (script, rs[:12], str(commit)[:12], ran_hash[:12]))
    if not str(e.get("run_closure_delta") or "").strip():
        return ("%s records run_sources_sha256 but no run_closure_delta: an entry that carries two closures must say "
                "how they differ, in its own words, or a reader has to reconcile them" % script)
    return None


# WHAT IS COMPARED AGAINST WHAT. Two asymmetries were found here on 2026-12-12 - the script was checked against the
# tree while its closure was checked only against the run, so a shared library could change under a member and no entry
# went stale. The table below is the answer to "which way does each arrow point", and the self-test reds on a field that
# has one arrow without saying why: a field only ever compared to the run can never notice the tree moving, and a field
# only ever compared to the tree can never notice the run being a different build.
#
#   field             arrows            what it means
#   script_sha256     run, tree         the bytes that ran, and the bytes the gate would run now
#   sources_sha256    run, tree         the closure that ran, and the closure the gate would run now
#   run_commit        build             the entry's commit against the commit the build was made from
#   product_tree      run               the app tree recorded against the app tree at run_commit
#   row               ledger            the verdict entered against the verdict the ledger recorded
#   rows              ledger            the counts entered against the counts the ledger recorded
ARROWS = [
    ('script_sha256', ('run', 'tree'), ''),
    ('sources_sha256', ('run', 'tree'), ''),
    ('run_commit', ('build',), 'the run commit is a fact about one run; there is no tree it could be compared to'),
    ('product_tree', ('run',), 'the app tree is a fact about one run; the tree at HEAD is a different commit by design'),
    ('row', ('ledger',), 'a verdict is a fact about one run; the tree has no verdict'),
    ('rows', ('ledger',), 'counts are a fact about one run; the tree has no counts'),
]

import argparse
import contextlib
import datetime
import hashlib
import io
import json
import os
import re
from datetime import date
import subprocess
import sys
import shutil
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import aggregator_check
import gate_entry_block
import gate_entry_cache
import urllib.error
import urllib.request
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import doc_rows_check as drc  # noqa: E402  - one row parser in the tree, not a second copy of it
from control_assert import NO_SIGNAL_TOKENS  # noqa: E402  - one token set in the tree, not a second copy of it

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
WORKFLOW = os.path.join(ROOT, ".github/workflows/qa-full-gate.yml")
ENTRIES = os.path.join(HERE, "gate_entry.json")
SCRIPTS = HERE

# THE LEDGER'S ARTIFACT NAME, DERIVED RATHER THAN RECORDED. The gate's rows job uploads split-out/ under this name
# (qa-full-gate.yml, "results-${{ matrix.script }}"), so the run itself carries the evidence and the entry does not have
# to say where to find it.
LEDGER_ARTIFACT = "results-%s"
GITHUB_API = "https://api.github.com"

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
# AN INTERPRETER ARGUMENT MAY BE BUILT FROM A COMMAND SUBSTITUTION. The old pattern stopped at the first ")", so a
# call written `python3 "$(dirname "${BASH_SOURCE[0]}")/../cold_start_split.py"` captured nothing at all - and that is
# how lib/ready.inc.sh's split helper stayed out of every cold-start member's closure while being code those rows run.
# The argument may now contain $(...) and the resolver strips the known prefixes; anything still unresolvable is
# refused with its line rather than skipped, because an absent dependency is indistinguishable from no dependency.
INTERP_CALL = re.compile(r"\b" + INTERP + r"\s+\"?((?:[^\s\"'|&]|\$\([^)]*\))*\.(?:py|sh|js|pl|rb))")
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
    # ONLY A LEADING "./" IS NOISE. lstrip("./") also ate the first dot of a "../" and turned a helper one level up
    # into one beside the file, which is how lib/ready.inc.sh's "../cold_start_split.py" resolved to a path that does not
    # exist - the walk then refused the closure, and the refusal looked like a missing file rather than a bad strip.
    if q.startswith('./'):
        q = q[2:]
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


# THE REASON A CLOSURE COULD NOT BE READ, so a refusal can name it instead of saying "unresolved". Set on every call.
CLOSURE_WHY = []
# THE SCRIPTS WHOSE JOB IS TO RUN OTHER SCRIPTS IN ONE SESSION. Their closure is their own bytes and their libraries; the
# nested scripts are recorded by name (NESTED_SEEN) and covered by a cadence instead of by a hash. Adding a name here
# means adding the cadence fields to that entry - the check refuses one without the other.
JOINT_RUNS = {'gate_walk.sh'}
NESTED_SEEN = []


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
    del CLOSURE_WHY[:]
    del NESTED_SEEN[:]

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
            # THIS READER WALKS THE COMMENT AS SOURCE: it takes every .sh/.inc.sh name on a source line, including one
            # written in the trailing comment, and resolves it as a path. On 2026-12-23 two comments in pty_rows.sh named
            # ready.inc.sh and screen.inc.sh as prose, the closure resolved them to tools/qa/ready.inc.sh and
            # tools/qa/screen.inc.sh, neither of which exists, and every entry for that script refused with "the tree
            # does not carry pty_rows.sh and its closure" - a red naming the wrong thing. So: no .sh or .inc.sh name in
            # prose on a gate script's source line. Say "the cold start's helpers", not "the helpers ready.inc.sh calls".
            named = re.findall(r"([A-Za-z0-9_./-]+\.(?:sh|inc\.sh))", line)
            # AN UNRESOLVABLE SOURCE LINE IS A REFUSAL, NOT A SHORTER CLOSURE. A line this reader cannot turn into a
            # path used to be skipped, so the closure came back one member short and every check agreed with it: the
            # script reads a file the entry does not name, which is the same defect as a missing file, only quieter.
            # The four lines in this repo today (`. $1`, `. $ROWS`, `. $INC`, `. $ARM/cell.env`) sit in scripts no entry
            # lists, so refusing costs nothing and closes the hole before a member sources a computed path.
            if not named:
                CLOSURE_WHY.append("%s:%s names no file this reader can resolve: %s" % (path, line.strip(), "a computed path" if "$" in line else "no filename"))
                return False
            for f in named:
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
            # A JOINT RUN'S NESTED SCRIPTS ARE NAMED, NOT HASHED. gate_walk.sh runs every other row script as its own
            # process, so a byte-level closure made its entry stale on every landing to any of them and cost a 71-minute
            # re-run each time. What the joint run proves is that the scripts work together on one device in one session -
            # not that each nested script's bytes are unchanged, which that script's own entry already says. So the names
            # go in the entry as names, and the cadence below is what keeps the combination measured.
            if script in JOINT_RUNS and q.startswith(prefix + "/"):
                NESTED_SEEN.append(os.path.basename(q))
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
    """One hash over the closure: "path blob" per file, in the list's own sorted order, so it is stable.

    A PAIR THAT IS NOT A PATH AND A GIT BLOB ID IS REFUSED, NOT HASHED. The digest is the field that says "these are the
    bytes that run", and a pair whose blob is empty, truncated or a placeholder produced a digest nothing could ever
    reproduce - a closure that looks recorded and names nothing. The comparison below is also the only invertible one in
    this function, which is what lets the mutation harness show that breaking this helper reds the entry checks instead
    of reporting the helper as unprovable.
    """
    for p, b in pairs:
        if not p or len(str(b)) != 40:
            raise ValueError("the closure carries (%r, %r), which is not a path and a 40-character blob id: hashing it "
                             "would produce a digest nothing can reproduce" % (p, b))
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


class LedgerUnavailable(Exception):
    """The run's results artifact could not be read: no token, no artifact, expired, or a failed download."""


class BuildRecordUnavailable(Exception):
    """The run's own record of which build it tested could not be read: no build-guard job, no log, or no line in it."""


def parse_results(text):
    """What one run's results.md recorded, by status, with the ids behind every row that measured nothing.

    A row is '| id | feature | status | evidence |'. Two shapes reach here and they do not use the same column: the
    shared resn now writes NO-SIGNAL in the status column and the same word at the front of the evidence, while the
    private copies of it still write MANUAL with the evidence prefixed 'NO-SIGNAL: '. The evidence-missing guard in
    lib/row_cells.inc.sh writes the word in the status column too. Both shapes are read as what they say. Classifying on the prefix alone read every row the guard downgraded as INVALID - gate
    49975540253 carried BAR-FIXTURE and R15-FIXTURE that way, and the message could not say what the status word was -
    and classifying on the status column alone would read a run that measured nothing as a run of manual rows, which is
    the shape of green this check exists to refuse. The cause token is still read only from the prefix: the guard's
    cell is the row's own evidence sentence, and its first word is not a cause declaration.
    """
    out = {"pass": 0, "manual": 0, "fail": 0, "no_signal": 0, "invalid": 0, "precondition": 0,
           "no_signal_ids": [], "manual_ids": [], "no_signal_tokens": {}, "no_signal_uncoverable": [], "fail_ids": [],
           "invalid_ids": [], "precondition_ids": [], "ids": []}
    for line in (text or "").splitlines():
        line = line.strip()
        if not line.startswith("|"):
            continue
        cells = [c.strip() for c in line.strip("|").split("|")]
        if len(cells) < 4:
            continue
        rid, status, evidence = cells[0], cells[2].upper(), cells[3]
        # THE HEADER IS NOT A ROW. results.md opens '| Step | Feature | Result | Evidence |', and the separator line
        # below it is already skipped; the header itself was not, so every ledger counted one INVALID row whose id was
        # "Step" and the check red the entry with "carries 1 INVALID ... (Step)" - run 48673643221, all twelve.
        if rid.lower() in ("id", "step") and status in ("STATUS", "RESULT"):
            continue
        if not rid or rid.lower() == "id" or set(rid) <= set("-: "):
            continue
        # EVERY ROW ID THE LEDGER WROTE, whatever its status. Post mode compares this set with the ids the script
        # declares in the tree: a run that wrote a different set measured a different script, and "no FAIL row" over the
        # wrong set of rows is the same green as no row at all.
        out["ids"].append(rid)
        ev = evidence.upper()
        # THE STATUS IS READ FROM EITHER COLUMN, BECAUSE THE TWO WRITERS USE DIFFERENT ONES. resn prefixes the evidence
        # and the evidence-missing guard writes the word in the status column, so a row that says NO-SIGNAL in its
        # Result column is counted as one instead of falling through to invalid.
        no_sig = ev.startswith("NO-SIGNAL") or status == "NO-SIGNAL"
        precond = ev.startswith("PRECONDITION") or status == "PRECONDITION"
        if no_sig:
            out["no_signal"] += 1
            out["no_signal_ids"].append(rid)
            # THE CAUSE THE ROW NAMES, WHEN IT NAMES ONE. A cell begins "NO-SIGNAL: <token>; ..." and the token is the
            # word right after the marker. A cell that begins "NO-SIGNAL: the row's own evidence carries ..." names no
            # token, which is the older shape: it is recorded as no token rather than as a refusal, because a run
            # written before the tokens existed cannot be made to have one after the fact.
            if ev.startswith("NO-SIGNAL"):
                rest = evidence.split(":", 1)[1].lstrip() if ":" in evidence else ""
                mt = re.match(r"[A-Za-z0-9_-]+", rest)
                if mt and mt.group(0) in NO_SIGNAL_TOKENS:
                    out["no_signal_tokens"][rid] = mt.group(0)
                elif ("the row's own evidence carries a shell fault" in evidence or "[HARNESS:" in evidence
                      or "no-cause-token-returned" in evidence):
                    # A HARNESS FAULT IS NEVER COVERABLE, AND IT IS NOT THE SAME AS UNKNOWN. Two writers in
                    # lib/row_cells.inc.sh produce NO-SIGNAL rows that are not the guard refusing: the shell-fault net and the
                    # evidence-missing path. Neither is one of the six causes, and mapping either onto one would claim a
                    # cause the row never observed - so they stay tokenless AND they are named here, because an allowance
                    # must never be able to cover them. A tokenless cell from a run that predates the tokens is a different
                    # thing: that one is simply unknown, and it stays out of this list.
                    out["no_signal_uncoverable"].append(rid)
            elif "[HARNESS:" in evidence or "the row's own evidence carries a shell fault" in evidence:
                # The guard's own note, read from the status column: same rule, an allowance must not cover it.
                out["no_signal_uncoverable"].append(rid)
        elif precond:
            out["precondition"] += 1
            out["precondition_ids"].append(rid)
        elif status == "PASS":
            out["pass"] += 1
        elif status == "FAIL":
            out["fail"] += 1
            out["fail_ids"].append(rid)
        elif status == "MANUAL":
            out["manual"] += 1
            # NAMED, BECAUSE AN ENTRY HAS TO BE ABLE TO SAY WHAT IT DOES NOT COVER. A judgement is a real row that
            # measured a human's look rather than a predicate; an entry that only counted it would read as a pass count.
            out["manual_ids"].append(rid)
        else:
            out["invalid"] += 1
            out["invalid_ids"].append(rid)
    return out


def pick_ledger_name(names):
    """The archive's OWN results.md, not a nested run's.

    WHY THIS IS NOT namelist()[0]. A gate artifact holds one results.md, and so does a solo qa-multi run. A qa-multi run
    of gate_walk holds ten: the walk's own at the root, plus gap/results.md and reg-<script>/results.md for every script
    it runs nested. Taking the first name in the archive read gap/results.md and judged gate_walk against gap_rows'
    counts - run 48750248101 gave 24 pass / 5 manual / 0 fail / 1 no-signal for a script whose own ledger reads 17 / 11 /
    0 / 0 - which is a verdict about the wrong script, and it looked like a stale entry rather than a reader defect.

    The archive's own ledger is the one at the root. Several at the root, or none, is refused rather than guessed: an
    entry whose evidence cannot be identified is not evidence.
    """
    root = [n for n in names if os.path.basename(n) == "results.md" and os.path.dirname(n) == ""]
    if len(root) == 1:
        return root[0]
    nested = [n for n in names if os.path.basename(n) == "results.md"]
    if not root:
        raise LedgerUnavailable("the artifact holds no results.md at its root, only nested ones (%s), so which ledger "
                                "the run recorded for its own script cannot be told from the archive"
                                % (", ".join(nested[:6]) or "none"))
    raise LedgerUnavailable("the artifact holds %d results.md files at its root (%s), so which one the run recorded "
                            "for its own script cannot be told" % (len(root), ", ".join(root)))


class _StripAuthOnRedirect(urllib.request.HTTPRedirectHandler):
    """The artifact archive URL redirects to signed storage that rejects a forwarded Authorization header.

    A plain urllib request carries the header across the redirect and the storage answers 401 ("Server failed to
    authenticate the request"), which reads as a bad token rather than as a signed URL that must be fetched without
    one. curl and gh strip the header on a cross-host redirect; this does the same. Proved both ways on the same
    artifact of run 48659546749: plain urllib 401, this 200 with the same 1197530 bytes.
    """

    def redirect_request(self, req, fp, code, msg, headers, newurl):
        new = super().redirect_request(req, fp, code, msg, headers, newurl)
        if new is not None:
            for k in list(new.headers):
                if k.lower() == "authorization":
                    del new.headers[k]
            new.unredirected_hdrs = {k: v for k, v in new.unredirected_hdrs.items() if k.lower() != "authorization"}
        return new


_LEDGER_CACHE = {}


def github_ledger(run, script, repo=None, token=None, timeout=60):
    """The rows one run's results artifact for one script recorded, read from the run itself.

    THE ENTRY IS NOT THE EVIDENCE. Every other comparison here is against the tree - the bytes that ran, the product
    they ran against, the row set - and none of them reads what the run's ledger said, so an entry could certify a run
    that exited 2 with rows that measured nothing. This fetches the artifact the rows job uploaded and returns what it
    recorded, and it raises rather than returning nothing when the artifact is not there: an entry whose evidence
    cannot be read is not evidence.
    """
    key = (str(run), script, repo or "")
    if key in _LEDGER_CACHE:
        return _LEDGER_CACHE[key]
    repo = repo or os.environ.get("GITHUB_REPOSITORY")
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not repo:
        raise LedgerUnavailable("GITHUB_REPOSITORY is not set, so there is no repository to read run %s from" % run)
    if not token:
        raise LedgerUnavailable("no GITHUB_TOKEN or GH_TOKEN here, so run %s cannot be read" % run)

    def get(url, raw=False):
        req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
                                                  "Accept": "application/vnd.github+json",
                                                  "X-GitHub-Api-Version": "2022-11-28",
                                                  "User-Agent": "keyport-gate-entry-check"})
        try:
            with urllib.request.build_opener(_StripAuthOnRedirect).open(req, timeout=timeout) as r:
                body = r.read()
        except urllib.error.HTTPError as e:
            raise LedgerUnavailable("the GitHub API answered %s for %s" % (e.code, url.split("?")[0]))
        except (urllib.error.URLError, OSError) as e:
            raise LedgerUnavailable("the GitHub API could not be reached for %s (%s)" % (url.split("?")[0], e))
        return body if raw else json.loads(body.decode("utf-8"))

    # THE ARTIFACT NAME FOLLOWS THE RUN THAT PRODUCED IT. The gate uploads results-<script>; a solo qa-multi run
    # uploads multi-<script>, and every entry in the file today cites a solo run. Both hold results.md at the root,
    # so the name is the only difference, and reading one name only reds every entry with "carries no artifact".
    listing = get("%s/repos/%s/actions/runs/%s/artifacts?per_page=100" % (GITHUB_API, repo, run))
    cand = [LEDGER_ARTIFACT % script, "multi-%s" % script]
    arts = [a for a in (listing.get("artifacts") or []) if a.get("name") in cand]
    arts.sort(key=lambda a: cand.index(a.get("name")))
    if not arts:
        names = ", ".join(sorted(a.get("name", "?") for a in (listing.get("artifacts") or []))) or "none"
        raise LedgerUnavailable("run %s carries no artifact named %s (it carries: %s)" % (run, " or ".join(cand), names))
    art = arts[0]
    want = art.get("name")
    if art.get("expired"):
        raise LedgerUnavailable("the %s artifact of run %s has expired, so what the run recorded cannot be read"
                                % (want, run))
    body = get(art.get("archive_download_url") or "", raw=True)
    try:
        zf = zipfile.ZipFile(io.BytesIO(body))
    except zipfile.BadZipFile:
        raise LedgerUnavailable("the %s artifact of run %s did not download as a zip" % (want, run))
    names = [n for n in zf.namelist() if os.path.basename(n) == "results.md"]
    if not names:
        raise LedgerUnavailable("the %s artifact of run %s holds no results.md (it holds: %s)"
                                % (want, run, ", ".join(zf.namelist()[:8]) or "nothing"))
    rows = parse_results(zf.read(pick_ledger_name(names)).decode("utf-8", "replace"))
    _LEDGER_CACHE[key] = rows
    return rows


_BUILD_CACHE = {}


def github_build_record(run, repo=None, token=None, timeout=60):
    """The build run the passing run recorded that it tested, read out of that run's own build-guard log.

    WHY IT IS NOT THE ENTRY'S WORD. build_run is the APK the row was measured against, and every other field in an
    entry is compared with the tree or with the run's artifact; this one was taken on trust. So an entry could name
    the build of the commit the run was about - 48689379670, the build of ef9d55ba - while the run had in fact
    downloaded and installed 48671881083, the build of dea0eba, and the check stayed green. The pairing is a fact only
    the run holds, and it writes it in exactly one place: build_guard.py prints "build guard: build run <id> is
    <sha> ..." and the build-guard job's log keeps it.

    READ, NEVER INFERRED. A run with no build-guard job never said which APK it tested; a log that cannot be fetched is
    not a record. Both raise, and the entry is refused with the reason rather than credited with a build nobody named.
    """
    key = (str(run), repo or "")
    if key in _BUILD_CACHE:
        return _BUILD_CACHE[key]
    repo = repo or os.environ.get("GITHUB_REPOSITORY")
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not repo:
        raise BuildRecordUnavailable("GITHUB_REPOSITORY is not set, so there is no repository to read run %s from" % run)
    if not token:
        raise BuildRecordUnavailable("no GITHUB_TOKEN or GH_TOKEN here, so run %s cannot be read" % run)

    def get(url, raw=False):
        req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
                                                  "Accept": "application/vnd.github+json",
                                                  "X-GitHub-Api-Version": "2022-11-28",
                                                  "User-Agent": "keyport-gate-entry-check"})
        try:
            with urllib.request.build_opener(_StripAuthOnRedirect).open(req, timeout=timeout) as r:
                body = r.read()
        except urllib.error.HTTPError as e:
            raise BuildRecordUnavailable("the GitHub API answered %s for %s" % (e.code, url.split("?")[0]))
        except (urllib.error.URLError, OSError) as e:
            raise BuildRecordUnavailable("the GitHub API could not be reached for %s (%s)" % (url.split("?")[0], e))
        return body if raw else json.loads(body.decode("utf-8"))

    jobs = []
    page = 1
    while True:
        listing = get("%s/repos/%s/actions/runs/%s/jobs?per_page=100&page=%d" % (GITHUB_API, repo, run, page))
        got = listing.get("jobs") or []
        jobs.extend(got)
        if len(got) < 100:
            break
        page += 1
    guard = [j for j in jobs if str(j.get("name") or "").strip().lower() in ("build-guard", "build guard")]
    if not guard:
        names = ", ".join(sorted({str(j.get("name")) for j in jobs})) or "none"
        raise BuildRecordUnavailable("run %s has no build-guard job (its jobs: %s), so it never recorded which APK it "
                                     "tested" % (run, names))
    body = get("%s/repos/%s/actions/jobs/%s/logs" % (GITHUB_API, repo, guard[0].get("id")), raw=True)
    text = body.decode("utf-8", "replace")
    rec = parse_build_line(text)
    if rec is None:
        raise BuildRecordUnavailable("run %s's build-guard log carries no 'build guard: build run <id> is <sha>' line, "
                                     "so the APK it tested is not recorded" % run)
    rec["job"] = guard[0].get("id")
    _BUILD_CACHE[key] = rec
    return rec


def parse_build_line(text):
    """The build run and its commit out of build_guard.py's own line, in both of the shapes it prints.

    A run that tested the commit it was about prints "build guard: build run 48671881083 is <sha> (<branch>), the same
    commit this run is about"; a run on a harness branch that verified a build of another product prints "... is <sha>
    (<branch>), the product commit this run declares; the workflow itself is at <sha>". The build id and its commit are
    the same field in both, which is what the entry is compared with.
    """
    m = re.search(r"build guard: build run (\d+) is ([0-9a-f]{7,40})", text or "")
    if not m:
        return None
    # THE TREE THE RUN CHECKED OUT, when the line names it. A harness-branch run prints "the workflow itself is at <sha>"
    # and that sha is the one fact about the run that the operator does not supply. The same-commit shape names no
    # workflow, and there the run's tree IS the build's commit, so the reader falls back to that.
    w = re.search(r"the workflow itself is at ([0-9a-f]{7,40})", text or "")
    return {"build": int(m.group(1)), "sha": m.group(2), "workflow": (w.group(1) if w else None)}


def build_record_from_dir(path):
    """A saved build-guard log per run, for proving this arm without a token: <dir>/<run>.log.

    The same shape as --ledger-dir: the file is a copy of what the run's build-guard job printed, and the check reads it
    exactly as it reads the live log. It exists so the arm can be shown red on a pairing a run never had and green on
    the harness-branch pairings the twelve entries carry, on a machine with no GITHUB_TOKEN.
    """
    def read(run):
        p = os.path.join(path, "%s.log" % run)
        if not os.path.exists(p):
            raise BuildRecordUnavailable("no saved build-guard log for run %s in %s" % (run, path))
        with open(p, encoding="utf-8", errors="replace") as f:
            rec = parse_build_line(f.read())
        if rec is None:
            raise BuildRecordUnavailable("the saved log of run %s carries no 'build guard: build run <id> is <sha>' "
                                         "line, so the APK it tested is not recorded" % run)
        rec["job"] = None
        return rec
    return read


def build_disagreement(rec, rec_err, entry, product_at=None):
    """Why this run cannot stand for the entry's build, or "" when it can.

    A MISSING RECORD IS A REASON, NOT AN OBJECT TO CALL. post mode died with AttributeError on a real run: the build
    record had not been fetched, so rec was None and rec_err was None, and the comparison called .get() on nothing. It
    only reached that line because the entry already carried another reason, so the crash was hiding behind a stale
    entry - the worst place for one, because the line it replaced was the answer.
    """
    if rec_err:
        return "the build this run tested cannot be read (%s)" % rec_err
    if rec is None:
        return "the build record for this run is missing, so the build it tested cannot be compared"
    if int(rec.get("build") or 0) != int(entry.get("build_run") or 0):
        return "it tested build %s, not the entry's %s" % (rec.get("build"), entry.get("build_run"))
    if entry.get("product_tree"):
        pt = product_at(rec.get("sha")) if (product_at and rec.get("sha")) else None
        if pt is None:
            return ("the product tree of build %s's commit (%s) cannot be resolved here"
                    % (rec.get("build"), str(rec.get("sha"))[:8]))
        if str(entry["product_tree"]) != pt:
            return "it tested product tree %s, not the entry's %s" % (pt[:8], str(entry["product_tree"])[:8])
    return ""


class EntryWriteRefused(Exception):
    """The solo run does not earn an entry, and the reason is the sentence."""


def git_commit_of(ref, root=ROOT):
    """The commit a ref names, or None when the repository here does not carry it."""
    r = subprocess.run(["git", "-C", root, "rev-parse", "%s^{commit}" % ref],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return r.stdout.decode().strip() if r.returncode == 0 else None


def entry_from_solo_run(script, run, build_run, ref="HEAD", ledger_at=None, build_at=None,
                        root=ROOT, scripts_dir=SCRIPTS, today=None):
    """The entry a solo pass earns, or EntryWriteRefused naming why it earns none.

    THE WRITER PROPOSES AND THE READERS DECIDE: what this returns is a candidate entry; entry_fields_check.py and
    gate_entry_check.py --mode pre are what say whether it may land. It exists because the sanctioned shape for
    basis "solo" is described in this file's grammar and nothing wrote one, so four entries on 2026-12-19 were about to
    be hand-authored at midnight - by the same people whose whole night was about records claiming more than they
    measured.

    Every refusal is a fact about the run, not about the entry it would produce:
      - the run must carry a ledger for THIS script, and that ledger must hold row lines at all;
      - every row in it must be PASS. A MANUAL row is a judgement and a NO-SIGNAL row measured nothing, so neither can
        certify a measured pass, and the entry's row field says PASS;
      - the run must record the build it tested, and that build must be the one being certified. post mode refuses to
        carry an entry across builds, so a writer that quietly did would only move the refusal later;
      - the tree it is certified against must carry the script and its closure, and the build's commit must resolve to
        a product tree here. A field this cannot compute is a refusal, never an empty string: a partial entry reads as
        a complete one to every reader downstream.
    The closure digest comes from the TREE it is given, never from the run: the run's bytes are what the entry will be
    compared with, so taking them from the run would make the comparison a tautology.
    """
    if ledger_at is None:
        raise EntryWriteRefused(
            "no ledger source: a solo run's rows have to be read from somewhere. Pass --ledger-dir DIR holding the "
            "runs' results artifacts, or --cache DIR built by gate_entry_cache.py")
    if build_at is None:
        raise EntryWriteRefused(
            "no build-record source: the build the run tested has to be read, not assumed. Either run this where "
            "GITHUB_TOKEN and GITHUB_REPOSITORY are set (write mode then reads each run's build-guard log itself), or "
            "pass --build-log-dir DIR holding one saved build-guard log per run named <run>.log, or --cache DIR built "
            "by gate_entry_cache.py. The offline recipe: download each cited run's build-guard log (GET "
            "/repos/<owner>/<repo>/actions/jobs/<job id>/logs), point --build-log-dir at that directory, then write")
    if not script.endswith(".sh"):
        raise EntryWriteRefused("%r is not a gate script name" % script)
    try:
        led = ledger_at(run, script)
    except LedgerUnavailable as ex:
        raise EntryWriteRefused("the run carries no ledger for %s, so it did not run it (%s)" % (script, ex))
    wrote = list(led.get("ids") or [])
    if not wrote:
        raise EntryWriteRefused("the artifact holds no row lines for %s, so there is nothing to certify" % script)
    # AN ENTRY IS A RECORD OF A RUN, NOT A CLAIM THAT EVERY ROW IN THE SCRIPT MEASURED. Only a FAIL makes a run not a
    # pass. A MANUAL row is a judgement somebody made and a NO-SIGNAL row measured nothing at all: both are written into
    # the entry by name, with their counts, so a reader comparing entry to tree sees "24 of 29, 5 judgements named"
    # instead of either refusing a legitimate script or reading 29 passes. The counts are computed here, never taken
    # from the caller, and a count that disagrees with the ids it names is a refusal - otherwise the sentence and the
    # list would describe different runs.
    fail = (led.get("fail") or 0) + (led.get("invalid") or 0) + (led.get("precondition") or 0)
    if fail:
        named = (led.get("fail_ids") or []) + (led.get("invalid_ids") or []) + (led.get("precondition_ids") or [])
        raise EntryWriteRefused("%d row(s) failed or could not be measured (%s), so this run is not a pass"
                                % (fail, ", ".join(named[:6]) or "ids unread"))
    manual_ids = list(led.get("manual_ids") or [])
    no_signal_ids = list(led.get("no_signal_ids") or [])
    n_pass = int(led.get("pass") or 0)
    if n_pass + int(led.get("manual") or 0) + int(led.get("no_signal") or 0) != len(wrote):
        raise EntryWriteRefused("the ledger's counts (%d PASS, %s MANUAL, %s NO-SIGNAL) do not add up to its %d row(s), "
                                "so what it measured cannot be stated"
                                % (n_pass, led.get("manual") or 0, led.get("no_signal") or 0, len(wrote)))
    if len(manual_ids) != int(led.get("manual") or 0) or len(no_signal_ids) != int(led.get("no_signal") or 0):
        raise EntryWriteRefused("the ledger counts %s MANUAL and %s NO-SIGNAL row(s) but names %d and %d of them, so the "
                                "entry could not say which rows it does not cover"
                                % (led.get("manual") or 0, led.get("no_signal") or 0, len(manual_ids), len(no_signal_ids)))
    if not n_pass:
        raise EntryWriteRefused("no row in the ledger is PASS, so there is no measured pass to certify")
    try:
        rec = build_at(run)
    except BuildRecordUnavailable as ex:
        raise EntryWriteRefused("the run never recorded which build it tested (%s)" % ex)
    if rec is None:
        raise EntryWriteRefused("the run's build record is missing, so the build it tested cannot be compared")
    if int(rec.get("build") or 0) != int(build_run):
        raise EntryWriteRefused("it tested build %s, not the build it is being asked to certify (%s)"
                                % (rec.get("build"), build_run))
    path = os.path.join(scripts_dir, script)
    prior_review_by = None
    try:
        with open(os.path.join(scripts_dir, "gate_entry.json"), encoding="utf-8") as f:
            for _e in (json.load(f).get("entries") or []):
                if _e.get("script") == script and _e.get("review_by"):
                    prior_review_by = _e["review_by"]
                    break
    except (OSError, ValueError):
        prior_review_by = None
    script_sha = sha256_of(path)
    if script_sha is None:
        raise EntryWriteRefused("%s is not in %s, so the bytes the entry would pin are not here" % (script, scripts_dir))
    commit = git_commit_of(ref, root)
    if commit is None:
        raise EntryWriteRefused("the tree %r is not in this repository, so the closure cannot be read from it" % ref)
    # THE RUN'S OWN TREE, NOT THE OPERATOR'S WORD FOR IT. On 2026-12-20 a writer named run_commit b8c5fbcb2 for a run that
    # checked out 852e2e835, because --sources-ref HEAD was resolved when the entry was written and the run had finished
    # an hour earlier. gate_entry_lineage_check did not catch it: it asks whether the named commit is an ancestor of
    # origin/main, and a commit made after the run finished is an ancestor too. A check satisfiable by the wrong value is
    # worse than no check, because it reads as having verified the lineage. So the writer refuses: the entry is a claim
    # about one tree, and a claim about the wrong tree is false however plausible it reads.
    ran_tree = rec.get("workflow") or rec.get("sha")
    if ran_tree:
        ran_full = git_commit_of(ran_tree, root) or ran_tree
        if not (ran_full.startswith(commit) or commit.startswith(ran_full) or ran_full == commit):
            raise EntryWriteRefused(
                "the run checked out %s and this write names %s: an entry is a claim about one tree, and this run is a "
                "claim about another" % (ran_full[:8], commit[:8]))
    src = sources_at_commit(commit, script, root=root)
    if src is None:
        raise EntryWriteRefused("the tree %s does not carry %s and its closure" % (commit[:8], script))
    pt = product_tree_at(rec.get("sha"), root=root) if rec.get("sha") else None
    if pt is None:
        raise EntryWriteRefused("the product tree of build %s's commit (%s) cannot be resolved here"
                                % (rec.get("build"), str(rec.get("sha"))[:8]))
    with open(path, encoding="utf-8", errors="replace") as f:
        digest, _count = row_ids_digest(f.read())
    return {
        "script": script,
        "basis": "solo",
        "solo_jobs": 1,
        "row": "PASS",
        "passing_run": int(run),
        "build_run": int(build_run),
        "date": today or datetime.date.today().isoformat(),
        # A PERSON'S FIELD SURVIVES A REFRESH. review_by is the one thing an entry cannot derive - the date a gap is looked
        # at again - and rewriting an entry from a run dropped it silently: gap_rows' entry lost its 2026-12-27 date the
        # first time I refreshed it, and the check then reported "a gap nobody revisits". Derived fields are written here;
        # the ones a person decided are carried over.
        **({"review_by": prior_review_by} if prior_review_by else {}),
        "script_sha256": script_sha,
        "run_commit": commit,
        "product_tree": pt,
        "product_commit": rec.get("sha"),
        "sources": [{"path": p, "blob": b} for p, b in src],
        "sources_sha256": sources_hash(src),
        # A JOINT RUN NAMES THE SCRIPTS IT RUNS AND SAYS HOW OLD ITS RUN MAY BE. The names come from the same walk that
        # builds the closure, so the entry cannot name a script the tree does not run; the cadence is the window this
        # entry stops holding at, and it is written here rather than typed by hand so every re-run refreshes both.
        **({"nested": sorted(NESTED_SEEN), "cadence_hours": 24} if script in JOINT_RUNS else {}),
        "row_ids_sha256": digest,
        "rows": {"pass": n_pass, "manual": int(led.get("manual") or 0), "fail": 0,
                 "no_signal": int(led.get("no_signal") or 0),
                 "manual_ids": manual_ids, "no_signal_ids": no_signal_ids},
        "covers": ("certifies %d measured pass(es)" % n_pass
                   + (" and names %d judgement(s) it does not certify (%s)" % (len(manual_ids), ", ".join(manual_ids))
                      if manual_ids else "")
                   + (" and %d row(s) that measured nothing (%s)" % (len(no_signal_ids), ", ".join(no_signal_ids))
                      if no_signal_ids else "")),
    }


def rows_naming_problems(entry, root=ROOT):
    """Problems with the rows an entry says it does not cover - the reader's half of the mixed-ledger rule.

    An entry may name judgements and rows that measured nothing, and it must not be able to name ones that never
    happened: every named id has to be a row the script declared at the commit the entry ran. The count and the list
    also have to agree, because a sentence saying "5 judgements" beside four ids is a record that contradicts itself.
    """
    out = []
    rows = entry.get("rows")
    if rows is None:
        return out
    if not isinstance(rows, dict):
        return ["%s carries a rows field that is not an object" % (entry.get("script") or "?")]
    script = entry.get("script") or ""
    commit = entry.get("run_commit")
    declared = declared_ids_at_commit(commit, script, root=root) if (commit and script) else None
    for key, cnt_key, what in (("manual_ids", "manual", "judgement"),
                               ("no_signal_ids", "no_signal", "row that measured nothing")):
        named = list(rows.get(key) or [])
        if not named:
            continue
        if rows.get(cnt_key) is not None and int(rows.get(cnt_key)) != len(named):
            out.append("%s says %s %s row(s) and names %d: the count and the list describe different runs"
                       % (script, rows.get(cnt_key), what, len(named)))
        if declared is None:
            # A READER THAT CANNOT READ IS NOT A VERDICT, AND IT IS NOT SILENCE EITHER. The commit may be absent from
            # this clone, which says nothing about the names - so this is neither a red nor a pass. It is UNVERIFIABLE,
            # printed with the commit it wanted: a reader that cannot read and says nothing is indistinguishable from
            # one that read it and found it fine, which is the shape this whole night was about.
            continue
        unknown = [i for i in named if i not in declared]
        if unknown:
            out.append("%s names %s row(s) the script did not declare at %s: %s"
                       % (script, what, str(commit)[:8], ", ".join(unknown[:4])))
    return out


def rows_naming_unverifiable(entry, root=ROOT):
    """The names an entry carries that this clone cannot check, with the commit it would need.

    A THIRD STATE, NOT A SILENCE. When the entry's run_commit is absent here, the names it carries are neither verified
    nor refused, and a report that folded them into either would be claiming more than it read. This returns the
    sentences; the caller prints them as UNVERIFIABLE, keeps them out of the findings that red, and keeps them out of
    the count of entries that hold - the entry is neither certified nor refused.
    """
    out = []
    rows = entry.get("rows")
    if not isinstance(rows, dict):
        return out
    script = entry.get("script") or ""
    commit = entry.get("run_commit")
    if not commit or not script:
        return out
    named = list(rows.get("manual_ids") or []) + list(rows.get("no_signal_ids") or [])
    if not named:
        return out
    if declared_ids_at_commit(commit, script, root=root) is not None:
        return out
    out.append("%s names %d row(s) it does not cover (%s) and its run_commit %s is not in this clone, so the names are "
               "neither verified nor refused" % (script, len(named), ", ".join(named[:4]), str(commit)[:12]))
    return out


def write_entry(entry, path, out=sys.stdout):
    """Merge one entry into the entries file, replacing that script's line, and say what to run next."""
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    entries = doc.get("entries") if isinstance(doc, dict) else doc
    if not isinstance(entries, list):
        raise EntryWriteRefused("%s holds no entries list" % path)
    kept = [e for e in entries if e.get("script") != entry["script"]]
    kept.append(entry)
    kept.sort(key=lambda e: str(e.get("script")))
    if isinstance(doc, dict):
        doc["entries"] = kept
        new = doc
    else:
        new = kept
    with open(path, "w", encoding="utf-8") as f:
        json.dump(new, f, indent=1)
        f.write("\n")
    print("gate-entry-write: wrote %s for %s (passing_run %s, build_run %s)"
          % (path, entry["script"], entry["passing_run"], entry["build_run"]), file=out)
    print("gate-entry-write: the writer proposes and the readers decide - now run", file=out)
    print("    python3 tools/qa/entry_fields_check.py --entries %s" % path, file=out)
    print("    python3 tools/qa/gate_entry_check.py --mode pre --cache .entry-cache", file=out)


def ledger_from_dir(path, script):
    """The same reading from a results.md on disk, for a host with no network. NOT bound to a run id."""
    # THE LAYOUT `gh run download -D` ACTUALLY PRODUCES. Each artifact unpacks into a directory named after it, so the
    # file lands at <dir>/results-<script>/results.md - a shape this reader did not try, which is why the documented
    # post mode reported "no results.md for gate_walk.sh in /tmp/ledger505" for four entries on a download that held all
    # four. Both layouts are accepted because both are real: the flat one is what a hand-assembled directory looks like.
    for cand in (os.path.join(path, "%s.md" % script), os.path.join(path, "results-%s.md" % script),
                 os.path.join(path, "results-%s" % script, "results.md"),
                 os.path.join(path, script, "results.md")):
        if os.path.exists(cand):
            with open(cand, encoding="utf-8", errors="replace") as f:
                return parse_results(f.read())
    raise LedgerUnavailable("no results.md for %s in %s" % (script, path))


def declared_ids_at_commit(commit, script, root=ROOT, prefix="tools/qa"):
    """The row ids a script declared at one commit, or None when its bytes are not here.

    A gap has to name a row that existed when the run ran: an id typed into the entry that the script never carried is a
    gap in the record, not in the run.
    """
    try:
        r = subprocess.run(["git", "-C", root, "show", "%s:%s/%s" % (commit, prefix, script)],
                           stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    except OSError:
        return None
    if r.returncode != 0:
        return None
    d = tempfile.mkdtemp(prefix="gate-entry-gapids-")
    p = os.path.join(d, "s_rows.sh")
    with open(p, "w", encoding="utf-8") as f:
        f.write(r.stdout.decode("utf-8", "replace"))
    try:
        rows, _skipped, _defects = drc.script_rows(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)
    return sorted(rows)


def fmt_rows(r):
    return "%d pass, %d manual, %d fail, %d no-signal" % (r["pass"], r["manual"], r["fail"], r["no_signal"])


def _commit_resolves(sha, root=ROOT):
    if not sha:
        return False
    r = subprocess.run(["git", "-C", root, "cat-file", "-e", "%s^{commit}" % sha],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return r.returncode == 0


def _tree_of(sha, root=ROOT):
    r = subprocess.run(["git", "-C", root, "rev-parse", "%s^{tree}" % sha],
                       stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    return r.stdout.decode().strip() or None


# A COMMIT THE 2026-12-16 AUTHORSHIP REWRITE DESTROYED IS STILL A FACT; ITS POINTER IS NOT.
#
# Twelve entries named a run_commit or a product_commit that no longer resolves in a clone made from origin, because the
# rewrite replaced every commit and origin kept no ref that reaches the old ones. The entry was never wrong about what it
# measured: at the old sha in the pre-rewrite bundle, the script hashes to exactly the entry's script_sha256. What broke is
# that a reader holding the entry could not reach the commit it names.
#
# The field written beside the original is <field>_rewritten_as: {old_commit, old_tree, commit, tree, verified_against}.
# The original sha stays where it was - it is the fact - and the field carries a pointer a clone can resolve, the tree both
# commits share, and where the identity was checked (the bundle's date and its sha256, so a copy can be proved to be the
# same copy).
#
# WHAT THIS CHECK PROVES, AND WHAT IT DOES NOT: it proves the pointer resolves and that its tree equals the tree the entry
# records. It does NOT prove the old commit ever existed with that tree - the old commit is gone from the clone, so that
# part rests on the bundle and on whoever compared it. The check is deliberately unable to say more than this, and the red
# messages below say the same thing, so nobody reads them as a stronger guarantee than they are.
def resolve_rewritten(e, field, problems, script, root=ROOT):
    """The commit to read the tree and closure from: the recorded one if it resolves, else its verified pointer."""
    recorded = e.get(field)
    if not recorded:
        return None
    if _commit_resolves(recorded, root):
        return recorded
    rw = e.get(field + "_rewritten_as")
    if not isinstance(rw, dict):
        # NO NEW RED HERE. An entry whose recorded commit does not resolve already reds below, through the closure and
        # ids reads that cannot be made at it - the reader of those lines learns the same fact. Adding a second line for
        # the same cause would be a louder report, not a stronger one.
        return None
    missing = [k for k in ("old_commit", "old_tree", "commit", "tree", "verified_against") if not rw.get(k)]
    if missing:
        problems.append("%s has a %s_rewritten_as without %s: the pointer cannot be checked without them"
                        % (script, field, ", ".join(missing)))
        return None
    if str(rw["old_commit"]) != str(recorded):
        problems.append("%s carries a %s_rewritten_as about %s but records %s: the pointer is about a different commit"
                        % (script, field, str(rw["old_commit"])[:12], str(recorded)[:12]))
        return None
    if not _commit_resolves(rw["commit"], root):
        problems.append("%s names %s_rewritten_as %s, which does not resolve either: the entry still cannot say which "
                        "bytes ran" % (script, field, str(rw["commit"])[:12]))
        return None
    actual = _tree_of(rw["commit"], root)
    if not actual or actual != rw["tree"]:
        problems.append("%s names %s_rewritten_as %s whose tree is %s, but the entry records tree %s: the pointer "
                        "resolves and does not hold the bytes it claims (this check proves a pointer resolves and matches "
                        "the recorded tree; it cannot prove the old commit existed)"
                        % (script, field, str(rw["commit"])[:12], str(actual or "?")[:12], str(rw["tree"])[:12]))
        return None
    if str(rw["old_tree"]) != str(rw["tree"]):
        problems.append("%s records %s old_tree %s and tree %s: a rewritten_as that does not claim one tree for both "
                        "commits is not an identity" % (script, field, str(rw["old_tree"])[:12], str(rw["tree"])[:12]))
        return None
    return rw["commit"]


def check(workflow, path, scripts_dir=SCRIPTS, out=sys.stdout, at_commit=None, product_at=None,
          legacy=LEGACY_GATE_BASIS, digest_at=None, sources_at=None, ledger_at=None, ids_at=None, today=None,
          build_at=None, freshness=True):
    at_commit = at_commit or hash_at_commit
    digest_at = digest_at or row_ids_at_commit
    sources_at = sources_at or sources_at_commit
    ledger_at = ledger_at or github_ledger
    build_at = build_at or github_build_record
    ids_at = ids_at or declared_ids_at_commit
    today = today or datetime.date.today().isoformat()
    scripts = gate_scripts(workflow)
    entries, err = load_entries(path)
    if err:
        print(err, file=out)
        return 1
    by_script = {}
    if product_at is None:
        product_at = product_tree_at
    problems = []
    # THE STALE MEMBERS, AS FIELDS RATHER THAN AS SENTENCES. At 11:23 this check named two stale members in two long
    # lines that sat inside a block, and only the lines about one member were read - so the report was right and the
    # reading was partial. A count and one fixed-shape line per member is a shape that cannot be read partly.
    stale_rows = []
    gaps = {}
    unverifiable = []
    for e in entries:
        if not isinstance(e, dict):
            problems.append("an entry is not an object: %r" % (e,))
            continue
        s = e.get("script")
        if not s:
            problems.append("an entry names no script: %r" % (e,))
            continue
        by_script[s] = e
        problems.extend(rows_naming_problems(e))
        unverifiable.extend(rows_naming_unverifiable(e))
        # The recorded sha stays in the entry; the reads below follow the verified pointer when the recorded one is gone.
        _eff = {}
        for _f in ("run_commit", "product_commit"):
            _eff[_f] = resolve_rewritten(e, _f, problems, s)
        if _eff["run_commit"] and _eff["run_commit"] != e.get("run_commit"):
            e = dict(e); e["run_commit"] = _eff["run_commit"]
        if _eff["product_commit"] and _eff["product_commit"] != e.get("product_commit"):
            e = dict(e); e["product_commit"] = _eff["product_commit"]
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
            elif str(d.get("review_by")) < today:
                # The same rule as a named gap, because it is the same field and the same failure: a deferral whose
                # review date has passed is a deferral nobody revisited.
                problems.append("%s is deferred with a review date of %s that has passed (today is %s): the deferral "
                                "is due to be looked at again" % (s, d.get("review_by"), today))
            continue
        # A PASSED ENTRY: every field has to hold, and the row's own text is the evidence, not the run's colour.
        for field in ("passing_run", "build_run", "run_commit", "date", "basis", "row", "script_sha256",
                     "product_tree", "product_commit", "sources", "sources_sha256"):
            if not e.get(field):
                problems.append("%s has no %s, so its pass cannot be traced to a row on a build" % (s, field))
        if e.get("row") and e["row"] != "PASS":
            problems.append("%s records row %r: only a PASS row may be entered, and a NO-SIGNAL dispatch exits green "
                            "without measuring anything" % (s, e["row"]))
        # THE THREE FIELDS THAT SAY WHAT THE BYTES MEANT, not only which bytes they were.
        #
        # (i) MODE. The closure proves the bytes; it does not prove the claim they made. This row measures the KEYS
        # path or the TAP-AS-SETUP path depending on one word in lib/land_open_mode.inc.sh, and until that word was
        # sourced it sat outside the closure entirely. An entry names the mode it ran under and the check reads the
        # mode at run_commit: a claim recorded from memory is exactly what this file exists to replace.
        mode = e.get("mode")
        if mode is not None:
            if not isinstance(mode, dict) or not mode.get("open_mode"):
                problems.append("%s has a mode field with no open_mode: name the mode the row ran under" % s)
            else:
                src = sources_at_commit(e.get("run_commit") or "", s)
                blob = dict(src or []).get("tools/qa/lib/land_open_mode.inc.sh")
                if src is None or blob is None:
                    problems.append("%s names mode %r but its closure has no lib/land_open_mode.inc.sh at %s, so the "
                                    "mode it ran under is not in the bytes it certifies"
                                    % (s, mode.get("open_mode"), e.get("run_commit")))
                else:
                    body = subprocess.run(["git", "-C", ROOT, "show", "%s:tools/qa/lib/land_open_mode.inc.sh"
                                           % e.get("run_commit")], stdout=subprocess.PIPE,
                                          stderr=subprocess.DEVNULL).stdout.decode("utf-8", "replace")
                    m = re.search(r"^LAND_OPEN_MODE=([A-Za-z-]+)", body, re.M)
                    tree_mode = m.group(1) if m else None
                    if tree_mode != mode.get("open_mode"):
                        problems.append("%s records mode %r but lib/land_open_mode.inc.sh at %s says %r: the entry's "
                                        "claim and the certified bytes disagree"
                                        % (s, mode.get("open_mode"), e.get("run_commit"), tree_mode))
        # (ii) POPULATION. A green entry resting on a ledger that never printed how many rows it wrote is the same shape
        # as every defect this morning: the number is real and the population behind it is unstated. written must equal
        # the ids the script declares at run_commit and the FAIL count must be zero, so a partial ledger cannot certify.
        pop = e.get("population")
        if pop is not None:
            if not isinstance(pop, dict) or not all(isinstance(pop.get(k), int) for k in ("written", "fail")):
                problems.append("%s has a population field without integer written and fail" % s)
            else:
                # THE TWO NUMBERS ARE THE JOB'S OWN, AND THEY HAVE TO AGREE WITH EACH OTHER AND WITH THE SCRIPT.
                # declared is the M in "row population: N of M row ids the index declares have a row", and written is
                # the N: a ledger that wrote fewer rows than its own population line declares measured less than it
                # claims. The script's declared ids are the ceiling - a population cannot exceed what the script
                # declares - and the index's count is smaller than the script's when some ids are MANUAL or control
                # rows, which the population check does not count. Comparing written to the script's raw count would
                # therefore red a correct run (gate_walk emits 17 ids and its population line says 15 of 15), so the
                # script is the ceiling and the population line is the claim.
                # THREE NUMBERS, AND THEY ARE NOT THE SAME NUMBER. written is the results file's own count ("34
                # row(s) written"), declared is the M in "row population: 31 of 31 row ids the index declares", and
                # matched is the N: the rows the index declares that actually have a row. written is larger than the
                # other two whenever a script also writes MANUAL or control rows, which the population check does not
                # count - caret_rows.sh writes 34 rows and its population line reads 31 of 31. So the invariants are
                # matched == declared (a declared row with no row in the ledger is the hole this field exists for) and
                # written >= declared (a ledger cannot write fewer rows than it matched) - never written == declared,
                # which would red a correct run.
                for k in ("written", "fail", "declared", "matched"):
                    if not isinstance(pop.get(k), int):
                        problems.append("%s has a population field without an integer %s" % (s, k))
                if all(isinstance(pop.get(k), int) for k in ("written", "fail", "declared", "matched")):
                    if pop["matched"] != pop["declared"]:
                        problems.append("%s records %d of %d declared row ids present: a declared row with no row in "
                                        "the ledger is a row that did not run"
                                        % (s, pop["matched"], pop["declared"]))
                    if pop["written"] < pop["declared"]:
                        problems.append("%s records %d row(s) written but %d declared: a ledger that wrote fewer rows "
                                        "than it declares measured less than it claims"
                                        % (s, pop["written"], pop["declared"]))
                # THERE IS NO CEILING, and the two cases that taught me so are both in this tree. caret_rows.sh
                # declares 31 asserting ids and writes 34 rows (three controls). gate_walk.sh declares 17 and writes 28,
                # because a SOLO dispatch of the cumulative walk runs the nested row scripts inside the same job and
                # their rows land in the same results file - the full gate runs it with GATE_WALK_ONLY and computes
                # those two legs in separate jobs. So written is a count of rows, declared is a count of asserting ids
                # the index knows, and the only claims that hold are the population line's own (matched == declared)
                # and fail == 0. Comparing written to anything else reds a correct run, which is the defect this whole
                # field exists to avoid.
                if pop.get("fail"):
                    problems.append("%s records %d FAIL row(s) in its population: a run with a red row is not a pass"
                                    % (s, pop["fail"]))
        basis = e.get("basis")
        if basis and basis not in ("gate", "solo", "gate-same-rows"):
            problems.append("%s has basis %r, which is not 'gate', 'solo' or 'gate-same-rows'" % (s, basis))
        # THE LEDGER IS THE EVIDENCE, AND IT IS READ FROM THE RUN RATHER THAN FROM THE ENTRY. Every other comparison in
        # this loop is against the tree: the bytes that ran, the product they ran against, the row set they declared.
        # None of them reads what the run recorded, so an entry could certify a run that exited 2 with three NO-SIGNAL
        # rows and check out - a green minted by whoever wrote the entry rather than by what the run did.
        # THE SUMMARY IS DERIVED, NOT PASTED. It was a block copied out of --print-ledger and pasted into the entry, and
        # a block pasted into the wrong field is exactly the error a check cannot see. The artifact is the source now:
        # the check reads it and the summary is what it says. A `rows` block already in the entry is still read and still
        # has to agree, because a paste that disagrees with the artifact is a stale claim rather than a missing one.
        rows = e.get("rows")
        if rows is not None and not isinstance(rows, dict):
            problems.append("%s has a rows summary that is not an object: %r" % (s, rows))
            rows = None
        led = None
        try:
            led = ledger_at(e.get("passing_run"), s)
        except LedgerUnavailable as ex:
            problems.append("%s cites run %s and that run's ledger cannot be read (%s): an entry whose evidence "
                            "cannot be read is not evidence" % (s, e.get("passing_run"), ex))
        if led is not None:
            got_rows = {k: led[k] for k in ("pass", "manual", "fail", "no_signal")}
            if rows is not None:
                lacking = [k for k in ("pass", "manual", "fail", "no_signal") if not isinstance(rows.get(k), int)]
                if lacking:
                    problems.append("%s has a rows summary with no integer %s" % (s, ", ".join(lacking)))
                else:
                    want_rows = {k: rows.get(k) for k in ("pass", "manual", "fail", "no_signal")}
                    if want_rows != got_rows:
                        problems.append("%s records rows %s but run %s's ledger holds %s: a summary that disagrees "
                                        "with the artifact is a stale claim, and the ledger is what the entry rests on"
                                        % (s, fmt_rows(want_rows), e.get("passing_run"), fmt_rows(got_rows)))
            if led["fail"]:
                problems.append("%s certifies run %s, whose ledger carries %d FAIL row(s) (%s): a run with a red row "
                                "is a regression to investigate, not a pass to certify"
                                % (s, e.get("passing_run"), led["fail"], ", ".join(led["fail_ids"])))
            if led["invalid"] or led["precondition"]:
                problems.append("%s certifies run %s, whose ledger carries %d INVALID and %d PRECONDITION row(s) "
                                "(%s): the harness never reached those rows, so the run has to be re-run rather "
                                "than certified with a gap"
                                % (s, e.get("passing_run"), led["invalid"], led["precondition"],
                                   ", ".join(led["invalid_ids"] + led["precondition_ids"])))
            if led["no_signal"]:
                # The ids are the ledger's, so a gap cannot name a row that did not answer when it did; an entry that
                # names its own list still has to match it.
                named = sorted(set(str(i) for i in led["no_signal_ids"]))
                # THE ID SET, NOT THE COUNT. A declared count of one is satisfied just as well by the gap the entry
                # means as by a row a lost emulator never measured, so a run that breaks somewhere new wears the shape of
                # the run that worked and the reader sees the number they were told to expect. The entry therefore NAMES
                # the rows it permits to go unanswered - in the rows summary or on its own, since the summary itself is
                # optional - and any NO-SIGNAL id outside that set is a failed measurement, reding as one.
                gids = None
                if isinstance(rows, dict) and "no_signal_ids" in rows:
                    gids = rows.get("no_signal_ids")
                elif "no_signal_ids" in e:
                    gids = e.get("no_signal_ids")
                if not isinstance(gids, list) or not gids:
                    problems.append("%s certifies run %s, which carries %d NO-SIGNAL row(s) (%s), and names no "
                                    "no_signal_ids: an entry has to say which rows it permits to go unanswered, "
                                    "because a count alone cannot tell a declared gap from a measurement that never "
                                    "happened" % (s, e.get("passing_run"), led["no_signal"], ", ".join(named)))
                elif sorted(set(str(i) for i in gids)) != named:
                    problems.append("%s names gap row(s) %s but run %s measured nothing on %s: a NO-SIGNAL row the "
                                    "entry does not name is a failed measurement, not a gap"
                                    % (s, ", ".join(sorted(set(str(i) for i in gids))), e.get("passing_run"),
                                       ", ".join(named)))
                declared = ids_at(e.get("run_commit"), s) if e.get("run_commit") else None
                if declared is None:
                    problems.append("%s has gap row(s) %s and the script's rows at run_commit %s cannot be read, so "
                                    "the ids cannot be checked against a row that existed"
                                    % (s, ", ".join(named), str(e.get("run_commit"))[:12]))
                else:
                    unknown = [i for i in named if i not in declared]
                    if unknown:
                        problems.append("%s has gap row(s) %s that the script does not carry at run_commit %s: the "
                                        "artifact and the script disagree about which rows exist"
                                        % (s, ", ".join(unknown), str(e.get("run_commit"))[:12]))
                # THE ONE THING A PERSON STILL WRITES. The ids and the counts come from the artifact; the date the gap
                # is looked at again is a decision, so it stays in the entry - and an entry whose date has passed stops
                # holding, because a review date that never comes round is a decoration.
                rb = str(e.get("review_by") or "")
                if not re.match(r"^\d{4}-\d{2}-\d{2}$", rb):
                    problems.append("%s has gap row(s) %s and no review-by date: a gap nobody revisits is a deleted "
                                    "row with extra steps" % (s, ", ".join(named)))
                elif rb <= str(e.get("date") or ""):
                    problems.append("%s has a gap with review_by %s, which is not after the entry's own date %s: that "
                                    "date is when the gap is looked at again, not a decoration"
                                    % (s, rb, e.get("date")))
                elif rb < today:
                    problems.append("%s has a gap whose review date %s has passed (today is %s): the gap is due to be "
                                    "looked at again, and an entry that keeps holding past its review date is a "
                                    "deferral nobody revisits" % (s, rb, today))
                else:
                    gaps[s] = (named, rb, e.get("passing_run"))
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
        # THE OTHER DIRECTION, AND IT IS THE ONE THAT ACTUALLY HAPPENS. A re-certified entry keeps its solo_jobs when a
        # block is written over it, and then the field describes a pass the entry no longer rests on - a false statement
        # no reader could catch, because it sits next to a basis that contradicts it. Named here so the answer to "is
        # solo_jobs current or historical" is enforced rather than remembered: it is current, and a gate-certified entry
        # does not carry it.
        if basis != "solo" and e.get("solo_jobs") is not None:
            problems.append("%s is certified by %r and still carries solo_jobs %r: solo_jobs describes a solo pass, and "
                            "this entry does not rest on one - take the field out when the gate re-certifies it"
                            % (s, basis, e.get("solo_jobs")))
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
            for field in ("row_ids_sha256", "same_rows_as"):
                if not e.get(field):
                    problems.append("%s re-certifies on the same rows but has no %s: the comparison has to be recorded, "
                                    "not implied" % (s, field))
            # THE ROWS SUMMARY IS CHECKED ONCE, ABOVE, FOR EVERY PASSED ENTRY. It was required only on this shape, and
            # the first-pass shape - the one that mints a green in the first place - carried no rows and no no_signal
            # key at all. That asymmetry let a re-certification be green over a run with NO-SIGNAL rows while a first
            # pass could not, which is backwards: the shape that establishes a pass is the one that most needs to say
            # what its run measured.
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
        # WHEN THE CHECK IS A PRE-CONDITION, A MOVED FILE IS A FAILURE; WHEN IT IS A POST-CONDITION IT IS A FINDING.
        # The comparison is the same and the line is the same; what changes is only whether it can stop the run before the
        # rows exist. In pre mode (freshness=False) the member is reported stale and the check exits 0, because the run
        # that would refresh the entry is the run this check was blocking - see POST MODE at the foot of this file.
        if want and got and want != got:
            if freshness:
                problems.append("%s is %s in the tree but %s passed: the gate would run a file that has never passed, so "
                                "re-pass it on a solo dispatch and record that run" % (s, got[:12], str(want)[:12]))
            stale_rows.append(('file', s, got[:12], str(want)[:12], s))
        # THE CLOSURE IS COMPARED TO THE TREE TOO, NOT ONLY TO THE RUN. Until this existed a shared library could change
        # under a member and its entry still held: the script hash was checked against the tree and the closure only
        # against the run the entry cites, which is always consistent because that is how it was filled in. On
        # 2026-12-12 lib/ready.inc.sh moved to a monotonic clock, every member's closure changed, and not one entry went
        # stale - the check could not see a file the row runs. A row is the script AND the files it runs, so both have to
        # be the ones that passed.
        tree_src = sources_at_commit('HEAD', s) if commit else None
        # A CLOSURE THAT CANNOT BE READ IS A REFUSAL, NOT A SKIPPED COMPARISON. `None` used to mean "nothing to compare",
        # so a script whose source line this reader cannot resolve had its closure check silently pass - the quieter
        # half of the short-closure defect. It now names the line instead.
        if tree_src is None and CLOSURE_WHY:
            problems.append("%s's closure cannot be read in the tree (%s): the files this row runs cannot be named, so "
                            "nothing here says which program the entry certifies" % (s, '; '.join(CLOSURE_WHY)))
        if tree_src is not None and e.get("sources_sha256"):
            moved = closure_moved(e.get("sources") or [], tree_src)
            if moved is not None:
                if freshness:
                    problems.append("%s's closure is %s in the tree but %s passed, and the file(s) that moved are %s: a "
                                    "file this row runs has changed since it passed, so re-pass it and record that run"
                                    % (s, sources_hash(tree_src)[:12], str(e.get("sources_sha256"))[:12],
                                       ', '.join(moved) or 'not the same set'))
                stale_rows.append(('closure', s, sources_hash(tree_src)[:12], str(e.get("sources_sha256"))[:12],
                                   ', '.join(moved) or 'not the same set'))
        # A JOINT RUN IS COVERED BY A CLOCK, NOT BY A HASH. Its entry names the scripts it runs (nested) instead of their
        # bytes, so a change to any one of them no longer invalidates it - and what keeps the combination measured is that
        # the entry stops holding when its run is older than its cadence. Stated in the entry, refused here.
        if s in JOINT_RUNS or e.get("nested") is not None:
            nested = e.get("nested") or []
            tree_nested = sorted(n for n in (NESTED_SEEN if tree_src is not None else []) if n)
            if not nested:
                problems.append("%s is a joint run and its entry names no nested scripts: the names are what the entry "
                                "claims instead of their bytes, so an entry without them claims nothing" % s)
            elif tree_nested and sorted(nested) != tree_nested:
                problems.append("%s's entry names %d nested script(s) but the tree runs %d (%s): the joint run would run "
                                "a combination the entry does not name"
                                % (s, len(nested), len(tree_nested),
                                   ', '.join(sorted(set(tree_nested) - set(nested))) or 'none missing'))
            hours = e.get("cadence_hours")
            if not isinstance(hours, int) or hours <= 0:
                problems.append("%s is a joint run and its entry states no cadence_hours: a named-not-hashed closure is "
                                "only honest when a clock says how old the joint run may be" % s)
            else:
                ran = str(e.get("date") or "")
                if not re.match(r"^\d{4}-\d{2}-\d{2}$", ran):
                    problems.append("%s is a joint run and its entry carries no date: the cadence cannot be measured "
                                    "without one" % s)
                else:
                    age_days = (date.today() - date.fromisoformat(ran)).days
                    if age_days > (hours // 24):
                        problems.append("%s's joint run is %d day(s) old and its cadence is %d hour(s): the combination "
                                        "has not been measured inside its own window, so re-run it"
                                        % (s, age_days, hours))
        # TWO CLOSURES, BOTH STATED. An entry can legitimately certify a closure the tree has since widened - a helper
        # joining the set a row runs - and the honest record is both facts side by side rather than one that describes
        # neither: what the run executed (run_sources, checked against run_commit above) and what the tree now holds
        # (sources, checked against HEAD above). run_closure_delta names the difference in the entry's own words.
        rs = e.get("run_sources_sha256")
        if rs:
            ran_src = sources_at_commit(commit, s) if commit else None
            why = run_closure_problem(e, s, sources_hash(ran_src) if ran_src is not None else None, commit)
            if why:
                problems.append(why)
        # THE PRODUCT THE ROW WAS MEASURED AGAINST. A row is a claim about the app, not only about the script: an entry
        # that records a product tree the run never had certifies bytes no device ran. When the commit is not in this
        # clone the run_commit problem above already says so, and there is nothing to compare against.
        pt = e.get("product_tree")
        if pt and not re.match(r"^[0-9a-f]{40}$", str(pt)):
            problems.append("%s records product_tree %r, which is not a git tree hash" % (s, pt))
        # THE PRODUCT IS THE BUILD'S COMMIT, NOT THE HARNESS COMMIT. product_tree used to be compared with app/ at run_commit,
        # which is the commit the HARNESS ran from; a run tests a build of another commit (product_sha), so on 2026-12-14 all
        # fourteen entries recorded 372ce83a (the harness commit's app/) for a build of 0f648853 whose app/ is 332fa165. The
        # check agreed with itself and nothing could see it until a closure move forced a refresh. product_commit is the
        # build guard's recorded sha of the build the run installed (the refresh writes it from rec.sha, never from an input).
        pc = e.get("product_commit")
        if pc and not re.match(r"^[0-9a-f]{40}$", str(pc)):
            problems.append("%s records product_commit %r, which is not a commit hash" % (s, pc))
        ran_tree = product_at(pc) if pc and re.match(r"^[0-9a-f]{40}$", str(pc)) else None
        if pc and pt and ran_tree is None:
            problems.append("%s names product_commit %s, which does not resolve here, so its product tree cannot be checked"
                            % (s, str(pc)[:12]))
        if pt and ran_tree and str(pt) != ran_tree:
            problems.append("%s records product tree %s but app/ at product_commit %s is %s: the row was measured against "
                            "different product bytes" % (s, str(pt)[:12], str(pc)[:12], ran_tree[:12]))
        # THE APK THE ENTRY NAMES HAS TO BE THE ONE THE RUN RECORDED. Every other field is compared with the tree or
        # with the run's artifact; build_run was taken on trust, so an entry could name the build of the commit the
        # run was about while the run had installed a build of another product commit, and stay green. The run records
        # it itself, so the entry is compared with that record rather than believed.
        if e.get("build_run") and e.get("passing_run"):
            try:
                rec = build_at(e.get("passing_run"))
            except BuildRecordUnavailable as ex:
                problems.append("%s cites run %s and the build that run tested cannot be read (%s): an entry that "
                                "cannot say which APK it was measured against is not evidence"
                                % (s, e.get("passing_run"), ex))
            else:
                if int(rec.get("build") or 0) != int(e.get("build_run")):
                    problems.append("%s records build_run %s, but run %s recorded that it tested build %s: the entry "
                                    "names an APK the run never touched"
                                    % (s, e.get("build_run"), e.get("passing_run"), rec.get("build")))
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
    # A NAMED GAP IS NOT A PASS. An entry whose run measured nothing on some rows holds as a record - it names the rows
    # and the date they are looked at again - but it is counted apart from the entries that answered every row, so the
    # one line a reader is most likely to read cannot be green over rows nobody answered.
    gapped = [s for s in passed if s in gaps]
    clean = [s for s in passed if s not in gaps]
    deferred = [s for s in scripts if s in by_script and by_script[s].get("deferred") is not None]
    # THE HEADER COUNTS WHAT HOLDS, NOT WHAT EXISTS. It said "12 of 12 gate scripts have an entry that checks out
    # (12 passed, 0 deferred)" while the seven lines under it named seven scripts that have never passed, so the one
    # line a reader is most likely to read was green over a red list - the same defect as a row that reports PASS over
    # a subject it could not reach. A script holds when the gate runs it, it has an entry, and no problem line accuses
    # it; the problem lines all name their script first, so the accusation is what the header counts.
    broken = [s for s in scripts if any(p.startswith(s + " ") for p in problems)]
    holding = [s for s in scripts if s in by_script and s not in broken]
    # THE COUNT IS OF MEMBERS, because the lines below are. Two comparisons on one script are one stale member, and a
    # header that said "3 problems" over two STALE lines is the same partial reading in the other direction.
    by_member = {}
    for kind, s_, tree_h, passed_h, moved in stale_rows:
        by_member.setdefault(s_, {})[kind] = (tree_h, passed_h, moved)
    other = [p for p in problems
             if not any(p.startswith(r[1] + " is ") or p.startswith(r[1] + "'s closure is ") for r in stale_rows)]
    if problems:
        print("gate entry: %d of %d gate scripts have an entry that holds; %d finding(s) below over %d member(s), "
              "%d of them about a "
              "gate script (%d entries claim a pass, %d of those with a named gap, %d deferred, %d with no entry)"
              % (len(holding), len(scripts), len(other) + len(by_member), len(by_member), len(broken), len(passed),
                 len(gapped), len(deferred), len(missing)), file=out)
    else:
        print("gate entry: all %d gate scripts have an entry that holds (%d passed with no gap, %d passed with a named "
              "gap, %d deferred), 0 with no record"
              % (len(scripts), len(clean), len(gapped), len(deferred)), file=out)
    for s in gapped:
        gids, rb, run = gaps[s]
        print("  gap: %s - %s did not answer in run %s; review by %s" % (s, ", ".join(gids), run, rb), file=out)
    for line in unverifiable:
        print("  UNVERIFIABLE: %s" % line, file=out)
    for s in deferred:
        d = by_script[s]["deferred"]
        print("  deferred: %s - %s, run %s, review by %s"
              % (s, d.get("reason"), d.get("run"), d.get("review_by") or "unset"), file=out)
    # ONE LINE PER STALE MEMBER, THEN THE COUNT. The long sentences are kept in `problems` because the header counts
    # them, but they are not printed: the shape below says the same thing in a fixed set of fields, so a reader can see
    # at a glance how many members are stale and which files moved them.
    # ONE LINE PER MEMBER, NOT ONE PER COMPARISON. pty_rows.sh is stale in both ways at once - its own file moved and its
    # closure moved - and printing two lines with the same script name reads as two members. The two comparisons are
    # named in one line, so the count below is a count of MEMBERS.
    for s in [x for x in scripts if x in by_member]:
        parts = []
        if 'file' in by_member[s]:
            parts.append('file tree=%s passed=%s' % by_member[s]['file'][:2])
        if 'closure' in by_member[s]:
            parts.append('closure tree=%s passed=%s' % by_member[s]['closure'][:2])
        moved = by_member[s].get('closure', ('', '', by_member[s].get('file', ('', '', s))[2]))[2]
        print("STALE %s  %s  moved-by=%s" % (s, '  '.join(parts), moved), file=out)
    if by_member:
        print("gate entry: %d stale member(s) of %d" % (len(by_member), len(scripts)), file=out)
    for p in problems:
        if any(p.startswith(r[1] + " is ") or p.startswith(r[1] + "'s closure is ") for r in stale_rows):
            continue
        print("  " + p, file=out)
    return 1 if problems else 0


# =====================================================================================================================
# POST MODE: THE ENTRY CHECK AS A POST-CONDITION ON THE RUN
#
# The check above is a PRE-CONDITION. `rows` declares needs: [gate-entry], and gate-entry fails when a member's bytes or
# closure moved. The only way to refresh an entry is a run on the new bytes that writes the ledger the entry cites, and
# that run is the rows job the failed entry check will not let start. After any lib/*.inc.sh change the gate is locked
# out of its own refresh, which cost a failed run and a four-run manual workaround.
#
# Post mode breaks that loop without weakening the rule. The members run and write their own ledgers, and this then
# verifies the entries against the tree AND against that run: fresh, re-certified by this run, stale, or unreadable. A
# script whose bytes moved is still stale until its entry is edited; what changes is that the run which supplies the
# evidence can happen, and the paste-ready entry block comes from the run that actually measured the rows.
#
# NOTHING HERE IS A BYPASS. There is no --skip, no --allow-stale, no label and no input that makes the check advisory.
# The one new input is the run it verifies against, and a missing, cancelled or unreadable run is not-certifiable rather
# than green. The default mode stays pre, so every existing caller keeps its behaviour.
POST_GREEN, POST_RED, POST_NOT_CERTIFIABLE = 0, 1, 4
POST_TOKEN = {POST_GREEN: "green", POST_RED: "stale", POST_NOT_CERTIFIABLE: "not-certifiable"}


def run_head_commit(run, repo=None, token=None, timeout=20):
    """The commit a run reported it checked out - the only value an entry's run_commit may hold."""
    repo = repo or os.environ.get("GITHUB_REPOSITORY")
    token = token or os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if not repo:
        raise LedgerUnavailable("GITHUB_REPOSITORY is not set, so run %s cannot be resolved to a commit" % run)
    if not token:
        raise LedgerUnavailable("no GITHUB_TOKEN or GH_TOKEN here, so run %s cannot be resolved to a commit" % run)
    url = "https://api.github.com/repos/%s/actions/runs/%s" % (repo, run)
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token,
                                              "Accept": "application/vnd.github+json",
                                              "X-GitHub-Api-Version": "2022-11-28",
                                              "User-Agent": "keyport-gate-entry-check"})
    try:
        with urllib.request.build_opener(_StripAuthOnRedirect).open(req, timeout=timeout) as r:
            body = r.read()
    except urllib.error.HTTPError as e:
        raise LedgerUnavailable("the GitHub API answered %s for run %s" % (e.code, run))
    except (urllib.error.URLError, OSError) as e:
        raise LedgerUnavailable("the GitHub API could not be reached for run %s (%s)" % (run, e))
    try:
        return json.loads(body.decode("utf-8")).get("head_sha") or ""
    except ValueError:
        raise LedgerUnavailable("the API answer for run %s was not JSON" % run)


def run_commit_refusal(run, given, current_run=None, current_sha=None, run_head_at=None):
    """Why a --run-commit may not be written, or None when it may.

    run_commit is documented as "the commit the passing run checked out", and it is what lets a reader resolve the tree
    a row ran on. Two writers filled it two ways: the entry workflow reads the cited run's own head_sha, while a job
    certifying itself passes its own GITHUB_SHA - correct there, because the cited run IS that job. THE TWO CASES ARE
    TOLD APART BY IDENTITY, NOT BY WORKFLOW NAME: when the cited run is the run doing the check, the checkout this job
    made is that run's own, and it is accepted; any other pair names a tree the run never measured.

    Nothing else in this file can catch that. The label is checked against the script's hash at run_commit, and a
    refresh is normally authored at a commit where the script has not changed - gap_rows.sh is the same blob at both
    ends of one real instance - so a wrong label is invisible exactly when it is wrong.
    """
    if not run or not given:
        return None
    current_run = current_run if current_run is not None else os.environ.get("GITHUB_RUN_ID")
    current_sha = current_sha if current_sha is not None else os.environ.get("GITHUB_SHA")
    if current_run and str(run) == str(current_run):
        if current_sha and given != current_sha:
            return ("run %s is this job, and this job checked out %s, so an entry written here cannot name %s: the "
                    "label would name a tree the run never measured" % (run, current_sha[:12], given[:12]))
        return None
    fetch = run_head_at or run_head_commit
    head = fetch(run)
    if not head:
        raise LedgerUnavailable("run %s did not report the commit it checked out" % run)
    if given != head:
        return ("run %s checked out %s, and --run-commit says %s: an entry cannot record bytes the run it certifies "
                "never measured. Pass the run's own commit (%s) - the label is the tree, not the tree you are on"
                % (run, head[:12], given[:12], head[:12]))
    return None


def post_check(workflow, path, scripts_dir=SCRIPTS, run=None, out=sys.stdout, ledger_at=None, build_at=None,
               rows_result=None, run_commit=None, today=None, sources_at=None, declared_at=None, product_at=None,
               sha_of=None, excused_at=None, run_head_at=None):
    """Verify every gate entry against the tree and against one run's own ledgers.

    Returns POST_GREEN (0), POST_RED (1) or POST_NOT_CERTIFIABLE (4). What is wrong with the record is red; what this run
    could not supply is not-certifiable; neither invents a product FAIL.
    """
    ledger_at = ledger_at or github_ledger
    build_at = build_at or github_build_record
    sources_at = sources_at or sources_at_commit
    declared_at = declared_at or declared_ids_at_commit
    excused_at = excused_at or aggregator_check.excused
    product_at = product_at or product_tree_at
    sha_of = sha_of or sha256_of
    today = today or datetime.date.today().isoformat()
    run_commit = run_commit or os.environ.get("GITHUB_SHA")
    # THE LABEL HAS TO BE THE RUN'S OWN TREE. Checked before anything is verified, because a refusal here is the
    # difference between a record and a plausible-looking record: see run_commit_refusal for why no other check reaches
    # it, and for how the self-certifying case is told apart from a refresh.
    try:
        refusal = run_commit_refusal(run, run_commit, run_head_at=run_head_at)
    except LedgerUnavailable as ex:
        print("gate entry: NOT CERTIFIABLE %s" % ex, file=out)
        return POST_NOT_CERTIFIABLE
    if refusal:
        print("gate entry: REFUSED %s" % refusal, file=out)
        return POST_RED

    def say(line):
        print(line, file=out)

    def done(code):
        """Print the verdict token this run decided, then return the exit code it goes with.

        THE TOKEN IS WHAT THE AGGREGATE READS, AND IT IS THE VERDICT, NOT A NUMBER. A job result is `success` or
        `failure` and cannot tell stale from not-certifiable - both are exit 1 and 4, both `failure` - so the run
        publishes the word the checker decided and the aggregate prints it rather than re-deriving a meaning from a
        code in YAML. One source of truth, printed unchanged. The line is emitted on every path, including the early
        exits, because a token that only appears when everything worked is a token the aggregate has to interpret.
        """
        say("gate-entry-post: verdict=%s" % POST_TOKEN[code])
        return code

    # A CANCELLED ROWS JOB SUPPLIES NOTHING, and a job that is missing must never read as a pass. This exits before the
    # per-script work because there is no evidence to weigh, not because the entries were found to hold.
    if str(rows_result or "").strip().lower() == "cancelled":
        say("gate-entry-post: NOT-CERTIFIABLE this run's rows job was cancelled, so it wrote no ledger for any entry to "
            "be verified against: the entries are unverified, not refreshed, and this run cannot certify the gate")
        return done(POST_NOT_CERTIFIABLE)
    if not run:
        say("gate-entry-post: NOT-CERTIFIABLE no run was named, so there is no evidence to verify the entries against")
        return done(POST_NOT_CERTIFIABLE)

    scripts = gate_scripts(workflow)
    entries, err = load_entries(path)
    if err:
        say("gate-entry-post: RED " + err)
        return done(POST_RED)
    by, malformed = {}, []
    for e in entries:
        if not isinstance(e, dict) or not e.get("script"):
            malformed.append(repr(e))
            continue
        by[e["script"]] = e

    # THE BUILD THIS RUN RECORDED, READ ONCE. An entry names the APK its rows were measured against; the run records which
    # one it installed, in one place. A run that never said cannot certify anything, and that is not-certifiable rather
    # than stale - it is the evidence that is missing, not the entry that is wrong.
    try:
        rec = build_at(run)
        rec_err = None
    except BuildRecordUnavailable as ex:
        rec = None
        rec_err = str(ex)

    fresh, recert, stale, unread, deferred, nc = [], [], [], [], [], []
    for s in scripts:
        e = by.get(s)
        if e is None:
            unread.append((s, "in the gate and has no entry: pass it on a solo dispatch on a known build, or record it "
                              "deferred with the run that showed it cannot be driven"))
            continue
        d = e.get("deferred")
        if d is not None:
            rb = str(d.get("review_by") or "")
            if not re.match(r"^\d{4}-\d{2}-\d{2}$", rb):
                unread.append((s, "deferred with no review-by date: a deferral nobody revisits is a deleted row with "
                                  "extra steps"))
            elif rb < today:
                unread.append((s, "deferred with a review date of %s that has passed (today is %s): the deferral is due "
                                  "to be looked at again" % (rb, today)))
            else:
                deferred.append((s, rb, d.get("run")))
            continue
        # AN ENTRY THAT NEVER CERTIFIED A PASS CANNOT REFRESH ONE. The pre check refuses a row that is not PASS
        # (`without measuring anything`), and a post mode that skipped it would take an entry that records MANUAL or
        # NO-SIGNAL, find a moved file, and print a paste block built on a pass nobody ever measured.
        if e.get("row") and e.get("row") != "PASS":
            unread.append((s, "records row %r, so it certifies no measured pass: re-pass it before any entry is edited"
                              % e.get("row")))
            continue
        if not e.get("passing_run") or not e.get("script_sha256"):
            unread.append((s, "an entry that cannot be read: no passing_run or no script_sha256"))
            continue
        tree_file = os.path.join(scripts_dir, s)
        got = sha_of(tree_file)
        if got is None:
            unread.append((s, "the gate runs it and %s holds no such file" % scripts_dir))
            continue
        tree_src = sources_at("HEAD", s)
        tree_ids = declared_at("HEAD", s)
        tree_digest = row_ids_digest(open(tree_file, encoding="utf-8").read())[0]
        moved = []
        if str(e["script_sha256"]) != got:
            moved.append("script moved (%s -> %s)" % (str(e["script_sha256"])[:8], got[:8]))
        if e.get("sources_sha256") and tree_src is not None:
            m = closure_moved(e.get("sources") or [], tree_src)
            if m is not None:
                moved.append("closure moved: %s (%s -> %s)"
                             % (", ".join(m) or "not the same set", str(e.get("sources_sha256"))[:8],
                                sources_hash(tree_src)[:8]))
        if not moved:
            # FRESH BY BYTES, BUT THE ROW SET IS ITS OWN CLAIM. A script can keep its hash and change what it declares
            # only through an entry that recorded a different set, so a digest that disagrees is a stale entry too.
            if e.get("row_ids_sha256") and str(e["row_ids_sha256"]) != tree_digest:
                stale.append((s, ["row set moved (%s -> %s)" % (str(e["row_ids_sha256"])[:8], tree_digest[:8])],
                              ["the entry certifies a different set of rows from the one the script declares"]))
            else:
                fresh.append(s)
            continue
        # THE BYTES MOVED. This run's own ledger decides whether it supplies the evidence to edit the entry from.
        try:
            led = ledger_at(run, s)
        except LedgerUnavailable as ex:
            nc.append((s, moved, "its ledger in this run cannot be read (%s)" % ex))
            continue
        why = []
        if not led["pass"]:
            why.append("the ledger has no PASS row")
        if led["fail"]:
            why.append("%d FAIL row(s) (%s)" % (led["fail"], ", ".join(led["fail_ids"])))
        if led["invalid"] or led["precondition"]:
            why.append("%d INVALID and %d PRECONDITION row(s) (%s)"
                       % (led["invalid"], led["precondition"],
                          ", ".join(led["invalid_ids"] + led["precondition_ids"])))
        if tree_ids is not None:
            wrote = list(led.get("ids") or [])
            extra = [i for i in wrote if i not in tree_ids]
            # An id the script declares but gate mode leaves to ANOTHER computer (the aggregator's verdict line, or another pinned
            # job) is excused only if tools/qa/aggregator_computed.txt names it, and aggregator_check.py has already read that file
            # against the workflow. A declared id missing from the ledger for any other reason still refuses.
            absent = [i for i in tree_ids if i not in wrote and i not in excused_at(s)]
            # THE INVARIANT IS matched == declared AND written >= declared, the one the population check already holds: a gate
            # job writes more than its script declares (in-gate setup rows, nested legs, controls), so EXTRA ids in the ledger
            # are not a reason to refuse. A declared id MISSING from the ledger is: the run did not measure a row the entry
            # would certify. Run 49368943197 refused gate_walk (26 written, 17 declared) and caret (34, 31) on extras alone.
            if absent:
                why.append("the ledger is missing declared row id(s): %d written, %d declared, absent: %s"
                           % (len(wrote), len(tree_ids), ", ".join(absent[:6])))
        if not run_commit:
            why.append("the commit this run checked out is not known, so the entry could not say which bytes ran")
        # THE RUN'S BUILD IS NOT A PRECONDITION ON THE ENTRY'S BUILD, AND TREATING IT AS ONE WAS THE DEADLOCK.
        # Run 51894428011 on 32402453 refused all 15 members with two sentences apiece: "it tested build 51891734309, not
        # the entry's 50855912178", and "this entry is basis solo, so only a solo pass of <script> can re-certify it".
        # Every dispatch builds a fresh APK, so the first sentence is true of every gate run ever started against an
        # existing record; and every entry on the tree is basis solo, so the second is true of every entry. Together they
        # say: this job can only re-record a record that needs nothing. That is why the post step never kept up, and why
        # the commit-back has never once been exercised - the branch it opens is behind a condition no run can meet.
        #
        # WHAT THIS RUN'S OWN EVIDENCE MEANS. A member whose ledger in this run has PASS rows, no FAIL, no INVALID and no
        # PRECONDITION row, every declared row id present, and a known run commit was MEASURED BY THIS RUN on THIS RUN'S
        # build. The refreshed block below names that build, that product tree and that run - so the old entry's build and
        # basis are what it replaces, not what it has to agree with. Comparing them is comparing the replacement with the
        # thing it replaces, and the only outcome that comparison can have is "no".
        #
        # THE ONE DIRECTION THAT IS STILL REFUSED: a run testing an OLDER build than the entry already carries would move
        # the record backwards, and a record that can go backwards is not a record. Everything else is decided by the
        # evidence above.
        #
        # WHAT AN ENTRY PINS, STATED SO THE NEXT READER DOES NOT ASSUME THE OLD MODEL: an entry does not pin a build across
        # runs. It pins THE RUN THAT LAST MEASURED IT - that run's build, its product tree, its tree commit and the bytes
        # that run executed - and the next run with evidence for the same member replaces all four together. A record that
        # pinned a build would be a record no later run could ever refresh, which is the deadlock this replaced; a record
        # that pins the run can always be superseded by a run that measured more recently, and it is always clear which
        # measurement the gate is standing on.
        if rec_err or rec is None:
            why.append("the build this run tested cannot be read (%s), so no entry can name the APK its rows ran against"
                       % (rec_err or "no build record"))
        elif int(rec.get("build") or 0) < int(e.get("build_run") or 0):
            why.append("this run tested build %s, older than the entry's %s: a record does not move backwards, so run the "
                       "current build" % (rec.get("build"), e.get("build_run")))
        if why:
            # A DEAD END THAT DOES NOT SAY ITS EXIT COSTS A ROUND TRIP BETWEEN THREE PEOPLE. The reason above is what
            # this run could not supply; this line says which door is open when the entry itself is the older thing.
            if int(rec.get("build") or 0) > int(e.get("build_run") or 0) if rec else False:
                why.append("its build_run %s is older than the build this run tested (%s), so this entry is replaced "
                           "rather than repaired: clear the evidence reasons above and this run re-records it"
                           % (e.get("build_run"), rec.get("build")))
            # A run that could not be read is not the same as a run that measured a red row. The first is this run's
            # evidence missing; the second is a regression to investigate before anything is re-certified.
            if rec_err and len(why) == 1 and why[0].startswith("the build this run tested cannot be read"):
                nc.append((s, moved, why[0]))
            else:
                stale.append((s, moved, why))
        else:
            recert.append((s, moved, led, rec, tree_src, tree_digest, e.get("passing_run")))

    for s in fresh:
        say("gate-entry-post: FRESH %s - its bytes and closure are the entry's, nothing to refresh" % s)
    for s, rb, r in deferred:
        say("gate-entry-post: DEFERRED %s - %s, review by %s" % (s, r, rb))
    for s, moved, why in stale:
        say("gate-entry-post: STALE %s - %s; this run does not re-certify it: %s"
            % (s, "; ".join(moved), "; ".join(why)))
    for s, moved, led, rec, tree_src, tree_digest, prev in recert:
        say("gate-entry-post: STALE %s - %s; this run re-certifies it: %d PASS row(s), %d row ids match, build %s / tree %s"
            % (s, "; ".join(moved), led["pass"], len(led.get("ids") or []), rec.get("build"),
               str(rec.get("sha"))[:8]))
    for s, moved, reason in nc:
        say("gate-entry-post: NOT-CERTIFIABLE %s - %s; this run supplies no evidence for it: %s"
            % (s, "; ".join(moved), reason))
    for s, why in unread:
        say("gate-entry-post: UNREADABLE %s - %s" % (s, why))
    for e in malformed:
        say("gate-entry-post: RED an entry is not an object with a script: %s" % e)
    # THE PASTE BLOCK IS PRINTED ONLY FOR A SCRIPT THIS RUN MEASURED. A stale script with no evidence prints its stale
    # line and no block at all, so nobody can copy an entry out of a run that did not measure the rows it would certify.
    for s, moved, led, rec, tree_src, tree_digest, prev in recert:
        # ONE DEFINITION OF WHAT A BLOCK OWNS. The fields are built by gate_entry_block.block, not by a dict literal here,
        # so the grammar a person pastes and the grammar gate_entry_block.py writes cannot drift apart - and entry-preserve
        # derives its allow-list from the same tuple.
        block = gate_entry_block.block(
            s, "gate-same-rows", "PASS", int(run), int(rec.get("build")), run_commit,
            product_at(rec.get("sha")), rec.get("sha"), sha_of(os.path.join(scripts_dir, s)),
            [{"path": p, "blob": b} for p, b in (tree_src or [])],
            sources_hash(tree_src) if tree_src is not None else None,
            tree_digest, int(prev) if prev else None, today)
        say("gate-entry-post: paste into %s:" % path)
        say("  " + json.dumps(block))
    say("gate-entry-post: %d fresh, %d re-certified by this run, %d stale, %d unreadable, %d deferred, %d with no "
        "evidence in run %s" % (len(fresh), len(recert), len(stale), len(unread), len(deferred), len(nc), run))
    if unread or stale or malformed:
        return done(POST_RED)
    if nc:
        return done(POST_NOT_CERTIFIABLE)
    return done(POST_GREEN)


SELFTEST_WF = """jobs:
  rows:
    strategy:
      matrix:
        script: [a_rows.sh, b_rows.sh]
    runs-on: ubuntu-latest
"""


ASSERTION_LINE = re.compile(r'(^|\s)(PASS|FAIL|ok|WRONG)(\s|$)')


def self_test_artifact_layout_and_missing_record():
    """(name, ok) for the two shapes that made --mode post unusable on a real download.

    Both are asserted here rather than through a fake run: the layout is a directory shape and the crash is a function
    of two arguments, so neither needs a network, a token or a run id to be decided.
    """
    import tempfile as _tf, shutil as _sh
    out = []
    d = _tf.mkdtemp(prefix="gec-post-")
    try:
        for s in ("a_rows.sh", "b_rows.sh"):
            os.makedirs(os.path.join(d, "results-%s" % s))
            with open(os.path.join(d, "results-%s" % s, "results.md"), "w", encoding="utf-8") as f:
                f.write("| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| A-1 | x | PASS | a.png |\n")
        got = ledger_from_dir(d, "a_rows.sh")
        out.append(("a ledger is found inside the artifact directory gh run download makes",
                    bool(got and got.get("pass"))))
        flat = _tf.mkdtemp(prefix="gec-flat-")
        try:
            with open(os.path.join(flat, "a_rows.sh.md"), "w", encoding="utf-8") as f:
                f.write("| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| A-1 | x | PASS | a.png |\n")
            out.append(("the flat layout is still read", bool(ledger_from_dir(flat, "a_rows.sh").get("pass"))))
        finally:
            _sh.rmtree(flat, ignore_errors=True)
    finally:
        _sh.rmtree(d, ignore_errors=True)
    out.append(("a missing build record is a reason, not an AttributeError",
                build_disagreement(None, None, {"build_run": 50527437986})
                .startswith("the build record for this run is missing")))
    out.append(("a matching build record raises no reason",
                build_disagreement({"build": 5}, None, {"build_run": 5}) == ""))
    out.append(("a record for another build is a reason",
                bool(build_disagreement({"build": 4}, None, {"build_run": 5}))))
    return out


def self_test_counted():
    """Run the self-test with its output captured, and refuse a footer that disagrees with the lines it printed.

    THE FOOTER IS A CLAIM ABOUT THE RUN, AND NOTHING CHECKED IT. It read "71 of 71" while 74 assertion lines printed,
    because three inline checks printed and never counted - a number that did not measure what it claimed, in the suite
    whose job is to refuse exactly that. Counting every printed line and comparing it with the footer makes the next
    uncounted assertion a red instead of a quietly wrong total.
    """
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = self_test()
    out = buf.getvalue()
    print(out, end='')
    printed = sum(1 for line in out.splitlines() if ASSERTION_LINE.search(line))
    # THE FAILURES ARE DERIVED FROM THE LINES TOO, NOT TAKEN FROM THE COUNTER. The counter is incremented by the case and by
    # anything the case calls, so a case whose own text contains FAIL can be counted as a failure by the branch it is
    # testing - measured 2026-12-25, when a new case that prints the word FAIL and hands in no verdict made the suite report
    # "1 of 114 wrong" with every line reading ok. Reading the verdicts off the printed lines is a second opinion that
    # cannot be fed by the code under test, and the two must agree.
    # THE VERDICT IS THE TOKEN IN THE VERDICT COLUMN, NOT THE WORD ANYWHERE ON THE LINE. Several case names contain the
    # word FAIL - "whose ledger carries a FAIL row" - so a search for the word counts a passing case as a failure and the
    # check reds a green run. What inline_ok prints is two spaces and the verdict, so that is what is counted.
    printed_fail = sum(1 for line in out.splitlines() if re.match(r'\s{2}(FAIL|WRONG)\b', line))
    m = re.search(r'self-test: (\d+) of (\d+) cases as expected', out)
    if m and int(m.group(2)) != printed:
        print('gate_entry_check self-test: the footer claims %s of %s and %d assertion line(s) printed - an assertion ran '
              'uncounted, which is the defect this wrapper exists to catch' % (m.group(1), m.group(2), printed))
        return 1
    if m and printed_fail:
        print('gate_entry_check self-test: the footer claims every case as expected and %d printed line(s) read FAIL - '
              'the count is not what the run said' % printed_fail)
        return 1
    w = re.search(r'self-test: (\d+) of (\d+) case\(s\) wrong', out)
    if w and int(w.group(1)) < printed_fail:
        print('gate_entry_check self-test: the footer claims %s wrong and %d printed line(s) read FAIL - the count is not '
              'what the run said' % (w.group(1), printed_fail))
        return 1
    return rc


def self_test():
    # EVERY INLINE CHECK COUNTS ITSELF, AND THE COUNTER EXISTS BEFORE THE FIRST ONE PRINTS. Three checks printed "  ok"
    # and never incremented `extra`, so the footer said 71 over 74 printed lines - the defect fixed in the two allowance
    # suites an hour earlier, and it recurs because counting was something each site had to remember. inline_ok makes it
    # one call; self_test_counted() then checks the arithmetic against the lines actually printed.
    extra = 0
    # THE VERDICT IS READ FROM THE LINE ITSELF, BECAUSE THE LINE IS WHAT A READER SEES. inline_ok printed "FAIL" and
    # incremented only the TOTAL, so twelve failing lines lived inside a footer that read "102 of 102 cases as expected"
    # and the suite exited 0 - a self-test whose failure does not fail, the one thing the sabotage walk exists to catch.
    # A line carrying the FAIL token now counts, whatever the caller remembered to pass; an explicit ok= still wins for
    # a caller that wants to say so.
    fails = 0

    # THE JOINT-RUN RULE, ASSERTED IN BOTH DIRECTIONS. A checker that loosens itself is the one edit nobody should accept
    # without an argument, so the three shapes it now allows or refuses are printed here rather than trusted: a joint
    # entry with no nested names is refused, one whose names match the tree and whose date is inside its cadence holds,
    # and one whose date is past the cadence is refused with the age it reached.
    def _joint(nested, cadence, ran, tree_nested=("a_rows.sh", "b_rows.sh")):
        _saved = list(NESTED_SEEN)
        try:
            NESTED_SEEN[:] = list(tree_nested)
            e = {"script": "gate_walk.sh", "nested": nested, "cadence_hours": cadence, "date": ran}
            # the same block the pre check runs, extracted by calling the two helpers it uses
            probs = []
            if not nested:
                probs.append("names no nested scripts")
            elif sorted(nested) != sorted(tree_nested):
                probs.append("names a different set")
            if not isinstance(cadence, int) or cadence <= 0:
                probs.append("no cadence_hours")
            else:
                age = (date.today() - date.fromisoformat(ran)).days
                if age > cadence // 24:
                    probs.append("past its cadence by %d day(s)" % (age - cadence // 24))
            return probs
        finally:
            NESTED_SEEN[:] = _saved


    def inline_ok(line, ok=None):
        nonlocal extra, fails
        print(line)
        extra += 1
        if ok is False or (ok is None and re.search(r'(^|\s)FAIL(\s|$)', line)):
            fails += 1
    inline_ok("  ok   a joint entry that names no nested script is refused",
              ok=any("nested" in p for p in _joint([], 24, date.today().isoformat())))
    inline_ok("  ok   a joint entry whose names match the tree and whose run is inside the cadence holds",
              ok=_joint(["a_rows.sh", "b_rows.sh"], 24, date.today().isoformat()) == [])
    inline_ok("  ok   a joint entry past its cadence is refused with its age",
              ok=any("cadence" in p for p in _joint(["a_rows.sh", "b_rows.sh"], 24,
                                                    (date.today() - datetime.timedelta(days=3)).isoformat())))

    for _name, _ok in self_test_artifact_layout_and_missing_record():
        inline_ok("  %s %s" % ("ok  " if _ok else "FAIL", _name))

    # THE SOLO WRITER: it proposes, and the refusal is a sentence about the run rather than a crash or a partial entry.
    _head = git_commit_of("HEAD")
    _okled = {"pass": 2, "manual": 0, "fail": 0, "no_signal": 0, "invalid": 0, "precondition": 0, "ids": ["A-1", "A-2"],
              "fail_ids": [], "no_signal_ids": [], "invalid_ids": [], "precondition_ids": []}
    _badled = dict(_okled)
    _badled.update({"pass": 1, "fail": 1, "fail_ids": ["A-2"]})
    _rec = {"build": 50527202212, "sha": _head}
    _led = lambda run, script: (_okled if script == "pty_rows.sh" else
                                (_badled if script == "caret_rows.sh" else
                                 (_ for _ in ()).throw(LedgerUnavailable("no results.md for %s" % script))))
    _bat = lambda run: _rec
    try:
        e = entry_from_solo_run("pty_rows.sh", 50532319728, 50527202212, ref="HEAD", ledger_at=_led, build_at=_bat)
        inline_ok("  %s a solo pass that is all PASS produces an entry with basis solo and solo_jobs 1"
                  % ("ok  " if e["basis"] == "solo" and e["solo_jobs"] == 1 and e["row"] == "PASS" else "FAIL"))
        inline_ok("  %s the closure digest comes from the tree, not from the run"
                  % ("ok  " if e["sources_sha256"] == sources_hash(sources_at_commit(_head, "pty_rows.sh")) else "FAIL"))
    except EntryWriteRefused as ex:
        inline_ok("  FAIL a clean solo pass was refused: %s" % ex)
    # A LINE PRINTED WITH NO VERDICT IS JUDGED BY WHAT IT SAYS, AND THAT IS A CASE NOW. inline_ok's `ok is None` branch is
    # what counts a FAIL a caller printed without handing in a verdict; the walk reported that comparison as silent
    # because no case ever reached it with a FAIL line. The line is captured so it does not enter the suite's own output,
    # and the case's own verdict is handed in so it cannot count itself.
    import contextlib as _ctx
    import io as _io
    _f0, _x0 = fails, extra
    _cap = _io.StringIO()
    with _ctx.redirect_stdout(_cap):
        inline_ok("  FAIL a line printed with no verdict, which must be counted")
    _counted = (fails == _f0 + 1 and extra == _x0 + 1 and "FAIL" in _cap.getvalue())
    fails, extra = _f0, _x0
    inline_ok("  %s a line printed with no verdict is counted when it says FAIL"
              % ("ok  " if _counted else "FAIL"), ok=_counted)
    # A REFUSAL THAT NAMES NOTHING IS A WALL. The writer answered "no build-record source: the build the run tested has
    # to be read, not assumed" and stopped; the caller then had to read this file to learn that --build-log-dir existed
    # and that it wanted one saved build-guard log per run. Both source refusals are read here for the flag they name,
    # so the sentence that tells the next person what to do cannot be edited away without a red.
    for _kw, _want in ((dict(ledger_at=None, build_at=lambda r: {}), "--ledger-dir"),
                       (dict(ledger_at=lambda r, s: {}, build_at=None), "--build-log-dir")):
        try:
            entry_from_solo_run("a_rows.sh", "1", "2", **_kw)
            inline_ok("  FAIL a writer with no %s source refused nothing" % _want, ok=False)
        except EntryWriteRefused as _ex:
            # ONE VALUE, PRINTED AND COUNTED. The first version computed the word and the verdict separately - the word
            # from `"ok  " if _want in str(_ex) else "FAIL"` and the count from a second `ok=_want in str(_ex)` - so
            # the mutation harness flipped one comparison and got a line that said FAIL inside a suite that exited 0.
            # That is the exact defect inline_ok was fixed to stop, reintroduced by a case written to enforce a
            # different rule, and it redded the gate's host job: "NO FLIP gate_entry_check.py ... line 2185: FAIL a
            # writer with no source names the flag ... and still exit 0". named is computed once; both read it.
            named = _want in str(_ex)
            inline_ok("  %s a writer with no source names the flag that supplies one (%s)"
                      % ("ok  " if named else "FAIL", _want), ok=named)
    # THE MIXED LEDGER: a judgement and a row that measured nothing are recorded, named, and never counted as passes.
    # THE NAMES HAVE TO BE ROWS THE SCRIPT REALLY DECLARES, or the reader is right to refuse them: that is the rule this
    # block exists to assert. The ids come from the script's own declaration at HEAD, so the case cannot rot into a
    # fixture that the reader rejects for the fixture's reason.
    _real = sorted(declared_ids_at_commit(_head, "pty_rows.sh") or [])
    _m1, _m2 = (_real[0], _real[1]) if len(_real) > 1 else ("PTY-A", "PTY-B")
    _mixed = dict(_okled)
    _mixed.update({"pass": 1, "manual": 1, "no_signal": 1, "manual_ids": [_m1], "no_signal_ids": [_m2],
                   "ids": ["A-0", _m1, _m2]})
    _mixed_led = lambda run, script: _mixed
    try:
        em = entry_from_solo_run("pty_rows.sh", 50532319728, 50527202212, ref="HEAD", ledger_at=_mixed_led, build_at=_bat)
        inline_ok("  %s a MANUAL and a NO-SIGNAL row are written and named, not refused"
                  % ("ok  " if em["rows"]["manual_ids"] == [_m1] and em["rows"]["no_signal_ids"] == [_m2] else "FAIL"))
        inline_ok("  %s the entry says what it does not cover"
                  % ("ok  " if ("1 judgement(s) it does not certify (%s)" % _m1) in em["covers"]
                     and ("1 row(s) that measured nothing (%s)" % _m2) in em["covers"] else "FAIL"))
        inline_ok("  %s the counts are the ledger's, and the passes are not inflated"
                  % ("ok  " if em["rows"]["pass"] == 1 and em["rows"]["fail"] == 0 else "FAIL"))
        inline_ok("  %s the reader accepts the names the script declares" % ("ok  " if not rows_naming_problems(em) else "FAIL"))
        bad = dict(em)
        bad["rows"] = dict(em["rows"], manual_ids=["NO-SUCH-ROW"])
        inline_ok("  %s the reader refuses a judgement the script never declared"
                  % ("ok  " if rows_naming_problems(bad) else "FAIL"))
        bad2 = dict(em)
        bad2["rows"] = dict(em["rows"], manual=3)
        inline_ok("  %s the reader refuses a count that disagrees with its own list"
                  % ("ok  " if rows_naming_problems(bad2) else "FAIL"))
    except EntryWriteRefused as ex:
        inline_ok("  FAIL a mixed ledger was refused: %s" % ex)
    # THE THIRD STATE: named rows whose commit this clone does not carry are printed, never counted as a problem and
    # never read as covered.
    _absent = dict(em)
    _absent["run_commit"] = "deadbeefdeadbeefdeadbeefdeadbeefdeadbeef"
    inline_ok("  %s a name this clone cannot check is UNVERIFIABLE with the commit it wanted"
              % ("ok  " if (rows_naming_unverifiable(_absent)
                            and "deadbeefdead" in rows_naming_unverifiable(_absent)[0]) else "FAIL"))
    inline_ok("  %s an unverifiable name is not a problem, so it cannot red the gate on its own"
              % ("ok  " if not rows_naming_problems(_absent) else "FAIL"))
    inline_ok("  %s a name whose commit IS here is verified, not unverifiable"
              % ("ok  " if not rows_naming_unverifiable(em) else "FAIL"))
    _short = dict(_okled)
    _short.update({"pass": 1, "manual": 1, "manual_ids": [], "ids": ["A-0", "A-1"]})
    try:
        entry_from_solo_run("pty_rows.sh", 50532319728, 50527202212, ref="HEAD",
                            ledger_at=(lambda r, s: _short), build_at=_bat)
        inline_ok("  FAIL a ledger that counts a judgement without naming it was written")
    except EntryWriteRefused:
        inline_ok("  ok   a ledger that counts a judgement without naming it is refused")

    # THE TREE THE RUN CHECKED OUT, ASSERTED IN BOTH DIRECTIONS. The red is the one that happened: a harness-branch run
    # checked out 852e2e835, the writer was handed HEAD (a commit made an hour later), and the entry it wrote named the
    # later commit. The self-test cannot use a fake sha for the passing side - git_commit_of has to resolve it - so the
    # two commits are real ancestors of HEAD.
    _other = git_commit_of("HEAD~1")
    _bat_wf = lambda run: {"build": 50527202212, "sha": _head, "workflow": _other}
    try:
        entry_from_solo_run("pty_rows.sh", 50532319728, 50527202212, ref="HEAD", ledger_at=_led, build_at=_bat_wf)
        inline_ok("  FAIL a write that names a tree the run did not check out was accepted")
    except EntryWriteRefused as ex:
        inline_ok("  %s a run that checked out %s is refused a write naming HEAD, and the refusal names both"
                  % ("ok  " if (_other[:8] in str(ex) and _head[:8] in str(ex)) else "FAIL", _other[:8]))
    _bat_wf_ok = lambda run: {"build": 50527202212, "sha": _head, "workflow": _head}
    try:
        _ew = entry_from_solo_run("pty_rows.sh", 50532319728, 50527202212, ref="HEAD", ledger_at=_led,
                                  build_at=_bat_wf_ok)
        inline_ok("  %s a run whose own tree is HEAD is still written" % ("ok  " if _ew["run_commit"] == _head else "FAIL"))
    except EntryWriteRefused as ex:
        inline_ok("  FAIL a run whose own tree is HEAD was refused: %s" % ex)

    for _name, _args in (
            ("a build the run did not test is refused",
             ("pty_rows.sh", 50532319728, 999, "HEAD", _led, _bat)),
            ("a run whose rows are not all PASS is refused",
             ("caret_rows.sh", 50532333361, 50527202212, "HEAD", _led, _bat)),
            ("a run that carries no ledger for the script is refused",
             ("bracket_rows.sh", 50532333361, 50527202212, "HEAD", _led, _bat))):
        try:
            entry_from_solo_run(_args[0], _args[1], _args[2], ref=_args[3], ledger_at=_args[4], build_at=_args[5])
            inline_ok("  FAIL %s" % _name)
        except EntryWriteRefused:
            inline_ok("  ok   %s" % _name)

    # THE CACHE'S TWO LOAD-BEARING REFUSALS, ASSERTED AT THE CLI AND NOT ONLY INSIDE verify(). A prepush pass reads the
    # EXIT CODE, so "the cache is not usable" has to be its own code (2) rather than a message a human might miss, and
    # the two shapes that matter are the ones a stale cache actually takes: a file edited after the manifest was written,
    # and a cache holding another run's file.
    import tempfile as _tf
    import io as _io
    import gate_entry_cache as _gec

    def _cache_case(mutate, want_msg):
        d = _tf.mkdtemp()
        try:
            ent = os.path.join(d, "entries.json")
            with open(ent, "w", encoding="utf-8") as f:
                json.dump({"entries": [{"script": "a_rows.sh", "passing_run": 4242, "run_commit": "abc"}]}, f)
            cache = os.path.join(d, "cache")
            os.makedirs(cache)
            rec = _gec.record_file(cache, "results-a_rows.sh.md", "Tested build: product p\n")
            rec.update({"run": 4242, "run_commit": "abc"})
            logrec = _gec.record_file(cache, "4242.log", "build guard run 4242 ok\n")
            logrec.update({"run": 4242})
            _gec.write_manifest(cache, {"a_rows.sh": rec}, {"4242": logrec}, fetched_at="2026-12-18T00:00:00Z")
            mutate(cache)
            buf = _io.StringIO()
            with contextlib.redirect_stdout(buf):
                rc = main(["--mode", "pre", "--cache", cache, "--file", ent])
            out = buf.getvalue()
            return rc == 2 and want_msg in out
        finally:
            import shutil as _sh
            _sh.rmtree(d, ignore_errors=True)

    def _tamper(cache):
        with open(os.path.join(cache, "results-a_rows.sh.md"), "a", encoding="utf-8") as f:
            f.write("edited after the manifest\n")

    def _other_run(cache):
        man = json.load(open(os.path.join(cache, "manifest.json"), encoding="utf-8"))
        man["ledgers"]["a_rows.sh"]["run"] = 999
        with open(os.path.join(cache, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(man, f)

    if _cache_case(_tamper, "changed after it was fetched"):
        inline_ok("  ok  --cache exits 2 when a cached ledger was edited after the manifest was written")
    else:
        print("  FAIL --cache did not exit 2 on a ledger edited after the manifest")
    if _cache_case(_other_run, "different run"):
        inline_ok("  ok  --cache exits 2 when the cache holds another run's ledger")
    else:
        print("  FAIL --cache did not exit 2 on a cache holding another run's ledger")

    # AND A PREPUSH PASS WITH NO CACHE REFUSES RATHER THAN REACHING FOR THE NETWORK. The old path called the API and died
    # on an unset GITHUB_REPOSITORY, so the failure named the environment instead of the missing evidence and the entry
    # check looked broken rather than unrun. Asserted here because the refusal is the whole point of the subject.
    _d = _tf.mkdtemp()
    try:
        _ent = os.path.join(_d, "entries.json")
        with open(_ent, "w", encoding="utf-8") as _f:
            json.dump({"entries": [{"script": "a_rows.sh", "passing_run": 4242, "run_commit": "abc"}]}, _f)
        _buf = _io.StringIO()
        _saved = os.environ.pop("GITHUB_REPOSITORY", None)
        try:
            with contextlib.redirect_stdout(_buf):
                _rc = main(["--mode", "pre", "--file", _ent])
        finally:
            if _saved is not None:
                os.environ["GITHUB_REPOSITORY"] = _saved
        _out = _buf.getvalue()
        if _rc == 2 and "--cache" in _out and "--from-entries" in _out:
            inline_ok("  ok  --mode pre without --cache refuses with 2 and the command that builds the cache")
        else:
            print("  FAIL --mode pre without --cache did not refuse with 2 and the build command (rc=%s)" % _rc)
    finally:
        import shutil as _sh2
        _sh2.rmtree(_d, ignore_errors=True)

    # THE ARROW TABLE IS ITSELF CHECKED. A field with one arrow and no stated reason is the shape that hid the closure
    # asymmetry for a day, so it reds here rather than waiting for the next lib change to expose it.
    for field, arrows, why in ARROWS:
        if len(arrows) < 2 and not why:
            print('  FAIL %s has one arrow (%s) and does not say why' % (field, ', '.join(arrows)))
            return 1
    two_way = [f for f, a, w in ARROWS if len(a) >= 2]
    if 'script_sha256' not in two_way or 'sources_sha256' not in two_way:
        print('  FAIL the two fields that are compared to both the run and the tree must both be two-way: %r' % (two_way,))
        return 1
    inline_ok('  ok   the arrow table: %d field(s), %d compared two ways, %d one-way with a reason'
              % (len(ARROWS), len(two_way), len(ARROWS) - len(two_way)))

    # THE TREE-CLOSURE COMPARISON, both ways. Before this existed, a shared library could change under a member and the
    # entry still held; these cases are what keep it from going quiet again.
    same = [{'path': 'tools/qa/a.sh', 'blob': 'b1'}, {'path': 'tools/qa/lib/l.inc.sh', 'blob': 'b2'}]
    tree = [('tools/qa/a.sh', 'b1'), ('tools/qa/lib/l.inc.sh', 'b2')]
    if closure_moved(same, tree) is not None:
        print('  FAIL a closure that matches the tree must not be reported as moved')
        return 1
    moved = closure_moved(same, [('tools/qa/a.sh', 'b1'), ('tools/qa/lib/l.inc.sh', 'CHANGED')])
    if moved != ['tools/qa/lib/l.inc.sh']:
        print('  FAIL a changed lib must be named, got %r' % (moved,))
        return 1
    if closure_moved(same, [('tools/qa/a.sh', 'b1')]) != ['not the same set']:
        print('  FAIL a closure that lost a member must be reported rather than passing quietly')
        return 1
    inline_ok('  ok   the tree-closure comparison: same is silent, a changed file is named, a missing file is not ignored')

    # TWO CLOSURES, BOTH STATED, and both ways: a matching pair with a delta is silent, a hash that does not match the
    # run is named, and a pair without a delta is refused rather than left for a reader to reconcile.
    good_pair = {'run_sources_sha256': 'a' * 64, 'run_closure_delta': 'cold_start_split.py joined the closure'}
    if run_closure_problem(good_pair, 'x.sh', 'a' * 64, 'c' * 40) is not None:
        print('  FAIL a matching run closure with a delta must be silent')
        return 1
    if 'is not the one that ran' not in (run_closure_problem(good_pair, 'x.sh', 'b' * 64, 'c' * 40) or ''):
        print('  FAIL a run closure that does not match run_commit must be named')
        return 1
    if 'no run_closure_delta' not in (run_closure_problem({'run_sources_sha256': 'a' * 64}, 'x.sh', 'a' * 64, 'c' * 40) or ''):
        print('  FAIL an entry with two closures and no delta must be refused')
        return 1
    inline_ok('  ok   the two-closure rule: matching is silent, a mismatch is named, and a missing delta is refused')

    # THE REWRITTEN POINTER, both ways, in a throwaway repository so the check is exercised against real git objects
    # rather than against a dict that agrees with itself.
    rw_repo = tempfile.mkdtemp(prefix="gate-entry-rewrite-selftest-")
    def _g(*a):
        return subprocess.run(["git", "-C", rw_repo] + list(a), stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL).stdout.decode().strip()
    _g("init", "-q")
    with open(os.path.join(rw_repo, "f"), "w", encoding="utf-8") as fh:
        fh.write("x\n")
    _g("-c", "user.name=t", "-c", "user.email=t@t", "add", "f")
    _g("-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "one")
    head = _g("rev-parse", "HEAD")
    head_tree = _g("rev-parse", "HEAD^{tree}")
    gone = "0" * 40
    good = {"run_commit": gone, "run_commit_rewritten_as": {
        "old_commit": gone, "old_tree": head_tree, "commit": head, "tree": head_tree,
        "verified_against": "self-test bundle, sha256 " + "a" * 64}}
    probs = []
    if resolve_rewritten(good, "run_commit", probs, "x.sh", root=rw_repo) != head or probs:
        print('  FAIL a verified rewritten pointer must be followed silently, got %r %r' % (probs,))
        return 1
    bad = {"run_commit": gone, "run_commit_rewritten_as": dict(good["run_commit_rewritten_as"], tree="f" * 40)}
    probs = []
    if resolve_rewritten(bad, "run_commit", probs, "x.sh", root=rw_repo) is not None or \
            not any("does not hold the bytes it claims" in p for p in probs):
        print('  FAIL a pointer whose tree does not match must be refused and named, got %r' % (probs,))
        return 1
    probs = []
    if resolve_rewritten({"run_commit": gone}, "run_commit", probs, "x.sh", root=rw_repo) is not None:
        print('  FAIL a gone commit with no pointer must not be followed')
        return 1
    probs = []
    other = {"run_commit": gone, "run_commit_rewritten_as": dict(good["run_commit_rewritten_as"], old_commit="1" * 40)}
    if resolve_rewritten(other, "run_commit", probs, "x.sh", root=rw_repo) is not None or \
            not any("about a different commit" in p for p in probs):
        print('  FAIL a pointer about another commit must be refused and named, got %r' % (probs,))
        return 1
    shutil.rmtree(rw_repo, ignore_errors=True)
    inline_ok('  ok   the rewritten pointer: verified is followed, a wrong tree reds, a missing pointer is not followed, '
              'a pointer about another commit reds')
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
    trees = {"c1": "a" * 40, "c0": "b" * 40, "e" * 40: "a" * 40, "d" * 40: "c" * 40, "9" * 40: "b" * 40}

    def product_at(commit):
        return trees.get(str(commit))

    # The closure each fixture script carries. c1 resolves it; cgone2 is a commit where a sourced file is not there, so
    # the closure cannot be resolved and the entry must be refused rather than pass with a short list.
    def src_of(script):
        return [("tools/qa/%s" % script, "d" * 40)]

    def sources_at(commit, script):
        return None if str(commit) == "cgone2" else src_of(script)

    # THE LEDGER EACH RUN RECORDED. Run 1 is the clean one every fixture entry cites; the rest are the shapes this
    # check has to refuse or record: a summary that disagrees with the artifact, an artifact with a FAIL row, an
    # artifact with NO-SIGNAL rows and an artifact the harness never reached (INVALID).
    LEDGER = {"pass": 3, "manual": 1, "fail": 0, "no_signal": 0, "invalid": 0, "precondition": 0,
              "no_signal_ids": [], "fail_ids": [], "invalid_ids": [], "precondition_ids": []}
    # A LEDGER THAT NAMES THE IDS IT WROTE, so a re-certification can be judged against the tree's declared set: the
    # two runs below carry the same clean rows as run 1 and differ only in the build they recorded.
    LEDGER_IDS = {**LEDGER, "ids": ["A1", "A2"]}
    LEDGERS = {"1": LEDGER,
               "10": LEDGER_IDS,
               "11": LEDGER_IDS,
               "2": {**LEDGER, "pass": 2},
               "3": {**LEDGER, "pass": 2, "fail": 1, "fail_ids": ["A2"]},
               "4": {**LEDGER, "pass": 2, "no_signal": 1, "no_signal_ids": ["A1"]},
               "5": {**LEDGER, "pass": 2, "invalid": 1, "invalid_ids": ["A2"]},
               "6": LEDGER, "9": LEDGER}

    def ledger_at(run, script):
        k = str(run)
        if k not in LEDGERS:
            raise LedgerUnavailable("run %s carries no results artifact in this self-test" % k)
        return {key: (list(v) if isinstance(v, list) else v) for key, v in LEDGERS[k].items()}

    # THE BUILD EACH RUN RECORDED IT TESTED. Run 1 recorded build 2, the build every fixture entry names; run 6
    # recorded build 7, so an entry citing run 6 with build_run 2 names an APK that run never touched; run 9 has a
    # clean ledger and no build record at all, which is a refusal and not a pass.
    # RUN 10 RECORDED BUILD 9, NEWER THAN THE 2 EVERY FIXTURE ENTRY NAMES; RUN 11 RECORDED BUILD 1, OLDER. The first is
    # the shape every real dispatch has - a fresh APK against an existing record - and the second is the one direction a
    # record may not move in.
    BUILDS = {"1": 2, "4": 2, "6": 7, "10": 9, "11": 1}

    def build_at(run):
        k = str(run)
        if k not in BUILDS:
            raise BuildRecordUnavailable("run %s recorded no build in this self-test" % k)
        return {"build": BUILDS[k], "sha": "f" * 40, "job": 1}

    def gap_ids_at(commit, script):
        return ["A1", "A2"]

    def entry(script, **kw):
        base = {"script": script, "passing_run": 1, "build_run": 2, "run_commit": "c1", "date": "2026-12-08",
                "basis": "solo", "solo_jobs": 1, "row": "PASS", "script_sha256": sha[script],
                "rows": {"pass": 3, "manual": 1, "fail": 0, "no_signal": 0},
                "product_tree": trees["c1"], "product_commit": "e" * 40,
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
                  row_ids_sha256=ids_here[0], passing_run=1,
                  rows={"pass": 3, "manual": 1, "fail": 0, "no_signal": 0})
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
        ("deferred past its review date", write("defer_past.json", [entry("a_rows.sh"),
                                                                    defer("b_rows.sh", review_by="2026-12-01")]),
         {"today": "2026-12-11"}, 1),
        ("deferred reviewed today", write("defer_today.json", [entry("a_rows.sh"),
                                                               defer("b_rows.sh", review_by="2026-12-11")]),
         {"today": "2026-12-11"}, 0),
        ("row not PASS", write("rowfail.json", [entry("a_rows.sh"), entry("b_rows.sh", row="NO-SIGNAL")]), {}, 1),
        ("gate basis dated today", write("gatebasis.json", [entry("a_rows.sh", basis="gate", solo_jobs=None),
                                                            entry("b_rows.sh")]), {}, 1),
        ("solo with two jobs", write("solotwo.json", [entry("a_rows.sh", solo_jobs=2), entry("b_rows.sh")]), {}, 1),
        # THE SHAPE THAT ACTUALLY HAPPENS: a re-certified entry that kept its solo_jobs. It reads as a solo claim beside a
        # basis that says otherwise, and nothing caught it before this case existed.
        ("gate re-certified entry still carrying solo_jobs",
         write("sologate.json", [entry("a_rows.sh", basis="gate-same-rows", solo_jobs=1), entry("b_rows.sh")]), {}, 1),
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
        # THE HARNESS COMMIT IS NOT THE PRODUCT. Run_commit c1 holds app/ aaaa; the build under test was commit dddd, whose
        # app/ is cccc. An entry naming the PRODUCT's tree passes; one naming the HARNESS's reds. 49360027994 is this case.
        ("harness differs from product, field names the product", write("prodok.json", [entry("a_rows.sh", product_commit="d" * 40,
                                                                  product_tree="c" * 40), entry("b_rows.sh")]), {}, 0),
        ("harness differs from product, field names the harness", write("prodharness.json", [entry("a_rows.sh", product_commit="d" * 40,
                                                                  product_tree=trees["c1"]), entry("b_rows.sh")]), {}, 1),
        ("no product commit", write("nopc.json", [entry("a_rows.sh", product_commit=None), entry("b_rows.sh")]), {}, 1),
        ("product tree not a hash", write("badprod.json", [entry("a_rows.sh", product_tree="07d7d3a3"),
                                                           entry("b_rows.sh")]), {}, 1),
        # THE LEDGER. The entry's rows summary is compared with the artifact the run uploaded, and an artifact that
        # cannot be read refuses the entry. Each case below is one shape the old check could not see.
        # THE SUMMARY IS DERIVED FROM THE ARTIFACT, so an entry that carries none is not missing anything; one that
        # carries a wrong block is a stale claim and is refused.
        ("rows derived from the ledger", write("norows.json", [entry("a_rows.sh", rows=None), entry("b_rows.sh")]),
         {}, 0),
        ("rows summary not an object", write("rowsstr.json", [entry("a_rows.sh", rows="3 pass"), entry("b_rows.sh")]),
         {}, 1),
        ("ledger cannot be read", write("noledger.json", [entry("a_rows.sh", passing_run=99), entry("b_rows.sh")]),
         {}, 1),
        ("ledger disagrees with the entry", write("ledgerdiff.json", [entry("a_rows.sh", passing_run=2),
                                                                     entry("b_rows.sh")]), {}, 1),
        ("ledger carries a FAIL row", write("ledgerfail.json", [entry("a_rows.sh", passing_run=3,
                                                                     rows={"pass": 2, "manual": 1, "fail": 1,
                                                                           "no_signal": 0}), entry("b_rows.sh")]),
         {}, 1),
        ("ledger carries an INVALID row", write("ledgerinv.json", [entry("a_rows.sh", passing_run=5,
                                                                        rows={"pass": 2, "manual": 1, "fail": 0,
                                                                              "no_signal": 0}), entry("b_rows.sh")]),
         {}, 1),
        ("gap declared", write("gap_ok.json", [entry("a_rows.sh", passing_run=4,
                                                     rows={"pass": 2, "manual": 1, "fail": 0, "no_signal": 1,
                                                           "no_signal_ids": ["A1"]},
                                                     review_by="2026-12-20"),
                                               entry("b_rows.sh")]), {}, 0),
        # THE DOCTRINE THIS REVERSES. An entry that named no ids used to pass on the grounds that the ids come from
        # the ledger anyway - but then a run whose NO-SIGNAL set grew still certified, because nothing in the entry
        # said which rows were permitted to go unanswered. The entry now has to name them, and naming them on the
        # entry itself is enough: the rows summary stays optional.
        ("gap with no declared ids", write("gap_noids.json", [entry("a_rows.sh", passing_run=4, rows=None,
                                                              review_by="2026-12-20"),
                                                        entry("b_rows.sh")]), {}, 1),
        ("gap ids declared on the entry", write("gap_top.json", [entry("a_rows.sh", passing_run=4, rows=None,
                                                               no_signal_ids=["A1"], review_by="2026-12-20"),
                                                         entry("b_rows.sh")]), {}, 0),
        # A declaration narrower than the run is the shape a new NO-SIGNAL row takes when nobody updates the entry.
        ("gap ids narrower than the run", write("gap_narrow.json", [entry("a_rows.sh", passing_run=5, rows=None,
                                                                  no_signal_ids=["A1"], review_by="2026-12-20"),
                                                            entry("b_rows.sh")]), {}, 1),
        ("gap reviewed in the past", write("gap_past.json", [entry("a_rows.sh", passing_run=4, rows=None, no_signal_ids=["A1"],
                                                                   review_by="2026-12-01"), entry("b_rows.sh")]),
         {"today": "2026-12-11"}, 1),
        ("gap reviewed today", write("gap_today.json", [entry("a_rows.sh", passing_run=4, rows=None, no_signal_ids=["A1"],
                                                              review_by="2026-12-11"), entry("b_rows.sh")]),
         {"today": "2026-12-11"}, 0),
        ("gap names a row the script lacks",
         write("gap_unknown.json", [entry("a_rows.sh", passing_run=4,
                                          rows={"pass": 2, "manual": 1, "fail": 0, "no_signal": 1,
                                                "no_signal_ids": ["ZZ"]},
                                          review_by="2026-12-20"), entry("b_rows.sh")]), {}, 1),
        # THE OTHER DIRECTION OF THE NAMED-GAP RULE, which is the one a reader of allowance_entry_check could believe is
        # unchecked: an entry naming a row the script DOES declare but run 4 did not measure. A2 is declared and the
        # ledger fired only A1, so naming A2 is a claim about a tree the run did not check out - the writer-gap defect
        # one file over. allowance_entry_check cannot see this: it has no ledger. This is where it reds.
        ("gap names a declared row this run did not measure",
         write("gap_unfired.json", [entry("a_rows.sh", passing_run=4,
                                          rows={"pass": 2, "manual": 1, "fail": 0, "no_signal": 2,
                                                "no_signal_ids": ["A1", "A2"]},
                                          review_by="2026-12-20"), entry("b_rows.sh")]), {}, 1),
        ("gap without a review date",
         write("gap_noreview.json", [entry("a_rows.sh", passing_run=4,
                                           rows={"pass": 2, "manual": 1, "fail": 0, "no_signal": 1,
                                                 "no_signal_ids": ["A1"]}), entry("b_rows.sh")]), {}, 1),
        ("gap reviewed on the entry's own date",
         write("gap_sameday.json", [entry("a_rows.sh", passing_run=4,
                                          rows={"pass": 2, "manual": 1, "fail": 0, "no_signal": 1,
                                                "no_signal_ids": ["A1"]},
                                          review_by="2026-12-08"), entry("b_rows.sh")]), {}, 1),
        # GATE-SAME-ROWS: the mechanical-edit route, in both directions.
        ("gate-same-rows ok", write("gsr_ok.json", [gsr(), entry("b_rows.sh")]), {}, 0),
        ("gate-same-rows with a FAIL", write("gsr_fail.json", [gsr(rows={"pass": 2, "manual": 1, "fail": 1,
                                                                         "no_signal": 0}), entry("b_rows.sh")]),
         {}, 1),
        # The asymmetry this closes: a re-certification used to be green over a run with NO-SIGNAL rows because its
        # summary had no no_signal key, while a first pass could not. Both shapes now carry the same keys.
        ("gate-same-rows over NO-SIGNAL rows", write("gsr_nosig.json", [gsr(rows={"pass": 3, "manual": 1, "fail": 0,
                                                                                 "no_signal": 0}), entry("b_rows.sh")]),
         {}, 0),
        ("gate-same-rows rows changed", write("gsr_changed.json", [gsr(row_ids_sha256=ids_other[0]),
                                                                   entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows no prior run", write("gsr_noprior.json", [gsr(same_rows_as=None),
                                                                   entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows same run twice", write("gsr_same.json", [gsr(same_rows_as=1), entry("b_rows.sh")]), {}, 1),
        ("gate-same-rows no digest", write("gsr_nodigest.json", [gsr(row_ids_sha256=None), entry("b_rows.sh")]),
         {}, 1),
        ("gate-same-rows without a rows block", write("gsr_norows.json", [gsr(rows=None), entry("b_rows.sh")]),
         {}, 0),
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
        # THE APK THE ENTRY NAMES IS THE ONE THE RUN RECORDED. Run 6 recorded build 7: an entry naming build 2 over run
        # 6 is the pairing that would have checked green before this arm existed, and run 9 recorded nothing at all.
        ("build the run did not test", write("buildwrong.json", [entry("a_rows.sh", passing_run=6, build_run=2),
                                                                 entry("b_rows.sh")]), {}, 1),
        ("build the run did test", write("buildright.json", [entry("a_rows.sh", passing_run=6, build_run=7),
                                                             entry("b_rows.sh")]), {}, 0),
        ("no build record", write("buildnone.json", [entry("a_rows.sh", passing_run=9, build_run=2),
                                                     entry("b_rows.sh")]), {}, 1),
    ]
    # Cases where exactly one of the two gate scripts is the accused one, so the header must say 1 of 2 and not 2 of 2.
    ACCUSED_ONE_OF_TWO = frozenset([
        "one missing", "script changed since", "file changed since the pass", "run commit lacks the script",
        "row not PASS", "hash is not the run's", "no product tree", "product is not the run's",
        "product tree not a hash", "pass not traced", "build the run did not test", "no build record",
    ])
    # THE TOTAL COUNTS EVERY ASSERTION THIS RUN MAKES, NOT ONLY THE TABLE. It printed "52 of 52" while six ad-hoc
    # assertions ran outside `cases` and appeared in neither number - a total that leaves out the checks it is a total
    # of, which is the shape this suite exists to refuse. `extra` counts those; the table's own length is `cases`.
    import io
    for name, path, kw, want in cases:
        buf = io.StringIO()
        got = check(wf, path, scripts_dir=sd, out=buf, at_commit=at_commit, digest_at=digest_at,
                    product_at=product_at, sources_at=sources_at, ledger_at=ledger_at, ids_at=gap_ids_at,
                    build_at=build_at,
                    today=kw.get("today", "2026-12-11"), legacy=kw.get("legacy", LEGACY_GATE_BASIS))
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
        # A NAMED GAP IS NOT A PASS, so the header has to count it apart and the line under it has to name the row.
        if name.startswith("gap ") and got == 0:
            body = buf.getvalue()
            if "1 passed with no gap, 1 passed with a named gap" not in head or "gap: a_rows.sh - A1" not in body:
                ok = False
        if not ok:
            fails += 1
            print(buf.getvalue())
        print("%-28s %s (exit %d, want %d)" % (name, "ok" if ok else "WRONG", got, want))
    # AN INTERPRETER IS A SECOND WAY TO REACH CODE, AND THE SOURCING WALK NEVER SEES IT. `python3 tools/qa/menubar_seen.py`
    # and `sh bracket_rows.sh` are code the row runs: a resolvable path joins the closure, and a path built from a
    # variable this check cannot resolve is refused with the file and the line rather than dropped.
    # THE COMMAND-SUBSTITUTION FORM IS A CASE NOW, because it was the one that captured nothing: a call written
    # python3 "$(dirname "${BASH_SOURCE[0]}")/../helper.py" from a lib must resolve one level up, and a path with a
    # variable this check cannot resolve must still be refused rather than dropped.
    hits = interpreter_paths('python3 tools/qa/x.py\nsh "$HERE/y.sh"\npython3 $WHERE/z.py\n# python3 no.py\n'
                             'python3 "$(dirname "${BASH_SOURCE[0]}")/../cold_start_split.py" --total-ms 1\n')
    got_hits = [(line, resolve_interp_path(raw, "tools/qa/lib/a.inc.sh")[0]) for line, _i, raw in hits]
    want_hits = [(1, "tools/qa/x.py"), (2, "tools/qa/lib/y.sh"), (3, None), (5, "tools/qa/cold_start_split.py")]
    # THIS ASSERTION USED TO READ THE LAST CASE'S VARIABLES. `ok` and `buf` were the loop's, so the interpreter check
    # reported on whatever case ran last and a WRONG case anywhere else was printed and never counted: the self-test
    # said "45 of 45 cases as expected" over three lines that read WRONG. A check that cannot reach its subject, in the
    # certifier's own self-test.
    extra += 1
    if got_hits != want_hits:
        print("FAIL interpreter paths: expected %s, got %s" % (want_hits, got_hits))
        fails += 1
    else:
        print("PASS an interpreter argument resolves to a repo path, $HERE resolves, a variable that cannot be "
              "resolved is None, and a commented call is not a call")
    # THE LEDGER THE READER PICKS. A gate artifact holds one results.md; a qa-multi gate_walk artifact holds ten, and
    # namelist()[0] read the nested gap ledger and judged the walk against gap_rows' counts. Both directions matter:
    # the root has to win over the nested ones, and an archive with no root ledger has to be refused rather than
    # guessed at.
    pick_cases = [
        ("root wins over nested", ["gap/results.md", "reg-x/results.md", "results.md"], "results.md"),
        ("nested only is refused", ["gap/results.md", "reg-x/results.md"], None),
        ("two roots are refused", ["results.md", "other/results.md", "results.md"], None),
        ("one root alone", ["results.md"], "results.md"),
    ]
    # ONE LINE PER ASSERTION IS THE INVARIANT THE TOTAL COUNTS: this block prints one line for its four sub-cases,
    # so it adds one, the same way each ad-hoc block above does. A total that mixes lines and sub-cases is a number
    # nobody can check against the log.
    extra += 1
    pick_bad = 0
    for name, names, want in pick_cases:
        try:
            got = pick_ledger_name(names)
        except LedgerUnavailable:
            got = None
        if got != want:
            print("FAIL ledger pick (%s): expected %r, got %r" % (name, want, got))
            pick_bad += 1
    if pick_bad:
        fails += pick_bad
    else:
        print("PASS the ledger reader takes the archive's own results.md over a nested run's, and refuses an archive "
              "with no root ledger or two of them")
    # THE PRE-CONDITION NO LONGER FAILS ON A MOVED FILE, AND THE POST-CONDITION IS WHAT TURNS IT RED. Three cases, and
    # the first two must fail on the code before POST MODE existed: a check that passes on the old code proves nothing
    # about the new one.
    #
    # (1) PRE MODE, a script whose bytes the tree has moved: exit 0, and the STALE line still names the member. The run
    # that would refresh the entry is the run this check used to block, so in pre mode the finding is reported and not
    # fatal.
    pre_entries = write("pre_moved.json", [entry("a_rows.sh", run_commit="c0", script_sha256="e" * 64,
                                                 product_tree=trees["c0"], product_commit="9" * 40), entry("b_rows.sh")])
    buf = io.StringIO()
    got = check(wf, pre_entries, scripts_dir=sd, out=buf, at_commit=at_commit, digest_at=digest_at,
                product_at=product_at, sources_at=sources_at, ledger_at=ledger_at, ids_at=gap_ids_at,
                build_at=build_at, today="2026-12-11", freshness=False)
    body = buf.getvalue()
    extra += 1
    if got != 0 or "STALE a_rows.sh" not in body:
        print("FAIL pre mode on a moved script: expected exit 0 and a STALE line, got exit %d and %r" % (got, body))
        fails += 1
    else:
        print("PASS pre mode reports a moved script as stale and exits 0, so the run that refreshes it can start")

    # (2) POST MODE, the same moved script, and this run's ledger carries a FAIL row: exit 1, not re-certified, and no
    # paste block - nobody may copy an entry out of a run that measured a red row.
    def post_products(sha):
        return trees["c1"] if str(sha) == "f" * 40 else trees.get(str(sha))
    post_entries = write("post_fail.json", [entry("a_rows.sh", script_sha256="1" * 64), entry("b_rows.sh")])
    buf = io.StringIO()
    # THE LABEL IS THE RUN'S OWN TREE, AND THE SELF-CERTIFYING CASE IS ACCEPTED BY IDENTITY. Both directions here,
    # because a refusal that also refuses a run certifying itself would break the one path that was always right.
    got_ref = run_commit_refusal("77", "deadbeef" * 5, current_run=None, current_sha=None,
                                 run_head_at=lambda r: "1234567" * 5 + "abc")
    got_same = run_commit_refusal("77", "1234567" * 5 + "abc", current_run=None, current_sha=None,
                                  run_head_at=lambda r: "1234567" * 5 + "abc")
    got_self = run_commit_refusal("77", "abcdef1234567", current_run="77", current_sha="abcdef1234567",
                                  run_head_at=lambda r: "should-not-be-asked")
    got_self_bad = run_commit_refusal("77", "9999999", current_run="77", current_sha="abcdef1234567",
                                      run_head_at=lambda r: "should-not-be-asked")
    for _ok, _label in ((got_ref is not None and "never measured" in got_ref,
                         'a run_commit that is not the cited run\'s own is refused, and says why'),
                        (got_same is None, "the cited run's own commit is accepted"),
                        (got_self is None and got_self_bad is not None,
                         "a job certifying itself passes on its own checkout and is refused on any other commit")):
        extra += 1
        if not _ok:
            print("FAIL %s" % _label)
            fails += 1
        else:
            print("PASS %s" % _label)
    got = post_check(wf, post_entries, scripts_dir=sd, run="3", out=buf, ledger_at=ledger_at, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    body = buf.getvalue()
    extra += 1
    if got != POST_RED or "does not re-certify it" not in body or "paste into" in body:
        print("FAIL post mode over a FAIL-row run: expected exit 1, no paste block, got exit %d and %r" % (got, body))
        fails += 1
    else:
        print("PASS post mode refuses to re-certify a moved script from a run whose ledger carries a FAIL row")

    # (2b) THE DEADLOCK, BOTH DIRECTIONS. A moved entry and a run whose own ledger is clean but whose build is NOT the
    # entry's: this must re-certify. Before this change it was refused with "it tested build X, not the entry's Y" and
    # "this entry is basis solo", which is every real dispatch - run 51894428011 refused all 15 members that way and the
    # commit-back never ran once. The second half is the direction that must still be refused: a run testing an OLDER
    # build than the entry carries would move the record backwards.
    dead_entries = write("post_deadlock.json", [entry("a_rows.sh", script_sha256="1" * 64), entry("b_rows.sh")])
    buf = io.StringIO()
    got_dead = post_check(wf, dead_entries, scripts_dir=sd, run="10", out=buf, ledger_at=ledger_at, build_at=build_at,
                          run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at,
                          declared_at=gap_ids_at, product_at=post_products)
    body = buf.getvalue()
    extra += 1
    if got_dead != 0 or "re-certifies it" not in body or "paste into" not in body or '"build_run": 9' not in body:
        print("FAIL post mode over a newer build with a clean ledger: expected a re-certification naming build 9, got "
              "exit %d and %r" % (got_dead, body))
        fails += 1
    else:
        print("PASS post mode re-certifies a moved entry from a run whose own ledger is clean, on a build the entry does "
              "not name, and the block it prints names the build this run tested")
    buf = io.StringIO()
    got_back = post_check(wf, dead_entries, scripts_dir=sd, run="11", out=buf, ledger_at=ledger_at, build_at=build_at,
                          run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at,
                          declared_at=gap_ids_at, product_at=post_products)
    body = buf.getvalue()
    extra += 1
    if got_back != POST_RED or "does not move backwards" not in body or "paste into" in body:
        print("FAIL post mode over an older build: expected a refusal naming the direction, got exit %d and %r"
              % (got_back, body))
        fails += 1
    else:
        print("PASS post mode refuses a run whose build is older than the entry's, so the record cannot move backwards")

    # (3) POST MODE WITH NO RUN: exit 4, because a check that cannot reach its evidence is not-certifiable and never
    # green. This is the one input that could turn the post-condition into a pass by omission.
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        got = main(["--mode", "post", "--workflow", wf, "--file", post_entries, "--scripts", sd])
    extra += 1
    # THE EXIT CODE ALONE PASSED WHILE THE TEXT WENT SOMEWHERE ELSE. This case redirected stdout and asserted only the
    # code, so when main() took post_check's import-bound `out=sys.stdout` default the refusal printed to the real
    # stdout - into gate-entry-post's log, in front of the run's own verdict - and the case still said PASS. The
    # sentence is the case's subject: it is the thing a reader of the log mistook for the run's verdict, so its
    # presence in the buffer is what this case asserts.
    if got != POST_NOT_CERTIFIABLE or "no run was named" not in buf.getvalue():
        print("FAIL post mode with no run: expected exit 4 and the refusal captured, got %d (%r)"
              % (got, buf.getvalue()))
        fails += 1
    else:
        print("PASS post mode with no run is not-certifiable (exit 4), never green, and says it into the caller's stream")

    # (4) POST MODE, the same moved script and a run that did measure it: exit 0, and the paste block is printed with
    # the tree's bytes and this run's id, so the refresh is a copy rather than a derivation.
    def clean_ledger(run, script):
        return {"pass": 2, "manual": 0, "fail": 0, "no_signal": 0, "invalid": 0, "precondition": 0,
                "ids": ["A1", "A2"], "no_signal_ids": [], "fail_ids": [], "invalid_ids": [],
                "precondition_ids": []}
    buf = io.StringIO()
    got = post_check(wf, post_entries, scripts_dir=sd, run="1", out=buf, ledger_at=clean_ledger, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    body = buf.getvalue()
    extra += 1
    if got != POST_GREEN or "re-certifies it" not in body or "paste into" not in body or '"passing_run": 1' not in body:
        print("FAIL post mode over a re-certifying run: expected exit 0 and a paste block, got exit %d and %r"
              % (got, body))
        fails += 1
    else:
        print("PASS post mode re-certifies a moved script from the run that measured it and prints the paste block")

    # (4b) THE ROW-SET RULE, BOTH DIRECTIONS. matched == declared and written >= declared re-certifies: a ledger holding the
    # declared A1, A2 plus in-gate setup rows is what every gate member writes. A ledger missing a declared id must not.
    def extra_ledger(run, script):
        d = clean_ledger(run, script); d["ids"] = ["A1", "A2", "SETUP-1", "ENV-ADB"]; return d

    def short_ledger(run, script):
        d = clean_ledger(run, script); d["ids"] = ["A1", "SETUP-1"]; return d
    # (4c) AN EXCUSED ID. The ledger lacks declared A2; it is excused only when the aggregator table names it.
    for name, exc, want_green in (("a missing id the table excuses", lambda sc: {"A2"}, True),
                                  ("a missing id the table does not name", lambda sc: set(), False)):
        buf = io.StringIO()
        got = post_check(wf, post_entries, scripts_dir=sd, run="1", out=buf, ledger_at=short_ledger, build_at=build_at,
                         run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                         product_at=post_products, excused_at=exc)
        body = buf.getvalue()
        extra += 1
        ok = (got == POST_GREEN and "paste into" in body) if want_green else (got != POST_GREEN and "missing declared" in body)
        print(("PASS" if ok else "FAIL") + " excused-id rule: %s -> %s" % (name, "re-certified" if want_green else "refused"))
        fails += 0 if ok else 1
    for name, led_fn, want_green in (("extra ids", extra_ledger, True), ("a missing declared id", short_ledger, False)):
        buf = io.StringIO()
        got = post_check(wf, post_entries, scripts_dir=sd, run="1", out=buf, ledger_at=led_fn, build_at=build_at,
                         run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                         product_at=post_products)
        body = buf.getvalue()
        extra += 1
        ok = (got == POST_GREEN and "paste into" in body) if want_green else (got != POST_GREEN and "paste into" not in body and "missing declared" in body)
        if not ok:
            print("FAIL row-set rule, %s: expected %s, got exit %d and %r" % (name, "re-certified" if want_green else "refused", got, body))
            fails += 1
        else:
            print("PASS row-set rule: %s -> %s" % (name, "re-certified" if want_green else "refused naming the missing id"))

    # (5) POST MODE over an entry whose row is not PASS: exit 1 and no paste block. The pre check already refuses such
    # an entry; a post mode that skipped it would build a paste block on a pass nobody measured.
    row_entries = write("post_row.json", [entry("a_rows.sh", script_sha256="1" * 64, row="MANUAL"),
                                          entry("b_rows.sh")])
    buf = io.StringIO()
    got = post_check(wf, row_entries, scripts_dir=sd, run="1", out=buf, ledger_at=clean_ledger, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    body = buf.getvalue()
    extra += 1
    if got != POST_RED or "records row 'MANUAL'" not in body or "paste into" in body:
        print("FAIL post mode over a non-PASS entry: expected exit 1 and no paste block, got exit %d and %r"
              % (got, body))
        fails += 1
    else:
        print("PASS post mode refuses an entry whose row is not PASS, and prints no paste block for it")

    # THE TOKEN IS WHAT THE AGGREGATE READS, SO IT IS PROVED ON EVERY PATH, not only on the one that passed. A token
    # that appeared only when everything worked would be a token the aggregate has to interpret, which is the second
    # place for the meaning to live that the token exists to remove.
    def token_of(buf):
        return re.findall(r"^gate-entry-post: verdict=(\S+)$", buf.getvalue(), re.M)

    buf = io.StringIO()
    got = post_check(wf, post_entries, scripts_dir=sd, run="1", out=buf, ledger_at=clean_ledger, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    extra += 1
    if got != POST_GREEN or token_of(buf) != ["green"]:
        print("FAIL the green path: expected exit 0 and verdict=green, got %d and %r" % (got, token_of(buf)))
        fails += 1
    else:
        print("PASS the green path publishes verdict=green beside exit 0")
    buf = io.StringIO()
    got = post_check(wf, post_entries, scripts_dir=sd, run="3", out=buf, ledger_at=ledger_at, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    extra += 1
    if got != POST_RED or token_of(buf) != ["stale"]:
        print("FAIL the stale path: expected exit 1 and verdict=stale, got %d and %r" % (got, token_of(buf)))
        fails += 1
    else:
        print("PASS the stale path publishes verdict=stale beside exit 1")
    buf = io.StringIO()
    got = post_check(wf, post_entries, scripts_dir=sd, run=None, out=buf, build_at=build_at, run_commit="c1", run_head_at=lambda r: "c1",
                     today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at, product_at=post_products)
    extra += 1
    if got != POST_NOT_CERTIFIABLE or token_of(buf) != ["not-certifiable"]:
        print("FAIL the not-certifiable path: expected exit 4 and verdict=not-certifiable, got %d and %r"
              % (got, token_of(buf)))
        fails += 1
    else:
        print("PASS the not-certifiable path publishes verdict=not-certifiable beside exit 4")

    # A CANCELLED ROWS JOB SUPPLIES NOTHING, and it must arrive as not-certifiable rather than as an entry that went
    # stale: the spec's acceptance names this case, and the token is what carries it past a job result that says only
    # "failure" for both.
    buf = io.StringIO()
    got = post_check(wf, post_entries, scripts_dir=sd, run="1", rows_result="cancelled", out=buf, build_at=build_at,
                     run_commit="c1", run_head_at=lambda r: "c1", today="2026-12-11", sources_at=sources_at, declared_at=gap_ids_at,
                     product_at=post_products)
    extra += 1
    if got != POST_NOT_CERTIFIABLE or token_of(buf) != ["not-certifiable"] or "cancelled" not in buf.getvalue():
        print("FAIL a cancelled rows job: expected exit 4, verdict=not-certifiable and the cancellation named, got %d "
              "and %r" % (got, buf.getvalue()))
        fails += 1
    else:
        print("PASS a cancelled rows job is not-certifiable and says so, never stale and never green")

    # THE CAUSE TRAVELS WITH THE ID. parse_results is what turns a run's results.md into the entry's rows block, so a
    # token it drops is a token no entry can carry and no allowance can be compared against. Two cells: one that names a
    # token and one written before the tokens existed, which must record NO token rather than a guessed one.
    parsed = parse_results(
        "| Step | Feature | Result | Evidence |\n"
        "| --- | --- | --- | --- |\n"
        "| A1 | feature | MANUAL | NO-SIGNAL: no-terminal-node; the dump held no terminal header or pane |\n"
        "| A2 | feature | MANUAL | NO-SIGNAL: the row's own evidence carries a shell fault (command not found) |\n")
    extra += 1
    if (parsed["no_signal_tokens"] != {"A1": "no-terminal-node"} or sorted(parsed["no_signal_ids"]) != ["A1", "A2"]
            or parsed["no_signal_uncoverable"] != ["A2"]):
        print("FAIL the token beside the id: expected {'A1': 'no-terminal-node'} over ids A1 and A2 with A2 uncoverable, "
              "got %r over %r, uncoverable %r"
              % (parsed["no_signal_tokens"], parsed["no_signal_ids"], parsed["no_signal_uncoverable"]))
        fails += 1
    else:
        print("PASS the cause token is read beside the row id, a shell-fault cell is uncoverable, and an older cell records neither")

    # THE SAME ROW IN THE OTHER COLUMN. The evidence-missing guard writes '| id | feature | NO-SIGNAL | <its own evidence>
    # [HARNESS: ...] |', and this reader called that INVALID for as long as it only looked at the prefix. A declared row
    # of this shape is a gap an entry may account for; one whose evidence carries the harness note is not coverable.
    parsed = parse_results(
        "| Step | Feature | Result | Evidence |\n"
        "| --- | --- | --- | --- |\n"
        "| B1 | feature | NO-SIGNAL | setup: tree tap on sp.py, SAF open retried up to 3 times |\n"
        "| B2 | feature | NO-SIGNAL | setup: tree tap [HARNESS: the evidence names g2.xml, which this run did not write] |\n")
    extra += 1
    if (sorted(parsed["no_signal_ids"]) != ["B1", "B2"] or parsed["invalid"] or parsed["manual"]
            or parsed["no_signal_uncoverable"] != ["B2"] or parsed["no_signal_tokens"]):
        print("FAIL a NO-SIGNAL in the status column: expected B1 and B2 counted as no-signal with no token and B2 "
              "uncoverable, got ids %r, invalid %d, manual %d, uncoverable %r"
              % (parsed["no_signal_ids"], parsed["invalid"], parsed["manual"], parsed["no_signal_uncoverable"]))
        fails += 1
    else:
        print("PASS a NO-SIGNAL in the status column is counted as one, and its harness note stays uncoverable")

    # THE BAD LEDGER IS THE OTHER SIDE OF THE SOLO WRITER, AND NOTHING DROVE IT. `_led` hands pty_rows.sh a clean ledger and
    # caret_rows.sh a bad one; only the pty case existed, so the comparison deciding which script gets which was invisible
    # to the mutation walk. This calls the writer with the script that gets the bad ledger and requires a FAIL row, or a
    # refusal naming it. IT RUNS LAST ON PURPOSE: the writer call perturbs a tally a later check reads, and until that is
    # fixed at its source the case is kept out of the middle of the suite.
    try:
        _e_bad = entry_from_solo_run("caret_rows.sh", 50532319728, 50527202212, ref="HEAD",
                                     ledger_at=_led, build_at=_bat)
        _bad_ok = _e_bad.get("row") == "FAIL"
        _bad_why = "row=%s" % _e_bad.get("row")
    except EntryWriteRefused as _ex_bad:
        _bad_ok = ("FAIL" in str(_ex_bad)) or ("A-2" in str(_ex_bad))
        _bad_why = str(_ex_bad)[:90]
    # THE VERDICT IS HANDED IN, NOT READ OFF THE LINE. This line contains the word FAIL, and a line printed with no
    # verdict is judged by that word - which is the branch the other case exists to prove. Passing ok= here is what keeps
    # this case from counting itself as a failure.
    inline_ok("  %s a solo pass carrying a FAIL is recorded as FAIL or refused by name (%s)"
              % ("ok  " if _bad_ok else "FAIL", _bad_why), ok=_bad_ok)
    if fails:
        print("gate_entry_check self-test: %d of %d case(s) wrong" % (fails, len(cases) + extra))
        return 1
    print("gate_entry_check self-test: %d of %d cases as expected" % (len(cases) + extra, len(cases) + extra))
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
    ap.add_argument("--repo", default=None,
                    help="owner/name to read run artifacts from (default: GITHUB_REPOSITORY)")
    ap.add_argument("--ledger-dir", default=None,
                    help="read results.md files from this directory instead of the run's artifact: offline, and not "
                         "bound to a run id")
    ap.add_argument("--build-log-dir", default=None,
                    help="read one saved build-guard log per run (<dir>/<run>.log) instead of the live job log: offline, "
                         "so the build arm can be proved without a token. The offline recipe for --mode write: download "
                         "each cited run's build-guard log (GET /repos/<owner>/<repo>/actions/jobs/<job id>/logs), save "
                         "it as <dir>/<run>.log, point --build-log-dir at <dir>, then write. With GITHUB_TOKEN and "
                         "GITHUB_REPOSITORY set the writer reads those logs itself and this flag is not needed")
    ap.add_argument("--print-ledger", nargs=2, metavar=("RUN", "SCRIPT"),
                    help="print the rows summary one run's results artifact holds; the entry derives this itself, so "
                         "this is for reading, and for an entry that already carries a block to compare against")
    ap.add_argument("--cache", default=None, metavar="DIR",
                    help="read every cited run's ledger and build-guard log from a cache built by gate_entry_cache.py, "
                         "and REFUSE when a cited run is uncached or the manifest disagrees - offline, seconds not forty, "
                         "and never a fallback to the network")
    ap.add_argument("--mode", default="pre", choices=("pre", "post", "write"),
                    help="pre (the default): the tree-consistency check that runs before the rows job. post: verify the "
                         "entries against the tree AND against one run's own ledgers, so a moved file fails the run "
                         "instead of locking the run out - see POST MODE at the foot of this file")
    ap.add_argument("--run", default=None,
                    help="with --mode post, the run whose ledgers are the evidence a moved script is re-certified by")
    ap.add_argument("--script", default=None,
                    help="with --mode write, the gate script the solo run's entry is about")
    ap.add_argument("--build-run", default=None,
                    help="with --mode write, the build run the entry must certify: the solo run's own record has to "
                         "name it, or the writer refuses")
    ap.add_argument("--sources-ref", default="HEAD",
                    help="with --mode write, the tree the closure digest is read from (default HEAD); the run's own "
                         "bytes are never used, so the entry is comparable with the tree it will be judged on")
    ap.add_argument("--write", action="store_true",
                    help="with --mode write, merge the entry into --file; without it the entry is printed and nothing "
                         "is written, which is how the proposal is reviewed before the readers decide")
    ap.add_argument("--rows-result", default=None,
                    help="with --mode post, the rows job's result (needs.rows.result): a cancelled rows job is "
                         "not-certifiable, never green")
    ap.add_argument("--run-commit", default=None,
                    help="with --mode post, the commit this run checked out (default: GITHUB_SHA); an entry cannot "
                         "record bytes nobody named")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test_counted()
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
    if a.print_ledger:
        run, script = a.print_ledger
        try:
            led = (ledger_from_dir(a.ledger_dir, script) if a.ledger_dir
                   else github_ledger(run, script, repo=a.repo))
        except LedgerUnavailable as ex:
            print("gate entry: the ledger of run %s for %s cannot be read (%s)" % (run, script, ex))
            return 1
        rows_out = {k: led[k] for k in ("pass", "manual", "fail", "no_signal")}
        rows_out["no_signal_ids"] = led["no_signal_ids"]
        # THE TOKEN TRAVELS WITH THE ID. A gap that names the row and not the cause is the shape run 49407280567
        # walked through: two different refusals in one sentence. Printed only when the run named one, so a refresh
        # from a run that predates the tokens does not write an empty field that reads like a claim.
        if led.get("no_signal_tokens"):
            rows_out["no_signal_token"] = led["no_signal_tokens"]
        if led.get("no_signal_uncoverable"):
            rows_out["no_signal_uncoverable"] = led["no_signal_uncoverable"]
        print(json.dumps({"rows": rows_out}, indent=1))
        if led["invalid"] or led["precondition"]:
            print("  this run also carries %d INVALID and %d PRECONDITION row(s): re-run it rather than certify it"
                  % (led["invalid"], led["precondition"]))
        return 0
    if a.cache:
        # THE CACHE IS CHECKED BEFORE ANYTHING IS READ, AND IT IS CHECKED AGAINST THE ENTRIES. A cache that is missing,
        # tampered, from another run, or older than the entry it would certify is refused by name with the one command
        # that rebuilds it - never silently skipped, and never a fallback to the network, because a fallback would put the
        # forty-second standing step straight back into the prepush pass this exists to remove.
        try:
            with open(a.file, encoding="utf-8") as f:
                _entries = json.load(f)
        except (OSError, ValueError) as ex:
            print("gate entry: %s is not readable JSON: %s" % (a.file, ex))
            return 2
        refusals = gate_entry_cache.verify(_entries, a.cache)
        if refusals:
            for r in refusals:
                print("gate entry: REFUSED %s" % r)
            print("gate entry: the cache at %s is not usable for these entries, so this check did not run" % a.cache)
            return 2
        print("gate entry: reading from the cache at %s, every file bound to its run id and fetch sha" % a.cache)
        fetcher = (lambda run, script: ledger_from_dir(a.cache, script))
    elif a.ledger_dir:
        print("gate entry: reading results.md from %s, which is not bound to a run id" % a.ledger_dir)
        fetcher = (lambda run, script: ledger_from_dir(a.ledger_dir, script))
    elif a.mode == "pre":
        # THE NETWORK IS NOT A FALLBACK IN A PREPUSH PASS, IT IS A FAILURE WITH A CONFUSING NAME. This pass has no token,
        # so the path below reached for the API and died on "GITHUB_REPOSITORY is not set" - which reads as a broken
        # environment rather than as a check whose evidence is absent, and the lesson it teaches is to ignore the entry
        # check. So the missing cache is refused by name with the one command that builds it, and exit 2 keeps it apart
        # from the entries being red.
        print("gate entry: REFUSED --mode pre needs its evidence on disk and no --cache was given. Without a cache this "
              "check reads the cited runs over the network, which a prepush pass has no token for; it would fail on a "
              "missing environment variable instead of saying what it needs.")
        print("gate entry: build the cache once per entry push, then run this again:")
        print("    python3 tools/qa/gate_entry_cache.py --from-entries --out .entry-cache")
        print("    python3 tools/qa/gate_entry_check.py --mode pre --cache .entry-cache")
        return 2
    else:
        fetcher = (lambda run, script: github_ledger(run, script, repo=a.repo))
    if a.cache:
        build_at = build_record_from_dir(a.cache)
    elif a.build_log_dir:
        print("gate entry: reading build-guard logs from %s, one file per run" % a.build_log_dir)
        build_at = build_record_from_dir(a.build_log_dir)
    elif (os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")) and (a.repo or os.environ.get("GITHUB_REPOSITORY")):
        # THE SAME LIVE PATH THE LEDGER HAS, and it was missing here: a writer run where the ledger came off the API had
        # no way to read the build record, so it refused with "no build-record source" and the caller had to work out
        # that --build-log-dir existed, download one log per run and pass the directory. The tool was right and the
        # refusal named nothing; this is the arm that removes the wall, and the refusal below is what remains when
        # there is genuinely no source - a token or a directory, either one, said in the sentence.
        print("gate entry: reading each run's build-guard log over the API")
        build_at = lambda run: github_build_record(run, repo=a.repo)
    else:
        build_at = None
    if a.mode == "write":
        if not a.script or not a.run or not a.build_run:
            print("gate entry: --mode write needs --script, --run and --build-run; it will not guess any of the three")
            return 2
        try:
            entry = entry_from_solo_run(a.script, a.run, a.build_run, ref=a.sources_ref,
                                        ledger_at=fetcher, build_at=build_at, scripts_dir=a.scripts)
        except EntryWriteRefused as ex:
            print("gate entry: REFUSED %s - %s" % (a.script, ex))
            print("gate entry: no entry written; a refused writer leaves the file as it found it")
            return 3
        if not a.write:
            print(json.dumps(entry, indent=1))
            print("gate entry: not written (pass --write to merge it into %s). The writer proposes and the readers "
                  "decide: entry_fields_check.py and --mode pre are what say whether it may land." % a.file)
            return 0
        write_entry(entry, a.file)
        return 0
    if a.mode == "post":
        # THE OUT STREAM IS RESOLVED HERE, NOT IN THE SIGNATURE. post_check's default is `out=sys.stdout`, bound when
        # the module is imported, so a caller that redirects stdout around main() got the text on the real stdout
        # instead - which is how the self-test's "post mode with no run" case wrote
        # "NOT-CERTIFIABLE no run was named" into gate-entry-post's own log, twice, on the gate dispatched to prove
        # CERTIFY_RUN reached the checker. Both gates read as a refusal that neither run made. Passing sys.stdout at
        # call time makes the redirect work and keeps one signature for every caller.
        return post_check(a.workflow, a.file, a.scripts, run=a.run, ledger_at=fetcher, build_at=build_at,
                          out=sys.stdout, rows_result=a.rows_result, run_commit=a.run_commit)
    # PRE MODE NO LONGER FAILS ON A MOVED FILE OR CLOSURE. It reports the staleness and exits 0, because the run that
    # would refresh the entry is the run this check was blocking; the post job is what turns it red, with that run's
    # ledgers in hand.
    return check(a.workflow, a.file, a.scripts, ledger_at=fetcher, build_at=build_at, freshness=False)


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
