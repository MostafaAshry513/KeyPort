#!/usr/bin/env python3
"""The `# no-signal allowed:` grammar, read once, for the gate's aggregate.

WHY THIS EXISTS
  The aggregate step in qa-full-gate.yml carried its own copy of the allowance rules, in shell, and the copy had three
  defects that this tree can show:

  1. IT NEVER SAW A ROW. It selected NO-SIGNAL rows with `grep '| NO-SIGNAL |'`, a verdict cell. At the time no shared
     emitter wrote that cell: resn() wrote the verdict MANUAL and put `NO-SIGNAL: <reason>` in the evidence cell
     (run_f01_f22.sh:83, gap_rows.sh:46 - private copies, and they still do). resn() now writes NO-SIGNAL in the verdict
     cell as well, and this check reads both shapes, so the loop sees the shared emitter's rows and the copies' rows. The
     per-row loop used to iterate over nothing on every run, and every rule
     inside it - the missing declaration, the undated declaration, the expired declaration - was dead code. The NS
     column of the aggregate table is structurally zero for the same reason, so the rule that reds a NO-SIGNAL row
     with no allowance could not fire either.
  2. ITS PATTERN MATCHED A FAMILY. `$nid([[:space:]]|-|$)` reads the row id and accepts any declaration that starts
     with it, so a declaration for AAA-ONE satisfied a NO-SIGNAL row named AAA.
  3. IT READ ONE EXPIRY. `... | tail -1` took the last date in the file, so with two dated declarations the earlier
     one was never read unless its own row happened to land NO-SIGNAL - which, per defect 1, it never did.

  The leg side already had this right: control_assert.py parses the same line with ALLOWED_RE, checks every
  declaration's date, and refuses an undated allowance the moment it is exercised. Two readers of one grammar is how
  this class of bug survives a fix, so this script imports that grammar instead of writing a second one, and the
  aggregate calls this script instead of grepping.

USAGE
  allowance_check.py --script tools/qa/X.sh --results res/results-X.md   check one ledger against one script
  allowance_check.py --self-test                                        prove the rules above, both directions
"""
import argparse
import datetime
import re
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from control_assert import (ALLOWED_RE, NO_SIGNAL_TOKENS, allowance_until, allowance_block,  # noqa: E402
                           allowance_conflict)
from row_population_check import declared_ids, emitter_names, strip_comments  # noqa: E402  (one row reader)


def declarations(path):
    """[(id, reason)] the script declares, and the ids it declared with no reason.

    The line grammar is control_assert's ALLOWED_RE and the date rule is its allowance_until: this reads a file the
    caller names, and the leg's own reader resolves names inside tools/qa, so the two share the rules and not the
    path handling.
    """
    # A DECLARATION IS A PARAGRAPH, AND THIS IS THE READER THE GATE ACTUALLY USES. It read one line per declaration, so
    # a date written on a declaration's fifth comment line was invisible here while control_assert could see it: with an
    # empty results table this reported F08-RUN, PALRAIL-ESC and PALRAIL-IME411 as undated, three of the five in the
    # tree, and the tree disagreed with itself about two of them. Same block reader as the other two, one grammar.
    decls, unexplained = [], []
    lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
    for i in range(len(lines)):
        m = ALLOWED_RE.match(lines[i])
        if not m:
            continue
        block = (allowance_block(lines, i) or '').strip()
        conflict = allowance_conflict(block)
        # A TOKEN OUTSIDE THE SIX IS REFUSED HERE TOO. This is the reader the gate's aggregate uses, and a rule that
        # lives in one of the three readers is a rule the gate never runs - the shape that let a live shell be refused
        # on a device, and the shape that made a stale consumer print a sentence nobody compared.
        token = m.group('token')
        if token and token not in NO_SIGNAL_TOKENS:
            unexplained.append((m.group('id'), 'it declares the cause token %r, which is not one of the cause tokens a '
                                               'refusal can carry (%s)' % (token, ', '.join(NO_SIGNAL_TOKENS))))
        elif block and conflict is None:
            decls.append((m.group('id'), block))
        elif not block:
            unexplained.append((m.group('id'), 'it carries no reason: an exception has to say why'))
        else:
            unexplained.append((m.group('id'), 'it names two different dates, %s, so it does not say when the allowance '
                                            'ends' % ' and '.join(conflict)))
    return decls, unexplained


def ledger_rows(path):
    """[(id, verdict, evidence)] from a results.md table. Header rows carry no verdict and are skipped."""
    rows = []
    with open(path, encoding='utf-8', errors='replace') as f:
        for line in f:
            if not line.startswith('| '):
                continue
            cells = [c.strip() for c in line.rstrip('\n').split('|')]
            if len(cells) < 5:
                continue
            rid, verdict, evidence = cells[1], cells[3], cells[4]
            if rid.lower() in ('step', '---') or verdict.lower() in ('result', 'verdict', '---'):
                continue
            rows.append((rid, verdict, evidence))
    return rows


def no_signal_rows(rows):
    """The rows that measured nothing, by the shape the emitters actually write.

    A verdict cell of NO-SIGNAL is accepted for a ledger written by some future emitter, but the two resn() bodies in
    this tree write MANUAL with `NO-SIGNAL: ...` leading the evidence cell, and a reader that only looks at the
    verdict cell sees neither.
    """
    out = []
    for rid, verdict, evidence in rows:
        v = verdict.upper()
        if v == 'NO-SIGNAL' or (v == 'MANUAL' and evidence.upper().startswith('NO-SIGNAL')):
            out.append(rid)
    return out


# A DECLARATION MAY NOT BUY A ROW THAT SAYS SOMETHING HAPPENED. From 2026-12-14 the shared resn() captures and does not
# judge: a row that could not reach its subject is NO-SIGNAL whatever the app did, and what the app did goes into the
# evidence cell. From 2026-12-25 it judges exactly one thing - a crash or ANR inside the row's own window is a FAIL, and
# its evidence does not lead with the marker - so the phrases below are now written by the private copies that still carry
# the old body, and by any ledger recorded before that change. They stay matched because those rows are still read.
# That is the right row - a FAIL whose evidence begins NO-SIGNAL is a product verdict on a feature nobody measured - but it
# puts the app's death and any crash behind the same `# no-signal allowed:` declaration that buys an ordinary gap. A gap is
# "the harness did not get that far"; these are not gaps, they are events, and buying one turns a dead app into a green run.
# The phrases are the emitter's own (lib/rows.inc.sh), matched rather than parsed because they live in a free-text cell.
UNBUYABLE = (
    ('the app was gone at the row\'s end', re.compile(r'app alive at row end: no\b')),
    ('the app\'s state could not be read', re.compile(r'app alive at row end: unknown')),
    ('a crash was in the row\'s window', re.compile(r'a crash was in this row\'s window')),
    ('the crash check had no log window', re.compile(r'the crash check had no log window')),
    # THE MEASURING INSTRUMENT FAILED, SO THE SCREEN WAS NEVER READ. This is the class the list was missing on
    # 2026-12-23. rows.inc.sh's callers write "the dump this row judges with (X) failed: ... the screen was never read,
    # so this row has no reading of the feature" - four scripts carry that sentence verbatim - and it matched none of the
    # four phrases above, so one declaration could buy every dump-judging row in the run. The defect that opens: an app
    # that hangs hard enough that uiautomator's dump fails turns every one of those rows NO-SIGNAL at once, one
    # declaration buys them all, and the run goes green over a frozen UI. A row whose own subject is the instrument it
    # judges with is not an ordinary gap, and it is not the row's business to declare it away.
    ('the row\'s own dump failed, so its screen was never read',
     re.compile(r'the screen was never read|the dump this row judges with \S* ?failed')),
)


def events_in(evidence):
    """[what the evidence records] - empty for an ordinary gap, which is the only thing a declaration may buy."""
    return [what for what, pattern in UNBUYABLE if pattern.search(evidence or '')]


def no_signal_evidence(rows):
    """{id: evidence} for the rows that measured nothing, so a caller can ask what the row says happened."""
    return {rid: evidence for rid, verdict, evidence in rows
            if verdict.upper() == 'NO-SIGNAL'
            or (verdict.upper() == 'MANUAL' and evidence.upper().startswith('NO-SIGNAL'))}


def check(script_path, results_path, today=None):
    """(problems, notes). An empty problems list is the only green."""
    today = today or datetime.date.today()
    problems, notes = [], []
    # A JUDGE THAT CANNOT READ ITS SUBJECT HAS TO SAY SO, BY NAME. The gate hands this script the file each pinned job
    # runs, and for apk-static that file is inline in the workflow, so `--script tools/qa/apk-static` reached open()
    # and came back as a FileNotFoundError traceback with no `allowance_check: ` line in it. The aggregate greps for
    # that prefix to build the row's verdict, so the row printed "allowance_check failed" - a red that named neither
    # the missing subject nor the fact that no row had been checked at all. That was the whole difference between a
    # green gate and a red one on 48150594374.
    for label, path in (('script', script_path), ('ledger', results_path)):
        if not os.path.isfile(path):
            return ['cannot read the %s it was handed: %s does not exist, so nothing here was checked - this is a '
                    'subject problem in the caller, not a verdict on a row' % (label, path)], notes
    decls, unexplained = declarations(script_path)
    declared = {d for d, _reason in decls}
    reasons = dict(decls)

    # AN EXCEPTION NOBODY HAD TO EXPLAIN IS NOT AN ALLOWANCE. Same rule the leg applies.
    for d, why in unexplained:
        problems.append('%s is marked no-signal allowed but %s' % (d, why))

    # EVERY DECLARATION'S DATE, WHETHER OR NOT ITS ROW WAS EXERCISED. An allowance that has run out is not an
    # allowance: leaving it in the file is the permanent exemption this whole mechanism exists to prevent.
    for d, reason in decls:
        until = allowance_until(reason)
        if until is None:
            notes.append('%s declares an allowance with no expiry: safe while unused, red the moment its row lands '
                         'NO-SIGNAL' % d)
            continue
        try:
            expires = datetime.date.fromisoformat(until)
        except ValueError:
            problems.append('%s carries an allowance expiring on "%s", which is not a date' % (d, until))
            continue
        if today > expires:
            problems.append('%s no-signal allowance expired on %s' % (d, until))
        else:
            notes.append('the no-signal allowance for %s expires on %s' % (d, until))

    # AN ALLOWANCE HAS TO NAME A ROW THE SCRIPT DECLARES. control_assert reds this in a leg, and the gate never runs
    # control_assert - it is not invoked anywhere in qa-full-gate.yml - so inside the gate the ALLOW column was a bare
    # count of declarations with nothing behind it. The row reader is row_population_check's, the same one that builds
    # ROW_INDEX, so an allowance for a row that was renamed or deleted cannot outlive it.
    with open(script_path, encoding='utf-8', errors='replace') as f:
        body = strip_comments(f.read())
    declared_rows, _dynamic = declared_ids(body, emitter_names(body, script_path))
    if not declared_rows:
        notes.append('%s declares no rows this reader can see, so its allowances have nothing to name'
                     % os.path.basename(script_path))
    for d, _reason in decls:
        if declared_rows and d not in declared_rows:
            problems.append('%s is marked no-signal allowed and the script does not declare that row: an allowance '
                            'for a row that does not exist covers nothing' % d)

    # EVERY NO-SIGNAL ROW NEEDS ITS OWN DECLARATION, BY EXACT ID. Not a family match: a declaration for AAA-ONE
    # says nothing about a row named AAA.
    evidence = no_signal_evidence(ledger_rows(results_path))
    for rid in sorted(set(no_signal_rows(ledger_rows(results_path)))):
        events = events_in(evidence.get(rid, ''))
        if events:
            problems.append('NO-SIGNAL row %s records that %s: a declaration cannot buy a row that says something '
                            'happened, because that is an event and not a gap' % (rid, ', and '.join(events)))
            continue
        if rid not in declared:
            problems.append('NO-SIGNAL row %s has no allowance declaration in %s' % (rid, os.path.basename(script_path)))
            continue
        until = allowance_until(reasons[rid])
        if until is None:
            problems.append('%s is NO-SIGNAL on an allowance with no expiry: a NO-SIGNAL row cannot slide out on an '
                            'undated exemption' % rid)
        elif today > datetime.date.fromisoformat(until):
            problems.append('%s is NO-SIGNAL and its allowance expired on %s' % (rid, until))
    return problems, notes


def unbought(script_path, results_path, today=None):
    """[(id, why)] NO-SIGNAL rows in the ledger that no LIVE declaration of this script buys.

    THIS IS THE EXIT'S QUESTION, AND IT IS NOT THE SAME AS check()'s. The full check also reds a declaration that is
    expired while its row measured PASS, one with no reason, and one naming a row the script does not declare - all
    correct for the gate's ALLOW column, and none of them a reason for a script's own exit to say the run measured
    nothing. A script's exit asks one thing: is every row that measured nothing bought by a declaration of that row, by
    exact id, still in date? The grammar is ALLOWED_RE and the date rule is allowance_until, the same two check() uses;
    what differs is only which problems are fatal here.
    """
    today = today or datetime.date.today()
    reasons = dict(declarations(script_path)[0])
    out = []
    evidence = no_signal_evidence(ledger_rows(results_path))
    for rid in sorted(set(no_signal_rows(ledger_rows(results_path)))):
        events = events_in(evidence.get(rid, ''))
        if events:
            out.append((rid, 'its evidence records that %s, so no declaration can buy it' % ', and '.join(events)))
            continue
        reason = reasons.get(rid)
        if reason is None:
            out.append((rid, 'no `# no-signal allowed: %s` line in %s' % (rid, os.path.basename(script_path))))
            continue
        until = allowance_until(reason)
        if until is None:
            out.append((rid, 'its declaration carries no expiry'))
            continue
        try:
            expires = datetime.date.fromisoformat(until)
        except ValueError:
            out.append((rid, 'its declaration expires on "%s", which is not a date' % until))
            continue
        if today > expires:
            out.append((rid, 'its allowance expired on %s' % until))
    return out


# ---------------------------------------------------------------- self-test

SELF_TEST_CASES = [
    # name, the rows this fixture script declares, its own text, its ledger, expected exit code, why
    ('exact declaration, live date, row exercised',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: precondition |\n', 0,
     'the ordinary case: one row, one declaration, in date'),
    ('shorter row is not covered by a longer declaration',
     ['AAA', 'AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA | shorter | MANUAL | NO-SIGNAL: precondition |\n', 1,
     'a family match in one direction'),
    ('longer row is not covered by a shorter declaration',
     ['AAA', 'AAA-ONE'],
     '# no-signal allowed: AAA - a reason until 2099-01-01\n',
     '| AAA-ONE | longer | MANUAL | NO-SIGNAL: precondition |\n', 1,
     'a family match in the other direction'),
    ('one expired declaration, its row measured PASS',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2020-01-01\n',
     '| AAA-ONE | one | PASS | ok |\n', 1,
     'an expiry has to be read whether or not the row was exercised'),
    ('two dated declarations, the first expired, both rows measured',
     ['AAA-ONE', 'AAA-TWO'],
     '# no-signal allowed: AAA-ONE - one until 2020-01-01\n'
     '# no-signal allowed: AAA-TWO - two until 2099-01-01\n',
     '| AAA-ONE | one | PASS | ok |\n| AAA-TWO | two | PASS | ok |\n', 1,
     'the last-date-only reader read 2099 and stayed green'),
    ('a declaration cannot buy a row whose own dump failed',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: the dump this row judges with (01.xml) failed: exit 1; the screen was never '
     'read, so this row has no reading of the feature |\n', 1,
     'the instrument failed: an ordinary gap this is not, and the declaration cannot buy it'),
    ('and the same declaration still buys an ordinary gap',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: precondition |\n', 0,
     'the boundary: only the instrument-failed class is unbuyable, everything else is unchanged'),
    ('NO-SIGNAL row with no declaration at all',
     ['AAA-ONE'],
     '# nothing declared here\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: precondition |\n', 1,
     'the shape the aggregate grep could not see'),
    ('undated declaration, exercised',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: precondition |\n', 1,
     'an undated exemption doing work is the hole'),
    ('undated declaration, not exercised',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason\n',
     '| AAA-ONE | one | PASS | ok |\n', 0,
     'CONTROL: an unused undated declaration is not a red, or the gate would red on a healthy tree'),
    ('a declaration cannot buy a row that records the app gone',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: the picker did not open (app alive at row end: no) |\n', 1,
     'capture-never-judge puts the death in the evidence; a declaration must not turn it into a bought gap'),
    ('a declaration cannot buy a row that records a crash in its window',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: the picker did not open (app alive at row end: yes); a crash was in this '
     'row\'s window |\n', 1,
     'the same rule for a crash'),
    ('CONTROL: an ordinary gap with a live declaration is still bought',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | MANUAL | NO-SIGNAL: the picker did not open (app alive at row end: yes) |\n', 0,
     'the rule must not red every NO-SIGNAL row the emitter now writes with an app state'),
    ('verdict-cell NO-SIGNAL, live declaration',
     ['AAA-ONE'],
     '# no-signal allowed: AAA-ONE - a reason until 2099-01-01\n',
     '| AAA-ONE | one | NO-SIGNAL | precondition |\n', 0,
     'a ledger written by an emitter that puts the class in the verdict cell'),
]


def self_test():
    import tempfile
    d = tempfile.mkdtemp(prefix='allowance-check-selftest-')
    fails = 0
    # THE TOTAL IS COUNTED AS THE ASSERTIONS PRINT. It was len(SELF_TEST_CASES) + 4 + len(parity), a hand-kept constant
    # that the cases added later did not bump - the same defect fixed in allowance_entry_check, where the footer claimed
    # 15 while printing 21. A count that does not measure what it claims is not a report.
    total = 0

    def say(line):
        nonlocal total
        print(line)
        total += 1
    for i, (name, declares, script, ledger, want, why) in enumerate(SELF_TEST_CASES):
        sp = os.path.join(d, 'fixture_%d.sh' % i)
        rp = os.path.join(d, 'results_%d.md' % i)
        body = '#!/usr/bin/env bash\nres() { :; }\n'
        body += ''.join('res %s "feature" 1 "evidence"\n' % rid for rid in declares)
        with open(sp, 'w', encoding='utf-8') as f:
            f.write(body + script)
        with open(rp, 'w', encoding='utf-8') as f:
            f.write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' + ledger)
        problems, _notes = check(sp, rp)
        got = 1 if problems else 0
        ok = got == want
        say('%-58s %s (exit %d, want %d)  %s' % (name[:58], 'ok' if ok else 'WRONG', got, want, why))
        if not ok:
            fails += 1
            for p in problems:
                print('    %s' % p)
    # THE ROW CHECK, ON A REAL SCRIPT. A synthetic fixture declares no rows, so this one is bracket_rows.sh copied
    # twice: unmodified it must be green, and with an allowance for a row it does not declare it must red. That is the
    # cross-check the gate never had - control_assert reds it in a leg, and qa-full-gate.yml does not run
    # control_assert at all.
    import shutil
    real = os.path.join(HERE, 'bracket_rows.sh')
    if os.path.exists(real):
        clean = os.path.join(d, 'real_clean.sh')
        dirty = os.path.join(d, 'real_dirty.sh')
        # THE COPY NEEDS THE INCLUDES THE SCRIPT READS, OR IT IS NOT THE SAME SCRIPT. Every row this file declares goes
        # through an emitter in lib/rows.inc.sh, and the population reader follows the include by the name the script
        # names - so a copy alone in a temp dir resolves no include, knows only the emitters the body itself names, and
        # declared no rows at all. On 2026-12-23 that turned this case green for the wrong reason: BRACKET-JUMP-CHANNEL
        # moved from resn to res, res was no longer an emitter the copy could see, and the fixture stopped declaring the
        # row the dirty copy was supposed to be an allowance for. The lib comes with the copy now.
        lib = os.path.join(HERE, 'lib')
        if os.path.isdir(lib) and not os.path.isdir(os.path.join(d, 'lib')):
            shutil.copytree(lib, os.path.join(d, 'lib'))
        shutil.copyfile(real, clean)
        with open(real, encoding='utf-8', errors='replace') as f:
            text = f.read()
        with open(dirty, 'w', encoding='utf-8') as f:
            f.write(text + '\n# no-signal allowed: NOT-A-ROW - a reason until 2099-01-01\n')
        # A FIXTURE THAT DECLARES NOTHING PASSES EVERY CASE ABOUT DECLARATIONS. The case above is only meaningful while
        # this copy really declares rows, so that is asserted rather than assumed: if the copy resolves no include again,
        # the self-test says so instead of reporting two green cases about nothing.
        with open(clean, encoding='utf-8', errors='replace') as f:
            _body = strip_comments(f.read())
        _rows, _dyn = declared_ids(_body, emitter_names(_body, clean))
        say('%-58s %s  %s'
            % ('the fixture copy declares the rows it is about to test', 'ok' if _rows else 'WRONG',
               '%d row(s) visible in the copy' % len(_rows)))
        if not _rows:
            fails += 1
        empty = os.path.join(d, 'real_results.md')
        with open(empty, 'w', encoding='utf-8') as f:
            f.write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| X | f | PASS | ok |\n')
        for label, path, want in [('real script, unmodified', clean, 0),
                                  ('real script, allowance for a row it does not declare', dirty, 1)]:
            problems, _notes = check(path, empty)
            got = 1 if problems else 0
            ok = got == want
            say('%-58s %s (exit %d, want %d)  %s'
                  % (label[:58], 'ok' if ok else 'WRONG', got, want,
                     'the ALLOW cross-check the gate never had'))
            if not ok:
                fails += 1
                for p in problems:
                    print('    %s' % p)
    # A JUDGE WITH NO SUBJECT MUST NAME IT. This is the case the gate hit: the subject did not exist, python raised,
    # and the row printed a generic failure. It exits 1 either way - the point is that the line it prints starts with
    # `allowance_check: ` and says which path it could not read, so the aggregate can put that in the row.
    import io
    from contextlib import redirect_stdout
    probe = os.path.join(d, 'probe_results.md')
    with open(probe, 'w', encoding='utf-8') as f:
        f.write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n| X | f | PASS | ok |\n')
    buf = io.StringIO()
    with redirect_stdout(buf):
        rc = main(['--script', os.path.join(d, 'no-such-script.sh'), '--results', probe])
    out = buf.getvalue()
    named = rc == 1 and any(l.startswith('allowance_check: ') and 'no-such-script.sh' in l for l in out.splitlines())
    say('%-58s %s (exit %d, want 1)  %s'
          % ('subject that does not exist names itself', 'ok' if named else 'WRONG', rc,
             'the traceback case: a red that could not say what it was'))
    if not named:
        fails += 1
        print('    output was: %r' % out)
    # A CAUSE TOKEN OUTSIDE THE SIX IS REFUSED BY THE READER THE GATE RUNS. This is the aggregate's reader, and a rule
    # that only the entry-side reader carries is a rule the gate never applies - so this asserts the exact line here
    # too, on a declaration that is otherwise perfect (reason, date, one id).
    tok_script = os.path.join(d, 'bad_token_rows.sh')
    with open(tok_script, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: AAA-ONE token=looked-fine-to-me - the row never reached a prompt. '
                'Allowance until 2099-01-01\n')
    decls, unexplained = declarations(tok_script)
    # THE EXPECTATION IS BUILT FROM THE SHARED TUPLE, NOT TYPED BESIDE IT. It listed the tokens by hand, so adding
    # 'command-absent' to control_assert.NO_SIGNAL_TOKENS turned this case red while the reader was right and the
    # fixture was stale - the same stale copy this file was written to stop existing between two readers. The whole
    # sentence is still compared, and it cannot fall behind the set it describes.
    want_line = ("bad_token_rows.sh declares an allowance for AAA-ONE: it declares the cause token "
                 "'looked-fine-to-me', which is not one of the cause tokens a refusal can carry (%s)"
                 % ', '.join(NO_SIGNAL_TOKENS))
    got = ['%s declares an allowance for %s: %s' % (os.path.basename(tok_script), d, why) for d, why in unexplained]
    ok = got == [want_line] and not decls
    say('%-58s %s  %s' % ('a cause token outside the cause set is refused here too', 'ok' if ok else 'WRONG',
                            'a rule in one reader is a rule the gate never runs'))
    if not ok:
        fails += 1
        for line in got:
            print('    %s' % line)
    # PARITY: the leg's reader and this one have to accept and refuse the same three lines. They share the parser,
    # and this asserts it, because sharing is the fix and a second copy is how the two drifted apart.
    from control_assert import ALLOWED_RE
    parity = [
        ('# no-signal allowed: AAA-ONE - a reason until 2099-01-01', 'AAA-ONE', '2099-01-01', None),
        ('  #   no-signal allowed: PALRAIL-ESC - no rail node to tap', 'PALRAIL-ESC', None, None),
        ('# no-signal allowed: IM-OVERLAY - a reason until 2026-12-15', 'IM-OVERLAY', '2026-12-15', None),
        ('# no-signal allowed: GAP-FS-REVOKE token=no-terminal-node - no terminal in the dump. Allowance until '
         '2026-12-18', 'GAP-FS-REVOKE', '2026-12-18', 'no-terminal-node'),
    ]
    for line, want_id, want_until, want_token in parity:
        m = ALLOWED_RE.match(line)
        got_id = m.group('id') if m else None
        got_until = allowance_until(m.group('reason') if m else '')
        got_token = m.group('token') if m else None
        ok = got_id == want_id and got_until == want_until and got_token == want_token
        say('%-58s %s (%r, %r, %r)' % ('parity with control_assert.ALLOWED_RE', 'ok' if ok else 'WRONG',
                                         got_id, got_until, got_token))
        if not ok:
            fails += 1
    # THE SENTENCE, NOT THE COUNT. Every case above computes `1 if problems else 0`, so a problem line can say anything
    # at all and the suite stays green. This is the reader the GATE uses, and it had no two-date case at all: a
    # declaration naming two dates must produce a line that NAMES BOTH and does not claim the declaration has no reason.
    sp = os.path.join(d, 'twodate.sh')
    rp = os.path.join(d, 'twodate.md')
    with open(sp, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\nres() { :; }\nres TWODATE-ONE "feature" 1 "evidence"\n'
                '# no-signal allowed: TWODATE-ONE - the earlier allowance until 2026-12-10 was too tight. '
                'Allowance until 2026-12-15\n')
    with open(rp, 'w', encoding='utf-8') as f:
        f.write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n')
    problems, _notes = check(sp, rp)
    # EQUALITY, NOT SUBSTRINGS - see the same case in allowance_entry_check: a conjunction lets a message keep the id and
    # the dates, avoid the one phrase that was pinned, and lie in a clause nobody pinned.
    want_line = ('TWODATE-ONE is marked no-signal allowed but it names two different dates, '
                 '2026-12-10 and 2026-12-15, so it does not say when the allowance ends')
    named = problems == [want_line]
    say('%-58s %s  %s' % ('a two-date declaration says exactly why it is refused',
                            'ok' if named else 'WRONG', 'the sentence is the verdict a person reads'))
    if not named:
        fails += 1
        for p in problems:
            print('    %s' % p)
    if fails:
        print('allowance_check self-test: %d of %d case(s) wrong' % (fails, total))
        return 1
    print('allowance_check self-test: %d of %d cases as expected' % (total, total))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--script')
    ap.add_argument('--results')
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--unbought', action='store_true',
                    help='print only the NO-SIGNAL rows no live declaration buys, and exit 1 if there are any')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.script or not a.results:
        print('allowance_check: --script and --results are both required (or --self-test)')
        return 1
    if a.unbought:
        # THE EXIT'S OWN QUESTION, ANSWERED BY THE SAME GRAMMAR. A tail that asked for the full check would exit 2 over a
        # declaration problem that is not a measurement problem, and a tail that grepped the declarations itself would be
        # the second reader this file exists to prevent.
        for label, path in (('script', a.script), ('ledger', a.results)):
            if not os.path.isfile(path):
                print('allowance_check: cannot read the %s it was handed: %s does not exist, so nothing here was '
                      'checked - this is a subject problem in the caller, not a verdict on a row' % (label, path))
                return 1
        missing = unbought(a.script, a.results)
        for rid, why in missing:
            print('allowance_check: NO-SIGNAL row %s is not bought: %s' % (rid, why))
        if missing:
            return 1
        print('allowance_check: every NO-SIGNAL row of %s is bought by its own declaration, in date'
              % os.path.basename(a.script))
        return 0
    try:
        problems, notes = check(a.script, a.results)
    except OSError as e:
        # Belt and braces: check() answers for a missing file, and this catches anything else that cannot be read
        # (permissions, a directory, a bad encoding) with the same prefix, so no path out of this script prints a
        # failure the aggregate cannot quote.
        print('allowance_check: cannot read what it was handed: %s' % e)
        return 1
    for n in notes:
        print('note: %s' % n)
    for p in problems:
        print('allowance_check: %s' % p)
    if problems:
        return 1
    print('allowance_check: every NO-SIGNAL row of %s is declared by its own id, and every declaration is in date'
          % os.path.basename(a.script))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
