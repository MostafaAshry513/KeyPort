#!/usr/bin/env python3
"""Decide whether a control leg produced what its matrix entry said it would.

The matrix states an expectation, and this reads the leg's own results.md against it. It exists as a script rather
than as inline shell for the same reason the matrix does: an assertion nobody tests is the class of thing this whole
night has been about, and this file is the one that decides whether every leg is right.

expect is one of three forms:

  green:N     at least N rows must PASS and no row may FAIL.
  red:N       at least one row must FAIL and at least N must still PASS. The pair is what separates a mutation that
              reached its row from one that broke the build. N may be 0, which says every measured row must red and
              none may still pass - the shape of a leg whose only other row is MANUAL.
  precondition:ENV-NAME
              the leg exists to prove the harness check fired: ENV-NAME must be present and classed
              PRECONDITION, and the leg must carry no app rows at all. This is the form that makes a
              simulation that did not reach the harness fail, instead of passing as a healthy leg.
  refused:ENV-NAME:<sentence>
              the leg exists to be refused, and it must be refused with that sentence. The precondition expectation
              is evaluated first; this form is green only when that check fails for the reason the entry names, so
              a leg that can never be green inside a suite that has to signal is a leg that states its designed
              refusal instead of being a permanent red. Any other failure reds it: a leg whose subject is a refusal
              must not be satisfied by an unrelated one, and "the gate stopped refusing" is the defect it exists to
              catch.
  measured:<script under tools/qa>
              the leg is a GATE run, and its ledger has to show it measured something. Every row the script declares
              must be in the ledger as PASS or FAIL - a NO-SIGNAL row reds this form and is named by id, because a
              NO-SIGNAL row is a row that measured nothing and the union step in the merge job only looks for a
              missing id or a "| FAIL |". Run 47929790962 would have gone GREEN with eighteen rows saying the
              fixture never opened: that is the hole this form closes.
              A row that can legitimately be unmeasurable is named by the script itself, the same way the conditional
              rows are, with `# no-signal allowed: <ID> - <reason>`; the allowance is printed with its count every
              run, so it can only be an explicit exception and never a place the gate hides.
              MANUAL rows are counted and printed by id. They are a row that says it needs a human, not a row that
              measured nothing, and they are not this form's subject.
  nosignal:<script under tools/qa>
              the leg exists to watch a NO-SIGNAL writer: every row the script declares must be in the ledger as
              NO-SIGNAL, with zero PASS and zero FAIL. The population is the script's own declarations, read through
              row_population_check's reader, not a count written into this entry - a count could not tell a run that
              emitted 18 of 20 from one that emitted all of them, and the rows are the thing being asserted.
              Strict on purpose: a MANUAL row added to that script later reds this form, and whoever adds it has to
              decide whether the control still means what it says. A red control is cheap; a MANUAL row that quietly
              stood in for a NO-SIGNAL is the shape this whole form exists to catch.
  rows:A=PASS,B=FAIL[,*=STATUS]
              named rows, each with the status it must have. Two rules come with this form that a count cannot have:
              a named row that never appears in results.md is a defect (a row that stopped existing), and any row
              not named may not FAIL unless the wildcard says otherwise.

Usage: control_assert.py --results control-out/results.md --expect green:2 [--patches ...] [--self-test]
"""
import argparse
import datetime
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ledger_collect import parse_rows  # noqa: E402  (same directory, run as a script)

STATUSES = ('PASS', 'FAIL', 'MANUAL', 'NO-SIGNAL', 'INVALID')


def rows_from(path):
    """[(id, status, cls, evidence)] for a results file, through the repo's one row reader.

    This file used to parse results.md itself, into a dict keyed by row id. Two rows that share an id
    collapsed into one, so a FAIL written before a PASS disappeared from the count, and a cell holding a
    literal pipe shifted the status column, so a row whose feature text quoted 'CP1252|CRLF' was read as
    prose and counted as neither PASS nor FAIL. Both were live on main on 2026-12-07: run 47738809788's
    restore_enc leg wrote six PASS rows and this file counted four, and f19_pair_rows.sh writes both of
    its directions under one id, so a healthy run counted one of two and a mutation leg that really did
    red reported "no row went red".

    ledger_collect.parse_rows already read both shapes correctly - it takes the first cell whose whole
    value is a verdict, and it returns a list - so this reads through it. One reader in the repo; a copy
    of it here would be a second reader with a delay.
    """
    text = open(path, errors='replace').read()
    return [(r, s, c, e) for r, s, c, e in parse_rows(text)]


def parse_rows_expect(spec):
    """[(id or '*', STATUS)] from the part after 'rows:'."""
    named = []
    for part in spec.split(','):
        part = part.strip()
        if not part:
            continue
        if '=' not in part:
            raise ValueError('%r is not ID=STATUS' % part)
        rid, _, status = part.partition('=')
        status = status.strip().upper()
        if status not in STATUSES:
            raise ValueError('%r is not one of %s' % (status, ', '.join(STATUSES)))
        named.append((rid.strip(), status))
    if not named:
        raise ValueError('names no row')
    return named


def declared_population(script):
    """(the row ids a script under tools/qa declares, the call sites whose id is not a literal).

    One reader in the repo: this file reads the ledger through ledger_collect.parse_rows, and it reads the
    declarations through row_population_check. A private copy of either would be a second reader with a delay, and
    the two would disagree about a row the day one of them was fixed.

    The second element is why this returns a pair and not a list: a script that builds an id in a loop declares
    only part of its rows literally, so a caller comparing a count against the population has to know those sites
    exist rather than read the literals as the whole population.
    """
    import row_population_check as rpc
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), os.path.basename(script))
    lines = rpc.strip_comments(open(path, errors='replace').read())
    return rpc.declared_ids(lines, rpc.emitter_names(lines, path))


def declared_rows(script):
    """The row ids a script under tools/qa declares, with the ids it builds in a loop left out."""
    declared, _dynamic = declared_population(script)
    return declared


# THE SIX CAUSES A REFUSAL CAN CARRY, and the only words a declaration may name as its reason for one. A NO-SIGNAL
# row says the evidence is missing; the token says WHAT was missing, and the difference matters: run 49407280567 wrote a
# false NO-SIGNAL (the guard misread a live pane) and a real one (no terminal in the dump) in the same sentence, so no
# allowance could tell a false refusal from a gap. The set is closed because an open vocabulary is a sentence again.
# input-mismatch is the one member with no producer in the shell yet: the spec assigns it to vline_retry, which sets no
# token today. It stays in the set because the spec's closed set is the contract the shell side is written against, and
# the note goes when the shell-side commit lands its producer - a token removed from the set would have to be re-added
# with that commit anyway, and a token kept without its producer cannot pass silently: a declaration naming it matches
# no cell, so every run reports it as an allowance with no cause to compare.
# control-token-missing is the seventh and it is not the guard's: gap_rows' revoke row types a line that writes a control
# token, and when the file it wrote is empty and the token arrived zero times the row measured nothing. That is a different
# cause from any of the six, and until it had a name the cell began with "fs-cat2", which no reader could place.
NO_SIGNAL_TOKENS = ('dump-never-written', 'no-terminal-node', 'no-shell-header-local', 'no-prompt',
                    'pane-unreadable', 'input-mismatch', 'control-token-missing',
                    # THE CAUSE CAN BE THE PRODUCT NOT HAVING THE THING THE ROW DRIVES. RD-SWITCH types a palette command that
                    # the app has never had, so the leg cannot reach the tree at all; calling that a red would be a verdict on
                    # the product's keyboard handling, which the leg never exercised. A capability the app does not have is a
                    # cause, and a row that reports it with this token measures nothing - which is the truth about the row.
                    'command-absent',
                    # AN AREA OF A SELF-TEST THAT NEVER REPORTED. The app's link self-test runs its areas in sequence and
                    # stops on the first abort, so the areas behind it log neither their ok line nor their own FAILED
                    # line: the row measured nothing, and calling that a FAIL is a verdict on work the app never did.
                    # Run 49984135673 wrote LINK5 and LINK7 FAIL that way, after the mirror area stalled and the
                    # harness's fixed wait cut the capture before the app reached them.
                    'subcheck-never-reached',
                    # A ROW THAT DERIVES ITS TAP POINT FROM THE SCREEN CANNOT TAP A SCREEN THAT DOES NOT CARRY THE
                    # POINT. qa_touch's TT4 reads the status bar's "Ln n, Col n" span and the tab strip's file node out
                    # of one dump and taps the middle of what they describe; a dump taken while the terminal is closing
                    # can carry neither, and after three bounded reads the row makes no tap and says so. That is not
                    # pane-unreadable - the pane is not what went missing - and it is not dump-never-written, because
                    # the dump was written and read. The cause class is the anchor the point is derived from, the name
                    # says that, and the producer is TT4's own resn in qa_touch.sh.
                    'no-anchor-node')
# NAMED GROUPS, SO A NEW CLAUSE CANNOT MOVE A READER'S ARGUMENT. The token is a clause between the id and the dash, and
# adding it positionally would have made group(2) the token for every reader that read group(2) as the reason - each one
# still running, none of them wrong on a declaration that carries no token, all of them wrong the day one does. Named
# groups make the clause additive: a reader asks for 'reason' and gets the reason whatever sits in front of it.
ALLOWED_RE = re.compile(r'^\s*#\s*no-signal allowed:\s*(?P<id>[A-Za-z0-9_.-]+)'
                        r'\s*(?:token=(?P<token>[A-Za-z0-9_-]+))?\s*(?:-\s*(?P<reason>.*))?$')
# `... until YYYY-MM-DD` on the same declaration. WHY IT EXISTS: an allowance with no end is a permanent exemption from
# measuring a row, and the only thing that ever revoked one was somebody remembering to. The date lives in the
# declaration itself, so this needs no state from a previous run and no API - it reads the script, compares the date to
# today and reds the leg once the date has passed. A row that has to keep its allowance re-earns it with a new date and
# a run that proves the row still cannot be driven.
# THE PHRASE THE GRAMMAR USES, NOT THE WORD "until" ANYWHERE IN THE PARAGRAPH. A declaration explains itself, and the
# explanation can contain the word: pal_rail_rows.sh:163 says the allowance "had no end at all until 2026-12-15" and then
# ends the paragraph with "Allowance until 2026-12-18". Searching for `until <date>` alone found both, so the id came
# out as a two-date CONFLICT and was refused - a dated declaration rejected because it described its own history. This
# pattern only matches the phrase a declaration uses to state its end, so prose about a past date cannot refuse it.
ALLOWANCE_UNTIL_RE = re.compile(r'allowance\s+until\s+(\d{4}-\d{2}-\d{2})', re.I)


def allowance_until(reason):
    """The YYYY-MM-DD an allowance stops being one, or None when the declaration carries no `until`.

    THE LAST `until` IN THE BLOCK WINS, not only one at the very end of it. caret_rows.sh's F08-RUN ends its date on the
    fourth comment line and then goes on explaining itself for another eight; an end-anchored search found nothing and
    reported a dated allowance as a permanent one. Reading the last date in the declaration is the same answer for a
    one-line declaration and the right one for a paragraph.
    """
    found = allowance_dates(reason)
    return found[0] if found else None


def allowance_dates(reason):
    """Every date a declaration states as its end, in order.

    THE PHRASE WINS, AND A BARE TRAILING DATE IS THE OLDER FORM. "Allowance until YYYY-MM-DD" is what a declaration uses
    to state its end, and prose around it can contain the word "until" with a past date - pal_rail_rows.sh:163 says the
    allowance "had no end at all until 2026-12-15" before ending the paragraph with "Allowance until 2026-12-18". When
    the phrase is present, only phrase dates count, so an explanation can never refuse a dated declaration. A
    declaration that carries no phrase but ends with a bare "until YYYY-MM-DD" is still read, which is the form the
    older declarations and the self-test fixtures use.
    """
    text = reason or ''
    found = ALLOWANCE_UNTIL_RE.findall(text)
    if found:
        return found
    m = re.search(r'(?:^|\s)until\s+(\d{4}-\d{2}-\d{2})\s*$', text)
    return [m.group(1)] if m else []


def allowance_conflict(reason):
    """The distinct dates a declaration names, sorted, when it names more than one - else None.

    A BLOCK THAT NAMES TWO DATES DOES NOT SAY WHEN THE ALLOWANCE ENDS. "until 2026-12-18, previously until 2026-12-15"
    is a real shape a person writes, and a reader that takes the last one silently loosens the tolerance while one that
    takes the first guesses. Neither is allowed here: the declaration has to say one thing, and a block that says two
    is returned so the caller can red and name both.
    """
    dates = sorted(set(allowance_dates(reason)))
    return dates if len(dates) > 1 else None


def allowance_block(lines, i):
    """The declaration at lines[i] plus its continuation comment lines, as one reason string.

    A DECLARATION IS A PARAGRAPH, NOT A LINE. The reasons these carry are long - PALRAIL-ESC's runs to nine comment
    lines - and caret_rows.sh's F08-RUN ends its block with "Allowance until 2026-12-18" on the fourth. Reading only the
    first line made that dated allowance read as undated: the parser could not see a date that was in the file, which is
    the same defect as a guard that cannot tell a missing dump from an empty one, one layer over. The block stops at the
    first line that is not a comment.
    """
    m = ALLOWED_RE.match(lines[i])
    if not m:
        return None
    parts = [(m.group('reason') or '').strip()]
    j = i + 1
    while j < len(lines) and lines[j].lstrip().startswith('#'):
        # A BLOCK ENDS AT THE NEXT DECLARATION. Two declarations in one comment paragraph with no code between them would
        # otherwise make the first swallow the second, and first-date-wins would give the first the second's date - a
        # reader that guesses, which is the thing this whole family of fixes removes. No live case today: pal_rail's two
        # are separated by code, and this stops the next one from being a case at all.
        if ALLOWED_RE.match(lines[j]):
            break
        parts.append(lines[j].lstrip().lstrip('#').strip())
        j += 1
    return ' '.join(p for p in parts if p)


def undated_allowances(script):
    """[(id, reason)] declarations whose block carries no `until`, i.e. a permanent exemption.

    THE DATE IS NOT OPTIONAL. An allowance with no end is a permanent pass on a row nobody has to measure again, and the
    only thing that ever revoked one was somebody remembering to. Three of them existed in this tree on 2026-12-15
    (PALRAIL-ESC, PALRAIL-IME411, F08-RUN) and a checker could not see any of them, because the entry that would have
    compared them recorded no gap. This is the source-side refusal: a declaration that carries no date is named here
    rather than being allowed to exist.
    """
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), os.path.basename(script))
    out = []
    lines = open(path, errors='replace').read().splitlines()
    for i in range(len(lines)):
        m = ALLOWED_RE.match(lines[i])
        if not m:
            continue
        block = allowance_block(lines, i) or ''
        if allowance_until(block) is None:
            out.append((m.group('id'), block))
    return out


def no_signal_allowances(script):
    """[(id, reason)] the script names as legitimately unmeasurable, from its own comments.

    Read from the raw text, not through strip_comments: the marker is a comment, and it is the script's declaration
    about itself rather than something an emitter can write. A marker with no reason is not an allowance - an
    exception nobody had to explain is how a gate stops meaning anything - and it is reported as a defect by the
    caller.
    """
    # A BARE NAME RESOLVES INSIDE tools/qa, WHICH IS WHAT A LEG PASSES; an absolute path is taken as given, which is how
    # a self-test can hand this reader a fixture without writing a file into the tree.
    path = script if os.path.isabs(script) else os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                             os.path.basename(script))
    out, bad = [], []
    lines = open(path, errors='replace').read().splitlines()
    for i in range(len(lines)):
        m = ALLOWED_RE.match(lines[i])
        if not m:
            continue
        block = (allowance_block(lines, i) or '').strip()
        # THE DATE IS PART OF THE DECLARATION, NOT AN OPTION ON IT. An allowance with no `until` is a permanent pass on a
        # row nobody has to measure again, and on 2026-12-15 three of them were in this tree with nothing able to see
        # them. A parser that will not accept one is better than a checker that reds on one, because then no future
        # member can create the shape at all: this returns it through the same channel a declaration with no reason
        # already uses, so the leg reds and names the id.
        conflict = allowance_conflict(block)
        token = m.group('token')
        # A TOKEN OUTSIDE THE SIX IS REFUSED WHERE IT IS WRITTEN, not where it is compared. A declaration that names a
        # cause nobody can read is a sentence pretending to be a token: it would sit in the tree, look specific, and
        # never match a cell, so the allowance would red on every run for a reason the reader cannot fix by measuring.
        if token and token not in NO_SIGNAL_TOKENS:
            bad.append((m.group('id'), 'it declares the cause token %r, which is not one of the cause tokens a refusal can '
                                       'carry (%s)' % (token, ', '.join(NO_SIGNAL_TOKENS))))
        elif block and allowance_until(block) is not None and conflict is None:
            out.append((m.group('id'), block))
        elif not block:
            bad.append((m.group('id'), 'it carries no reason: an exception has to say why'))
        elif conflict is not None:
            bad.append((m.group('id'), 'it names two different dates, %s, so it does not say when the allowance ends'
                                    % ' and '.join(conflict)))
        else:
            bad.append((m.group('id'), 'it carries no `until` date, so it is a permanent exemption'))
    return out, bad


def measured_verdict(expect, declared, rows, allowed, unexplained):
    """(ok, lines) for a gate leg: every declared row has to be PASS or FAIL, and none may be NO-SIGNAL."""
    lines = []
    if not declared:
        return False, ['::error::%s names a script that declares no rows, so this run cannot be shown to have '
                       'measured anything' % expect]
    allow = dict(allowed)
    seen = {}
    for rid, status, cls, _e in rows:
        seen.setdefault(rid, []).append((status, cls))
    missing = [rid for rid in declared if rid not in seen]
    nosig = [rid for rid in declared if rid in seen
             and any(st == 'NO-SIGNAL' or cl == 'NO-SIGNAL' for st, cl in seen[rid])]
    nosig_allowed = [rid for rid in nosig if rid in allow]
    nosig_bad = [rid for rid in nosig if rid not in allow]
    manual = [rid for rid in declared if rid in seen
              and not any(st == 'NO-SIGNAL' or cl == 'NO-SIGNAL' for st, cl in seen[rid])
              and any(cl == 'MANUAL' or st == 'MANUAL' for st, cl in seen[rid])]
    n_pass = sum(1 for rid in declared for st, _cl in seen.get(rid, []) if st == 'PASS')
    n_fail = sum(1 for rid in declared for st, _cl in seen.get(rid, []) if st == 'FAIL')
    measured = len(declared) - len(missing) - len(nosig)
    undeclared = [rid for rid in allow if rid not in declared]
    unused = [rid for rid in allow if rid not in nosig]
    lines.append('expect=%s  kind=measured  declared rows=%d  measured rows=%d (PASS=%d FAIL=%d)  MANUAL rows=%d  '
                 'NO-SIGNAL rows=%d  missing rows=%d  no-signal allowed by the script=%d (used this run=%d)'
                 % (expect, len(declared), measured, n_pass, n_fail, len(manual), len(nosig), len(missing),
                    len(allow), len(nosig_allowed)))
    ok = True
    # An allowance has to be an exception to a real row. One that names an id the script does not declare is an
    # exemption outliving its subject - the same defect the conditional-row markers were fixed for - and one that
    # no row needed this run is printed rather than red, because a row that may legitimately be unmeasurable is
    # PASS on a healthy run and its allowance is then simply not used.
    for rid in undeclared:
        lines.append('::error::%s is marked no-signal allowed and the script does not declare that row: an '
                     'allowance for a row that does not exist covers nothing' % rid)
        ok = False
    for rid in unused:
        lines.append('note: the no-signal allowance for %s was not needed in this run (%s)'
                     % (rid, allow[rid]))
    today = datetime.date.today()
    for rid in sorted(allow):
        until = allowance_until(allow[rid])
        if until is None:
            continue
        try:
            expires = datetime.date.fromisoformat(until)
        except ValueError:
            lines.append('::error::%s carries an allowance expiring on "%s", which is not a date'
                         % (rid, until))
            ok = False
            continue
        if today > expires:
            lines.append('::error::%s no-signal allowance expired on %s: %s - re-earn it with a new date and a run '
                         'that proves the row still cannot be driven' % (rid, until, allow[rid]))
            ok = False
        else:
            lines.append('note: the no-signal allowance for %s expires on %s' % (rid, until))
    for rid in missing:
        lines.append('::error::%s is declared by the script and the run never wrote it' % rid)
        ok = False
    for rid in nosig_bad:
        lines.append('::error::%s is NO-SIGNAL: this row measured nothing, and a gate run may not count it as '
                     'coverage' % rid)
        ok = False
    for rid in nosig_allowed:
        lines.append('note: %s is NO-SIGNAL and the script allows it: %s' % (rid, allow[rid]))
        # AN UNDATED ALLOWANCE IS ONLY SAFE WHILE IT IS NOT USED. A declaration with no `until` costs nobody anything
        # on a run where its row measures PASS or FAIL: the exemption was never exercised, and pal_rail_rows.sh's two
        # undated declarations are unused today for exactly that reason. The moment the row lands NO-SIGNAL on an
        # undated declaration, the exemption is doing work with no end in sight, and that is the hole this closes.
        if allowance_until(allow[rid]) is None:
            lines.append('::error::%s declares an allowance with no expiry: a NO-SIGNAL row cannot slide out on an '
                         'undated exemption - add `until YYYY-MM-DD` to the declaration' % rid)
            ok = False
    for rid, why in unexplained:
        lines.append('::error::%s is marked no-signal allowed but %s' % (rid, why))
        ok = False
    if manual:
        lines.append('note: MANUAL rows (a human judgement, not a measurement): %s' % ', '.join(sorted(manual)))
    if measured == 0 and not missing:
        lines.append('::error::no declared row of this script produced a measurement')
        ok = False
    return ok, lines


def nosignal_verdict(expect, declared, rows):
    """(ok, lines) for a leg whose every declared row has to be NO-SIGNAL.

    NO-SIGNAL is read by class as well as by status cell: resn() in this repo writes the verdict cell NO-SIGNAL,
    but the same word leads the evidence cell in the older resn() bodies, and a row that says NO-SIGNAL either way
    measured nothing. PASS and FAIL are counted over the declared rows only, so a stray row from somewhere else
    cannot satisfy or red the assertion - the population is the declarations, and the counts are printed with it.
    """
    lines = []
    if not declared:
        return False, ['::error::%s names a script that declares no rows, so this expectation measures nothing'
                       % expect]
    seen = {}
    for rid, status, cls, _e in rows:
        seen.setdefault(rid, []).append((status, cls))
    missing = [rid for rid in declared if rid not in seen]
    bad = [rid for rid in declared if rid in seen
           and not all(st == 'NO-SIGNAL' or cl == 'NO-SIGNAL' for st, cl in seen[rid])]
    n_nosig = len(declared) - len(missing) - len(bad)
    n_pass = sum(1 for rid in declared for st, _cl in seen.get(rid, []) if st == 'PASS')
    n_fail = sum(1 for rid in declared for st, _cl in seen.get(rid, []) if st == 'FAIL')
    lines.append('expect=%s  kind=nosignal  declared rows=%d  NO-SIGNAL rows=%d  PASS rows=%d  FAIL rows=%d  '
                 'missing rows=%d' % (expect, len(declared), n_nosig, n_pass, n_fail, len(missing)))
    ok = True
    for rid in missing:
        lines.append('::error::%s is declared by the script and the run never wrote it - the fallback did not '
                     'speak for this row' % rid)
        ok = False
    for rid in bad:
        got = ', '.join(sorted({st for st, _cl in seen[rid]}))
        lines.append('::error::%s is %s and this leg requires every declared row NO-SIGNAL' % (rid, got))
        ok = False
    if n_pass:
        lines.append('::error::%d declared row(s) PASSED on a leg that was supposed to measure nothing: the '
                     'subject was in the run, so this is not the control it claims to be' % n_pass)
        ok = False
    if n_fail:
        lines.append('::error::%d declared row(s) FAILED on a leg that was supposed to measure nothing' % n_fail)
        ok = False
    return ok, lines


def verdict(expect, rows):
    """(ok, lines) for one leg. lines are printed either way; the first ::error:: is the reason."""
    lines = []
    kind, _, arg = expect.partition(':')
    # A row classed PRECONDITION says the harness never reached the subject. Nothing about the build was judged, so
    # a count over the remaining rows is not a verdict: it is a count of the rows that happened to run before the
    # harness gave out. Refused before any counting, for every kind that counts.
    pre = [(r, e) for _r, _s, c, e in rows if c == 'PRECONDITION' for r in [_r]]
    sim = ''
    for _r, e in pre:
        m = re.search(r'honoured (ENV_SIM=[A-Za-z0-9_=.-]+)', e or '')
        if m:
            sim = m.group(1)
            break
    if kind == 'precondition':
        name = arg.strip()
        if not name:
            return False, ['::error::expectation %r names no row' % expect]
        lines.append('expect=%s  kind=precondition  row=%s  sim=%s' % (expect, name, sim or 'none'))
        got = [(s, c, e) for r, s, c, e in rows if r == name]
        if not got:
            lines.append('::error::this leg never wrote %s, so the harness check it exists for did not run' % name)
            return False, lines
        status, cls, _e = got[0]
        if cls != 'PRECONDITION':
            lines.append('::error::expected PRECONDITION on %s and got %s - the simulation did not apply, so this '
                         'leg proved nothing about the harness' % (name, status))
            return False, lines
        # And the simulation the entry exports has to be the one the row honoured. A PRECONDITION row that no
        # simulation produced is a starved host, not a guard being ignored, and on a starved host this expectation
        # is satisfied by the very condition the mutation exists to break: the leg would green and say the harness
        # works. This sits after the class check so a PASS row still reports the mutation, not the host.
        want_sim = ''
        for g in os.environ.get('GUARDS', '').split():
            if g.startswith('ENV_SIM='):
                want_sim = g
                break
        if want_sim and sim != want_sim:
            lines.append('::error::this entry exports %s and the row does not show it was honoured (%s): a '
                         'PRECONDITION row no simulation produced means the host was starved, so this leg did '
                         'not prove the guard was ignored' % (want_sim, sim or 'none'))
            return False, lines
        app = sorted({r for r, _s, _c, _e in rows if not r.startswith('ENV-')})
        if app:
            lines.append('::error::%d app row(s) were written on a leg whose harness never reached the subject (%s); '
                         'a leg that could not run must not produce app rows' % (len(app), ', '.join(app)))
            return False, lines
        return True, lines
    if kind == 'refused':
        row, _, sentence = arg.partition(':')
        if not row.strip() or not sentence.strip():
            return False, ['::error::expectation %r names no row and sentence; the form is '
                           'refused:ENV-NAME:<the sentence the assert must refuse with>' % expect]
        inner_ok, inner = verdict('precondition:' + row, rows)
        first = next((l for l in inner if l.startswith('::error::')), '')
        lines.append('expect=%s  kind=refused  row=%s' % (expect, row))
        if inner_ok:
            lines.append('::error::this leg exists to be refused and the gate accepted it: %s - the refusal this '
                         'leg proves has stopped happening' % (first or 'no error at all'))
            return False, lines
        if sentence not in first:
            lines.append('::error::the gate refused, but not with the sentence this entry names. named %r, got %r '
                         '- a refusal for another reason is not the one this leg exists to show'
                         % (sentence, first))
            return False, lines
        lines.append('refused as designed: %s' % first)
        return True, lines
    if kind in ('green', 'red'):
        if pre:
            lines.append('::error::the harness never reached the subject: %s classed PRECONDITION%s - no app row was '
                         'judged, so this leg says nothing about the build'
                         % (', '.join(r for r, _e in pre), (' (%s)' % sim) if sim else ''))
            return False, lines
        if not arg.isdigit():
            return False, ['::error::expectation %r has no count' % expect]
        need = int(arg)
        # The count is over APP rows. The ENV- rows say whether this run could judge anything; they are not the
        # subject, and a floor satisfied by two harness rows is a floor that counted the instrument instead of the
        # measurement. They are printed beside the count so the population is never ambiguous - green:6 means six
        # app rows passed, with the harness rows named separately.
        # No existing matrix number moves: every leg before this cut wrote zero harness rows, so PASS rows=N is the
        # same N it was, and the harness rows= field appears only once a leg writes ENV rows. The first dispatch of
        # the harness rows changes the shape of every leg's assert line at once; that is this field appearing, not
        # eight new findings.
        harness = [r for r, _s, _c, _e in rows if r.startswith('ENV-')]
        rows = [(r, s, c, e) for r, s, c, e in rows if not r.startswith('ENV-')]
        n_fail = sum(1 for _r, s, _c, _e in rows if s == 'FAIL')
        n_pass = sum(1 for _r, s, _c, _e in rows if s == 'PASS')
        # This check came in from dev B's landing (f746ebf, merged as 6ae644fa) as inline code inside the assert
        # block that AL replaces with this script. It is carried here field for field - the NO-SIGNAL count on
        # the printed line and the refusal below - because replacing that block would otherwise have deleted a
        # check that landed two commits before this patch was cut. That is why AL can land at all, and it is
        # the reason a patch that replaces a block has to be re-cut after anything lands inside it.
        # A row that reports NO-SIGNAL measured nothing. On a green leg the required PASS count already catches it
        # (one PASS and one NO-SIGNAL is a leg that measured half of itself). On a red leg it has to be refused
        # outright: the leg exists to prove the mutation reached the row, and a row that never ran cannot be part
        # of that proof however many other rows went red.
        # A NO-SIGNAL is counted by the CLASS the reader carries, not by the verdict cell alone. resn() writes its
        # rows MANUAL with 'NO-SIGNAL: <why>' at the front of the evidence cell, so a count that looked only for
        # the verdict NO-SIGNAL saw one row where the inline counter this repository used before - grep
        # 'NO-SIGNAL:' - saw three. On 2026-12-07 QA measured exactly that on a four-row table of real resn output:
        # 1 by verdict, 3 by the counter. That made this field and the refusal below blind on the rows they exist
        # for, which is dev B's check lost a second time.
        n_nosig = sum(1 for _r, _s, c, _e in rows if c == 'NO-SIGNAL')
        lines.append('expect=%s  kind=%s  required PASS rows=%d  PASS rows=%d  FAIL rows=%d  NO-SIGNAL rows=%d%s'
                     % (expect, kind, need, n_pass, n_fail, n_nosig,
                        ('  harness rows=%d' % len(harness)) if harness else ''))
        if kind == 'red':
            if n_nosig > 0:
                lines.append('::error::%d row(s) reported NO-SIGNAL on a red leg: a row that measured nothing '
                             'cannot be part of the proof that the mutation reached the row' % n_nosig)
                return False, lines
            # red:0 is not "a minimum of zero PASS rows" - that would be red:1 with a weaker sentence. It says the
            # leg has no row that may still pass: every measured row must red, and the only rows left are MANUAL,
            # NO-SIGNAL or absent. r03's tree-noop leg is that shape (three measured rows red, one resm MANUAL).
            if need == 0 and n_pass > 0:
                lines.append('::error::this leg requires every measured row to red and none to pass; %d row(s) '
                             'still passed' % n_pass)
                return False, lines
            if n_fail == 0:
                lines.append('::error::this is a mutation leg and no row went red - the mutation did not reach the '
                             'row, so this control proves nothing')
                return False, lines
            if n_pass < need:
                lines.append('::error::this leg redded a row but only %d of the %d PASS rows it requires passed - '
                             'the other direction did not measure' % (n_pass, need))
                return False, lines
            return True, lines
        if n_fail > 0:
            lines.append('::error::%d row(s) failed on a build that was expected to pass them' % n_fail)
            return False, lines
        if n_pass == 0:
            lines.append('::error::no row passed and none failed: every row was a precondition or a manual note, '
                         'so this leg measured nothing')
            return False, lines
        if n_pass < need:
            lines.append('::error::%d of the %d PASS rows this leg requires passed, with no FAIL - the leg measured '
                         'less than its expectation' % (n_pass, need))
            return False, lines
        return True, lines
    if kind == 'measured':
        script = arg.strip()
        if not script:
            return False, ['::error::expectation %r names no script; the form is measured:<script under tools/qa>'
                           % expect]
        try:
            declared = declared_rows(script)
            allowed, unexplained = no_signal_allowances(script)
        except OSError as e:
            return False, ['::error::expectation %r cannot read %s: %s' % (expect, script, e)]
        return measured_verdict(expect, declared, rows, allowed, unexplained)
    if kind == 'nosignal':
        script = arg.strip()
        if not script:
            return False, ['::error::expectation %r names no script; the form is nosignal:<script under tools/qa>'
                           % expect]
        try:
            declared = declared_rows(script)
        except OSError as e:
            return False, ['::error::expectation %r cannot read %s: %s' % (expect, script, e)]
        return nosignal_verdict(expect, declared, rows)
    if kind == 'fixture':
        # THE MUTANT HALF OF A PAIR. This leg can only check its own half: the rows it names must PASS here. The
        # other half - the same rows declared NO-SIGNAL on the clean tree - lives in another leg's results file, and
        # a leg that asserted it would be claiming a reading it never took. control_matrix.check holds the pair
        # together where both entries are visible.
        try:
            parse_rows_expect(arg)
        except ValueError as e:
            return False, ['::error::expectation %r does not parse: %s' % (expect, e)]
        lines.append('expect=%s  kind=fixture  the NO-SIGNAL half of this pair is the clean leg for the same script'
                     % expect)
        kind = 'rows'
    if kind == 'rows':
        try:
            named = parse_rows_expect(arg)
        except ValueError as e:
            return False, ['::error::expectation %r does not parse: %s' % (expect, e)]
        wildcard = dict((r, s) for r, s in named if r == '*')
        named = [(r, s) for r, s in named if r != '*']
        lines.append('expect=%s  named rows=%d  wildcard=%s  rows in the run=%d'
                     % (expect, len(named), wildcard.get('*', '(unnamed may not FAIL)'), len(rows)))
        ok = True
        # Rows are a list, and an id may appear more than once: f19_pair_rows.sh writes both of its
        # directions under one id on a healthy run, and both have to count. A named id is satisfied only
        # when every row that carries it has the named status, so one direction going red under a named
        # PASS is an error rather than a coin toss over which of the two the reader happened to keep.
        written = {}
        for rid, status, _c, _e in rows:
            written.setdefault(rid, []).append(status)
        for rid, want in named:
            if rid not in written:
                lines.append('::error::%s was named by the entry and the run never wrote it' % rid)
                ok = False
                continue
            for status in written[rid]:
                if status != want:
                    lines.append('::error::%s is %s and the entry says %s' % (rid, status, want))
                    ok = False
        named_ids = dict(named)
        for rid, statuses in written.items():
            if rid in named_ids:
                continue
            for status in statuses:
                if '*' in wildcard:
                    if status != wildcard['*']:
                        lines.append('::error::%s is %s and the entry says every unnamed row is %s'
                                     % (rid, status, wildcard['*']))
                        ok = False
                elif status == 'FAIL':
                    lines.append('::error::%s failed and the entry does not name it' % rid)
                    ok = False
        return ok, lines
    return False, ['::error::expectation %r has an unknown kind' % expect]


def self_test():
    ONE_DATE = 'the row cannot measure this. Allowance until 2026-12-18'
    NO_DATE = 'the row cannot measure this, and nobody said for how long'
    SAME_TWICE = 'Allowance until 2026-12-18, and it was also allowance until 2026-12-18 before'
    TWO_DATES = 'Allowance until 2026-12-18, previously allowance until 2026-12-15'
    # THE SHAPE THAT REFUSED A DATED DECLARATION: prose about a past date, then the date it means. Only the phrase
    # "allowance until" states an end; "had no end at all until 2026-12-15" is the row explaining itself.
    HISTORY = 'this had no end at all until 2026-12-15, and now it does. Allowance until 2026-12-18'
    cases = []

    def run(expect, text):
        return verdict(expect, [(r, s, c, e) for r, s, c, e in parse_rows(text)])

    def tbl(*pairs):
        return '\n'.join('| %s | feature | %s | evidence |' % (i, s) for i, s in pairs) + '\n'

    def case(name, want, got):
        cases.append((name, want, got))

    # THE FIXTURE THIS FILE HAS TO READ CORRECTLY, and it carries the three shapes that were live on main
    # on 2026-12-07: a cell whose feature text contains a literal pipe, one id written twice, and the FAIL
    # written BEFORE the PASS on that id. Measured with both readers on that table before this change:
    # the dict-keyed reader this file used to carry read 7 data rows, PASS=5, FAIL=0, MANUAL=1 (it also
    # counted the header line as a row); parse_rows reads 8 rows, PASS=6, FAIL=1, MANUAL=1, which is what
    # the fixture says. The FAIL-before-PASS case is the one that matters: the old reader kept the last
    # writer and turned a red row into a green.
    FIXTURE = (
        '| Step | Feature | Result | Evidence |\n'
        '| --- | --- | --- | --- |\n'
        '| A | one | PASS | e |\n'
        '| B | two | PASS | e |\n'
        "| PIPE | the status line reads 'CP1252|CRLF' after the restart | PASS | e |\n"
        '| DUP | forward direction | FAIL | e |\n'
        '| DUP | reverse direction | PASS | e |\n'
        '| M | a precondition note | MANUAL | e |\n'
        '| F | four | PASS | e |\n'
        '| G | five | PASS | e |\n'
    )
    fix = [(r, s, c, e) for r, s, c, e in parse_rows(FIXTURE)]
    case('the fixture is read as 8 rows', 8, len(fix))
    case('the fixture counts 6 PASS, 1 FAIL, 1 MANUAL',
         (6, 1, 1), (sum(1 for _r, s, _c, _e in fix if s == 'PASS'), sum(1 for _r, s, _c, _e in fix if s == 'FAIL'),
                     sum(1 for _r, s, _c, _e in fix if s == 'MANUAL')))
    # THE ROWS, NOT A COUNT OF THEM. This read 1 == count(r == 'DUP' and s == 'FAIL'), and the fixture's DUP pair is
    # one FAIL and one PASS, so the count is 1 for the filter and 1 for its complement: flipping == to != on the status
    # left the case green, and a reader that kept only the PASS would have been caught by neither. The list pins which
    # statuses came back, in the order the reader returned them, which is the property the last-writer-wins reader this
    # case exists for got wrong.
    case('a FAIL written before a PASS on one id is still a FAIL, and the PASS is the second row',
         ['FAIL', 'PASS'], [s for r, s, _c, _e in fix if r == 'DUP'])
    # THE LIST, NOT ITS FIRST ELEMENT. This read [s for ... if r == 'PIPE'][0], and a filter whose complement still
    # yields a PASS made the case unable to notice a wrong filter: flipping == to != left it green. Comparing the whole
    # list proves the fixture carries exactly one PIPE row and that the reader gave it a PASS.
    case('a pipe inside a cell does not hide that row\'s verdict',
         ['PASS'], [s for r, s, _c, _e in fix if r == 'PIPE'])
    # THE SHAPE THE SCRIPTS ACTUALLY WRITE. resn() writes its rows MANUAL with 'NO-SIGNAL: <why> (app alive at
    # row end: yes)' at the front of the EVIDENCE cell - f19_pair_rows.sh:52, restore_enc_rows.sh:81, and the same
    # in bracket, gap and gate_walk - and one row below carries NO-SIGNAL in the status cell, the shape
    # diff_frames.sh writes. Measured on the reader as it stood before this cut: 1 row classified NO-SIGNAL (the
    # status-cell one) where the inline counter's grep 'NO-SIGNAL:' found 3. That is the count and the refusal
    # below blind on the rows they exist for, and the fixture for it is copied from the scripts' own output rather
    # than made up to suit the reader.
    RESN = (
        '| Step | Feature | Result | Evidence |\n'
        '| --- | --- | --- | --- |\n'
        '| DJSTEP | j after a change jump steps one row | NO-SIGNAL | guard, no red control |\n'
        '| F19 | Line Endings -> CRLF writes one CRLF per line | MANUAL | NO-SIGNAL: the picker never opened '
        '(app alive at row end: yes) |\n'
        '| R-ENC | the restored tab saves with its own charset | MANUAL | NO-SIGNAL: the restore log never named '
        'a branch |\n'
        '| BR-OPEN | the bracket opens the picker | MANUAL | NO-SIGNAL: the dump could not be proved newer '
        '(app alive at row end: no) |\n'
    )
    resn_rows = [(r, s, c, e) for r, s, c, e in parse_rows(RESN)]
    case('a resn row is classed NO-SIGNAL although its status cell says MANUAL',
         3, sum(1 for _r, s, c, _e in resn_rows if s == 'MANUAL' and c == 'NO-SIGNAL'))
    case('every row of the resn fixture counts as NO-SIGNAL, as the inline counter counted them',
         4, sum(1 for _r, _s, c, _e in resn_rows if c == 'NO-SIGNAL'))
    case('the evidence cell travels out of the reader',
         4, len([1 for _r, _s, _c, e in resn_rows if e]))
    # THE SHARED EMITTER'S OWN SHAPE, COPIED FROM A RUN OF IT RATHER THAN MADE UP: resn writes NO-SIGNAL in the status
    # cell and the same word at the front of the evidence. The fixture above is the private copies' shape - MANUAL plus a
    # prefix - and it has to keep reading as NO-SIGNAL, because those copies are still on the tree and every ledger
    # written before the vocabulary moved is full of them. This one says the column and the class agree now.
    RESN_ONE_COLUMN = (
        '| Step | Feature | Result | Evidence |\n'
        '| --- | --- | --- | --- |\n'
        '| TERM-NOTICE | the terminal says why it did not connect | NO-SIGNAL | NO-SIGNAL: the notice never arrived '
        '(app alive at row end: yes) |\n'
    )
    one = list(parse_rows(RESN_ONE_COLUMN))[0]
    case('a row the shared emitter writes carries NO-SIGNAL in the status cell', 'NO-SIGNAL', one[1])
    case('and the same word in its class, so the two columns agree', 'NO-SIGNAL', one[2])
    ok, ls = run('red:1', RESN)
    case('a red leg made only of resn rows is refused, not reported as no red', (False, True),
         (ok, 'NO-SIGNAL on a red leg' in '\n'.join(ls)))
    ok, ls = run('green:2', RESN)
    case('a green leg of resn rows is red, and says it measured nothing rather than counting them', (False, True),
         (ok, 'no row passed and none failed' in '\n'.join(ls)))
    ok, _ = run('green:6', FIXTURE.replace('| DUP | forward direction | FAIL | e |\n', ''))
    case('green:6 passes once the FAIL row is gone: a pipe row and a repeated id both still count', True, ok)
    ok, ls = run('red:1', FIXTURE)
    case('red:1 on the fixture passes on the FAIL that used to disappear', True, ok)
    ok, ls = run('rows:DUP=FAIL,M=PASS', FIXTURE)
    case('a named id is checked on every row that carries it', (False, True),
         (ok, 'DUP is PASS and the entry says FAIL' in '\n'.join(ls)))

    ok, _ = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS')))
    case('green:2 with two PASS passes', True, ok)

    ok, ls = run('green:2', tbl(('A', 'PASS'), ('B', 'NO-SIGNAL: nothing measured')))
    case('green:2 with one PASS and one NO-SIGNAL is red', (False, True),
         (ok, '1 of the 2 PASS rows' in '\n'.join(ls)))

    ok, ls = run('green:1', tbl(('A', 'PASS'), ('B', 'FAIL')))
    case('a FAIL on a green leg is red for the expected reason', (False, True),
         (ok, 'expected to pass them' in '\n'.join(ls)))

    ok, _ = run('red:1', tbl(('A', 'FAIL'), ('B', 'PASS')))
    case('red:1 with one FAIL and one PASS passes', True, ok)

    ok, ls = run('red:1', tbl(('A', 'PASS'), ('B', 'PASS')))
    case('red:1 with no FAIL is red', (False, True), (ok, 'no row went red' in '\n'.join(ls)))

    ok, ls = run('red:1', tbl(('A', 'FAIL'), ('B', 'NO-SIGNAL: fixture never opened'), ('C', 'PASS')))
    case('a NO-SIGNAL row on a red leg is refused', (False, True),
         (ok, 'NO-SIGNAL on a red leg' in '\n'.join(ls)))

    ok, _ = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS'), ('C', 'NO-SIGNAL: note')))
    case('a NO-SIGNAL row on a green leg is not itself an error', True, ok)

    ok, _ = run('red:0', tbl(('A', 'FAIL'), ('B', 'FAIL'), ('C', 'MANUAL')))
    case('red:0 with every measured row red and a MANUAL passes', True, ok)

    ok, ls = run('red:0', tbl(('A', 'FAIL'), ('B', 'PASS')))
    case('red:0 with a row still passing is red', (False, True),
         (ok, 'none to pass' in '\n'.join(ls)))

    ok, _ = run('rows:A=PASS,B=FAIL', tbl(('A', 'PASS'), ('B', 'FAIL'), ('C', 'MANUAL')))
    case('rows: passes on the named statuses, and an unnamed MANUAL is not a FAIL', True, ok)

    ok, ls = run('rows:A=PASS', tbl(('A', 'PASS'), ('B', 'FAIL')))
    case('an unnamed row that failed is red', (False, True), (ok, 'does not name it' in '\n'.join(ls)))

    ok, ls = run('rows:A=PASS,B=PASS', tbl(('A', 'PASS')))
    case('a named row the run never wrote is red', (False, True), (ok, 'never wrote it' in '\n'.join(ls)))

    ok, _ = run('rows:B=FAIL,*=PASS', tbl(('A', 'PASS'), ('B', 'FAIL'), ('C', 'PASS')))
    case('a wildcard states what the unnamed rows must be', True, ok)

    ok, ls = run('rows:B=FAIL,*=PASS', tbl(('A', 'FAIL'), ('B', 'FAIL')))
    case('a wildcard catches an unnamed row that is not what it says', (False, True),
         (ok, 'every unnamed row is PASS' in '\n'.join(ls)))

    ok, ls = run('rows:A=SOMETIMES', tbl(('A', 'PASS')))
    case('an unknown status is refused', (False, True), (ok, any('does not parse' in l for l in ls)))

    ok, ls = run('rows:A', tbl(('A', 'PASS')))
    case('a rows: part without = is refused', (False, True), (ok, any('does not parse' in l for l in ls)))

    ok, ls = run('amber:1', tbl(('A', 'PASS')))
    case('an unknown kind is refused', (False, True), (ok, any('unknown kind' in l for l in ls)))

    # THE FIXTURE KIND AT RUNTIME: the mutant leg's half of the pair, which is the rows it names passing here. Its
    # other half is the clean leg's NO-SIGNAL, and this leg cannot see that file - control_matrix.check holds the
    # pair. So these cases assert only what a leg may claim, and one of them is the row NOT passing.
    ok, ls = run('fixture:A=PASS', tbl(('A', 'PASS'), ('B', 'PASS')))
    case('a fixture leg passes when its named row answers on the mutant', (True, True),
         (ok, any('kind=fixture' in l for l in ls)))
    ok, ls = run('fixture:A=PASS', tbl(('A', 'NO-SIGNAL')))
    case('a fixture leg reds when its row still abstains on the mutant', (False, True),
         (ok, any('A is NO-SIGNAL' in l for l in ls)))
    ok, ls = run('fixture:A', tbl(('A', 'PASS')))
    case('a fixture part without = is refused', (False, True), (ok, any('does not parse' in l for l in ls)))

    ok, ls = run('green', tbl(('A', 'PASS')))
    case('a kind with no count is refused', (False, True), (ok, any('has no count' in l for l in ls)))

    # THE ENVIRONMENT LEGS. A harness check that could not be established is PRECONDITION, and the three legs this
    # form has to tell apart are: healthy (the ENV rows pass and the app rows run), the guard honoured (the named ENV
    # row is PRECONDITION, the leg wrote no app rows, and the line says which simulation it honoured), and the guard
    # that never fired (the variable was set, the leg ran healthy, so the same entry has to come back red or the two
    # green legs are a story the gate tells itself).
    env_row = ('| ENV-KVM | the device has a usable /dev/kvm | MANUAL | PRECONDITION: /dev/kvm absent; '
               'honoured ENV_SIM=nokvm |\n')
    # The harness rows are not the subject. Two of them beside two app rows must not read as four: a floor
    # satisfied by the instrument counted the instrument.
    ok, ls = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS'))
                 + tbl(('ENV-KVM', 'PASS'), ('ENV-ADB', 'PASS')))
    case('a floor counts app rows, not the two ENV rows beside them', (True, True),
         (ok, any('PASS rows=2' in l and 'harness rows=2' in l for l in ls)))
    ok, ls = run('green:2', tbl(('A', 'PASS')) + tbl(('ENV-KVM', 'PASS'), ('ENV-ADB', 'PASS')))
    case('and two ENV PASS rows cannot satisfy a floor one app row short', (False, True), (ok, True))
    ok, ls = run('green:2', tbl(('A', 'PASS'), ('B', 'PASS')) + env_row)
    case('a leg carrying a PRECONDITION row is refused before the count', (False, True),
         (ok, any('harness never reached the subject' in l and 'ENV-KVM' in l for l in ls)))
    case('and the refusal names the simulation that was honoured', True,
         any('ENV_SIM=nokvm' in l for l in ls))

    ok, ls = run('precondition:ENV-KVM', env_row)
    case('precondition:ENV-KVM passes on the guarded leg', True, ok)
    case('and its line says which simulation it honoured', True,
         any('sim=ENV_SIM=nokvm' in l for l in ls))

    ok, ls = run('precondition:ENV-KVM', tbl(('ENV-KVM', 'PASS')))
    case('precondition:ENV-KVM reds when the row passed - the simulation did not apply', (False, True),
         (ok, 'the simulation did not apply' in '\n'.join(ls)))

    ok, ls = run('precondition:ENV-KVM', env_row + tbl(('A', 'PASS')))
    case('precondition:ENV-KVM reds when app rows were written anyway', (False, True),
         (ok, 'must not produce app rows' in '\n'.join(ls)))

    ok, ls = run('precondition:ENV-KVM', tbl(('A', 'PASS')))
    case('precondition:ENV-KVM reds when the ENV row was never written', (False, True),
         (ok, 'never wrote ENV-KVM' in '\n'.join(ls)))

    # refused:<row>:<sentence> - the leg's designed outcome is a refusal, so it is green when the gate refuses
    # with the named sentence and red otherwise. Three cases, because the two ways it can lie are different: the
    # gate accepting the leg, and the gate refusing for something else.
    ok, ls = run('refused:ENV-KVM:expected PRECONDITION on ENV-KVM and got PASS - the simulation did not apply',
                 tbl(('ENV-KVM', 'PASS')) + tbl(('A', 'PASS')))
    case('a refused leg greens when the gate refuses with the sentence it names', True, ok)
    ok, ls = run('refused:ENV-KVM:expected PRECONDITION on ENV-KVM and got PASS - the simulation did not apply',
                 env_row)
    case('and reds when the gate stops refusing', (False, True),
         (ok, 'has stopped happening' in '\n'.join(ls)))
    ok, ls = run('refused:ENV-KVM:expected PRECONDITION on ENV-KVM and got PASS - the simulation did not apply',
                 env_row + tbl(('A', 'PASS')))
    case('and reds when it refuses for a different reason', (False, True),
         (ok, 'not with the sentence this entry names' in '\n'.join(ls)))

    # The guard the entry declares has to be the one the row honoured. Without this the leg greens on a starved
    # host, where the row is PRECONDITION for the host's reason rather than because the mutation ignored the guard.
    _saved = os.environ.get('GUARDS')
    os.environ['GUARDS'] = 'ENV_SIM=nokvm'
    ok, ls = run('precondition:ENV-KVM', env_row)
    case('a precondition leg greens when the declared guard is the one the row honoured', True, ok)
    os.environ['GUARDS'] = 'ENV_SIM=noadb'
    ok, ls = run('precondition:ENV-KVM', env_row)
    case('and reds when the row honoured a different guard than the entry declares', (False, True),
         (ok, 'did not prove the guard was ignored' in '\n'.join(ls)))
    if _saved is None:
        del os.environ['GUARDS']
    else:
        os.environ['GUARDS'] = _saved

    # nosignal:<script> - the form the fold control leg uses. It has to red on each way a "nothing was measured"
    # leg can lie: a row that passed, a row that failed, a declared row the run never wrote, and a script that
    # declares nothing at all. The declared list is passed in here so the cases do not depend on a script's text.
    DECL = ['R1', 'R2', 'R3']
    ns = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
    ok, ls = nosignal_verdict('nosignal:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  ns + ''.join('| %s | f | NO-SIGNAL | why |\n' % i for i in DECL))])
    case('nosignal passes when every declared row is NO-SIGNAL', True, ok)
    case('and its line carries the population it counted', True, any('declared rows=3  NO-SIGNAL rows=3' in l
                                                                    for l in ls))
    ok, ls = nosignal_verdict('nosignal:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  ns + '| R1 | f | NO-SIGNAL | why |\n| R2 | f | PASS | why |\n'
                                       '| R3 | f | NO-SIGNAL | why |\n')])
    case('nosignal reds when a declared row passed', (False, True),
         (ok, 'R2 is PASS' in '\n'.join(ls)))
    case('and the PASS count is stated, not just the row', True, 'PASS rows=1' in '\n'.join(ls))
    ok, ls = nosignal_verdict('nosignal:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  ns + '| R1 | f | NO-SIGNAL | why |\n| R2 | f | FAIL | why |\n'
                                       '| R3 | f | NO-SIGNAL | why |\n')])
    case('nosignal reds when a declared row failed', (False, True), (ok, 'FAIL rows=1' in '\n'.join(ls)))
    ok, ls = nosignal_verdict('nosignal:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  ns + '| R1 | f | NO-SIGNAL | why |\n| R3 | f | NO-SIGNAL | why |\n')])
    case('nosignal reds on a declared row the run never wrote', (False, True),
         (ok, 'R2 is declared by the script and the run never wrote it' in '\n'.join(ls)))
    ok, ls = nosignal_verdict('nosignal:x', [],
                              [(r, s, c, e) for r, s, c, e in parse_rows(ns)])
    case('nosignal reds when the script declares nothing, rather than passing on an empty set', (False, True),
         (ok, any('declares no rows' in l for l in ls)))
    ok, ls = nosignal_verdict('nosignal:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  ns + '| R1 | f | MANUAL | NO-SIGNAL: the picker never opened |\n'
                                       '| R2 | f | NO-SIGNAL | why |\n| R3 | f | NO-SIGNAL | why |\n')])
    case('a resn row written MANUAL with NO-SIGNAL in its evidence counts as NO-SIGNAL', True, ok)
    ok, ls = run('nosignal:no_such_script_here.sh', tbl(('A', 'PASS')))
    case('nosignal on a script that is not there reds instead of passing quietly', (False, True),
         (ok, any('cannot read' in l for l in ls)))

    # measured:<script> - the gate form. It has to red on the two ways a gate can pass while measuring nothing: a
    # NO-SIGNAL row, and a declared row that never ran. Run 47929790962 is the artifact this exists for: eighteen
    # NO-SIGNAL rows and two missing, which the union step's "ids present, no FAIL" test would have called green.
    MNS = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | FAIL | e |\n| R3 | f | PASS | e |\n')],
                              [], [])
    case('measured greens when every declared row is PASS or FAIL', True, ok)
    case('and its line carries the population and both counts', True,
         any('declared rows=3  measured rows=3 (PASS=2 FAIL=1)' in l for l in ls))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n'
                                       '| R2 | f | NO-SIGNAL | not measured: the fixture never opened |\n'
                                       '| R3 | f | PASS | e |\n')], [], [])
    case('measured reds on a NO-SIGNAL row and names it', (False, True),
         (ok, 'R2 is NO-SIGNAL' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | MANUAL | NO-SIGNAL: the picker never opened |\n'
                                       '| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')], [], [])
    case('a resn row written MANUAL with NO-SIGNAL in its evidence still reds the gate form', (False, True),
         (ok, 'R1 is NO-SIGNAL' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R3 | f | PASS | e |\n')], [], [])
    case('measured reds on a declared row the run never wrote', (False, True),
         (ok, 'R2 is declared by the script and the run never wrote it' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', [],
                              [(r, s, c, e) for r, s, c, e in parse_rows(MNS + '| R1 | f | PASS | e |\n')],
                              [], [])
    case('measured reds when the script declares nothing, rather than passing on an empty population', (False, True),
         (ok, any('declares no rows' in l for l in ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | MANUAL | a human looks at this |\n'
                                       '| R3 | f | PASS | e |\n')], [], [])
    case('a MANUAL row is not NO-SIGNAL: it greens the gate form and is printed by id', (True, True),
         (ok, 'MANUAL rows (a human judgement, not a measurement): R2' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | NO-SIGNAL | why |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('R1', 'this device has no such menu. Allowance until 2099-01-01')], [])
    case('a NO-SIGNAL the script names with a reason greens, and the allowance is printed', (True, True),
         (ok, 'R1 is NO-SIGNAL and the script allows it' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | NO-SIGNAL | why |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('R1', 'this device has no such menu')], [])
    case('an undated allowance that is actually used reds: a NO-SIGNAL row may not slide out on an exemption with no '
         'end', (False, True),
         (ok, 'R1 declares an allowance with no expiry' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [], [('R1', 'it carries no reason: an exception has to say why')])
    case('a no-signal allowance with no reason is a defect', (False, True),
         (ok, 'carries no reason' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('ZZZ9', 'a row this script does not declare')], [])
    case('an allowance for an id the script does not declare reds, and the count says it covered nothing',
         (False, True),
         (ok, 'ZZZ9 is marked no-signal allowed and the script does not declare that row' in '\n'.join(ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('R2', 'this device has no such menu')], [])
    case('an allowance no row needed is printed, not red, and the count separates allowed from used', (True, True),
         (ok, 'no-signal allowed by the script=1 (used this run=0)' in '\n'.join(ls)
              and any('allowance for R2 was not needed in this run' in l for l in ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | NO-SIGNAL | why |\n| R2 | f | NO-SIGNAL | why |\n'
                                       '| R3 | f | NO-SIGNAL | why |\n')], [], [])
    case('a ledger of nothing but NO-SIGNAL reds every row and says no measurement was produced', (False, True),
         (ok, 'may not count it as coverage' in '\n'.join(ls)))
    ok, ls = run('measured:no_such_script_here.sh', tbl(('A', 'PASS')))
    case('measured on a script that is not there reds instead of passing quietly', (False, True),
         (ok, any('cannot read' in l for l in ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('R2', 'this device has no such menu. Allowance until 2020-01-01')], [])
    # THIS ONE STAYS AS WRITTEN, AND IT IS NAMED RATHER THAN COUNTED DEAD. It requires BOTH phrases on the SAME line,
    # which is the assertion - an expiry message that says the date but not why, or why but not the date, is a different
    # message - and neither the joined-string form nor a list count moves under the inversion, because the phrases sit on
    # one line in every fixture. Rewriting it to a per-output check would make it flippable by making it test something
    # the case does not assert, and a weaker check that flips is worse than a stronger one that does not. mutation_harness
    # --name-silent reports it as insensitive by form for exactly this reason.
    case('an allowance past its until date reds, with the date and the reason in the message', (False, True),
         (ok, any('expired on 2020-01-01' in l and 'this device has no such menu' in l for l in ls)))
    ok, ls = measured_verdict('measured:x', DECL,
                              [(r, s, c, e) for r, s, c, e in parse_rows(
                                  MNS + '| R1 | f | PASS | e |\n| R2 | f | PASS | e |\n| R3 | f | PASS | e |\n')],
                              [('R2', 'this device has no such menu. Allowance until 2099-01-01')], [])
    case('an allowance inside its until date is a note, not a red', (True, True),
         (ok, 'expires on 2099-01-01' in '\n'.join(ls)))
    # THE FOUR SHAPES OF A DATE IN A DECLARATION, and the fourth is the one that matters: a block that names two
    # different dates does not say when the allowance ends, so it is a red rather than a pick. "until 2026-12-18,
    # previously until 2026-12-15" is a shape a person writes, and a reader that takes one of them silently loosens or
    # silently guesses.
    case('one date: it is the date', ('2026-12-18', None), (allowance_until(ONE_DATE), allowance_conflict(ONE_DATE)))
    case('no date: undated, and no conflict to report', (None, None), (allowance_until(NO_DATE), allowance_conflict(NO_DATE)))
    case('the same date twice: still one date, no conflict',
         ('2026-12-18', None), (allowance_until(SAME_TWICE), allowance_conflict(SAME_TWICE)))
    case('two different dates: a red naming both, never a pick',
         ['2026-12-15', '2026-12-18'], allowance_conflict(TWO_DATES))
    case('prose about a past date is not a second date: the declaration still reads one',
         ('2026-12-18', None), (allowance_until(HISTORY), allowance_conflict(HISTORY)))

    # THE TOKEN, IN THE COPY THE LEG ACTUALLY RUNS. no_signal_allowances is what a leg calls, and the same rule lives in
    # allowance_check for the aggregate; each is asserted in its own suite because a rule that exists in one reader and
    # not the other is a rule half the gate never applies. Deleting the closed-set branch HERE left this suite at 74
    # passed and 0 failed - the mutation found nothing, which is the finding: the leg's own refusal had no test at all.
    import tempfile
    td = tempfile.mkdtemp(prefix='control-assert-token-')

    def decl_script(name, line):
        sp = os.path.join(td, name)
        with open(sp, 'w', encoding='utf-8') as f:
            f.write('#!/usr/bin/env bash\n' + line + '\n')
        return sp

    good = decl_script('good_token_rows.sh',
                       '# no-signal allowed: AAA-ONE token=no-prompt - it never reached a prompt. '
                       'Allowance until 2026-12-18')
    allowed, bad_decl = no_signal_allowances(good)
    case('a cause token in the six is accepted and the id is still an allowance',
         (['AAA-ONE'], []), ([i for i, _ in allowed], [why for _i, why in bad_decl]))
    outside = decl_script('bad_token_rows.sh',
                          '# no-signal allowed: AAA-ONE token=looked-fine-to-me - it never reached a prompt. '
                          'Allowance until 2026-12-18')
    allowed, bad_decl = no_signal_allowances(outside)
    # THE EXPECTATION IS BUILT FROM THE SET, NOT TYPED BESIDE IT. It listed the tokens by hand, so adding 'command-absent'
    # turned this case red for the right reason in the wrong place: the reader was correct and the fixture was stale. The
    # sentence is still compared in full, and it now cannot fall behind the tuple it is about.
    want_line = ("it declares the cause token 'looked-fine-to-me', which is not one of the cause tokens a refusal can carry "
                 "(%s)" % ", ".join(NO_SIGNAL_TOKENS))
    case('a cause token outside the cause set is refused by the leg reader, and the id is not an allowance',
         ([], [want_line]), ([i for i, _ in allowed], [why for _i, why in bad_decl]))

    bad = 0
    for name, want, got in cases:
        if got == want:
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (want %r, got %r)' % (name, want, got))
    print('control_assert self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--results', default='control-out/results.md')
    ap.add_argument('--expect', default=os.environ.get('EXPECT', '').strip())
    ap.add_argument('--patches', default=os.environ.get('PATCHES', '').strip())
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    # A BARE RUN IS A USAGE ERROR, NOT A RED LEG. With no arguments at all this printed the same "states no
    # expectation" line and exited 1 as a leg that really had no expectation, so a check nobody passed anything to
    # looked exactly like a leg that failed - and that is the shape that keeps a check in a set nobody runs. A leg
    # that is given arguments and no expectation is still a red: that one is the matrix's defect, not the caller's.
    if len(sys.argv) == 1:
        ap.print_usage(sys.stderr)
        print("control_assert: a bare run names no results and no expectation, so it judges nothing. The gate passes "
              "--results and --expect (or EXPECT); exiting 2 keeps that apart from a leg that failed.", file=sys.stderr)
        return 2
    if a.self_test:
        return self_test()
    if not a.expect:
        print('::error::this leg states no expectation; the matrix refuses an entry without one, and an assertion '
              'with no expectation asserts nothing')
        return 1
    if not os.path.exists(a.results):
        print('::error::no results.md at %s - the script did not run' % a.results)
        return 1
    ok, lines = verdict(a.expect, rows_from(a.results))
    for l in lines:
        print(l)
    print('patch=%s' % (a.patches or 'none'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
