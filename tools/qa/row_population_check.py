#!/usr/bin/env python3
"""A row script's rows must be exactly the rows it declares, in both directions.

WHY THIS EXISTS
  A results.md is written by whichever helper the script calls, so a row can appear in the ledger that no
  declaration asked for, and a declared row can silently not run. Both were live on 2026-12-07: pty_rows.sh was
  counted as "19 rows, 14 PASS" in a report while both of its builds actually measured 21 rows and 16 PASS, and
  nothing in the tree could have contradicted the wrong number. A row count in the control matrix catches a ledger
  that grows; it cannot catch a ledger that shrinks, and it cannot name either.

  So the two directions are checked here, and both are defects:
    declared, not in the ledger   the row never ran - the quiet kind of missing coverage
    in the ledger, not declared   something other than a declaration wrote the row - the count means nothing

WHAT IT CHECKS
  The emitters are not a hand-kept list: an emitter is any function in the script whose body appends to
  results.md. Its call sites are then read for a literal first argument, which is the row id. Ids are compared
  with the ids in the ledger's rows. A call site whose first argument is not a literal cannot be checked and is
  reported as such, with its line number, rather than skipped.

  The counts are printed with their population - declared, emitted, defects - so a check that read one row
  cannot look like a check that read twenty-one.

WHAT IT CANNOT SEE
  The index is generated from the same scripts, so a row deleted from a script and from ROW_INDEX.md in the same
  commit leaves both sides agreeing on a smaller population. That shows up only as a coverage change in
  QA_MATRIX.md and FEATURE_COVERAGE.md, not here.

CHECKED
  The scripts whose ledgers are compared, by name. A script not in this list is reported as not checked, with the
  count - it is not silently skipped, because a population that quietly stops being checked is the same defect one
  level up. Adding a script here is the whole wiring; the split workflow calls this for whatever script it ran.

USAGE
  python3 tools/qa/row_population_check.py --script tools/qa/pty_rows.sh --results out/results.md
  python3 tools/qa/row_population_check.py --from-workflow pty_rows.sh --results split-out/results.md
  python3 tools/qa/row_population_check.py --list          every checked script is on this tree
  python3 tools/qa/row_population_check.py --self-test
"""
import os
import re
import sys
import tempfile

# Row ids carry lowercase too (PTY0f, PTY0a-hw). A pattern that cannot see those rows makes both sides of this
# check agree on a count that is wrong - the exact failure it exists to catch - so the id is any word-shaped cell.
# The scripts whose population is gated by --list: a script here must be on the tree. r03_tab_rows.sh joins this
# list in the commit that lands it, not before, so the gate does not red on main for a script still on its branch.
# --from-workflow compares whatever script the split actually ran, listed here or not, so coverage does not wait.
CHECKED = [
    'pty_rows.sh',
    'r03_tab_rows.sh',
]

ROW_ID = r'[A-Za-z0-9][A-Za-z0-9_.-]*'
LEDGER_ROW = re.compile(r'^\|\s*(' + ROW_ID + r')\s*\|')
FUNC_DEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')

# A row the script itself says is conditional: it exists only when its subject was in the run, so a full run may
# legitimately never emit it. The script owns the declaration and its reason; the check reads both and prints them,
# so nothing is excused silently. The emit direction stays strict: a conditional id that appears in a ledger still
# has to be declared, and it has to carry evidence saying what it did not measure.
CONDITIONAL = re.compile(r'^#\s*conditional row:\s*(' + ROW_ID + r')(?:\s*[-:]\s*(\S.*))?$')


def strip_comments(text):
    """Remove shell comments, quote-aware, so a commented-out declaration is not a declaration."""
    out = []
    for line in text.splitlines():
        buf, q = [], None
        for ch in line:
            if q:
                if ch == q:
                    q = None
                buf.append(ch)
                continue
            if ch in ('"', "'"):
                q = ch
                buf.append(ch)
                continue
            if ch == '#':
                break
            buf.append(ch)
        out.append(''.join(buf))
    return out


HEREDOC = re.compile(r"<<-?\s*'?\"?([A-Za-z_][A-Za-z0-9_]*)'?\"?")
# A row emitter writes a LEDGER ROW into results.md: a quoted pipe then a cell. A helper that appends a provenance
# line to the same file is not an emitter - gap_rows.sh's geo() writes "geometry start: 1080x1920 ..." there, and
# counting it made `geo start` and `geo end` into declarations with the ids "start" and "end", which no ledger can
# contain: run 47919401791 redded a correct run with "declared, never emitted: start / end". The test is the shape of
# the write, not the file name it goes to.
LEDGER_WRITE = re.compile(r'''["']\|\s''')


def emitter_names(lines):
    """Functions in the script whose body appends to results.md.

    Braces inside a heredoc (the scripts embed python) are not shell structure, so a heredoc body is skipped
    whole; a one-line function is closed on its own definition line, not by the next `}` anywhere below it.
    """
    def writes_row(line):
        return 'results.md' in line and LEDGER_WRITE.search(line) is not None

    names, cur, depth, body, heredoc = [], None, 0, [], None
    for line in lines:
        if heredoc:
            if line.strip() == heredoc:
                heredoc = None
            continue
        h = HEREDOC.search(line)
        if cur is None:
            m = FUNC_DEF.match(line)
            if not m:
                continue
            cur, body = m.group(1), [line]
            depth = line.count('{') - line.count('}')
            if depth <= 0:
                if writes_row(line):
                    names.append(cur)
                cur = None
            if h:
                heredoc = h.group(1)
            continue
        body.append(line)
        depth += line.count('{') - line.count('}')
        if depth <= 0:
            if any(writes_row(b) for b in body[1:]):
                names.append(cur)
            cur, body = None, []
            continue
        if h:
            heredoc = h.group(1)
    return names


def declared_ids(lines, emitters):
    """Row ids at the call sites of the emitters, plus call sites whose id is not a literal."""
    ids, dynamic = [], []
    for n, line in enumerate(lines, 1):
        for name in emitters:
            for m in re.finditer(r'(?<![\w.])' + re.escape(name) + r'\s+(.*)$', line):
                rest = m.group(1).strip()
                if not rest:
                    continue
                lit = re.match(r'(' + ROW_ID + r')\b', rest)
                if lit:
                    ids.append(lit.group(1))
                elif re.match(r'["\'$]', rest):
                    dynamic.append((n, name))
    return ids, dynamic


def ledger_ids(path):
    """Row ids in the ledger, skipping the header row (its first two cells are the column names)."""
    ids = []
    with open(path, errors='ignore') as f:
        for line in f:
            m = LEDGER_ROW.match(line)
            if not m:
                continue
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if len(cells) > 1 and cells[0].lower() == 'step' and cells[1].lower() == 'feature':
                continue
            # Any other table's header row: it names its columns and carries no verdict. Counting it would let a
            # one-row-short ledger look complete.
            if any(c.lower() in ('result', 'verdict', 'findings', 'screenshot', 'evidence', 'state') for c in cells) \
                    and not any(c.upper() in ('PASS', 'FAIL', 'MANUAL', 'NO-SIGNAL') for c in cells):
                continue
            ids.append(m.group(1))
    return ids


def unsatisfied(declared, written):
    """Declared ids with no row. A row may carry a suffix on a declared id: a script that builds the id by
    concatenation (`res L1$T`) declares L1 and writes L1-PORT. Each declared id still needs its own row, and
    the longest declaration claims the row first, so one row cannot satisfy two declarations.
    """
    used, missing = set(), []
    for d in sorted(declared, key=len, reverse=True):
        hit = None
        for w in sorted(written, key=len, reverse=True):
            if w in used:
                continue
            if w == d or (w.startswith(d) and w[len(d)] in '-._:'):
                hit = w
                break
        if hit is None:
            missing.append(d)
        else:
            used.add(hit)
    return sorted(missing)


def check_index(script, results, excepted=None):
    """The population every runner can name: the row ids the index declares for the script.

    The emitter-based check above is the strict one and it only knows a script whose own body writes the ledger: a
    script that emits through a sourced helper has no emitter here, and a wrapper like qa_touch.sh's resl hides its
    call sites. This mode asks the one parser that already answers "what rows does this script declare" - the same
    one ROW_INDEX and the gate entries are built from (the index is generated from the scripts, so a row deleted
    from both agrees with itself - see WHAT IT CANNOT SEE) - and compares that set with the ids in the ledger. Every
    declared id must have a row: PASS, MANUAL, FAIL and NO-SIGNAL all count, because a row that measured nothing
    still says so. A row written that the index does not carry is printed and is not a failure by itself.
    --except names ids that another job owns and writes; they are removed from the population by name, never by a
    pattern, and the job that writes them carries its own check.
    """
    import tempfile, shutil
    sys.path.insert(0, HERE)
    import doc_rows_check as drc
    d = tempfile.mkdtemp(prefix='population-index-')
    try:
        with open(script, encoding='utf-8', errors='ignore') as f:
            body = f.read()
        with open(os.path.join(d, os.path.basename(script)), 'w', encoding='utf-8') as f:
            f.write(body)
        rows, _skipped, _defects = drc.script_rows(d)
    finally:
        shutil.rmtree(d, ignore_errors=True)
    declared = set(rows)
    if excepted:
        # A row that another job owns is named here, not dropped: the caller has to say which ids it expects from
        # somewhere else, and the place that writes them has its own check. Silence would be the short-run hole.
        for x in excepted:
            declared.discard(x)
    written = set(ledger_ids(results))
    missing = unsatisfied(declared, written)
    extra = sorted(written - set(declared))
    print('row population: %d of %d row ids the index declares have a row in %s'
          % (len(declared & written), len(declared), results))
    if extra:
        print('  note %d row id(s) written that the index does not carry: %s' % (len(extra), ', '.join(extra[:12])))
    if missing:
        print('  RED %d declared id(s) have no row, so the run stopped before them: %s'
              % (len(missing), ', '.join(missing[:20])))
        return 1
    return 0


def check_cases(cases, results):
    """The matrix's population is its case list: every case in the list must have written a row.

    A cell that aborted its case loop used to exit on the FAIL count over the cases it managed, so run 47972620851
    wrote 2 rows of its 41, printed "2 cases, 0 FAIL" and went green. The list is the population there, and it is
    compared the same way a row script's declarations are.
    """
    want = [l for l in open(cases, encoding='utf-8', errors='replace').read().split('\n') if l.strip()]
    got = ledger_ids(results)
    print('row population: %d of %d cases in %s have a row in %s' % (min(len(got), len(want)), len(want), cases, results))
    if len(got) < len(want):
        print('  RED %d case(s) in the list never produced a row: the run stopped early, so it cannot report on them'
              % (len(want) - len(got)))
        return 1
    if len(got) > len(want):
        print('  note %d row(s) beyond the case list' % (len(got) - len(want)))
    return 0


def conditional_rows(raw):
    """(ids, reasons, defects) for the conditional-row markers the script declares about itself."""
    ids, reasons, defects = [], {}, []
    for line in raw.splitlines():
        m = CONDITIONAL.match(line.strip())
        if not m:
            continue
        rid, reason = m.group(1), (m.group(2) or '').strip()
        if rid in reasons:
            continue
        ids.append(rid)
        if not reason:
            defects.append('conditional row %s is marked with no reason: a conditional id with no stated reason '
                           'is an exemption, not a declaration' % rid)
        reasons[rid] = reason
    return ids, reasons, defects


def ledger_evidence(path):
    """id -> evidence cell, for the rows in the ledger."""
    out = {}
    with open(path, errors='ignore') as f:
        for line in f:
            m = LEDGER_ROW.match(line)
            if not m:
                continue
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if len(cells) > 1 and cells[0].lower() == 'step' and cells[1].lower() == 'feature':
                continue
            out[m.group(1)] = cells[3] if len(cells) > 3 else ''
    return out


def check(script, results):
    with open(script, errors='ignore') as f:
        raw = f.read()
    lines = strip_comments(raw)
    emitters = emitter_names(lines)
    if not emitters:
        return ['no emitter function found: no function in %s appends to results.md' % script], 0, 0, [], []
    declared, dynamic = declared_ids(lines, emitters)
    emitted = ledger_ids(results)
    dset, eset = set(declared), set(emitted)
    cond, _reasons, defects = conditional_rows(raw)
    cset = set(cond)
    for i in cond:
        if i not in dset:
            defects.append('conditional row %s is marked conditional and declared nowhere: the marker excuses a '
                           'row that does not exist' % i)
    evidence = ledger_evidence(results)
    for i in sorted(cset & eset):
        # a conditional row that appeared has to say what it did not measure; appearing with an empty evidence
        # cell is the row showing up without a subject, which is the thing the marker must not excuse.
        if not evidence.get(i, '').strip():
            defects.append('conditional row %s is in the ledger with no evidence: it has to say what it did not '
                           'measure' % i)
    for i in sorted(dset - eset - cset):
        defects.append('declared, never emitted (the row did not run): %s' % i)
    for i in sorted(eset - dset):
        defects.append('emitted, not declared (something other than a declaration wrote it): %s' % i)
    return defects, len(dset), len(eset), dynamic, cond


def self_test():
    fixture = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
resm() { echo "| $1 | x | MANUAL | e |" >> "$OUT/results.md"; }
note() { echo "not a ledger"; }
# res COMMENTED "a commented-out declaration is not a declaration"
res A1 "one"
T=$(x); res A2 "two"
resm A3 "three"
res A1f "four: a lowercase id, which a pattern that only allows capitals cannot see"
res "$DYN" "not a literal id"
'''
    cases = []

    def run(ledger, expect_defects, label):
        d = tempfile.mkdtemp()
        sp, rp = os.path.join(d, 'rows.sh'), os.path.join(d, 'results.md')
        open(sp, 'w').write(fixture)
        open(rp, 'w').write(ledger)
        defects, nd, ne, dyn, cond = check(sp, rp)
        ok = len(defects) == expect_defects
        cases.append((ok, label, defects, nd, ne, dyn))

    head = '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n', 0,
        'a ledger that matches its declarations, including the resm row, the inline call site and a lowercase id')
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n', 1,
        'a lowercase declared row missing from the ledger is a defect (a pattern that cannot see it would say 0)')
    run(head + '| A1 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n', 1,
        'a declared row missing from the ledger is a defect')
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n| Z9 | f | PASS | e |\n', 1,
        'a ledger row with no declaration is a defect')
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n| COMMENTED | f | PASS | e |\n', 1,
        'a commented-out declaration does not declare: its ledger row is a defect')
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A1f | f | PASS | e |\n| Z9 | f | PASS | e |\n', 2,
        'one row missing and one undeclared are two defects, named separately')
    # THE CONDITIONAL MARKER. A row the script says may legitimately not be emitted is counted and printed, not
    # excused silently - and the marker cannot excuse a row that is declared nowhere, a row with no reason, or a
    # row that shows up with no evidence.
    cond_fixture = fixture + '# conditional row: A2 - emitted only when its subject was in the run\n'
    cond_no_reason = fixture + '# conditional row: A2\n'
    cond_undeclared = fixture + '# conditional row: A2 - emitted only when its subject was in the run\n' \
                               '# conditional row: Q7 - a row nobody declares\n'

    def run_text(text, ledger, label, expect):
        d = tempfile.mkdtemp()
        sp, rp = os.path.join(d, 'rows.sh'), os.path.join(d, 'results.md')
        open(sp, 'w').write(text)
        open(rp, 'w').write(ledger)
        defects, nd, ne, dyn, cond = check(sp, rp)
        ok = len(defects) == expect and 'A2' in cond
        cases.append((ok, label, defects, nd, ne, dyn))

    base_ledger = head + '| A1 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n'
    run_text(cond_fixture, base_ledger,
             'a conditional row that did not run is counted, not a defect', 0)
    run_text(cond_fixture, base_ledger + '| A2 | f | NO-SIGNAL | nothing was measured |\n',
             'a conditional row that did run with evidence is clean', 0)
    run_text(cond_fixture, base_ledger + '| A2 | f | NO-SIGNAL |  |\n',
             'a conditional row in the ledger with no evidence is a defect', 1)
    run_text(cond_no_reason, base_ledger,
             'a conditional marker with no reason is a defect', 1)
    run_text(cond_undeclared, base_ledger,
             'a conditional marker for an undeclared row is a defect', 1)

    # A HELPER THAT WRITES TO results.md BUT NOT A LEDGER ROW IS NOT AN EMITTER. gap_rows.sh's geo() appends
    # "geometry start: ..." to results.md, and treating that as an emitter declared two rows called start and end
    # that no ledger can carry: run 47919401791 redded a correct 30-row run with "declared, never emitted: start".
    prov = fixture + ('geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: 1080x1920 | density 420" '
                      '>> "$OUT/results.md"; }\ngeo start\n')
    d = tempfile.mkdtemp()
    sp, rp = os.path.join(d, 'rows.sh'), os.path.join(d, 'results.md')
    open(sp, 'w').write(prov)
    open(rp, 'w').write(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n')
    defects, nd, ne, dyn, cond = check(sp, rp)
    cases.append((len(defects) == 0 and nd == 4,
                  'a helper that writes a provenance line to results.md declares no rows (geo start is not a row)',
                  defects, nd, ne, dyn))

    failed = 0
    for ok, label, defects, nd, ne, dyn in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        if not ok:
            failed += 1
            print('       declared=%d emitted=%d defects=%r' % (nd, ne, defects))
    # The index population and the case population, each in both directions.
    px = tempfile.mkdtemp()
    isp = os.path.join(px, 'i_rows.sh')
    open(isp, 'w').write('#!/bin/sh\nres I1 "one" 1 1\nres I2 "two" 1 1\n')
    ifull, ishort = os.path.join(px, 'ifull.md'), os.path.join(px, 'ishort.md')
    open(ifull, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                           '| I1 | one | PASS | e |\n| I2 | two | MANUAL | e |\n')
    open(ishort, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                            '| I1 | one | PASS | e |\n')
    cp = os.path.join(px, 'cases.txt')
    open(cp, 'w').write('c1 a\nc2 b\nc3 c\n')
    cfull, cshort = os.path.join(px, 'cfull.md'), os.path.join(px, 'cshort.md')
    open(cfull, 'w').write('| Case | State | Result | Findings | Shot |\n| --- | --- | --- | --- | --- |\n'
                           '| c1 | s | PASS | clean | p |\n| c2 | s | PASS | clean | p |\n| c3 | s | PASS | clean | p |\n')
    open(cshort, 'w').write('| Case | State | Result | Findings | Shot |\n| --- | --- | --- | --- | --- |\n'
                            '| c1 | s | PASS | clean | p |\n')
    suf, sufshort = os.path.join(px, 'suffix.md'), os.path.join(px, 'suffixshort.md')
    open(suf, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                         '| I1-A | one | PASS | e |\n| I2-B | two | PASS | e |\n')
    open(sufshort, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                              '| I1-A | one | PASS | e |\n| I1-C | one | PASS | e |\n')
    for label, got, want in (
        ('an id built by concatenation matches its row', check_index(isp, suf), 0),
        ('two rows on one declaration do not stand in for two declarations', check_index(isp, sufshort), 1),
        ('every id the index declares has a row', check_index(isp, ifull), 0),
        ('an index id with no row is a red', check_index(isp, ishort), 1),
        ('an excepted id is not a missing row', check_index(isp, ishort, ['I2']), 0),
        ('every case in the list has a row', check_cases(cp, cfull), 0),
        ('a case that never produced a row is a red', check_cases(cp, cshort), 1),
    ):
        ok = got == want
        print(('  ok   ' if ok else '  FAIL ') + label)
        if not ok:
            print('       exit %d, want %d' % (got, want))
        cases.append((ok, label, [], 0, 0, []))
    dynok = any(d for _, _, _, _, _, d in cases)
    print(('  ok   ' if dynok else '  FAIL ') + 'a call site with a non-literal id is reported, not skipped')
    failed += 0 if dynok else 1
    print('self-test: %d passed, %d failed' % (len(cases) + 1 - failed, failed))
    return 1 if failed else 0


HERE = os.path.dirname(os.path.abspath(__file__))


def check_list():
    """Every checked script must be on this tree: a list that silently shrinks is the defect one level up."""
    missing = [n for n in CHECKED if not os.path.isfile(os.path.join(HERE, n))]
    print('row population: %d of %d checked scripts on this tree' % (len(CHECKED) - len(missing), len(CHECKED)))
    for n in missing:
        print('  RED %s is in the checked list and not on this tree' % n)
    return 1 if missing else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--list' in argv:
        return check_list()
    if '--index' in argv or '--cases' in argv:
        results = ''
        if '--results' in argv and argv.index('--results') + 1 < len(argv):
            results = argv[argv.index('--results') + 1]
        if '--index' in argv:
            i = argv.index('--script') if '--script' in argv else -1
            script = argv[i + 1] if i >= 0 and i + 1 < len(argv) else ''
            if not script or not results:
                print('row population: --index needs --script and --results', file=sys.stderr)
                return 2
            if not os.path.isfile(script):
                print('row population: %s is not in the tree' % script, file=sys.stderr)
                return 2
            if not os.path.isfile(results):
                print('row population: %s was not written - the run produced no ledger' % results, file=sys.stderr)
                return 1
            exc = []
            if '--except' in argv and argv.index('--except') + 1 < len(argv):
                exc = [x for x in argv[argv.index('--except') + 1].replace(',', ' ').split() if x]
            return check_index(script, results, exc)
        i = argv.index('--cases')
        cases = argv[i + 1] if i + 1 < len(argv) else ''
        if not cases or not results:
            print('row population: --cases needs a case list and --results', file=sys.stderr)
            return 2
        if not os.path.isfile(cases):
            print('row population: %s is not here - there is no case list to compare against' % cases, file=sys.stderr)
            return 2
        if not os.path.isfile(results):
            print('row population: %s was not written - the run produced no ledger' % results, file=sys.stderr)
            return 1
        return check_cases(cases, results)
    if '--from-workflow' in argv:
        i = argv.index('--from-workflow')
        name = os.path.basename(argv[i + 1]) if i + 1 < len(argv) else ''
        if not name:
            print('row population: no script named', file=sys.stderr)
            return 2
        if name not in CHECKED:
            print('  note %s is not in the checked list (%d checked: %s); its ledger is still compared'
                  % (name, len(CHECKED), ', '.join(CHECKED)))
        argv = argv[:i] + ['--script', os.path.join(HERE, name)] + argv[i + 2:]
    script = results = None
    for i, a in enumerate(argv):
        if a == '--script' and i + 1 < len(argv):
            script = argv[i + 1]
        if a == '--results' and i + 1 < len(argv):
            results = argv[i + 1]
    if not script or not results:
        print(__doc__.strip().splitlines()[-2:][0], file=sys.stderr)
        return 2
    if not os.path.isfile(script):
        print('row population: %s is not in the tree' % script, file=sys.stderr)
        return 2
    if not os.path.isfile(results):
        print('row population: %s was not written - the script produced no ledger' % results, file=sys.stderr)
        return 2
    defects, nd, ne, dynamic, cond = check(script, results)
    for n, name in dynamic:
        print('  note %s:%d: %s call site with a non-literal row id, not checkable' % (script, n, name))
    print('row population: %d declared, %d emitted, %d conditional (named by the script: %s), %d defect(s)'
          % (nd, ne, len(cond), ', '.join(cond) if cond else 'none', len(defects)))
    for d in defects:
        print('  RED ' + d)
    return 1 if defects else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
