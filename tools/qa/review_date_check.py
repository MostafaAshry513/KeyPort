#!/usr/bin/env python3
"""A review-by date under tools/qa that has already passed.

WHY THIS EXISTS
    Twice in one night the gate went red on a tree nobody had touched, because a file carried review-by dates that
    expired together:

      node_reader_baseline.txt   fifty entries, all `Allowance until 2026-12-23`, so at midnight on 24 December the
                                 whole list expired at once and the gate stopped every landing.
      the conversions GAPS       its own `expired on 2026-12-22`, which has been red inside `converter_tests.py
                                 --self-check` ever since - and that check is not a prepush subject, so no gate said so.

    Both were the same defect wearing different files. A review-by date is a promise to look again; a promise nobody
    can see coming is a cliff, and a cliff is discovered by whoever it lands on.

WHAT IT REFUSES
    A date in the past, in any file under tools/qa, where the date is written as a review-by marker - `Allowance
    until`, `expired on`, `review-by`, `review by`, `empty-by`. The line and the file are named.

    AND IT REPORTS THE DATES GROUPED, because the defect is the cluster and not the individual date: fifty entries on
    one day is one finding about a cliff, not fifty findings about entries. A reader who sees `2026-12-23  x50` knows
    what happened; a reader who sees fifty lines scrolls.

FOUR KINDS, AND ONLY ONE OF THEM IS A PROMISE NOBODY KEPT
    A date under tools/qa is one of four things, and a check that groups them together is read as noise the first time
    somebody disagrees with one line:
      promise    a review-by date in a row script or a check's own body: somebody said "look again by then". This is
                 the kind that lapses, and the kind worth naming to its owner.
      fixture    a date a test wrote to prove the expiry rule fires. `allowance_entry_check.py`'s subject IS allowance
                 strings, so its whole corpus is a fixture, and `2020-01-01` is a marker rather than a date.
      document   a date in a .md file, which records a decision rather than promising a look.
      selftest   a date in a *_selftest* / *_self_test* file, or inside a top-level `def self_test`.
      mention    the phrase inside quotation marks, which is prose ABOUT the grammar rather than a declaration using
                 it: control_assert.py says `the allowance "had no end at all until 2026-12-15"` while explaining why
                 a bare `until` is not the phrase, and reading that as a promise nobody kept is reading the file's own
                 docstring as a broken promise.
    Each hit is labelled with its kind, and the summary counts by kind.

WHEN THIS BECOMES A FAILING CHECK
    It reports and exits 0 today because a past date is a DECISION - renew it or do the work - and a check cannot make
    that decision; failing now would red a tree nobody touched, for dates that are fixtures. THE PRECONDITION FOR
    FLIPPING IT IS THE KINDS ABOVE: once `--fail` refuses only the `promise` kind, the fixture population can no longer
    red it, and it should be turned on. A report nobody reads is the decorative checker; a blocking red gets fixed
    within the hour, so the flip is the goal and this paragraph is the condition, not a preference.

WHAT IT DOES NOT CATCH, so its count is read as a floor
    A date written in another shape (`2026/12/23`, `23 Dec 2026`), a date in a file outside tools/qa, and a deadline
    that is not a review date at all. The marker list is the population: a new marker has to be added here before its
    dates are seen.

USAGE
    tools/qa/review_date_check.py            the passed dates, grouped (exit 0)
    tools/qa/review_date_check.py --fail     exit 1 when any has passed
    tools/qa/review_date_check.py --self-test prove it reds on a passed date and stays quiet on a future one
"""
import datetime
import glob
import os
import re
import sys

QA = os.path.join('tools', 'qa')

# THE MARKERS. A date is only a review-by date if one of these says so; a bare date in a file is not this check's
# business, which is what keeps the population small enough to be true.
MARKERS = ('Allowance until', 'expired on', 'review-by', 'review by', 'empty-by')
DATE = r'(\d{4}-\d{2}-\d{2})'
PATTERN = re.compile(r'(?:%s)\s*:?\s*%s' % ('|'.join(re.escape(m) for m in MARKERS), DATE), re.I)

TEXT_EXT = ('.txt', '.md', '.py', '.sh', '.json', '.yml', '.yaml', '.inc')

# A FIXTURE CORPUS IS NOT A PROMISE. allowance_entry_check.py's subject is allowance strings, so every date it holds
# exists to be read by its own rule, and 2020-01-01 is a marker rather than a date somebody promised to revisit.
FIXTURE_FILES = ('allowance_entry_check.py',)
FIXTURE_DATES = (datetime.date(2020, 1, 1),)


def kind_of(path, d, quoted=False):
    """Which of the kinds this hit is. Only `promise` is a lapsed promise."""
    name = os.path.basename(path)
    if quoted:
        return 'mention'
    if d in FIXTURE_DATES or name in FIXTURE_FILES:
        return 'fixture'
    if name.endswith('.md'):
        return 'document'
    if 'selftest' in name or 'self_test' in name:
        return 'selftest'
    return 'promise'


def _self_test_lines(body):
    """{line numbers inside a top-level `def self_test`} for a python file.

    A FIXTURE DATE IS NOT A REVIEW DATE. control_assert.py's own self-test writes `Allowance until 2026-12-18` to prove
    the expiry rule fires, and reading that as a promise nobody kept would make this check red on its own subject.
    """
    import ast
    try:
        tree = ast.parse(body)
    except SyntaxError:
        return set()
    out = set()
    for n in tree.body:
        if isinstance(n, ast.FunctionDef) and n.name == 'self_test':
            out.update(range(n.lineno, (getattr(n, 'end_lineno', None) or n.lineno) + 1))
    return out


def dates(root='.', today=None):
    """[(date, file, line, text)] for every review-by date written under tools/qa."""
    today = today or datetime.date.today()
    out = []
    base = os.path.join(root, QA)
    for dirpath, _dirs, files in os.walk(base):
        for f in sorted(files):
            if not f.endswith(TEXT_EXT):
                continue
            if f == os.path.basename(__file__):
                continue        # this file's own docstring quotes the dates it exists to find
            p = os.path.join(dirpath, f)
            try:
                body = open(p, encoding='utf-8', errors='replace').read()
            except OSError:
                continue
            skip = _self_test_lines(body) if p.endswith('.py') else set()
            for n, line in enumerate(body.split('\n'), 1):
                if n in skip:
                    continue
                for m in PATTERN.finditer(line):
                    # QUOTED IS A MENTION: the phrase is being talked about, not used.
                    quoted = line[:m.start()].rstrip()[-1:] in ('"', "'", '`')
                    try:
                        d = datetime.date.fromisoformat(m.group(1))
                    except ValueError:
                        continue
                    out.append((d, os.path.relpath(p, root), n, line.strip()[:120], kind_of(p, d, quoted)))
    return out


def passed(root='.', today=None):
    """[(date, file, line, text)] for the dates that are already behind us, oldest first."""
    today = today or datetime.date.today()
    return sorted([t for t in dates(root, today) if t[0] < today])


def promises(hits):
    """Only the `promise` kind: the ones a check may refuse, and the only kind that lapses."""
    return [h for h in hits if h[4] == 'promise']


def by_date(hits):
    """{date: [hits]}, so a cliff is one line and not fifty."""
    out = {}
    for h in hits:
        out.setdefault(h[0], []).append(h)
    return dict(sorted(out.items()))


def report(hits, today=None):
    today = today or datetime.date.today()
    for d, group in by_date(hits).items():
        print('review dates: %d entr(y|ies) expired on %s (%d day(s) ago)' % (len(group), d.isoformat(), (today - d).days))
        for _d, f, n, text, kind in group:
            print('    [%s] %s:%d  %s' % (kind, f, n, text))
    kinds = {}
    for h in hits:
        kinds[h[4]] = kinds.get(h[4], 0) + 1
    print('review dates: %d date(s) in the past across %d file(s); %d date(s) still ahead'
          % (len(hits), len({h[1] for h in hits}), len([t for t in dates(today=today) if t[0] >= today])))
    print('review dates: by kind - %s' % (', '.join('%s %d' % (k, kinds[k]) for k in sorted(kinds)) or 'none'))
    print('review dates: %d lapsed promise(s) - the kind that is worth naming to its owner'
          % kinds.get('promise', 0))


def _fixtures():
    return {
        # THE DEFECT: a date that has passed. 2021-06-01 is not the fixture marker, so this one is a promise.
        'a_passed_date': ('x.txt', 'Allowance until 2021-06-01\n', 1),
        # QUIET: a date still ahead.
        'a_future_date': ('x.txt', 'Allowance until 2099-01-01\n', 0),
        # QUIET: a date with no review marker is not this check's population.
        'a_bare_date': ('x.txt', 'written on 2021-06-01\n', 0),
        # THE SHAPES THE TREE ACTUALLY USES.
        'the_conversions_shape': ('x.py', '# GAPS entry: the declared gap expired on 2021-06-01\n', 1),
        'the_ratchet_shape': ('x.txt', '# ratchet: start 2019-12-16 copies 75 budget 8/week empty-by 2021-06-01\n', 1),
        'the_review_by_shape': ('x.txt', 'name  # review-by 2021-06-01\n', 1),
        # QUIET BY KIND: a document date, a selftest date, the fixture corpus and the fixture marker are not lapsed
        # promises. These are the four that make the flip possible, so each one gets its own case.
        'a_document_date': ('x.md', 'Allowance until 2021-06-01\n', 0),
        'a_selftest_date': ('x_selftest.sh', '# Allowance until 2021-06-01\n', 0),
        'the_fixture_corpus': ('allowance_entry_check.py', "X = 'Allowance until 2026-12-18'\n", 0),
        'a_fixture_marker_date': ('x.txt', 'Allowance until 2020-01-01\n', 0),
        # QUIET BY KIND: the phrase in quotation marks is prose about the grammar, not a declaration using it.
        'a_quoted_mention': ('x.py', 'says the allowance "had no end at all until 2021-06-01" before\n', 0),
        'a_backticked_mention': ('x.py', 'ends with `Allowance until 2021-06-01` and then\n', 0),
    }


def self_test():
    import shutil
    import tempfile
    fails = 0
    for name, (fname, body, want) in _fixtures().items():
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, QA))
            open(os.path.join(d, QA, fname), 'w').write(body)
            got = len(promises(passed(d, datetime.date(2026, 12, 24))))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    # AND THE GROUPING IS ITS OWN CASE: a cliff has to read as one line, not as its entries.
    d = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(d, QA))
        open(os.path.join(d, QA, 'x.txt'), 'w').write(''.join('f%d  # Allowance until 2021-06-01\n' % i for i in range(50)))
        grouped = by_date(passed(d, datetime.date(2026, 12, 24)))
        if list(grouped) != [datetime.date(2021, 6, 1)] or len(grouped[datetime.date(2021, 6, 1)]) != 50:
            print('self-test the fifty entries on one date are one group: got %r' % (grouped,))
            fails += 1
    finally:
        shutil.rmtree(d)
    print('review date self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv[1:]:
        return self_test()
    hits = passed('.')
    report(hits)
    # --fail refuses only the `promise` kind: a fixture date is a test doing its job, and a document date is a record.
    return 1 if ('--fail' in argv[1:] and promises(hits)) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
