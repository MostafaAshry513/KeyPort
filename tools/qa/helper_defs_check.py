#!/usr/bin/env python3
"""Every row helper a QA script calls must be defined in that script or in a file it sources.

A FALSE "NOT DEFINED" COSTS SOMEONE A SHADOWING DEFINITION, WHICH IS WORSE THAN THE REDUNDANCY THE CHECK EXISTS TO
PREVENT - SO THE SENTENCE HAS TO DISTINGUISH "NOTHING DEFINES THIS" FROM "I COULD NOT READ THE FILE THAT MIGHT".
dev E added a local resn() to term_run_local_rows.sh because this check reported resn as undefined when the scan could
not see lib/rows.inc.sh; fresh_def_lint then redded the shadowing definition it created, and the cost was a rejected
patch and a blocked chain. A source target that is not inside the tree this check was pointed at is now its own
finding (unresolved-include), named with the include, and it never reads as a statement about the code.

A helper that is called but never defined does not produce a FAIL: the shell prints
"command not found", the row is never written, and the run looks shorter instead of
wrong. Nothing else in the tree can see a row that was never written, which is why this
is a static check over the scripts rather than a row of its own.

WHAT A SELF-TEST MAY ASK, AND WHAT IT MAY NOT. A case that asks the machine a question - which binary is installed, what
a device answers, what the locale or the umask is - is measuring the machine, and it passes or fails for reasons that
have nothing to do with the code under test. The case below for one entry per name used `screen` as a word "nothing
defines"; on a host with GNU screen installed the word resolves to a program, is_helper_name() says it is not a helper,
and the second entry never appears - 25 passed here, 24 passed and 1 failed on the landing box. The fixture now uses names
no package installs and pins PATH to its own directory for the duration of the case. Either pin the answer or choose an
input nothing can resolve; an unpinned question is a test that reports on the host.

Usage: helper_defs_check.py [--scripts tools/qa] [--self-test]
"""
import argparse
import glob
import os
import re
import shutil
import sys
import tempfile

DEF = re.compile(r'^(?:function\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*\(\)', re.M)
# A command word in command position: the first word of a line or of a ; | && || segment, after any VAR=value
# prefixes and after `!`. Only words that are function names somewhere in the tree are judged, so adb, grep and
# prose cannot be mistaken for helpers.
# An assignment prefix may end the segment (`{ ok=1; break; }`), so it consumes to the end and there is then no
# command word; without that, `ok=1` read as a call to a helper named ok. A word followed by `=` is never a command.
CMDPOS = re.compile(r'^\s*[{}]?\s*(?:[A-Za-z_][A-Za-z0-9_]*=\S*\s*)*(?:!\s*)?([A-Za-z_][A-Za-z0-9_]*)(?![A-Za-z0-9_=])')
# A one-line function body starts a new command: `res() { resn "$1" "$2" "why"; }` puts resn in command position,
# and the scan used to stop at the brace. `{` is not split inside `${...}`, which is a parameter expansion.
SEG = re.compile(r'\|\||&&|;|\||(?<!\$)\{')
HEREDOC = re.compile(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?")
# Words that are not helpers even when some script happens to define a function of that name. `sleep`, `adb` and `r`
# are all defined as wrappers somewhere in this tree, and every script that calls the external of the same name is not
# borrowing a helper; a check that said so would be red on 72 files and read as noise.
# `if`, `while` and `until` OPEN a condition, and a call there is a call: `if ime_setting_ok; then` was invisible
# because only `then` was stripped, so the one place a precondition helper is most likely to sit was the one place
# this scan could not see.
LEAD = re.compile(r'^(?:do|then|else|elif|if|while|until|!|time|sudo)\s+')
BUILTIN = set('''if then else elif fi for while until do done case esac function select in time return local declare
    export readonly shift set unset eval exec exit source : true false read cd echo printf test break continue trap wait
    kill type command hash alias umask pwd jobs bg fg getopts let mapfile pushd popd'''.split())
EXTERNAL = set('''adb am pm uiautomator gradlew gradle java kotlinc python python3 pip node npm git curl wget unzip zip
    tar ssh scp sshd ssh-keygen busybox sh bash dash mkfifo sha1sum sha256sum md5sum realpath readlink pgrep pkill nohup
    setsid timeout xargs awk sed grep egrep fgrep find sort uniq cut tr head tail wc seq basename dirname cat cp mv rm
    mkdir rmdir ln chmod chown ls touch diff cmp tee date sleep env which file stat du df ps top killall ping nc
    ffmpeg magick convert'''.split())
CALL = re.compile(r'^\s*(res|resm|resn|resl|resp|[a-z][a-z0-9_]*_ok)\s+\S', re.M)
# The ledger writers, judged at every command position rather than only at the start of a line. Only res/resm/resn/
# resl/resp: judging the `*_ok` family that way named six selftest fixtures as broken scripts, which is a check
# redding files that are correct - the defect this check exists to prevent, one layer up.
EMITTER = re.compile(r'^(?:res|resm|resn|resl|resp)$')


def _inside_quotes(prefix):
    # A fixture written as a printf argument is not a call: `printf 'A=$(true); res MIDROW "d" 1 "e"\n'` puts res
    # after a semicolon inside a single-quoted string.
    for q in ("'", '"'):
        if prefix.count(q) % 2:
            return True
    return False


def emitter_calls(text):
    out = []
    heredoc = None
    for line in text.splitlines():
        if heredoc:
            if line.strip() == heredoc:
                heredoc = None
            continue
        h = HEREDOC.search(line)
        if h:
            heredoc = h.group(1)
        if line.lstrip().startswith('#'):
            continue
        pos = 0
        for seg in SEG.split(line):
            m = CMDPOS.match(seg)
            if m and EMITTER.match(m.group(1)) and not _inside_quotes(line[:pos + m.start(1)]):
                out.append(m.group(1))
            pos += len(seg) + 1
    return out
# `. file.sh` and `source file.sh`, with or without a VAR=1 prefix and with or without
# quotes, which is how r12_kotlin_rows.sh pulls helpers in: R12_HELPERS_ONLY=1 source "$(dirname "$0")/r12_rows.sh".
# A source line, whatever the target looks like: `. "$INC"` and `source $H` end in no *.sh, and a regex that
# demands one cannot see them.
SRCANY = re.compile(r'^\s*(?:[A-Za-z_][A-Za-z0-9_]*=[^\s;]*\s+)?(?:source|\.)\s+(.+)$', re.M)
ASSN = re.compile(r'^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=(\S+)', re.M)
# The first character is not a slash: the path in `$(dirname "$0")/pred.sh` starts after the
# closing paren, and a class that accepts a leading slash captures `/pred.sh` and joins it to nothing.
SH = re.compile(r'([A-Za-z0-9_.][A-Za-z0-9_./-]*\.sh)')


def refs_of(text):
    """Relative paths a script sources, resolving a target that is held in a variable.

    verdict_selftest.sh:38 sets INC=tools/qa/proof.inc.sh and :66 sources it with `. "$INC"`. A pattern that
    only accepts a literal *.sh on the source line reads that as an include nothing sources, which is a
    defect report about a file that is sourced on every run. The variable is resolved from an assignment in
    the same file, which is where a QA script puts it.
    """
    vars = dict(ASSN.findall(text))
    out = []
    for target in SRCANY.findall(text):
        # Strip the command and variable parts of the directory: `"$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"`
        # and `"$HERE/bracket_rows.sh"` both name a file after the prefix comes off. A path that is only a variable
        # is resolved from the assignments above, as before.
        plain = re.sub(r'\$\([^)]*\)', '', target)
        plain = re.sub(r'\$\{?[A-Za-z_][A-Za-z0-9_]*\}?', '', plain)
        m = SH.search(plain)
        if m:
            out.append(m.group(1))
            continue
        m = SH.search(target)
        if m:
            out.append(m.group(1))
            continue
        for v in re.findall(r'\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?', target):
            mv = SH.search(vars.get(v, ''))
            if mv:
                out.append(mv.group(1))
                break
    return out


def split_unquoted(ln, state=None):
    """(segments, quote still open at the end of the line), cutting only at unquoted ; | && || and at a comment.

    Three things the first version got wrong, each of which made a word that is not a command look like one:
    it split on every pipe, so `grep -q "isn't responding\\|has stopped"` produced a segment starting with `has`; it
    read `land=1` and `LN=$(grep ...)` as commands named land and LN; and it scanned the tail of a comment. The quote
    state has to cross lines too, because dump_selftest.sh and term_text_selftest.sh carry whole script bodies inside
    one quoted string.
    """
    out, cur, i = [], [], 0
    q = state
    while i < len(ln):
        c = ln[i]
        if c == '\\' and i + 1 < len(ln):
            cur.append(ln[i:i + 2]); i += 2; continue
        if q is None and c in ('"', "'"):
            q = c; cur.append(c); i += 1; continue
        if q is not None and c == q:
            q = None; cur.append(c); i += 1; continue
        if q is None and c == '#' and (i == 0 or ln[i - 1] in ' \t;|&'):
            break
        if q is None and c in ';|':
            out.append(''.join(cur)); cur = []
            i += 1
            while i < len(ln) and ln[i] in '|&':
                i += 1
            continue
        if q is None and c == '&' and ln[i:i + 2] == '&&':
            out.append(''.join(cur)); cur = []
            i += 2; continue
        cur.append(c); i += 1
    out.append(''.join(cur))
    return out, q


def after_open_quote(ln, q):
    """The part of the line after the quote that was open at its start, or None if it is still open at the end."""
    i = 0
    while i < len(ln):
        c = ln[i]
        if c == '\\':
            i += 2; continue
        if c == q:
            return ln[i + 1:]
        i += 1
    return None


DECLARE_F = re.compile(r'declare\s+-F\s+([A-Za-z_][A-Za-z0-9_]*)')


def optional_helpers(text):
    """Helpers this file asks bash whether it has before calling: `declare -F name`, with or without a `!`.

    A CALL BEHIND `declare -F` IS NOT "COMMAND NOT FOUND". The libs in this tree supply optional hooks - rows.inc.sh asks
    `if ! declare -F alive` before deciding what a dead app means, and row_cells.inc.sh asks the same about
    row_window_close - and a driver that does not define them is a driver that chose not to, not a broken one. The check
    read those calls as undefined and reported two of them as new hits on 2026-12-29, in files whose own comment says the
    guard is the point.
    """
    return set(DECLARE_F.findall(text))


def calls_of(text):
    """Command words this script invokes, with heredoc bodies, comments and quoted strings left out."""
    out = set()
    heredoc = None
    q = None
    for ln in text.splitlines():
        s = ln.strip()
        if heredoc is not None:
            if s == heredoc:
                heredoc = None
            continue
        m = HEREDOC.search(ln)
        if m:
            heredoc = m.group(1)
            continue
        if q is not None:
            # A line that starts inside a string continues an argument: dump_selftest.sh's embedded script and
            # verdict_selftest.sh's multi-line verdict both end with an argument after the closing quote, and neither
            # is a command position.
            tail = after_open_quote(ln, q)
            if tail is None:
                continue
            q = None
            continue
        if not s or s.startswith('#'):
            continue
        # A CASE LABEL IS A PATTERN LIST, AND SPLITTING THE LINE FIRST TURNS IT INTO A COMMAND WORD. The label is
        # everything up to the first `)`, with no whitespace in it: `grave)`, `grave|backtick)`, `*)`. Splitting on `|`
        # makes `grave|backtick) printf 68` into a segment `grave`, which CMDPOS reads as a call - invisible until the
        # label happens to share its name with a helper defined elsewhere in the tree, and then a brand-new script is
        # accused of calling a helper it never calls. diff_frames.sh defines grave(), and a keymap row's keycode map
        # has a `grave|backtick` label, which is exactly how this surfaced.
        head = s.split(')', 1)[0]
        if ')' in s and head and not re.search(r'\s', head) and '$(' not in head:
            continue
        segs, q = split_unquoted(ln)
        for seg in segs:
            prev = None
            while prev != seg:
                prev, seg = seg, LEAD.sub('', seg.lstrip())
            seg = seg.strip()
            # A SEGMENT THAT OPENS A BRACE GROUP AND THEN ASSIGNS IS AN ASSIGNMENT, NOT A COMMAND. The skip below
            # already ignored `VAR=value cmd`, but a brace in front of it put the segment out of its reach: the split on
            # `{` leaves ` { PANEL_WHY="the screen could not be read: $DUMP_REASON"`, the command rule consumed
            # `PANEL_WHY="the` as an assignment prefix - one non-space run, and the value has spaces - and then found the
            # word `screen` in command position. `screen` is a function defined elsewhere in this tree, so
            # lib/panel.inc.sh was accused of a call three lines above the real one. The brace is allowed here rather
            # than stripping quoted strings everywhere, because a quoted string in an argument is an argument.
            if re.match(r'^[{}]?\s*[A-Za-z_][A-Za-z0-9_]*=', seg):
                continue
            if re.match(r'^[A-Za-z_][A-Za-z0-9_]*\s*\(\)', seg):
                continue
            if re.match(r'^[A-Za-z_][A-Za-z0-9_]*\)', seg):
                continue

            m = CMDPOS.match(seg)
            if m:
                out.add(m.group(1))
    return out


def is_helper_name(w):
    """A word this check is willing to judge: not a builtin, not something on PATH, not a one-letter variable."""
    if len(w) < 2 or w in BUILTIN or w in EXTERNAL:
        return False
    return shutil.which(w) is None


def helper_universe(files):
    """Every function name any script in the tree defines: the names a row script can borrow by mistake."""
    uni = set()
    for f in files:
        # A HELPER THAT LIVES IN lib/ IS STILL A HELPER A ROW SCRIPT CAN CALL WITHOUT SOURCING IT. This used to skip every
        # *.inc.sh here, so the one place the shared helpers live was the one place the check could not see them: on
        # 3cbfe71 r12_kotlin_rows.sh called xml_count from lib/count.inc.sh with no include and this check reported clean,
        # while fold_mc_rows.sh's resn was caught only because resn is also defined in top-level scripts. With the skip
        # gone the same tree reports the xml_count call by name, and a tree that sources the include reports neither.
        uni |= set(DEF.findall(open(f, errors='ignore').read()))
    return uni


# THE INCLUDES THIS SCAN COULD NOT READ, per script. A source target that is not inside the tree the checker was
# pointed at leaves defs_of() with an empty definition set, and the old sentence then said the helpers were undefined -
# a claim about the code when the fact was about the invocation. dev E added a local resn() to term_run_local_rows.sh
# because this check said so, and fresh_def_lint then redded the shadowing definition it created.
MISSING_INCLUDES = []


def defs_of(path, seen=None):
    """Function names a script defines, plus those of every file it sources."""
    seen = seen if seen is not None else set()
    path = os.path.abspath(path)
    if path in seen or not os.path.isfile(path):
        return set()
    seen.add(path)
    text = open(path, errors='ignore').read()
    out = set(DEF.findall(text))
    for ref in refs_of(text):
        # The target is written relative to the script (`. "$(dirname "$0")/pred.sh"`) or to the repo root
        # (verdict_selftest.sh sets INC=tools/qa/proof.inc.sh and sources it from the root). Try both.
        cand = os.path.join(os.path.dirname(path), ref)
        target = cand if os.path.isfile(cand) else ref
        if not os.path.isfile(target):
            MISSING_INCLUDES.append((path, ref))
            continue
        out |= defs_of(target, seen)
    return out


INC = re.compile(r'\.inc\.sh$')


def files_of(scripts):
    """Every script under the directory, subdirectories included.

    Recursive on purpose: tools/qa/maestro/run_maestro.sh and tools/qa/lib/welcome.sh are row scripts too, and a
    glob that stops at the top level judges them not at all - a helper they never define is a row that is never
    written, with nothing in the tree to say so. The count is printed by main() so a narrowing glob shows up as a
    smaller number rather than as a quiet pass.
    """
    return sorted(glob.glob(os.path.join(scripts, '**', '*.sh'), recursive=True))


def scan(scripts):
    """[(script, kind, detail)] for every defect this check can see.

    kind is 'undefined' (detail is the sorted list of helpers called and never defined) or 'dead-include'
    (detail is empty: the file is a *.inc.sh fragment that no script sources, so nothing runs it).

    A *.inc.sh file is a fragment, not a runnable script: it is judged through the scripts that source it, and
    scanning it on its own would report every helper it legitimately borrows as missing. An include that no
    script sources is the opposite defect - code nothing runs - and it is a different sentence, not the same
    one with a placeholder in the name's place.
    """
    bad = []
    all_files = files_of(scripts)
    sourced = set()
    for f in all_files:
        for ref in refs_of(open(f, errors='ignore').read()):
            sourced.add(os.path.normpath(os.path.join(os.path.dirname(f), ref)))
            sourced.add(os.path.normpath(ref))
    universe = helper_universe(all_files)
    # AN INCLUDE'S OWN CALLS ARE JUDGED THROUGH THE DRIVERS THAT SOURCE IT. This used to `continue` past every *.inc.sh
    # after the dead-include check, so the one file shape that holds the shared code was the one shape whose calls were
    # never looked at: f19_pair.inc.sh called fixture_push() three times with no include for the library that defines it,
    # and this check reported clean because the file it was in ends in .inc.sh. The dead-include sentence stays - an
    # include nothing sources is still code nothing runs - and the calls are judged too, against the closure of every
    # driver that sources the include: a name missing from at least one of those closures is the "command not found" this
    # check exists for, and one entry per include keeps the list reviewable instead of one per driver.
    drivers_of = {}
    for d in all_files:
        if INC.search(d):
            continue
        for ref in refs_of(open(d, errors='ignore').read()):
            for cand in (os.path.normpath(os.path.join(os.path.dirname(d), ref)), os.path.normpath(ref)):
                drivers_of.setdefault(cand, set()).add(d)
    for f in all_files:
        if INC.search(f):
            if os.path.normpath(f) not in sourced:
                bad.append((f, 'dead-include', []))
            text = open(f, errors='ignore').read()
            borrowed_by = drivers_of.get(os.path.normpath(f), set())
            # ONE ENTRY PER INCLUDE, NAMING EVERY CALL SOME SOURCING DRIVER CANNOT RESOLVE. The strict reading is the
            # right one: a driver that sources this file and does not define the helper gets "command not found", and
            # whether sixty other drivers supply it is a fact about those drivers. What the tree's own libs declare in
            # their headers - screen.inc.sh names txt, ctrl and tapt - is a contract, and a contract one driver breaks is
            # still broken in that driver; the entries this rule produced are classified in the baseline rather than
            # argued away here.
            unreachable = set()
            optional = optional_helpers(text)
            for d in borrowed_by:
                have_d = defs_of(d)
                unreachable |= {c for c in calls_of(text) if c in universe and c not in have_d
                                and is_helper_name(c) and c not in optional}
            # ONE ENTRY PER NAME, NOT ONE PER FILE. A file that calls two helpers it cannot resolve used to produce a
            # single entry naming both, and the baseline matched that entry as a whole - so a false positive in the same
            # list kept a true positive from ever being counted, and fixing the false one turned the entry stale while
            # the real defect stayed. A hit is a name, so a hit is a line.
            for name in sorted(unreachable):
                bad.append((f, 'undefined', [name]))
            continue
        text = open(f, errors='ignore').read()
        del MISSING_INCLUDES[:]
        have = defs_of(f)
        optional = optional_helpers(text)
        missing = sorted({c for c in emitter_calls(text) if c not in have and c not in optional})
        if missing:
            # A MISSING INCLUDE OUTRANKS THE MISSING DEFINITION. When a file the script sources is not in the tree this
            # scan was pointed at, the definitions that file carries were never read, so "no definition" is a statement
            # about the invocation and not about the code. It says which include it could not read instead.
            if MISSING_INCLUDES:
                for ref in sorted({r for _p, r in MISSING_INCLUDES}):
                    bad.append((f, 'unresolved-include', [ref]))
            else:
                for name in missing:
                    bad.append((f, 'undefined', [name]))
        # A helper defined in a sibling script and called here without sourcing it is the same defect one step
        # quieter: bash says "command not found", and a `|| break` after it ends the block instead of failing it.
        borrowed = sorted({c for c in calls_of(text) if c in universe and c not in have and is_helper_name(c)})
        for name in borrowed:
            bad.append((f, 'borrowed', [name]))
        # A CALL TO A NAME NOTHING IN THE TREE DEFINES FELL THROUGH BOTH RULES ABOVE. Only emitter-shaped names were
        # judged undefined, and only names some other script defines were judged borrowed - so completion_ime_rows.sh
        # calling ime_setting_ok and ime_focus_present, defined in no file at all, was reported as 0 hits on a tree that
        # could not run its own failure path. The test is the same one is_helper_name already applies: a word that is
        # not a builtin, not an external and not on PATH, which nothing here defines and no file it sources defines.
        # AND IT MUST LOOK LIKE A HELPER, OR THE RULE IS NOISE. The first cut judged every word is_helper_name accepts
        # and found 25 hits on main, of which the great majority were prose: `app`, `was`, `No`, `content`, `PANE_CLASS`
        # - words a split line or a case label put in command position without being a call. The helpers this tree
        # writes are lower snake_case with at least one underscore (ime_setting_ok, xml_count, term_job_rows), so that
        # is the shape the rule judges; a name with no underscore in it is left to the emitter and borrowed rules.
        orphan = sorted({c for c in calls_of(text) if is_helper_name(c) and '_' in c
                         and re.match(r'^[a-z][a-z0-9]*(?:_[a-z0-9]+)+$', c)
                         and c not in have and c not in universe})
        for name in orphan:
            bad.append((f, 'orphan', [name]))
    return bad


DEFAULT_BASELINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'helper_defs_baseline.txt')


def load_baseline(path):
    """Entries already in the tree when a rule was added: {('path', 'kind', 'names'): note}.

    A baseline is not a list of known reds nobody has to look at. Each entry carries the classification a reader can
    check - `real:` for a call that is genuinely undefined at runtime and has to be fixed, `static-reader-limit:` for
    a script whose helpers arrive through a target this reader cannot follow, `known-debt-tracked:` for a call that is
    real and harmless today but that the tree means to remove, with the number and the tracking named in the note - and
    main() reds on an entry that no longer reproduces, so the file only ever shrinks.

    The default is the file beside this script, because a baseline nobody loads is a file that reads as a policy and
    acts as nothing: the only caller, apply_patch.sh, runs this with --scripts alone.
    """
    out = {}
    if not path or not os.path.isfile(path):
        return out
    for ln in open(path, errors='ignore'):
        ln = ln.strip()
        if not ln or ln.startswith('#'):
            continue
        body, _, note = ln.partition('#')
        parts = [p.strip() for p in body.split('|')]
        if len(parts) != 3:
            continue
        out[(os.path.normpath(parts[0]), parts[1], parts[2])] = note.strip()
    return out


DEFAULT_DECISIONS = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'helper_defs_decisions.txt')


def load_decisions(path):
    """{('path', 'kind', 'names'): reason} - calls the tree has DECIDED to leave unguarded, with the reason why.

    A DECISION IS NOT A BASELINE LINE, and the difference is what happens to the finding. A baseline entry says "this is
    a real hit we have not fixed"; a decision says "this hit is not a defect, and here is why" - the call is deliberate,
    and guarding it would be the bug. row_cells.inc.sh:75 is the case this mechanism was added for: `alive || rc=$?` is
    unguarded on purpose, because bash's 127 means "that name does not resolve" and every other non-zero means the app is
    not there, and guarding it with `declare -F` throws that distinction away - six rows once went FAIL "app not running"
    over a live editor because it had been thrown away.

    The two files have the same shape so a reader can diff them, and both red on an entry that no longer reproduces: a
    decision whose call has gone is a decision to review, not a line to keep.
    """
    return load_baseline(path)


def split_decided(bad, decisions):
    """(hits that still need a verdict, [(hit, reason)] the tree has decided, decision keys that no longer reproduce)."""
    keyed = {(os.path.normpath(f), k, ', '.join(d)): (f, k, d) for f, k, d in bad}
    kept, decided = [], []
    for f, k, d in bad:
        key = (os.path.normpath(f), k, ', '.join(d))
        if key in decisions:
            decided.append(((f, k, d), decisions[key]))
        else:
            kept.append((f, k, d))
    stale = [k for k in decisions if k not in keyed]
    return kept, decided, stale


def apply_baseline(bad, baseline):
    """(hits not in the baseline, baseline entries that no longer reproduce)."""
    keyed = {(os.path.normpath(f), k, ', '.join(d)): (f, k, d) for f, k, d in bad}
    new = [v for k, v in keyed.items() if k not in baseline]
    stale = [k for k in baseline if k not in keyed]
    return new, stale


def describe(path, kind, detail):
    """The sentence a reader gets. A dead include says so; it does not borrow the helper sentence."""
    if kind == 'dead-include':
        return ('%s is an include that no script sources, so nothing runs it; source it from the script that '
                'needs it, or delete it' % path)
    if kind == 'unresolved-include':
        return ('%s sources %s, which is not in the tree this check was pointed at, so the definitions that file carries '
                'were never read and this script cannot be judged from here; point --scripts at a tree that contains it'
                % (path, ', '.join(detail)))
    if kind == 'borrowed':
        return ('%s calls %s, which is defined in another QA script but not in this one or anything it sources; '
                'bash reports command not found and the block ends instead of failing' % (path, ', '.join(detail)))
    if kind == 'orphan':
        return ('%s calls %s, which nothing in this tree defines: not the file, not anything it sources, and not any '
                'other QA script. The call cannot run where it is written' % (path, ', '.join(detail)))
    return '%s calls %s with no definition in the file or in anything it sources' % (path, ', '.join(detail))


def self_test():
    cases = []
    d = tempfile.mkdtemp(prefix='helper-defs-')

    def fixture(name, files):
        p = os.path.join(d, name)
        os.makedirs(p, exist_ok=True)
        for fn, body in files.items():
            os.makedirs(os.path.dirname(os.path.join(p, fn)) or p, exist_ok=True)
            open(os.path.join(p, fn), 'w').write(body)
        return p

    def brief(files):
        return [(os.path.relpath(f, files), k) for f, k, _ in scan(files)]

    # 1. defined and called: clean
    f = fixture('clean', {'rows.sh': 'res() { :; }\nres A "d" 1 "e"\n'})
    cases.append(('defined helper passes', [], brief(f)))

    # 1b. AN ASSIGNMENT IS NOT A COMMAND LIST. lib/panel.inc.sh writes `PANEL_WHY="the screen could not be read: ..."`,
    # and the command rule - which consumes one non-space run - read that as an assignment of `"the` followed by a
    # command `screen`. `screen` is a function defined elsewhere in this tree, so the file was accused of calling a
    # helper it never calls, three lines above the real finding in the same file.
    f = fixture('assign', {'rows.sh': 'screen() { :; }\n',
                           'panel.sh': 'dump_to() { :; }\ndump_to x || { WHY="the screen could not be read: $X"; return 2; }\n'})
    cases.append(('an assignment inside a brace group is not a command', [], brief(f)))

    # 1c. A CALL BEHIND `declare -F` IS NOT A MISSING DEFINITION. The include below asks bash whether it has `alive` before
    # using it - the shape rows.inc.sh:88 and row_cells.inc.sh:89 use - and a driver that does not define it is a driver
    # that chose not to. The same include calling a name it never asks about is still a hit.
    f = fixture('declare_f', {
        'lib/a.inc.sh': ('if ! declare -F alive >/dev/null; then :; fi\nalive || rc=$?\n'
                         'if declare -F crashed >/dev/null; then crashed 1; fi\n'),
        'rows.sh': '. lib/a.inc.sh\n'})
    cases.append(('a helper asked about with declare -F is not an undefined call', [], brief(f)))
    # AND THE OTHER DIRECTION: a real call beside an assignment is still a call, or "skip assignments" could be
    # implemented by skipping every segment that contains an `=`, and the case above would still pass.
    f = fixture('assign-call', {'rows.sh': 'other_rows() { :; }\n',
                                'panel.sh': 'X=1; other_rows\n'})
    cases.append(('a real call beside an assignment is still a call',
                  [('panel.sh', 'borrowed')], brief(f)))

    # 1c. TWO HITS IN ONE FILE ARE TWO HITS. lib/panel.inc.sh was reported as "calls screen" and was in fact also calling
    # dump_to without sourcing the reader - one entry naming both, matched by the baseline as a whole, so the second hit
    # could not be counted while the first was there. A hit is a name, so a hit is an entry.
    # THE NAMES ARE DELIBERATELY IMPOSSIBLE ON A PATH. This case first used `screen`, which is a real program: the check
    # asks shutil.which() whether a word is a helper, so on a host with GNU screen installed the second hit vanished and
    # the case passed here and failed on the landing box. A fixture that depends on what the machine has installed is a
    # fixture that measures the machine.
    f = fixture('two-hits', {'rows.sh': 'zz_probe_one\nzz_probe_two\n',
                             'other_rows.sh': 'zz_probe_one() { :; }\nzz_probe_two() { :; }\n'})
    # AND THE CASE PINS PATH. is_helper_name() asks the host whether a word is a program, so a fixture that must not
    # depend on the host has to take the host out of the question: this case first used `screen`, which is a real
    # program, and on a box with GNU screen installed the second hit disappeared - 24 passed 1 failed on the landing
    # tree, 25 passed here. Pointing PATH at the fixture directory makes the answer the same everywhere.
    saved_path = os.environ.get('PATH', '')
    os.environ['PATH'] = f
    try:
        hits = sorted((k, tuple(d)) for _p, k, d in scan(f))
    finally:
        os.environ['PATH'] = saved_path
    cases.append(('two unresolvable calls in one file are two entries',
                  [('borrowed', ('zz_probe_one',)), ('borrowed', ('zz_probe_two',))], hits))

    # 2. called, never defined: the ux2_rows.sh shape, a row that would never be written
    f = fixture('missing', {'rows.sh': 'resm() { :; }\nresm A "d" 1 "e"\nresn B "d" 1 "e"\n'})
    cases.append(('undefined helper is named', [('rows.sh', 'undefined')], brief(f)))

    # 3a. THE HOLE THIS CHECK LEFT: a call into a sourced lib/ that the lib does not define. completion_ime_rows.sh
    # called ime_setting_ok and ime_focus_present, lib/ime.inc.sh defined neither, and the scan reported 0 hits because
    # the name was neither emitter-shaped nor defined elsewhere. Both shapes that hid it are here - the plain call and
    # the call in an `if` condition, which LEAD could not strip.
    f = fixture('lib-does-not-define', {
        'rows.sh': '. "$(dirname "$0")/lib/ime.inc.sh"\nime_setting_ok\nif ime_focus_present "$OUT/x.xml"; then :; fi\n',
        'lib/ime.inc.sh': 'ime_other_thing() { :; }\n'})
    # TWO CALLS, TWO ENTRIES: the plain call and the one in an if condition are separate hits now that a hit is a name.
    cases.append(('a call the sourced lib does not define is named, plain and in an if condition, one entry each',
                  [('rows.sh', 'orphan'), ('rows.sh', 'orphan')], brief(f)))

    # 3b. THE CONTROL: the same two calls, and the library defines them. Nothing may be reported, or the rule above is
    # a check that reds on correct code.
    f = fixture('lib-defines', {
        'rows.sh': '. "$(dirname "$0")/lib/ime.inc.sh"\nime_setting_ok\nif ime_focus_present "$OUT/x.xml"; then :; fi\n',
        'lib/ime.inc.sh': 'ime_setting_ok() { :; }\nime_focus_present() { :; }\n'})
    cases.append(('the same calls pass when the lib defines them', [], brief(f)))

    # 3. defined in a plain-sourced file: clean
    f = fixture('sourced', {'rows.sh': '. "$(dirname "$0")/pred.sh"\nresn B "d" 1 "e"\n',
                            'pred.sh': 'resn() { :; }\n'})
    cases.append(('helper from a sourced file passes', [], brief(f)))

    # 4a. THE TWO SENTENCES, because one without the other is the ambiguity moved rather than fixed. A source target that
    #     is not in the tree this scan was pointed at leaves the definitions unread, and that is a fact about the
    #     invocation: it says which include it could not read. A source target that IS there and genuinely lacks the
    #     helper is the real defect, and it keeps the old sentence.
    f = fixture('include-outside', {'rows.sh': '. "$(dirname "$0")/lib/rows.inc.sh"\nresn B "d" 1 "e"\n'})
    cases.append(('an include outside the scanned tree is named as a scope finding, not as an undefined helper',
                  [('rows.sh', 'unresolved-include')], brief(f)))
    f = fixture('include-inside', {'rows.sh': '. "$(dirname "$0")/lib/rows.inc.sh"\nresn B "d" 1 "e"\n',
                                   'lib/rows.inc.sh': 'res() { :; }\n'})
    cases.append(('an include inside the tree that lacks the helper is still an undefined helper',
                  [('rows.sh', 'undefined')], brief(f)))

    # 4. the env-prefixed source form r12_kotlin_rows.sh uses: clean
    f = fixture('sourced-env', {'rows.sh': 'X=1 source "$(dirname "$0")/helpers.sh" "$A" "$B"\nres A "d" 1 "e"\n',
                                'helpers.sh': 'res() { :; }\n'})
    cases.append(('helper from an env-prefixed source passes', [], brief(f)))

    # 4b. a ledger writer called from a one-line function body is in command position. Commit 0481dfe's fold
    #     fallback was `res() { resn "$1" "$2" "why"; }` with resn defined nowhere, and the scan stopped at the brace.
    f = fixture('one-line-body', {'rows.sh': 'res() { resn "$1" "$2" "why"; }\nres A "d" 1 "e"\n'})
    cases.append(('a ledger writer called inside a one-line body is named when undefined',
                  [('rows.sh', 'undefined')], brief(f)))

    # 5. a commented-out call is not a call
    f = fixture('commented', {'rows.sh': 'res() { :; }\n# resn B "d" 1 "e"\nres A "d" 1 "e"\n'})
    cases.append(('a commented call does not count', [], brief(f)))

    # 6. a source target held in a variable: the definition behind it still counts. Without resolution the
    #    helper reads as undefined and a script that is correct is reported red.
    f = fixture('var-sourced', {'rows.sh': 'H=pred.sh\n. "$H"\nresn B "d" 1 "e"\n',
                                'pred.sh': 'resn() { :; }\n'})
    cases.append(('a source target held in a variable is followed', [], brief(f)))

    # 7. an include sourced through a variable is sourced: the verdict_selftest.sh:38/:66 shape.
    f = fixture('var-include', {'verdict_selftest.sh': 'INC=proof.inc.sh\n. "$INC"\nproof_ok marker M\n',
                                'proof.inc.sh': 'proof_ok() { :; }\n'})
    cases.append(('an include sourced through a variable is not a dead include', [], brief(f)))

    # 8. an include no script sources says so, in its own sentence. Before this case existed the reader got
    #    "proof.inc.sh calls <include sourced by no script> with no definition in the file", which is a
    #    placeholder where a name belongs, and dev B read it as noise.
    f = fixture('dead-include', {'orphan.inc.sh': 'proof_ok() { :; }\n'})
    got = scan(f)
    msg = describe(got[0][0], got[0][1], got[0][2]) if got else ''
    cases.append(('a dead include is reported as a dead include',
                  ([('orphan.inc.sh', 'dead-include')], True, False),
                  ([(os.path.basename(x), k) for x, k, _ in got],
                   'no script sources' in msg,
                   'calls ' in msg)))

    # 9. a row script one directory down is scanned. maestro/run_maestro.sh and lib/welcome.sh live there, and a
    #    top-level glob does not judge them at all: a helper it never defines would be a row that is never
    #    written, with nothing in the tree to say so.
    f = fixture('subdir', {'maestro/rows.sh': 'resn B "d" 1 "e"\n'})
    cases.append(('an undefined helper in a subdirectory script is named',
                  [('maestro/rows.sh', 'undefined')], brief(f)))

    # 10. a helper defined in a sibling script and called without sourcing it: the pty_rows.sh shape. tapt() lived in
    #     accept_rows.sh and arabic_ime_rows.sh, pty_rows.sh called it, bash said command not found and `|| break`
    #     ended the dismissal loop on its first iteration. No row was written, so nothing on the device could show it.
    f = fixture('borrowed', {'a.sh': 'tapt() { :; }\n', 'b.sh': "for i in 1 2 3; do tapt anr1 'Wait' || break; done\n"})
    cases.append(('a helper borrowed from a sibling script is named',
                  [('b.sh', 'borrowed')], brief(f)))

    # 11. a case label that shares its name with a helper elsewhere is not a call to it. This is the shape that
    #     accused a brand-new keymap row of calling diff_frames.sh's grave(): the label `grave|backtick)` was read as a
    #     command word because the single-word label rule could not see a pipe.
    f = fixture('case-label', {'a.sh': 'grave() { :; }\n',
                               'b.sh': 'keycode_of() {\n  case "$1" in\n    grave|backtick) printf 68 ;;\n'
                                       '    *) return 1 ;;\n  esac\n}\nkeycode_of grave\n'})
    cases.append(('a case label is not a call to a helper of the same name', [], brief(f)))

    # 11c. A DECISION IS NOT A BASELINE LINE: the hit it covers is reported with its reason and is not a failure, and a
    # decision whose call has gone is due for review rather than kept. The two lists have the same shape so they diff.
    hits = [('lib/a.inc.sh', 'undefined', ['alive'])]
    kept, decided, stale = split_decided(hits, {(os.path.normpath('lib/a.inc.sh'), 'undefined', 'alive'): 'the 127 distinction'})
    cases.append(('a decided hit is reported with its reason and is not a failure',
                  (0, 1, 'the 127 distinction', []), (len(kept), len(decided), decided[0][1], stale)))
    kept, decided, stale = split_decided([], {(os.path.normpath('lib/a.inc.sh'), 'undefined', 'alive'): 'x'})
    cases.append(('a decision whose call has gone is due for review', (1, 0), (len(stale), len(decided))))

    # 12. the baseline: a hit it covers is not new, and an entry it carries that no longer reproduces is red. The
    #     point of the pair is that the file can only shrink - a fixed entry has to be deleted, not left behind.
    f = fixture('baseline', {'a.sh': 'tapt() { :; }\n', 'b.sh': "tapt anr1 'Wait' || break\n"})
    hits = scan(f)
    cov = {(os.path.normpath(os.path.join(f, 'b.sh')), 'borrowed', 'tapt'): 'real: fix'}
    new, stale = apply_baseline(hits, cov)
    cases.append(('a baselined hit is not new and nothing is stale', ([], []), (new, stale)))
    new, stale = apply_baseline(hits, {(os.path.normpath(os.path.join(f, 'c.sh')), 'borrowed', 'gone'): 'real: fix'})
    # AN INCLUDE IS JUDGED THROUGH ITS DRIVERS. A fragment that calls a helper no sourcing driver can resolve is the
    # defect the hole hid; a fragment whose drivers do define it is the tree's own contract pattern and must stay quiet.
    inc_f = fixture('incl', {'lib/x.inc.sh': 'use() {\n  nowhere_helper\n}\n',
                             'a.sh': '. "$(dirname "$0")/lib/x.inc.sh"\n',
                             'b.sh': '. "$(dirname "$0")/lib/x.inc.sh"\nnowhere_helper() { :; }\n'})
    got_inc = scan(inc_f)
    named = [g for g in got_inc if g[0].endswith('x.inc.sh') and g[1] == 'undefined']
    cases.append(('an include whose call no sourcing driver resolves is named', True, named != []))
    inc_ok = fixture('incl_ok', {'lib/y.inc.sh': 'use() {\n  supplied_helper\n}\n',
                                 'c.sh': '. "$(dirname "$0")/lib/y.inc.sh"\nsupplied_helper() { :; }\n'})
    # THE QUIET FIXTURE IS ASSERTED AS ITS RESULT, NOT AS A FILTER OVER ONE. This read
    # `not [g for g in scan(inc_ok) if g[0].endswith('y.inc.sh') and g[1] == 'undefined']`, and scan(inc_ok) is empty -
    # correctly, because the driver defines the helper - so the filter's comparison was never evaluated and inverting it
    # changed nothing. The fixture is right and the subject is right; what was wrong was the form, and it is the same
    # defect as `any(... for p in problems)` one level up. Every other case in this self-test already compares the
    # exact (relpath, kind) list, and this one does now too.
    cases.append(('and one every sourcing driver supplies is quiet', [], brief(inc_ok)))
    cases.append(('a hit the baseline does not cover is new, and its own entry is stale',
                  (1, 1), (len(new), len(stale))))

    # 13. THE BASELINE IS LOADED WITHOUT BEING ASKED FOR. The file existed for a day while the only caller ran this with
    #     --scripts alone, so every entry in it was read by nobody and the gate reported all of them as new. A baseline
    #     nobody loads is not a policy, it is a file. This case reads the default the way main() does and requires it to
    #     resolve to the file beside this script and to carry entries.
    default_baseline = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'helper_defs_baseline.txt')
    loaded = load_baseline(default_baseline)
    cases.append(('the default baseline is the file beside the script, and it loads', True,
                  os.path.isfile(default_baseline) and len(loaded) > 0))
    cases.append(('and the default argument is that path, not None',
                  default_baseline, DEFAULT_BASELINE))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('helper_defs_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--scripts', default='tools/qa')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--decisions', default=DEFAULT_DECISIONS,
                    help='calls the tree has decided to leave unguarded, each with its reason')
    ap.add_argument('--baseline', default=DEFAULT_BASELINE,
                    help='file of hits that predate the rule: anything not in it is a defect, and an entry that no '
                         'longer reproduces is one too, so the file only ever shrinks')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    enter_tree()
    bad = scan(a.scripts)
    population = len(files_of(a.scripts))
    if not population:
        print('could not look: no scripts under %s - an empty population is not a clean one, and a check that found '
              'nothing to read has not read anything' % a.scripts, file=sys.stderr)
        return 2
    baseline = load_baseline(a.baseline)
    decisions = load_decisions(a.decisions)
    bad, decided, stale_decisions = split_decided(bad, decisions)
    new, stale = apply_baseline(bad, baseline) if baseline else (bad, [])
    for f, kind, detail in new:
        print(describe(f, kind, detail))
    for path, kind, names in stale:
        print('%s|%s|%s is in the baseline and no longer reproduces; delete the line' % (path, kind, names))
    for (path, kind, names), reason in decided:
        print('DECIDED %s|%s|%s - %s' % (path, kind, ', '.join(names), reason or 'no reason recorded'))
    for path, kind, names in stale_decisions:
        print('%s|%s|%s is in the decisions file and no longer reproduces; the call it names has gone, so the decision '
              'is due for review' % (path, kind, names))
    print('scanned %d scripts under %s; %d hit(s), %d in the baseline, %d decided, %d new, %d stale, %d decision(s) to review'
          % (population, a.scripts, len(bad) + len(decided), len(bad) - len(new), len(decided), len(new), len(stale),
             len(stale_decisions)))
    return 1 if (new or stale or stale_decisions) else 0


if __name__ == '__main__':
    sys.exit(main())
