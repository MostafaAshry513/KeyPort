#!/usr/bin/env python3
"""Reject a crash or liveness read of the whole capture, because a log with no window answers for every row before it.

WHY THIS EXISTS
  The capture is one file that grows all run: `adb logcat -v threadtime > "$OUT/logcat-full.txt"` at the top, and every
  row after it reads the same file. A `crashed()` that greps it with no cursor therefore reports a crash from ANY row as
  a crash of the row being judged - a teardown three rows later reds a row that passed, and the cell says "crash in
  logcat" with no way to tell which row it belonged to. lib/anr.inc.sh:139 shows the shape that is right:
  `tail -n +"$from" "${OUT:-}/logcat-full.txt"`, where $from is the line count taken when the row began.

  The thirteen gate members and run_f01_f22 were moved onto the shared windowed reader in kp-168/169/170. The rest of
  the tree still carries the per-file copy, and this is the check that keeps the list from growing while the rest is
  migrated by touch.

WHAT IT FLAGS, and it is deliberately narrow
  A command segment that reads the capture (a literal `logcat-full.txt`) AND carries a crash or liveness pattern (FATAL
  EXCEPTION, ANR in, am_anr, isn't responding, has stopped, Force finishing, Cmdline:, Fatal signal) AND carries no
  window. The line is split on ; && || only, NOT on |, because a pipeline is one command here: `tail -n +$MARK f | grep
  -q ...` is windowed, and splitting at the pipe would hide the tail from the grep it feeds.

  A WINDOW IS ANY OF: `tail -n +<n|$var>`, `sed -n <range>`, `head -n -<n>`, an awk whose program mentions MARK or NR>,
  and the named helpers this tree already has - logcount, since_mark, row_window, or a $MARK/$from/$CURSOR/$TMARK
  reference in the same segment. A read that has none of those is reading the whole file.

SECOND RULE: A NODE PARSE THAT STOPS AT A '>' INSIDE AN ATTRIBUTE
  `<node [^>]*>` ends at the first '>', and a node's text or description can hold one - a terminal screen holds shell
  redirects, and that is how it was found: the pane node parsed as if it carried nothing while the file on disk was
  correct. lib/text_attrs.inc.sh carries the quote-aware match and is the one reader for this; a copy of the old pattern
  anywhere else is the finding, so migrating a copy to the library removes its entry and the lint points at the fix
  rather than at a syntax. Keyed per file, same ratchet discipline, own baseline: node_reader_baseline.txt.

WHAT IT DOES NOT CATCH, said out loud
  - A capture read through a variable that holds its path (`L=$OUT/logcat-full.txt; grep ... "$L"`): the lint sees the
    literal, and data flow is where a lint starts guessing at correct code.
  - A capture under a different file name (a second logcat stream written elsewhere).
  - A crash pattern this list does not name, and a crash decision taken in python or awk over the capture.
  - A window that is present but wrong (a cursor taken at the wrong moment). That is a review question; this file only
    asks whether the read was bounded at all.
  - RULE 2 does not see a node parsed by splitting on '>' with cut/awk, a regex written differently (`<node\s[^>]+>`),
    or an XML parser used correctly. It names one pattern because that pattern is the one copied twenty-odd times.

BASELINE
  tools/qa/window_baseline.txt, one entry per line: "<file> <count> [what moves it]" - how many unwindowed
  crash/liveness reads that script still has, and the condition under which the entry goes. "rides next run touch" is the
  ordinary case, because a window changes what a row reads on a device and needs a run to show it still reads it; a parked
  entry names its unblock instead. No entry names a patch: a patch id is unknowable when the entry is written. The lint reds on a file with an unwindowed read that is not listed, and reds on a listed count that
  no longer matches, so the list can only shrink and a partial migration has to say so. Keying on the file rather than a
  line keeps an entry meaningful when the file moves around it.

USAGE
  window_lint.py [--root .] [--list] [--self-test]
"""
import argparse
import contextlib
import datetime
import io
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
from control_assert import allowance_until  # noqa: E402  - the row allowances' own date rule, not a second copy
import carried_red  # noqa: E402  - the carried-red reader both ratchet checks share
BASELINE = os.path.join(HERE, "window_baseline.txt")
NODE_BASELINE = os.path.join(HERE, "node_reader_baseline.txt")
# The host_all subject name, which is the key the carried list uses.
SUBJECT = "evidence windows"
NODE_COPY = re.compile(r"<node \[\^>\]\*>")
NODE_READER = os.path.join("lib", "text_attrs.inc.sh")

# A pipeline is one command: split only where the shell starts a new one.
SEG_SPLIT = re.compile(r"&&|\|\||;")
CAPTURE = re.compile(r"logcat-full\.txt")
CRASH = re.compile(r"FATAL EXCEPTION|\bANR in\b|am_anr|isn't responding|has stopped|Force finishing"
                   r"|Cmdline:|Fatal signal", re.I)
# WHAT THIS RULE DOES NOT CATCH, measured 2026-12-25 rather than assumed. A whole-capture read that LEAVES THE LINE -
# `x=$(cat "$OUT/logcat-full.txt")`, grepped a few lines later where no window can be seen - is invisible here, because
# the crash word is on the other line. Widening the rule to any command substitution over the capture was tried and
# rejected on its own numbers: it flagged 120 lines in 30 scripts, and the ones inspected were app-event greps
# ('file.open name=', 'caret pane=', 'keymap run='), not crash questions. A lint that reds on 120 benign lines is
# wallpaper, and the honest place for this hole is here, named, rather than in a rule that cries wolf.
#
WINDOW = re.compile(r"tail\s+-[nc]\s*\+|tail\s+-n\s*\+|sed\s+-n\b|head\s+-n\s*-|awk\b.*(\bMARK\b|\bNR\s*>)"
                    r"|\blogcount\b|\bsince_mark\b|\brow_window\b|\$\{?(MARK|TMARK|from|FROM|CURSOR|CURS|START_LINE)\b")


WRITE_INTO = re.compile(r'>>?\s*"?\$?\{?OUT\}?/logcat-full\.txt')
READ_OF = re.compile(r'\b(cat|grep|tail|head|awk|sed|wc|logcount|since_mark)\b[^|]*logcat-full\.txt'
                     r'|logcat-full\.txt[^|]*\|')


def segments(line):
    return SEG_SPLIT.split(line)


def heredoc_lines(lines):
    """{line numbers inside a quoted heredoc body}: fixture text a script carries, not a read the script makes."""
    inside, tag, out = False, None, set()
    for n, line in enumerate(lines, 1):
        if inside:
            if line.strip() == tag:
                inside, tag = False, None
            else:
                out.add(n)
            continue
        m = re.search(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?", line)
        if m:
            inside, tag = True, m.group(1)
    return out


def unwindowed(text):
    """[(line number, segment)] for every crash/liveness read of the capture with no window in it."""
    out = []
    lines = text.splitlines()
    body = heredoc_lines(lines)
    for n, line in enumerate(lines, 1):
        if line.lstrip().startswith("#") or not CAPTURE.search(line) or n in body:
            continue
        for seg in segments(line):
            # A SEGMENT WITH NO WINDOW TOKEN IN IT IS THE FINDING. Written as a count rather than `not ... search(...)`
            # because that is the shape a reader of this file can see, and a mutation harness flipping it has to be able
            # to make this helper answer wrongly - which `not` gave it no way to do.
            if not (CAPTURE.search(seg) and CRASH.search(seg) and len(WINDOW.findall(seg)) == 0):
                continue
            # A WRITER IS NOT A READER. Five hits in row_window_selftest.sh were printf appends into the capture - the
            # fixture's own ANR lines - and the baseline recorded them as unwindowed reads. A segment that redirects
            # into the capture and never reads from it is writing the log, so it has no window to take.
            if WRITE_INTO.search(seg) and not READ_OF.search(seg):
                continue
            out.append((n, seg.strip()))
    return out


def scan(root):
    qa = os.path.join(root, "tools", "qa")
    found = {}
    for dirpath, dirnames, files in os.walk(qa):
        dirnames[:] = [d for d in dirnames if d not in ("pty-out", "qa-out", "__pycache__")]
        for f in sorted(files):
            if not f.endswith(".sh"):
                continue
            p = os.path.join(dirpath, f)
            try:
                text = open(p, errors="replace").read()
            except OSError:
                continue
            hits = unwindowed(text)
            if hits:
                found[os.path.relpath(p, qa)] = hits
    return found


def string_literal_lines(text):
    """{line numbers inside a STRING token}: a docstring or a heredoc body a .py file carries, not a parse it makes.

    WHY tokenize AND NOT A QUOTE COUNT. The first cut tracked triple quotes by hand and desynced: picker_selftest.py's
    node_at() is a real parse of a simulated dump, and it stopped being counted - a linter that hides a copy is worse than
    one that misses it. tokenize gives the exact spans, so a docstring is skipped because Python says it is a string and a
    regex in code is counted because Python says it is code."""
    import io, tokenize
    out = set()
    try:
        for tok in tokenize.generate_tokens(io.StringIO(text).readline):
            if tok.type == tokenize.STRING:
                out.update(range(tok.start[0], tok.end[0] + 1))
    except (tokenize.TokenError, IndentationError, SyntaxError):
        return out
    return out


def scan_nodes(root):
    """{file: [line numbers]} for every copy of the truncating node pattern outside the shared reader."""
    qa = os.path.join(root, "tools", "qa")
    found = {}
    for dirpath, dirnames, files in os.walk(qa):
        dirnames[:] = [d for d in dirnames if d not in ("pty-out", "qa-out", "__pycache__")]
        for f in sorted(files):
            if not (f.endswith(".sh") or f.endswith(".py")):
                continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, qa)
            if rel == NODE_READER or rel in (os.path.basename(__file__), "window_baseline.txt",
                                             "node_reader_baseline.txt"):
                continue
            try:
                text = open(p, errors="replace").read()
            except OSError:
                continue
            # NO LITERAL SKIPPING HERE, AND THE TWO ATTEMPTS AT IT ARE WHY. A regex IS a string literal, so tokenizing
            # marks the very code line that holds the pattern (viewer_fit.py:10 came back "skipped"), and a heredoc body
            # in a .sh file is usually an inline python reader - code, not fixture text - so skipping heredocs took the
            # count from 76 to 0. Both cuts hid real copies, which is worse than the prose this rule counts: a .py
            # docstring that QUOTES the pattern is recorded as a baseline entry with its reason instead.
            literals = set()
            hits = [n for n, line in enumerate(text.splitlines(), 1)
                    if not line.lstrip().startswith("#") and n not in literals and NODE_COPY.search(line)]
            if hits:
                found[rel] = hits
    return found


def load_baseline(path=BASELINE):
    entries = {}
    if not os.path.isfile(path):
        return entries
    for line in open(path, errors="replace"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 2)
        if len(parts) < 2 or not parts[1].isdigit():
            raise SystemExit("%s: an entry is \"<file> <count> [what moves it]\"" % path)
        # THE THIRD FIELD IS THE PROMISE THE FILE KEEPS: "rides next run touch" for an ordinary entry, the specific
        # unblock for a parked one ("needs certified dump"). It is not a patch id - an id is unknowable when the entry is
        # written and goes stale the moment a plan moves. It is read by people, not by this lint.
        entries[parts[0]] = int(parts[1])
    return entries


RATCHET_RE = re.compile(r"^#\s*ratchet:\s*start (\d{4}-\d{2}-\d{2}) copies (\d+) budget (\d+)/week empty-by "
                        r"(\d{4}-\d{2}-\d{2})")


def load_ratchet(path=NODE_BASELINE):
    """The ratchet the list is on: when it started, how big it was, the weekly budget, and the date it must be empty.

    MIGRATE-BY-TOUCH APPLIED NO PRESSURE AND THE LIST GREW UNDER IT: 73 copies in 53 files on 12 December, 75 in 54 two
    days later, and the baseline was widened to fit. A list that may only shrink but has no rate and no date shrinks by
    one when someone feels like it. The header states the three numbers, so the file itself says what it owes and when,
    and this reader is what makes the statement checkable instead of decorative.
    """
    try:
        for line in open(path, errors="replace"):
            m = RATCHET_RE.match(line.strip())
            if m:
                return {"start": datetime.date.fromisoformat(m.group(1)), "copies": int(m.group(2)),
                        "budget": int(m.group(3)), "empty_by": datetime.date.fromisoformat(m.group(4))}
    except OSError:
        return None
    return None


def load_reasons(path=NODE_BASELINE):
    """{file: the entry's whole line}, so the reason and its review date can be read off it."""
    out = {}
    try:
        for line in open(path, errors="replace"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            out[line.split()[0]] = line
    except OSError:
        return out
    return out


def ratchet_problems(path, total, today=None):
    """Every way the list can be short by drift instead of by decision, as printable lines."""
    today = today or datetime.date.today()
    out = []
    r = load_ratchet(path)
    if r is None:
        return ["node_reader_baseline.txt states no `# ratchet: start <date> copies <n> budget <k>/week empty-by "
                "<date>` header, so the list has no rate and no date and nothing here can say whether it is keeping up"]
    weeks = max(0, (today - r["start"]).days // 7)
    # THE FLOOR IS ZERO, for the reason plain_copies_check.problems states: a budget that asks for a negative number of
    # copies reds a list that has already converted every one.
    allowed = max(0, r["copies"] - r["budget"] * weeks)
    if total > allowed:
        out.append("the ratchet is behind: %d week(s) after %s at %d copy(ies)/week the list must be at %d or below and "
                   "it holds %d - converting one copy is not progress, the budget is" % (weeks, r["start"], r["budget"],
                                                                                        allowed, total))
    if today >= r["empty_by"] and total:
        out.append("the ratchet's date has arrived: the list had to be empty by %s and holds %d copy(ies)"
                   % (r["empty_by"], total))
    for f, line in sorted(load_reasons(path).items()):
        until = allowance_until(line)
        if until is None:
            out.append("%s: its entry carries no review-by date - write `Allowance until YYYY-MM-DD` on the line, so a "
                       "copy that was not converted this time is looked at again instead of riding along" % f)
        elif datetime.date.fromisoformat(until) < today:
            out.append("%s: its entry's review-by date %s has passed - convert it, or re-affirm the reason with a new "
                       "date; a date nobody re-reads is how a touch turns into a drift" % (f, until))
    return out


def run_nodes(root, baseline_path=NODE_BASELINE, list_only=False):
    found = scan_nodes(root)
    base = load_baseline(baseline_path)
    grew, shrank = [], []
    for f, hits in sorted(found.items()):
        listed = base.get(f)
        if listed is None:
            grew.append((f, hits))
        elif len(hits) > listed:
            grew.append((f, hits[listed:]))
        elif len(hits) < listed:
            shrank.append((f, listed, len(hits)))
    for f, listed in sorted(base.items()):
        if f not in found:
            shrank.append((f, listed, 0))
    if list_only:
        for f, hits in sorted(found.items()):
            print("%-34s %d node parse(s): %s" % (f, len(hits), ", ".join(":%d" % n for n in hits)))
        return 0
    for f, hits in grew:
        for n in hits:
            print("::error file=tools/qa/%s,line=%d::parses nodes with `<node [^>]*>`, which stops at the first '>' - a "
                  "node whose text or description holds one parses as if it carried nothing; read through "
                  "lib/text_attrs.inc.sh instead" % (f, n))
    for f, listed, now in shrank:
        print("::error file=tools/qa/%s::the baseline says %d copy(ies) of the truncating node parse and the file now "
              "has %d - update the entry, so the list keeps meaning something" % (f, listed, now))
    total = sum(len(h) for h in found.values())
    behind = ratchet_problems(baseline_path, total)
    for line in behind:
        print("::error file=tools/qa/node_reader_baseline.txt::%s" % line)
    if grew or shrank or behind:
        print("node reads: %d truncating parse(s) in %d file(s), %d new, %d baseline entr(ies) that no longer match, "
              "%d ratchet finding(s)" % (total, len(found), sum(len(h) for _, h in grew), len(shrank), len(behind)))
        return 1
    print("node reads: %d truncating parse(s) in %d file(s), every one a named entry in the baseline; no new one"
          % (total, len(found)))
    return 0


def run(root, baseline_path=BASELINE, list_only=False, node_baseline=NODE_BASELINE):
    found = scan(root)
    base = load_baseline(baseline_path)
    grew, shrank = [], []
    for f, hits in sorted(found.items()):
        listed = base.get(f)
        if listed is None:
            grew.append((f, hits))
        elif len(hits) > listed:
            grew.append((f, hits[listed:]))
        elif len(hits) < listed:
            shrank.append((f, listed, len(hits)))
    for f, listed in sorted(base.items()):
        if f not in found:
            shrank.append((f, listed, 0))
    if list_only:
        for f, hits in sorted(found.items()):
            print("%-34s %d unwindowed read(s): %s" % (f, len(hits), "; ".join(":%d" % n for n, _ in hits)))
        return run_nodes(root, node_baseline, True)
    for f, hits in grew:
        for n, seg in hits:
            print("::error file=tools/qa/%s,line=%d::reads the whole capture for a crash/liveness question with no "
                  "window - a crash from a later row reds this one; take a cursor first and read from it "
                  "(lib/anr.inc.sh:139): %s" % (f, n, seg[:160]))
    for f, listed, now in shrank:
        print("::error file=tools/qa/%s::the baseline says %d unwindowed read(s) and the file now has %d - update the "
              "entry, so the list keeps meaning something" % (f, listed, now))
    total = sum(len(h) for h in found.values())
    rule1 = 1 if (grew or shrank) else 0
    if rule1:
        print("window: %d unwindowed read(s) in %d file(s), %d new, %d baseline entr(ies) that no longer match"
              % (total, len(found), sum(len(h) for _, h in grew), len(shrank)))
    else:
        print("window: %d unwindowed crash/liveness read(s) in %d file(s), every one a named entry in the baseline; "
              "no new one" % (total, len(found)))
    # RULE 2 RUNS WHETHER RULE 1 REDS OR NOT. It used to be reached only on a clean rule 1, so a red on rule 1 hid
    # every copy of the truncating node parse - one check behind another, which is how a red can be true and useless at
    # the same time. The exit status is the worst of the two, decided at the end.
    rule2 = run_nodes(root, node_baseline, list_only)
    return 1 if (rule1 or rule2) else 0


def _expected_red(fn, *a, **kw):
    """Run a checker against a fixture that is SUPPOSED to red it, and reprint what it said as a plain line.

    THE MARKER IS THE WHOLE POINT OF THIS FUNCTION. `::error file=...::` is the right output for a real run: the job
    page should carry the finding where the tree really has one. But the self-test below feeds the same checker
    deliberately broken baselines, so every expected red was published as a workflow command, GitHub turned each into
    a failure-level annotation, and the host job page showed six failures over one failed subject - a reader counting
    the page concluded four more reds than the run had (run 51046708935, 2026-12-22).

    The checker is left alone: it must keep reding the tree. The fixture captures what it said and reprints it with the
    marker replaced by a word that cannot be mistaken for the run's own verdict, so the fixture's reds stay visible
    where they belong - under the PASS line that claims the case was exercised - and stop being annotations.
    """
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        r = fn(*a, **kw)
    for line in buf.getvalue().splitlines():
        print(line.replace("::error", "[expected-red]"))
    return r


def self_test():
    import datetime as _dt
    import tempfile
    ok = True

    # NO FIXTURE CARRIES A CALENDAR DATE. The ratchet arithmetic runs from the day it is called, so a fixture with a
    # hardcoded start - `start 2026-12-16` - quietly became a different test every week: on 2026-12-23 it computed a
    # requirement of -8 against a list holding 0 and three cases that assert "this is green" went red. That is a row
    # that cannot tell "the rule is wrong" from "the date moved", in the self-test of the mechanism that exists to stop
    # exactly that. Every start below is relative to the day the test runs, so what is asserted is the rule.
    _today = _dt.date.today()

    def _start(days_ago=0):
        return (_today - _dt.timedelta(days=days_ago)).isoformat()

    def fixture(body):
        d = tempfile.mkdtemp(prefix="windowlint-")
        qa = os.path.join(d, "tools", "qa")
        os.makedirs(qa)
        open(os.path.join(qa, "rows.sh"), "w").write(body)
        return d

    # THE NEGATIVE CONTROL IS A REAL SCRIPT'S SHAPE, copied from accept_rows.sh:43-47 as it stands in the tree today.
    real = (
        'crashed(){\n'
        '  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0\n'
        '  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0\n'
        '  return 1; }\n')
    d = fixture(real)
    found = _expected_red(scan, d)
    if found.get("rows.sh") and len(found["rows.sh"]) == 2:
        print("PASS the real script's shape fires, both of its reads")
    else:
        print("FAIL the negative control did not fire: %s" % found)
        ok = False

    # WINDOWED: the same reads behind a cursor, which is what lib/anr.inc.sh does.
    windowed = (
        'crashed(){\n'
        '  tail -n +"$from" "${OUT:-}/logcat-full.txt" | grep -A3 "FATAL EXCEPTION" | grep -q "Process: $PKG" && return 0\n'
        '  sed -n "$MARK,\\$p" "$OUT/logcat-full.txt" | grep -q "ANR in $PKG" && return 0\n'
        '  logcount "ANR in $PKG" && return 0\n'
        '  return 1; }\n')
    d = fixture(windowed)
    if not _expected_red(scan, d):
        print("PASS a windowed read is quiet: tail -n +$from, sed -n range, and the logcount helper")
    else:
        print("FAIL a windowed read was flagged: %s" % _expected_red(scan, d))
        ok = False

    # NOT THIS LINT'S SUBJECT: a plain wait for a string is a read of the capture with no crash pattern in it.
    d = fixture('logwait() { for i in 1 2 3; do grep -q "$1" "$OUT/logcat-full.txt" && return 0; done; return 1; }\n')
    if not _expected_red(scan, d):
        print("PASS a non-crash read of the capture is not flagged")
    else:
        print("FAIL a plain logwait was flagged")
        ok = False

    # A PIPE IS ONE COMMAND: splitting at | would hide the tail from the grep it feeds.
    d = fixture('x=$(tail -n +$MARK "$OUT/logcat-full.txt" | grep -c "FATAL EXCEPTION")\n')
    if not _expected_red(scan, d):
        print("PASS a pipeline is judged whole, so the tail counts as the window")
    else:
        print("FAIL the pipeline was split and flagged")
        ok = False

    # BOTH DIRECTIONS OF THE RATCHET.
    d = fixture(real)
    b = os.path.join(d, "baseline.txt")
    # rule 1 is the subject here, so rule 2 is given an empty baseline: otherwise the tree's node list would be read
    # against a fixture that has no node parses and would red for the wrong reason.
    nb0 = os.path.join(d, "no-nodes.txt")
    open(nb0, "w").write("# ratchet: start %s copies 0 budget 8/week empty-by 2099-01-01\n" % _start())
    open(b, "w").write("# named debt\nrows.sh 2\n")
    if _expected_red(run, d, b, node_baseline=nb0) == 0:
        print("PASS a listed count turns the violation green")
    else:
        print("FAIL a correct baseline entry did not")
        ok = False
    open(b, "w").write("rows.sh 3\n")
    if _expected_red(run, d, b, node_baseline=nb0) == 1:
        print("PASS a count the file does not match is red, so the list can only shrink")
    else:
        print("FAIL a stale count was accepted")
        ok = False
    open(os.path.join(d, "tools", "qa", "rows.sh"), "w").write(windowed)
    if _expected_red(run, d, b, node_baseline=nb0) == 1:
        print("PASS a file that no longer has an unwindowed read is red until its entry goes")
    else:
        print("FAIL a stale entry for a migrated file was accepted")
        ok = False

    # RULE 2: the truncating parse fires outside the library, is quiet inside it, and its ratchet works both ways.
    d = fixture('for m in re.finditer(r\'<node [^>]*>\',x):\n    pass\n')
    if scan_nodes(d):
        print("PASS the truncating node parse fires outside the library")
    else:
        print("FAIL the truncating node parse was not found")
        ok = False
    libdir = os.path.join(d, "tools", "qa", "lib")
    os.makedirs(libdir, exist_ok=True)
    open(os.path.join(libdir, "text_attrs.inc.sh"), "w").write('for m in re.finditer(r\'<node [^>]*>\',x): pass\n')
    if scan_nodes(d) and "lib/text_attrs.inc.sh" not in scan_nodes(d):
        print("PASS the library's own copy is exempt, so the fix is where the entry goes away")
    else:
        print("FAIL the library file was flagged: %s" % scan_nodes(d))
        ok = False
    nb = os.path.join(d, "nodes.txt")
    hdr = "# ratchet: start %s copies 1 budget 8/week empty-by 2099-01-01\n" % _start()
    open(nb, "w").write(hdr + "rows.sh 1  # a copy the touch rule has not reached - Allowance until 2099-01-01\n")
    if _expected_red(run_nodes, d, nb) == 0:
        print("PASS a listed node copy turns rule 2 green")
    else:
        print("FAIL a listed node copy did not")
        ok = False
    open(os.path.join(d, "tools", "qa", "rows.sh"), "w").write('print("reads through the library now")\n')
    if _expected_red(run_nodes, d, nb) == 1:
        print("PASS a file migrated to the library is red until its entry goes")
    else:
        print("FAIL a migrated file kept its entry")
        ok = False

    # THE RATCHET, IN FOUR DIRECTIONS, because a ratchet that cannot red is a comment. Each case writes the baseline it
    # is about and asks the same question: does the file's own numbers decide the verdict?
    def node_tree():
        d2 = fixture('print("<node [^>]*>")\n')
        return d2

    d2 = node_tree(); nb2 = os.path.join(d2, "nodes.txt")
    open(nb2, "w").write(("# ratchet: start %s copies 1 budget 8/week empty-by 2099-01-01\n"
                          "rows.sh 1  # not converted yet - Allowance until 2099-01-01\n") % _start())
    if _expected_red(run_nodes, d2, nb2) == 0:
        print("PASS a list on its ratchet with dated reasons is green")
    else:
        print("FAIL a list on its ratchet reded")
        ok = False
    open(nb2, "w").write(("# ratchet: start %s copies 1 budget 8/week empty-by 2099-01-01\n"
                          "rows.sh 1  # not converted yet\n") % _start())
    if _expected_red(run_nodes, d2, nb2) == 1:
        print("PASS an entry with no review-by date reds")
    else:
        print("FAIL an undated entry stayed green")
        ok = False
    # TWO WHOLE WEEKS AFTER A START OF 2 COPIES AT 8 A WEEK, one copy left is far behind: the budget is the rate, not a
    # suggestion, so the case has to move the calendar and not only the numbers.
    open(nb2, "w").write(("# ratchet: start %s copies 2 budget 8/week empty-by 2099-01-01\n"
                          "rows.sh 1  # not converted yet - Allowance until 2099-01-01\n") % _start(14))
    if _expected_red(run_nodes, d2, nb2) == 1:
        print("PASS a list that is behind its budget reds")
    else:
        print("FAIL a list behind its budget stayed green")
        ok = False
    open(nb2, "w").write("rows.sh 1  # not converted yet - Allowance until 2099-01-01\n")
    if _expected_red(run_nodes, d2, nb2) == 1:
        print("PASS a baseline with no ratchet header reds")
    else:
        print("FAIL a baseline with no ratchet header stayed green")
        ok = False

    print("self-test: PASS" if ok else "self-test: FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    ap.add_argument("--baseline", default=BASELINE)
    ap.add_argument("--node-baseline", default=NODE_BASELINE)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        # THE FIXTURE'S OWN MARKERS ARE CHECKED HERE, SO THE NEXT ONE CANNOT QUIETLY COME BACK. Every case that expects
        # a red goes through _expected_red(), which reprints the checker's `::error` as a plain line. A case added later
        # that calls the checker directly would publish its red as a workflow command again, GitHub would turn it into a
        # failure-level annotation, and the job page would show more failures than the run had - the defect of
        # 2026-12-22, run 51046708935. So the self-test's own output is captured and scanned: any workflow command in it
        # reds this subject and names the line, instead of riding along as an annotation on a green job.
        buf = io.StringIO()
        with contextlib.redirect_stdout(buf):
            rc = self_test()
        leaked = [l for l in buf.getvalue().splitlines() if "::error" in l]
        for line in buf.getvalue().splitlines():
            print(line.replace("::error", "[UNWRAPPED expected-red]"))
        if leaked:
            print("FAIL the self-test published %d workflow command(s): a red the fixture expected would become an "
                  "annotation on the job page and a reader counting it would see more failures than the run had - "
                  "wrap the call in _expected_red()" % len(leaked))
            return 1
        return rc
    # THE CHECK ITSELF SAYS WHEN ITS RED IS A CARRIED DEBT, and it says it with the numbers it just printed. The
    # subject runs `--self-test && window_lint.py`, so the self-test path above is untouched: the carry only decides the
    # verdict of a run against the tree, which is the one a gate reads.
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        rc = run(a.root, a.baseline, a.list, a.node_baseline)
    out = buf.getvalue()
    findings = [l for l in out.splitlines() if l.startswith("::error")]
    if rc and findings:
        ok, sentence = carried_red.decision(SUBJECT, findings, carried_red.numbers_from(findings))
        if ok:
            # The markers are neutralised on the way out: a carried red is not a failure of this run, and publishing it
            # as a workflow command would put a failure annotation on a green job - the defect of run 51046708935.
            print(out.replace("::error", "[carried-red]"), end="")
            print(sentence)
            return 0
        if sentence:
            print(sentence)
    print(out, end="")
    return rc


if __name__ == "__main__":
    sys.exit(main())
