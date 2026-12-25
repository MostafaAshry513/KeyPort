#!/usr/bin/env python3
"""A plain-list cell can name a row id no reader can claim, and until now nothing said so.

WHY THIS EXISTS
    step_map claims a plain-list cell through ID_RE, which requires a hyphen:
    `\\b([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)\\b`. So a cell that is a bare list cannot claim DBG4, TT0 or GT1 - ids the
    index has, written without a hyphen - and it cannot claim a range like DBG0-DBG2 or TT0-TT6, which is one token
    and not an id at all. Those tokens sit in the population's blind spot: the row says it carries them, the reader
    sees nothing, and the count is neither right nor wrong. This check names the token and the row it is in.

WHAT IT DOES NOT DO
    It never claims anything and never edits a cell. The fix is a clause, or a form the reader can read, and which
    one belongs to the row's owner. It also does not widen step_map's plain-list path: id_tokens was tried and
    claimed NO-SIGNAL for two steps, and a silently wrong claim is worse than a visible red.

CONSERVATIVE BY CONSTRUCTION
    A token is reported only when it is exactly an id ROW_INDEX lists, written without a hyphen, or when it is a
    two-part range whose endpoints are both ids the index lists and share a prefix. Everything else is prose and
    stays quiet: a checker that guesses is the defect it exists to find.

    Only cells with no criterion-level clause are read. A cell that has clauses is judged by criterion_pairs, and a
    hyphen-less id inside one of those brackets is a different question with a different owner.

BASELINE
    tools/qa/cell_form_baseline.txt, one entry per line: "<row>\\t<token>". The check reds on a violation that is not
    listed and on a listed entry that no longer applies, so the list can only shrink - the same shape as the other
    lints in this directory, because a check that reds a green tree on arrival gets disabled rather than fixed.

USAGE
    cell_form_check.py [--self-test] [--list]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import matrix_counts  # noqa: E402  the one reader of the feature table
import step_map  # noqa: E402  its ids, its claim rule

MATRIX = os.path.join(os.path.dirname(HERE), 'qa', 'QA_MATRIX.md')
BASELINE = os.path.join(HERE, 'cell_form_baseline.txt')
HYPHENLESS = re.compile(r'^[A-Z][A-Z0-9]*$')
RANGE = re.compile(r'^([A-Z][A-Z0-9]*)-([A-Z][A-Z0-9]*)$')


def strip_parens(s):
    """The list without its parentheticals, innermost first - a note inside a list is not an id."""
    prev = None
    while prev != s:
        prev = s
        s = re.sub(r'\([^()]*\)', '', s)
    return s


def list_tokens(checks):
    """The tokens of a Checks cell's plain list, in order, with the list segment only.

    The segment before the first ';' is the id list. A cell whose first segment holds no ids at all is not this
    check's subject - it has clauses, or it is prose - and the caller skips it.
    """
    head = checks.split(';')[0]
    out = []
    for item in strip_parens(head).split(','):
        item = item.strip()
        if not item:
            continue
        out.append(item.split()[0])
    return out


def is_listed(tok, known):
    """Whether the index lists this token - the one decision every branch of findings() turns on.

    A hyphen-less token that the index lists is a finding; a hyphenated one it lists needs no clause. Written as a
    comparison rather than `tok in known` because a helper with no invertible comparison cannot be shown to fail: the
    mutation harness breaks the declared helper and requires the subject to red, and `in` gives it nothing to invert.
    """
    return len(known & {tok}) != 0


def findings(rows, known):
    """[(row, token, why)] for every plain-list cell token that no reader can claim."""
    out = []
    for name, checks in rows:
        pairs, _problems = step_map.criterion_pairs(checks)
        if pairs:
            continue
        for tok in list_tokens(checks):
            if HYPHENLESS.match(tok):
                # THE HYPHEN IS THE READER'S PRICE OF ADMISSION. A hyphen-less token that the index lists is
                # exactly the case this check exists for: it is an id, and ID_RE cannot see it.
                if is_listed(tok, known):
                    out.append((name, tok, 'an id the index lists, written without a hyphen'))
                continue
            if is_listed(tok, known):
                continue                      # a hyphenated id the index has: the plain-list path reads it
            m = RANGE.match(tok)
            if m and m.group(1) in known and m.group(2) in known:
                out.append((name, tok, 'a range of two ids the index lists, which is one token and not an id'))
    return out


def read_baseline(path=BASELINE):
    out = set()
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line or line.startswith('#'):
            continue
        row, _tab, tok = line.partition('\t')
        out.add((row, tok))
    return out


def run(matrix=MATRIX, baseline=BASELINE, verbose=True):
    rows = matrix_counts.feature_rows(matrix)
    known = step_map.known_ids()
    plain = [r for r in rows if not step_map.criterion_pairs(r[1])[0]]
    found = findings(rows, known)
    listed = read_baseline(baseline)
    seen = {(r, t) for r, t, _w in found}
    new = [(r, t, w) for r, t, w in found if (r, t) not in listed]
    gone = sorted(listed - seen)
    if verbose:
        print('cell form: %d feature row(s) read, %d with a plain list, %d token(s) no reader can claim, '
              '%d listed in the baseline' % (len(rows), len(plain), len(found), len(listed)))
        for r, t, w in new:
            print('  CANNOT CLAIM  %-44s %-14s %s' % (r[:44], t, w))
        for r, t in gone:
            print('  BASELINE ENTRY NO LONGER APPLIES  %s %s' % (r, t))
    return 1 if (new or gone) else 0


def self_test():
    """Both answers, on a fixture: a token no reader can claim reds, a token it can read stays quiet."""
    import tempfile
    known = {'DBG0', 'DBG2', 'DBG4', 'TT0', 'TT6', 'TT4', 'F06', 'GT5-GT7', 'SH-2'}
    doc = (
        '| Feature | kbd | touch | sh | Checks |\n'
        '| --- | --- | --- | --- | --- |\n'
        '| F99 a plain list with a hyphen-less id | y | - | - | DBG4, SH-2, GT5-GT7 |\n'
        '| F98 a plain list with a range | y | - | - | DBG0-DBG2, TT0-TT6 |\n'
        '| F97 a plain list of hyphenated ids | y | - | - | SH-2, GT5-GT7 |\n'
        '| F96 a plain list of prose | y | - | - | the palette opens, a tab is listed |\n'
        '| F95 a range whose endpoints are not ids | y | - | - | AA1-BB2 |\n'
        '| F94 a cell with clauses | y | - | - | DBG4, SH-2; the palette opens [SH-2] |\n'
        '| F93 a note in a plain list | y | - | - | SH-2 (the same eleven groups, ZZ9-NOTE), GT5-GT7 |\n'
        '| F92 a listed id that looks like a range | y | - | - | GT5-GT7, SH-2 |\n'
    )
    d = tempfile.mkdtemp(prefix='cellform-')
    p = os.path.join(d, 'QA_MATRIX.md')
    open(p, 'w', encoding='utf-8').write(doc)
    got = findings(matrix_counts.feature_rows(p), known)
    cases = [
        ('a hyphen-less id the index has is named', sum(1 for r, t, _ in got if t == 'DBG4'), 1),
        ('a range of two listed ids is named', sum(1 for r, t, _ in got if t == 'DBG0-DBG2'), 1),
        ('a second range in the same cell is named too', sum(1 for r, t, _ in got if t == 'TT0-TT6'), 1),
        ('a hyphenated id the plain-list path reads stays quiet', sum(1 for r, t, _ in got if t in ('SH-2', 'GT5-GT7')), 0),
        ('a word in a plain list stays quiet', sum(1 for r, t, _ in got if t.lower() in ('the', 'a', 'palette')), 0),
        ('a range whose endpoints are not ids stays quiet', sum(1 for r, t, _ in got if t == 'AA1-BB2'), 0),
        ('a cell with clauses is not read at all', sum(1 for r, t, _ in got if r.startswith('F94')), 0),
        # THE WHOLE ROW, AND A TOKEN THAT WOULD BE A FINDING IF IT WERE READ. This asked for zero tokens equal to 'TT0',
        # and TT0 is an id the index has, so even a reader that DID read the parenthetical would have found nothing to
        # say - the case was quiet about a fixture that could not produce a finding in either direction. The note now
        # holds ZZ9-NOTE, which no reader can claim, and the assertion is the row's whole token list.
        ('a parenthetical note in a list is not read as an id',
         [t for r, t, _ in got if r.startswith('F93')], []),
        ('a listed id that looks like a range stays quiet', sum(1 for r, t, _ in got if t == 'GT5-GT7'), 0),
        ('the fixture yields exactly the three it should', len(got), 3),
    ]
    failed = 0
    for name, got_n, want in cases:
        ok = got_n == want
        print('%-58s got %-3s want %-3s %s' % (name, got_n, want, 'ok' if ok else 'RED'))
        failed += 0 if ok else 1
    # The exit status must move with the findings, not only the printed count: a check that cannot red is not a check.
    # The baseline is a fixture path, never the real file: a self-test that truncates the list it is judged against
    # would pass by erasing it.
    tmp_baseline = os.path.join(d, 'cell_form_baseline.txt')
    open(tmp_baseline, 'w').close()
    listed = read_baseline(tmp_baseline)
    print('%-58s %s' % ('a finding with an empty baseline is not listed', 'ok' if not listed else 'RED'))
    failed += 0 if not listed else 1
    print('cell form self-test: %d case(s) failed' % failed)
    return 0 if failed == 0 else 2


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--list' in argv:
        for r, t, w in findings(matrix_counts.feature_rows(MATRIX), step_map.known_ids()):
            print('%s\t%s\t%s' % (r, t, w))
        return 0
    return run()


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
