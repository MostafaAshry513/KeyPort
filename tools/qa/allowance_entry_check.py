#!/usr/bin/env python3
"""The script's allowance line and the entry's gap are two records of one fact. This reds when they disagree.

WHY THIS EXISTS
  A NO-SIGNAL row is tolerated in two places at once, and until now nothing compared them.

  The script carries `# no-signal allowed: <ID> - <reason>. Allowance until <YYYY-MM-DD>`, which is what the
  aggregate in qa-full-gate.yml reads (the ALLOW column, and the NS>0/AL=0 red at :437) and what control_assert
  reads in a leg. gate_entry.json carries the same gap as rows.no_signal_ids plus review_by, which is what
  gate_entry_check reads and what a person reads when they ask what is uncovered.

  Run 48718186345 showed what the split costs. The entry named GAP-FS-REVOKE with review_by 2026-12-18 and passed
  gate_entry_check; gap_rows.sh declared no allowance; the aggregate printed `gap_rows.sh | FAIL (NO-SIGNAL row with
  no allowance)` and the gate went red over a gap the entry had already recorded and dated. One fact, two files, one
  of them empty.

  The fix for that run is the declaration in the script. This is the reader that keeps the two from separating: when a
  script has a gap, the ids and the date have to be the same on both sides, and a difference is named on both sides.

WHAT IT ENFORCES, and one direction it deliberately does not
  Red:
    - the entry records a gap id the script does not declare (the aggregate reds, so the two disagree);
    - NO LONGER A RED: the script declares ids the entry's gap does not name. It was one, on the theory that an entry
      with a gap must account for every declaration, and pty_rows proved that theory wrong on 2026-12-20: the script
      declares allowances for ten rows and one of them fired, so the entry naming one and not the nine says what
      happened. THE SET THIS CHECK COMPARES IS THE FIRED SET, not the declared set - an allowance is a permission, and
      a permission that is not spent is neither required in the entry nor forbidden by it. What stays a red is the
      other direction, an entry naming a gap the script never declared, because that gap is invisible to the aggregate.
      THE RULE IS TWO-WAY, AND THIS FILE ONLY OWNS ONE SIDE OF IT. The other side - an entry naming a declared row the
      run did not fire - is checked where the ledger is: gate_entry_check compares the entry's no_signal_ids with the
      run's own set and reds "names gap row(s) X but run N measured nothing on Y" when they differ, which is set
      equality and therefore catches a named-but-unfired id as well as an unnamed-but-fired one. This file has no ledger
      and cannot check it; saying "printed, not required" here was imprecise, and it is corrected here so a reader does
      not conclude the second direction is unguarded;
    - the declaration's `until` and the entry's review_by are not the same date;
    - an entry gap whose declaration carries no `until`, or whose entry carries no review_by;
    - a declaration with no reason, or an entry gap recorded with no id at all.
  Not a red, and named in the output instead:
    - a script that declares an allowance and whose entry records no gap. That is the ordinary healthy shape, not a
      disagreement: a declaration is a standing tolerance, and an entry's gap is what one certifying run measured. A
      row that was exercised and passed leaves a declaration with nothing in the entry to match it. pal_rail_rows.sh
      (PALRAIL-ESC, PALRAIL-IME411) and ime_overlay_rows.sh (IM-OVERLAY) are exactly that on 2026-12-11, and a reader
      that red them would red a green tree - the defect this whole suite exists to refuse.

USAGE
  allowance_entry_check.py [--entry tools/qa/gate_entry.json] [--scripts tools/qa]
  allowance_entry_check.py --self-test
"""
import argparse
import json
import os
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

from control_assert import (ALLOWED_RE, NO_SIGNAL_TOKENS, allowance_until, allowance_block,  # noqa: E402
                           allowance_conflict)  # one grammar, not a second copy

DEFAULT_ENTRY = os.path.join(HERE, 'gate_entry.json')
DEFAULT_SCRIPTS = HERE


def declarations(path):
    """({id: until-or-None}, {id: token-or-None}, [(id, why)]) from a script's own comments.

    The token is what the declaration says the row refused FOR. It is carried separately from the date because the two
    answer different questions - when the tolerance ends, and what it is a tolerance of - and the entry records the same
    two facts from the other side.
    """
    out, tokens, unexplained = {}, {}, []
    if not os.path.isfile(path):
        return out, tokens, unexplained
    # A DECLARATION IS A PARAGRAPH. This read one line at a time, so a date on the declaration's fourth comment line was
    # invisible and a dated allowance was compared as an undated one - caret_rows.sh's F08-RUN is exactly that shape.
    lines = open(path, encoding='utf-8', errors='replace').read().splitlines()
    for i in range(len(lines)):
        m = ALLOWED_RE.match(lines[i])
        if not m:
            continue
        reason = (allowance_block(lines, i) or '').strip()
        conflict = allowance_conflict(reason)
        token = m.group('token')
        if token and token not in NO_SIGNAL_TOKENS:
            unexplained.append((m.group('id'), 'it declares the cause token %r, which is not one of the cause tokens a '
                                                'refusal can carry (%s)' % (token, ', '.join(NO_SIGNAL_TOKENS))))
        elif reason and conflict is None:
            out[m.group('id')] = allowance_until(reason)
            tokens[m.group('id')] = token
        elif not reason:
            unexplained.append((m.group('id'), 'it carries no reason: an exception has to say why'))
        else:
            unexplained.append((m.group('id'), 'it names two different dates, %s, so it does not say when the allowance '
                                            'ends' % ' and '.join(conflict)))
    return out, tokens, unexplained


def entry_gap(entry):
    """(ids, review_by, {id: token}) the entry records for one script.

    no_signal_token is read when the entry carries it and is empty when it does not. A run written from here on records
    one, but an entry written from a run that could not is not a disagreement: the checker reds a gap only when neither
    the entry nor the script's declaration names a cause, and a declaration-named cause the entry omits is a note.
    """
    rows = entry.get('rows') or {}
    ids = [str(i) for i in (rows.get('no_signal_ids') or [])]
    tokens = {str(k): v for k, v in (rows.get('no_signal_token') or {}).items()}
    uncoverable = [str(i) for i in (rows.get('no_signal_uncoverable') or [])]
    return ids, entry.get('review_by'), tokens, uncoverable


def check(entry_path=DEFAULT_ENTRY, scripts_dir=DEFAULT_SCRIPTS):
    """(problems, notes). An empty problems list is the only green."""
    problems, notes = [], []
    if not os.path.isfile(entry_path):
        return ['cannot read %s: with no entry there is nothing to compare a declaration with' % entry_path], notes
    try:
        with open(entry_path, encoding='utf-8') as f:
            doc = json.load(f)
    except ValueError as e:
        return ['%s is not JSON (%s)' % (entry_path, e)], notes
    entries = doc.get('entries')
    if not isinstance(entries, list):
        return ['%s has no entries list' % entry_path], notes

    dormant = []
    for e in entries:
        if not isinstance(e, dict):
            continue
        script = e.get('script')
        if not script:
            continue
        if e.get('deferred') is not None:
            notes.append('%s is deferred, so it has no pass for a declaration to agree with' % script)
            continue
        ids, review_by, entry_tokens, uncoverable = entry_gap(e)
        decl, decl_tokens, unexplained = declarations(os.path.join(scripts_dir, script))
        for d, why in unexplained:
            problems.append('%s declares an allowance for %s: %s' % (script, d, why))
        if not ids and not decl:
            continue
        if ids and not decl:
            problems.append('gate_entry.json records gap %s for %s with review_by %s and %s declares no '
                            '"# no-signal allowed:" line for it: the aggregate reads the script, so the entry\'s gap '
                            'is invisible to the gate and the run reds over a gap that is already recorded'
                            % (', '.join(sorted(ids)), script, review_by or 'unset', script))
            continue
        if decl and not ids:
            dormant.append('%s declares %s and its entry records no gap, so the tolerance was not needed by the '
                           'certifying run' % (script, ', '.join(sorted(decl))))
            continue
        # THE FIRED SET, NOT THE DECLARED SET. The entry is written from one run, so the ids it names are the rows that
        # refused IN THAT RUN; the script's declarations are permissions, one per row that may refuse, and a permission
        # nobody spent says nothing about the run. The red is therefore one direction only: an entry naming a gap the
        # script does not declare, because the aggregate reads the script and would not see it. A declaration the run
        # did not fire is printed, never required - requiring it is what made pty_rows (ten declared, one fired) a
        # disagreement it was not.
        only_entry = sorted(set(ids) - set(decl))
        only_script = sorted(set(decl) - set(ids))
        if only_entry:
            problems.append('%s and gate_entry.json disagree about which rows are the gap: the entry names %s, the '
                            'script declares %s; the entry names %s and the script does not declare it'
                            % (script, ', '.join(sorted(ids)) or 'none', ', '.join(sorted(decl)) or 'none',
                               ', '.join(only_entry)))
            continue
        if only_script:
            notes.append('%s declares an allowance for %s and the run this entry was written from did not fire it: an '
                         'allowance that is not spent is neither required in the entry nor forbidden by it'
                         % (script, ', '.join(only_script)))
            continue
        if not review_by:
            problems.append('%s records gap %s with no review_by while the script dates its allowance: one side has '
                            'an expiry and the other has none' % (script, ', '.join(sorted(ids))))
            continue
        for rid in sorted(ids):
            until = decl[rid]
            if until is None:
                problems.append('%s declares its allowance for %s with no "until" and the entry reviews that gap on '
                                '%s: an undated exemption outlives the date a person set' % (script, rid, review_by))
            elif until != review_by:
                problems.append('%s declares its allowance for %s until %s and gate_entry.json reviews that gap on '
                                '%s: one gap, two dates, and whichever file a reader opens tells them a different '
                                'story' % (script, rid, until, review_by))
        # THE TOKEN, COMPARED WHERE THE DATE IS COMPARED. A live allowance names the cause it tolerates and the run
        # records the cause the row refused for. When both sides name one and they differ, the tolerance is being spent
        # on a refusal nobody reviewed - the row is still allowed to be unmeasured, but not for the reason it is
        # unmeasured now - and that is a red while the allowance is live, not a note.
        for rid in sorted(ids):
            want = entry_tokens.get(rid)
            have = decl_tokens.get(rid)
            if want and have and want != have:
                problems.append('%s declares an allowance for %s until %s for the cause %s, and the run it was granted '
                                'against refused that row for %s: the allowance is live for a cause that is not the one '
                                'the row is spending it on' % (script, rid, decl.get(rid) or review_by, have, want))
            elif want and not have:
                notes.append('%s: the run refused %s for %s and the declaration names no token, so the allowance does '
                             'not say which cause it tolerates' % (script, rid, want))
            elif have and not want:
                notes.append('%s: the declaration names the cause %s for %s and the entry records none, so the two '
                             'sides are not yet comparable on the cause' % (script, have, rid))
        # A HARNESS FAULT IS NEVER COVERABLE, WHATEVER THE DECLARATION SAYS. The shell-fault net and the evidence-missing
        # path in lib/row_cells.inc.sh write NO-SIGNAL rows that no cause token describes, so an allowance over one would
        # be a tolerance for a lost instrument rather than for a row that cannot be measured. A tokenless cell from an
        # older run is NOT this case and is not a red: it is unknown, and it stays a note.
        for rid in sorted(set(ids) & set(uncoverable)):
            problems.append('%s declares an allowance for %s, and the run it was granted against wrote that row as a '
                            'harness fault (its cell names the instrument, not one of the named causes): an allowance '
                            'cannot cover a lost instrument, and this one has to stay red until a run measures the row'
                            % (script, rid))
        # THE TOKEN IS REQUIRED OF THE RUN, AND THE RED IS RESERVED FOR A GAP NOBODY EXPLAINS. A NO-SIGNAL row says the
        # evidence is missing; something has to say WHAT was missing, or the allowance it grants cannot be compared with
        # the refusal it tolerates and the next run can spend it on a different cause. A run that has already happened
        # cannot be made to have recorded a token after the fact, and the entry cannot carry a cause the run never wrote:
        # qa_touch.sh's TT4 refused at 09458a7d with "no tap was made: <why>" and no token, the row-side token landed
        # after it, so the entry is accurate as it stands and the declaration's cause is the only record of it. That is
        # the note above, not a red. When NEITHER side names a cause, nothing anywhere says what was missing, and that is
        # the red. Uncoverable ids are exempt because they are a harness fault and no allowance may cover them at all,
        # which the rule above already enforces.
        for rid in sorted(set(ids) - set(uncoverable) - set(entry_tokens)
                       - {r for r, t in decl_tokens.items() if t}):
            problems.append('%s records %s as NO-SIGNAL and names no cause token: a NO-SIGNAL row has to say what was '
                            'missing, and an allowance over it cannot be compared against a cause nobody recorded'
                            % (script, rid))
        if all(decl.get(r) == review_by for r in ids):
            notes.append('%s: %s, declared until %s and reviewed on %s - the same date on both sides'
                         % (script, ', '.join(sorted(ids)), review_by, review_by))
    for n in dormant:
        notes.append('dormant: %s' % n)
    return problems, notes


# ---------------------------------------------------------------- self-test

# name, entry script, entry rows.no_signal_ids, entry review_by, the script's declaration text, want, why
SELF_TEST_CASES = [
    ('one gap, declared with the same date', 'a_rows.sh', ['AAA-ONE'], '2026-12-18',
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 0,
     'the ordinary case: one gap, one declaration, one date'),
    ('the entry reviewed a day later than the script allows', 'a_rows.sh', ['AAA-ONE'], '2026-12-19',
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 1,
     'MUTATION: the entry moved forward and the script did not'),
    ('the entry reviewed a day earlier than the script allows', 'a_rows.sh', ['AAA-ONE'], '2026-12-17',
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 1,
     'MUTATION: the script moved forward and the entry did not'),
    ('the declared id flipped', 'a_rows.sh', ['AAA-ONE'], '2026-12-18',
     '# no-signal allowed: AAA-TWO - the revoke was not measured. Allowance until 2026-12-18\n', 1,
     'MUTATION: a declared id that is not the entry\'s gap'),
    ('the entry gap id flipped', 'a_rows.sh', ['AAA-TWO'], '2026-12-18',
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 1,
     'MUTATION: an entry gap the script does not declare'),
    ('the entry records a gap and the script is silent', 'a_rows.sh', ['AAA-ONE'], '2026-12-18',
     '# nothing declared here\n', 1,
     'run 48718186345: the entry names a gap the aggregate cannot see'),
    ('one of two declarations fired, and only the fired one is required', 'a_rows.sh', ['AAA-ONE'], '2026-12-18',
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n'
     '# no-signal allowed: AAA-TWO - a different row that may also refuse. Allowance until 2026-12-18\n', 0,
     'the pty_rows shape on 2026-12-20: ten declared, one fired, and the entry naming the one that fired'),
    ('the script declares and the entry records no gap', 'a_rows.sh', [], None,
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 0,
     'CONTROL: a standing tolerance the certifying run did not need is not a disagreement (pal_rail, ime_overlay)'),
    ('an undated declaration against a dated entry', 'a_rows.sh', ['AAA-ONE'], '2026-12-18',
     '# no-signal allowed: AAA-ONE - the revoke was not measured\n', 1,
     'an undated exemption doing work next to a date a person set'),
    ('a dated declaration against an entry with no review_by', 'a_rows.sh', ['AAA-ONE'], None,
     '# no-signal allowed: AAA-ONE - the revoke was not measured. Allowance until 2026-12-18\n', 1,
     'the other half of the same disagreement'),
    ('two gaps, one declared', 'a_rows.sh', ['AAA-ONE', 'AAA-TWO'], '2026-12-18',
     '# no-signal allowed: AAA-ONE - one until 2026-12-18\n', 1,
     'the entry counts two and the script tolerates one'),
    ('a declaration with no reason', 'a_rows.sh', [], None,
     '# no-signal allowed: AAA-ONE\n', 1,
     'an exception nobody had to explain is not an allowance'),
]


def self_test():
    d = tempfile.mkdtemp(prefix='allowance-entry-selftest-')
    fails = 0
    # THE TOTAL IS COUNTED AS THE ASSERTIONS PRINT, NOT KEPT BY HAND. This reported "15 of 15" while printing 21
    # assertion lines: the total was len(SELF_TEST_CASES) + 4, a constant that the two cases added last did not bump, so
    # two assertions ran and were never counted and the number had been four short before that. A count that does not
    # measure what it claims is the defect this cycle keeps removing, and it does not get an exemption for being the
    # self-test's own footer.
    total = 0

    def say(line):
        nonlocal total
        print(line)
        total += 1
    for i, (name, script, ids, review_by, body, want, why) in enumerate(SELF_TEST_CASES):
        sp = os.path.join(d, script)
        with open(sp, 'w', encoding='utf-8') as f:
            f.write('#!/usr/bin/env bash\nres() { :; }\nres AAA-ONE "feature" 1 "evidence"\n'
                    'res AAA-TWO "feature" 1 "evidence"\n' + body)
        # THE FIXTURE ENTRY NAMES A CAUSE FOR EVERY GAP, because the token is a required field now: a case that left it
        # out would be asserting the missing-token rule in every one of the fifteen rows instead of the rule it names.
        entry = {'script': script, 'rows': {'pass': 1, 'manual': 0, 'fail': 0, 'no_signal': len(ids),
                                            'no_signal_ids': ids,
                                            'no_signal_token': {i: 'no-prompt' for i in ids}}}
        if review_by:
            entry['review_by'] = review_by
        ep = os.path.join(d, 'gate_entry_%d.json' % i)
        with open(ep, 'w', encoding='utf-8') as f:
            json.dump({'entries': [entry]}, f)
        problems, _notes = check(ep, d)
        got = 1 if problems else 0
        ok = got == want
        say('%-58s %s (exit %d, want %d)  %s' % (name[:58], 'ok' if ok else 'WRONG', got, want, why))
        if not ok:
            fails += 1
            for p in problems:
                print('    %s' % p)
    # THE SENTENCE, NOT THE COUNT. Every case above computes `1 if problems else 0`, so a problem line can say anything
    # at all and the suite stays green - proved by mutation: the pre-fix consumer that printed the id as a raw tuple and
    # claimed "with no reason" about a declaration that had one left this suite at 14 of 14. A declaration with two dates
    # must produce a line that NAMES BOTH DATES and does not claim the declaration has no reason.
    sp = os.path.join(d, 'twodate_rows.sh')
    with open(sp, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: TWODATE-ONE - the earlier allowance until 2026-12-10 was too tight. '
                'Allowance until 2026-12-15\n')
    ep = os.path.join(d, 'gate_entry_twodate.json')
    with open(ep, 'w', encoding='utf-8') as f:
        json.dump({'entries': [{'script': 'twodate_rows.sh', 'rows': {'no_signal': 0, 'no_signal_ids': []}}]}, f)
    problems, _notes = check(ep, d)
    # EQUALITY, NOT FOUR SUBSTRINGS. The inputs are fixed and the message is fixed, so the exact line is what to assert:
    # a conjunction of substrings let a message keep the id and both dates, avoid the literal phrase "with no reason",
    # and still lie in a clause nobody pinned - "...so it does not say when the allowance ends, which is acceptable"
    # stayed green. The class of defect is a wrong sentence; the assertion has to be the sentence.
    want_line = ('twodate_rows.sh declares an allowance for TWODATE-ONE: it names two different dates, '
                 '2026-12-10 and 2026-12-15, so it does not say when the allowance ends')
    named = problems == [want_line]
    say('%-58s %s  %s' % ('a two-date declaration says exactly why it is refused',
                            'ok' if named else 'WRONG', 'the sentence is the verdict a person reads'))
    if not named:
        fails += 1
        for p in problems:
            print('    %s' % p)
    # THE TOKEN, WHICH IS THE HALF THE DATE CANNOT CARRY. A date says how long a tolerance lasts; the token says what
    # it tolerates. A live allowance spent on a different cause than the one the row refuses for is a tolerance nobody
    # reviewed, and it has to red while it is live - so each of these three cases asserts the exact line, not a count.
    tok = os.path.join(d, 'token_rows.sh')
    with open(tok, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: AAA-ONE token=%s - the row never reached a prompt. Allowance until 2026-12-18\n'
                % 'no-prompt')

    def token_case(label, entry_token, want_problems, want_why):
        ep = os.path.join(d, 'gate_entry_%s.json' % label.replace(' ', '_'))
        rows = {'pass': 1, 'manual': 0, 'fail': 0, 'no_signal': 1, 'no_signal_ids': ['AAA-ONE']}
        if entry_token is not None:
            rows['no_signal_token'] = {'AAA-ONE': entry_token}
        with open(ep, 'w', encoding='utf-8') as f:
            json.dump({'entries': [{'script': 'token_rows.sh', 'rows': rows, 'review_by': '2026-12-18'}]}, f)
        got, _notes = check(ep, d)
        ok = got == want_problems
        say('%-58s %s  %s' % (label[:58], 'ok' if ok else 'WRONG', want_why))
        if not ok:
            for p in got:
                print('    %s' % p)
        return ok

    if not token_case('the allowance and the run name the same cause', 'no-prompt', [],
                      'the ordinary case: one gap, one cause, one date'):
        fails += 1
    if not token_case('the allowance is live for a cause the row no longer refuses for', 'no-terminal-node',
                      ['token_rows.sh declares an allowance for AAA-ONE until 2026-12-18 for the cause no-prompt, and '
                       'the run it was granted against refused that row for no-terminal-node: the allowance is live '
                       'for a cause that is not the one the row is spending it on'],
                      'run 49407280567: a false refusal and a real gap printed the same sentence'):
        fails += 1
    # A TOKEN NOBODY CAN READ IS REFUSED WHERE IT IS WRITTEN. The declaration names a cause outside the cause set, and the
    # entry records no gap, so the only line is the refusal itself.
    bad = os.path.join(d, 'bad_token_rows.sh')
    with open(bad, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: AAA-ONE token=looked-fine-to-me - the row never reached a prompt. '
                'Allowance until 2026-12-18\n')
    ep = os.path.join(d, 'gate_entry_bad_token.json')
    with open(ep, 'w', encoding='utf-8') as f:
        json.dump({'entries': [{'script': 'bad_token_rows.sh', 'rows': {'no_signal': 0, 'no_signal_ids': []}}]}, f)
    got, _notes = check(ep, d)
    # THE EXPECTATION IS BUILT FROM THE SET, NOT TYPED BESIDE IT - the lesson control_assert.py:1002 already records.
    # This listed the seven tokens by hand, so adding 'command-absent' to NO_SIGNAL_TOKENS turned the case red while the
    # reader was right: the suite then reported a self-test that cannot pass, which is a finding about the fixture rather
    # than about the vocabulary it was written to guard.
    want_line = ("bad_token_rows.sh declares an allowance for AAA-ONE: it declares the cause token 'looked-fine-to-me', "
                 "which is not one of the cause tokens a refusal can carry (%s)" % ', '.join(NO_SIGNAL_TOKENS))
    ok = got == [want_line]
    say('%-58s %s  %s' % ('a cause token outside the cause set is refused', 'ok' if ok else 'WRONG',
                            'an open vocabulary is a sentence again'))
    if not ok:
        fails += 1
        for p in got:
            print('    %s' % p)
    # THE SUBJECT THAT IS NOT THERE. A judge with no entry to read must name the path it could not read, not raise.
    problems, _notes = check(os.path.join(d, 'no-such-entry.json'), d)
    named = len(problems) == 1 and 'no-such-entry.json' in problems[0]
    say('%-58s %s  %s' % ('entry that does not exist names itself', 'ok' if named else 'WRONG',
                            'a red that cannot say what it read is not a verdict'))
    if not named:
        fails += 1
        for p in problems:
            print('    %s' % p)
    # A HARNESS FAULT IS NEVER COVERABLE, AND A TOKENLESS OLDER CELL IS NOT A FAULT. Both outcomes have to be distinct in
    # the output, so this asserts the red for the first and requires the second to stay green with a note.
    unc = os.path.join(d, 'harness_fault_rows.sh')
    with open(unc, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: AAA-ONE - the row cannot measure this. Allowance until 2026-12-18\n')
    ep = os.path.join(d, 'gate_entry_harness_fault.json')
    with open(ep, 'w', encoding='utf-8') as f:
        json.dump({'entries': [{'script': 'harness_fault_rows.sh', 'review_by': '2026-12-18',
                                'rows': {'no_signal': 1, 'no_signal_ids': ['AAA-ONE'],
                                         'no_signal_uncoverable': ['AAA-ONE']}}]}, f)
    got, notes = check(ep, d)
    want_line = ('harness_fault_rows.sh declares an allowance for AAA-ONE, and the run it was granted against wrote '
                 'that row as a harness fault (its cell names the instrument, not one of the named causes): an allowance '
                 'cannot cover a lost instrument, and this one has to stay red until a run measures the row')
    ok = got == [want_line]
    say('%-58s %s  %s' % ('an allowance cannot cover a harness fault', 'ok' if ok else 'WRONG',
                            'a lost instrument is not a row that cannot be measured'))
    if not ok:
        fails += 1
        for p in got:
            print('    %s' % p)
    # THE FIELD IS REQUIRED NOW, SO A GAP WITH NO CAUSE IS A RED. Before the flip this case asserted a note, because an
    # older run cannot be made to have recorded a token after the fact; both entries were refreshed from runs that do
    # record one, so the requirement is real and the older-cell allowance is gone.
    ep = os.path.join(d, 'gate_entry_no_token.json')
    with open(ep, 'w', encoding='utf-8') as f:
        json.dump({'entries': [{'script': 'harness_fault_rows.sh', 'review_by': '2026-12-18',
                                'rows': {'no_signal': 1, 'no_signal_ids': ['AAA-ONE']}}]}, f)
    got, notes = check(ep, d)
    want_line = ('harness_fault_rows.sh records AAA-ONE as NO-SIGNAL and names no cause token: a NO-SIGNAL row has to '
                 'say what was missing, and an allowance over it cannot be compared against a cause nobody recorded')
    ok = got == [want_line]
    say('%-58s %s  %s' % ('a gap with no cause token is refused', 'ok' if ok else 'WRONG',
                          'the token is a required field, not a note'))
    if not ok:
        fails += 1
        print('    problems %r notes %r' % (got, notes))
    # AND THE OTHER DIRECTION, WHICH IS qa_touch.sh's TT4 IN THIS TREE: the run wrote no token, the declaration names the
    # cause, so the record is accurate as it stands and the two sides are a note rather than a disagreement. Without this
    # case the rule had one direction only and it red the one entry in the tree that could not satisfy it.
    sp = os.path.join(d, 'declared_cause_rows.sh')
    with open(sp, 'w', encoding='utf-8') as f:
        f.write('#!/usr/bin/env bash\n'
                '# no-signal allowed: AAA-ONE token=no-prompt - the row never reached a prompt. Allowance until 2026-12-18\n')
    ep = os.path.join(d, 'gate_entry_declared_cause.json')
    with open(ep, 'w', encoding='utf-8') as f:
        json.dump({'entries': [{'script': 'declared_cause_rows.sh', 'review_by': '2026-12-18',
                                'rows': {'no_signal': 1, 'no_signal_ids': ['AAA-ONE']}}]}, f)
    got, notes = check(ep, d)
    want_note = ('declared_cause_rows.sh: the declaration names the cause no-prompt for AAA-ONE and the entry records '
                 'none, so the two sides are not yet comparable on the cause')
    ok = got == [] and want_note in notes
    say('%-58s %s  %s' % ('a gap the declaration names and the entry cannot', 'ok' if ok else 'WRONG',
                          'a run cannot be made to have recorded a token after the fact'))
    if not ok:
        fails += 1
        print('    problems %r notes %r' % (got, notes))
    # PARITY WITH THE GRAMMAR THE LEG USES, so this reader and control_assert cannot drift either.
    # The third row is the token clause: the grammar has to read it, and the two readers have to agree about what the
    # reason is once a clause sits in front of it.
    for line, want_id, want_until, want_token in [
            ('# no-signal allowed: AAA-ONE - a reason until 2099-01-01', 'AAA-ONE', '2099-01-01', None),
            ('  #   no-signal allowed: PALRAIL-ESC - no rail node to tap', 'PALRAIL-ESC', None, None),
            ('# no-signal allowed: AAA-ONE token=no-prompt - a reason until 2099-01-01', 'AAA-ONE', '2099-01-01',
             'no-prompt')]:
        m = ALLOWED_RE.match(line)
        got_id = m.group('id') if m else None
        got_until = allowance_until(m.group('reason') if m else '')
        got_token = m.group('token') if m else None
        ok = (got_id, got_until, got_token) == (want_id, want_until, want_token)
        say('%-58s %s (%r, %r, %r)' % ('parity with control_assert.ALLOWED_RE', 'ok' if ok else 'WRONG',
                                         got_id, got_until, got_token))
        if not ok:
            fails += 1
    if fails:
        print('allowance_entry_check self-test: %d of %d case(s) wrong' % (fails, total))
        return 1
    print('allowance_entry_check self-test: %d of %d cases as expected' % (total, total))
    return 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--entry', default=DEFAULT_ENTRY)
    ap.add_argument('--scripts', default=DEFAULT_SCRIPTS)
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    try:
        problems, notes = check(a.entry, a.scripts)
    except OSError as e:
        print('allowance_entry_check: cannot read what it was handed: %s' % e)
        return 1
    for n in notes:
        print('note: %s' % n)
    for p in problems:
        print('allowance_entry_check: %s' % p)
    if problems:
        return 1
    # THE COUNT IS OF GAPS, NOT OF LINES, AND IT IS READ BACK FROM THE NOTES THAT SAY SO. This counted non-dormant
    # notes, so the day a second note per gap was added - the cause-token note - a tree with one gap printed
    # "2 gap(s)". The ids are taken from the covered note itself, which is the only note that states a gap and its date
    # agree, so the number is the ids and not the lines.
    gaps = sorted({rid.strip()
                   for n in notes if n.endswith('- the same date on both sides')
                   for rid in n.split(': ', 1)[1].split(', declared until', 1)[0].split(', ')})
    print('allowance_entry_check: %d gap(s) recorded by an entry, each declared by its own script with the same date; '
          '%d script(s) dormant' % (len(gaps), len([n for n in notes if n.startswith('dormant:')])))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
