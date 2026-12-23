#!/usr/bin/env python3
"""Which row scripts write a ledger that cannot say which build it measured.

WHY THIS EXISTS
    tools/qa/lib/provenance.inc.sh exists for exactly this and says so in its own header: on 2026-12-13 a nine-row
    certificate had to be checked against sixteen artifacts forwarded by hand, because none of the four ledgers named the
    product sha or the build run. The helper writes one line at the top of a ledger - "Tested build: product <sha>, build
    run <id>, harness <sha>, run <id>" - and names a missing QA_PRODUCT_SHA as a gap instead of leaving it blank.

    The helper only helps the scripts that source it. On 2026-12-16 the tree has 72 scripts under tools/qa that emit rows
    and 10 that source it, so 62 row scripts can only ever produce a ledger whose reader cannot tell which apk was on the
    device. That is the "an absent input read as a pass" shape one level above the rows: the row is complete and the
    identity of its subject is missing.

WHY THE POPULATION IS THE SCRIPT AND NOT THE WORKFLOW
    A first version asked the workflow instead, and it misnamed nineteen jobs: a row script named as an ARGUMENT to
    row_population_check.py --script, or in a shard's EXPECTED list, or in a JSON map, is not an invocation, and the jobs
    that really run rows do it through a shared runner the run line never names. A grep for a script name cannot tell a
    mention from a call, so this check reads the one thing it can read without ambiguity: whether the row-emitting script
    sources the helper.

WHAT IT REFUSES
    A script under tools/qa that emits rows (calls res/resn/resm) and does not source lib/provenance.inc.sh.

    REPORT-ONLY by default: the 62 are existing debt, and a red that means "work in progress" is a red people learn to
    ignore. --fail makes it a gate, which is main's call after the freeze; the value of gating is that a NEW row script
    cannot land without it.

USAGE
    tools/qa/provenance_gap_check.py             list the row scripts that cannot name their build (exit 0)
    tools/qa/provenance_gap_check.py --fail      exit 1 when any exists
    tools/qa/provenance_gap_check.py --self-test prove it reds on each shape
"""
import glob
import os
import re
import sys

# TWO WAYS A SCRIPT EMITS A ROW, AND THE SECOND WAS INVISIBLE UNTIL 18 DEC. The first is the shared emitter: a call to
# res/resn/resm followed by a row id. The second is a script that writes the row line itself - a printf or echo of a
# pipe-delimited line into the ledger - which is what ime_overlay_rows.sh does through its own row() function. A
# population of only the first kind reported a subset as if it were the whole set: the check said "30 scripts cannot name
# their build" while a script that writes rows by hand was never counted at all.
#
# AND THE MATCHER IS A COMMAND POSITION, NOT THE START OF A LINE (23 DEC). `^\s*res` saw only a row written as its own
# statement. `want TSPRE && res TSPRE ...` in accept_rows.sh, `*)    resn ANR-STALL ...` in anr_stall_cell.sh and the
# hand-written `r() { ... echo "| $1 | ..." >> "$OUT/results.md"; }` in qa_release.sh were all read as non-emitters, so
# the check never asked whether those scripts name their build: 79 row call sites in 27 files were outside the
# population, and six scripts were counted as writing no rows at all. The matcher reads a row call wherever a command can
# start - the line, or after && || ; { ( then do, or a case arm's ).
#
# WHAT IT STILL DOES NOT COUNT, and each of these is a self-test case rather than a paragraph: a call in a comment
# (proof.inc.sh documents the shape and the check read the comment as a call); a call inside a quoted string, which is a
# fixture payload printed into another script (doc_rows_check_selftest.sh does exactly that); and a call on the same line
# as a function definition, which is a wrapper (`res_sel() { want "$1" && res "$@"; }`) or a fixture body
# (verdict_selftest's `t_pass() { res F01 ... }`), not a row this script writes at its own level. A row written by a
# function the script defines IS still counted for the hand-written form, because that is how qa_release.sh writes every
# row it has - so the function-line skip applies to the emitter call, and to the hand-written form only in a *_selftest.
#
# WHAT IT STILL CANNOT SEE, stated because a checker that names its blind spot is worth more than one that reads zero: a
# row assembled somewhere this file cannot see - a row written by a function sourced from lib/ (the caller names the
# helper, not the write), a row built in a python heredoc, or a ledger written to a variable and appended later. Those
# scripts are counted as non-emitters, so they are silent here; the number is a floor, not a census.
COMMAND_POSITION = r'(?:^|[;&|({]|\bthen\b|\bdo\b|\))'
EMITS = re.compile(COMMAND_POSITION + r'\s*res(?:n|m)?\s+[A-Z0-9"\']', re.M)
EMITS_ROW = re.compile(COMMAND_POSITION + r'\s*(?:echo|printf)\b[^\n]*\|[^\n]*>>\s*"?\$\{?OUT\}?/results\.md', re.M)
FUNC_LINE = re.compile(r'[A-Za-z_][\w-]*\(\)\s*\{')
HELPER = 'provenance.inc.sh'


SELF_STAMPS = re.compile(r'Tested build:', re.M)


def strip_comments(body):
    """The script with comment text removed, so a documented shape cannot be read as a call.

    A `#` starts a comment only at the start of a word: `$#` and `${#x}` keep theirs.
    """
    return re.sub(r'(^|\s)#[^\n]*', r'\1', body, flags=re.M)


def strip_quotes(body):
    """The script with quoted strings emptied, so a fixture payload cannot be read as a call.

    The call NAME is never inside the quotes, so emptying them loses no real call: `res X "a row" 1 "e"` survives as
    `res X "" 1 ""` and still matches. Only the hand-written form is matched on unquoted text, because its ledger path
    is itself inside quotes.
    """
    return re.sub(r'"[^"]*"', '""', re.sub(r"'[^']*'", "''", body))


def _row_call(rx, text, skip_function_lines):
    """The first match of rx that is not the body of a function defined on its own line."""
    for m in rx.finditer(text):
        # THE MATCH MAY BE THE BRACE ITSELF OR A LATER `||` IN THE SAME BODY, so the head runs from the start of the line
        # through the matched character and any definition on that line before it makes the call a body: both
        # `t_pass() { res ...` and `t_toast() { proof_ok toast '' || resn ...` are fixtures, and a row written after a
        # definition that has already closed on the same line is the price of reading this without a shell parser.
        if skip_function_lines and FUNC_LINE.search(text[text.rfind('\n', 0, m.start()) + 1:m.start() + 1]):
            continue
        return m
    return None


def emits_rows(body, path=''):
    """True when the script writes a row, by the shared emitter or by hand. The one place the predicate lives."""
    plain = strip_comments(body)
    if _row_call(EMITS, strip_quotes(plain), True):
        return True
    return bool(_row_call(EMITS_ROW, plain, os.path.basename(path).endswith('_selftest.sh')))


def self_stamps(body):
    """True when the script writes its own "Tested build:" line instead of sourcing the helper.

    qa_matrix.sh does exactly that - it prints "Tested build: run <id>" at the head of its own ledger - so it NAMES its
    build without sourcing the helper, and counting it as a gap would report a script that already does the right thing as
    one that does not. The requirement is that a ledger can name its build; the helper is how most scripts do it, not the
    only way.
    """
    return bool(SELF_STAMPS.search(body))


def generates_fixtures(path, body):
    """True for a self-test that WRITES scripts containing a row line, rather than writing rows itself.

    row_guard_selftest.sh emits a printf whose text is itself a printf into results.md - a fixture, not a row - so it
    matched the hand-written pattern by carrying it inside a string. A file named *_selftest.sh that writes a shell body
    is a fixture writer and has no ledger of its own to stamp.
    """
    return os.path.basename(path).endswith('_selftest.sh') and ('printf "printf' in body or "printf 'printf" in body)


def gaps(root='.'):
    """Sorted [(script, emits_rows)] for row-emitting scripts that never source the provenance helper."""
    out = []
    for p in sorted(glob.glob(os.path.join(root, 'tools', 'qa', '*.sh'))):
        try:
            body = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if not emits_rows(body, p):
            continue
        # A SCRIPT THAT NAMES ITS OWN BUILD IS NOT A GAP, and a fixture writer has no ledger to name.
        if self_stamps(body) or generates_fixtures(p, body):
            continue
        # A COMPARISON, NOT `in`, SO THE HARNESS CAN BREAK IT. mutation_harness flips comparisons, and a membership test
        # is not one it can invert: the check would be carried as unbreakable debt and a reader could not tell whether
        # it measures anything. `count(HELPER) > 0` is the same predicate in a form that inverts, and the self-test's
        # three fixtures catch the inverted version.
        if body.count(HELPER) > 0:
            continue
        out.append(os.path.basename(p))
    return out


def report(names):
    for n in names:
        print('tools/qa/%s: emits rows and never sources lib/%s, so its ledger cannot name the build it measured'
              % (n, HELPER))
    print('provenance: %d row script(s) cannot name their build' % len(names))


def _fixtures():
    row = '#!/bin/sh\nres F00-X "a row" 1 "evidence"\n'
    hand = '#!/bin/sh\necho "| IM-OVERLAY | a row | PASS | e |" >> "$OUT/results.md"\n'
    hidden = '#!/bin/sh\nrow() { echo "| X | y |" >> "$OUT/results.md"; }\n'
    # THE FOUR SHAPES THE LINE-ANCHORED MATCHER COULD NOT SEE, and the three it must not start seeing.
    guarded = '#!/bin/sh\nwant TSPRE && res TSPRE "a row" 1 "e"\n'
    casearm = '#!/bin/sh\ncase "$R" in\n  *) resn X "a row" 0 "e" ;;\nesac\n'
    commented = '#!/bin/sh\n# proof_ok m "$M" || { resn F19 "$(reason)"; return; }\necho hi\n'
    printed = '#!/bin/sh\nprintf \'res MIDROW "d" 1 "e"\\n\' > "$d/rows.sh"\n'
    fixture_fn = '#!/bin/sh\nt_pass() { res F01 \'a feature\' 1 \'marker\'; }\n'
    return {
        'sources': (row + '. "$(dirname "$0")/lib/provenance.inc.sh"\n', 0),
        'silent': (row, 1),
        'not_a_row_script': ('#!/bin/sh\necho hi\n', 0),
        # THE KIND THAT WAS INVISIBLE: a row line written by hand rather than through res.
        'hand_written_row': (hand, 1),
        'hand_written_row_with_the_helper': (hand + '. "$(dirname "$0")/lib/provenance.inc.sh"\n', 0),
        # THE BLIND SPOT THAT WAS ASSERTED HERE AS PERMANENT IS NOW CLOSED: a row written by a function the script defines
        # is a row the script writes, and qa_release.sh writes every row it has that way. The case stays so that closing it
        # again would be caught.
        'row_written_inside_a_function': (hidden, 1),
        # NOT GAPS: a script that writes its own stamp.
        'self_stamped': (hand + 'printf "Tested build: run %s" "$B" >> "$OUT/results.md"\n', 0),
        # THE WIDENING, one case per shape, because a matcher that reads a command position has to prove it reads the
        # position and not just the word.
        'row_after_a_guard': (guarded, 1),
        'row_in_a_case_arm': (casearm, 1),
        'hand_written_row_in_a_function': (hidden, 1),
        # AND THE THREE IT MUST NOT COUNT: a shape in a comment, a shape printed into another script, and a fixture body
        # in a self-test - the last one written to a *_selftest.sh, which is where the exclusion applies.
        'row_only_in_a_comment': (commented, 0),
        'row_inside_a_printed_fixture': (printed, 0),
        'fixture_body_in_a_selftest_selftest': (fixture_fn, 0),
    }


def self_test():
    import shutil
    import tempfile
    fails = 0
    for name, (body, want) in _fixtures().items():
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, 'tools', 'qa'))
            name_on_disk = 'x_selftest.sh' if name.endswith('_selftest') else 'x_rows.sh'
            open(os.path.join(d, 'tools', 'qa', name_on_disk), 'w').write(body)
            got = len(gaps(d))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    print('provenance gap self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv[1:]:
        return self_test()
    names = gaps('.')
    report(names)
    return 1 if ('--fail' in argv[1:] and names) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
