#!/usr/bin/env python3
"""Check the QA matrix and the QA scripts against each other, in both directions.

Three shapes of the same disease, all of them ending in someone reading a report and believing something is
covered:
  - a script nobody dispatches (it emits no result and nothing reports its absence),
  - a row whose assertion measures a signal that does not exist (it passes on nothing),
  - a doc that names a row nobody wrote (this tool's first direction).
The first two need a device and a human. The third is static, and so is its mirror: a row that exists in a
script and appears in no document, which is how a written check stays invisible.

Direction 1 (doc -> scripts): every row id named in the matrix must be declared by some script. A doc id with
no declaration is a FAIL, not a warning: QA_MATRIX.md claimed "F19 x2" for a byte-exact save while no F19 row
existed anywhere in the tree.
Direction 2 (scripts -> doc/inventory): every row a script declares must be named by the matrix or by the
census inventory. Without this direction the rows that do exist stay invisible, which is the same failure with
the opposite sign.

Usage:
  doc_rows_check.py [--doc FILE]... [--scripts DIR] [--inventory FILE] [--direction both|doc|rows] [--json]
Exit code: 0 when both directions are clean, 1 when either is not, 2 on a usage error.

What it cannot see: whether a declared row is reachable (dispatched by a workflow), whether its assertion can
fail, or whether it ever ran. It compares names, nothing else, and says so on every run.
"""
import argparse, json, os, re, sys

ID = re.compile(r'^[A-Z][A-Za-z0-9]*(?:[-_][A-Za-z0-9]+)*$')
# A row is often declared mid-line: `SIG=$(...); res F16 "..."`, or guarded by `want X && res X "..."`.
# Anchoring at the start of the line missed 465 of the 975 declarations in this tree.
#
# WHICH NAMES COUNT AS A DECLARATION IS READ FROM THE SCRIPT, NOT KEPT HERE. This was the four names
# resn|resm|res|row, and a hand-kept list is right exactly as long as nobody adds a fifth writer. qa_touch.sh's
# resl was that fifth writer for seven rows (LINK2-LINK7, LINK10): it only forwarded to res/resn, so it declared
# nothing this reader could see, the ledger carried 75 rows for the script, this index carried 67, and W14's
# "qa_touch:ok" certified the gap. row_population_check already derives the emitter set from the script bodies;
# this reader asks it, so the index and the population check cannot disagree about what a declaration is.
# The four names this reader knew before it could derive anything. They stay as a floor, not as the rule: an emitter
# written inside a heredoc - bracket_rows.sh and arabic_ime_rows.sh both define res/resm/resn in a snippet they write
# out and source at run time - cannot be derived from the script body, and the rows those files declare through them
# are real (f19_pair.inc.sh's F19-CRLF and F19-LF, the MA rows). Deriving alone lost them, and direction 1 is what
# said so: eleven doc ids with no row in any script. The derived set is the general rule; this floor keeps the rows a
# static reader cannot reach.
KNOWN_EMITTERS = {'res', 'resm', 'resn', 'row'}


def decl_re(lines, path=None):
    """The declaration pattern for one script: every function in it that can write a row, plus `row`."""
    import row_population_check as _rpc        # no cycle: that module imports this one only inside a function
    names = sorted(set(_rpc.emitter_names(lines, path)) | KNOWN_EMITTERS, key=len, reverse=True)
    return re.compile(r"(?<![A-Za-z0-9_.$-])(?:%s)\s+([A-Za-z0-9_.\-]+)" % '|'.join(re.escape(n) for n in names))


def code_position(line, pos):
    """True when pos sits in code: outside quotes and before any unquoted '#'.

    The test this replaces was `'#' in head`, so a row was called commented-out whenever anything earlier on its
    line held a '#'. Three rows in run_f01_f22.sh grep an XML entity (&#10;) inside a single-quoted argument and
    were invisible to this check and to ROW_INDEX for as long as that was the rule; they only surfaced when their
    id stopped being shared with a row that was visible. Quote state is tracked instead of guessed from a count.
    """
    q = None
    i = 0
    while i < pos:
        c = line[i]
        if q:
            if c == '\\' and q == '"':
                i += 2
                continue
            if c == q:
                q = None
        elif c in ("'", '"'):
            q = c
        elif c == '#' and (i == 0 or line[i - 1] in ' \t;&|()'):
            # A '#' where a word can start opens a comment; inside a word it is data (`${g#*x}`, `$#`). The old
            # test stopped at every '#' and called the rest of the line commented out.
            return False
        i += 1
    return q is None
# A FIXTURE ROW is a row a test writes to exercise the verdict table, not a row of the product. It borrows a real id so the
# fixtures look like rows, which is exactly why it used to have to be declared. It no longer does: a declaration inside a
# heredoc body is text the script writes for another program, and this reader does not count it. A # qa-fixtures: list is
# now a defect that has to be deleted, because a list is correct exactly as long as nobody forgets it. The script says which ids are its
# fixtures in one comment line, this tool excludes them from that script and PRINTS how many it skipped and which.
# TWO RULES make that declaration a fact rather than a promise, because a skip is only as good as the person who last
# checked it. A list is honoured in a *_selftest.sh and nowhere else: in a row script one comment line would remove real
# rows from the population. And inside a self-test it covers only the declarations the self-test GENERATES - the rows it
# writes into a harness it then runs (a heredoc). A declaration of the same id in the self-test's own body is a row of
# that self-test, so the skip would hide a real row. Both are defects, printed and fatal, never silent skips.
FIXTURE = re.compile(r'^\s*#\s*qa-fixtures:\s*(.+)$')
HEREDOC = re.compile(r'<<(-?)\s*([\'\"]?)([A-Za-z_][A-Za-z0-9_]*)\2')
NOT_IDS = {'NONE', 'MANUAL', 'PASS', 'FAIL', 'MOVED', 'TODO', 'TBD', 'NA'}


def is_id(tok):
    tok = tok.strip().strip('`*')
    if not tok or tok in NOT_IDS or len(tok) < 2:
        return None
    if not ID.match(tok):
        return None
    if not any(c.isupper() for c in tok):
        return None
    if re.search(r'\.(ya?ml|sh|py|md|kt|json)$', tok):
        return None
    return tok


def expand(tok):
    """TV1-TV3 -> TV1, TV2, TV3; anything else -> itself."""
    tok = tok.strip().strip('`*')
    m = re.match(r'^([A-Za-z]+)(\d+)-([A-Za-z]+)(\d+)$', tok)
    if m and m.group(1) == m.group(3):
        a, b = int(m.group(2)), int(m.group(4))
        width = len(m.group(2)) if m.group(2).startswith('0') else 0   # EF01-EF03 keeps its padding
        if 0 <= b - a <= 20:
            return ['%s%0*d' % (m.group(1), width, i) if width else '%s%d' % (m.group(1), i)
                    for i in range(a, b + 1)]
    return [tok]


def doc_ids(path):
    """The ids named in the document's own coverage table, and nowhere else.

    Scoped to the table whose header row ends in a `Checks` cell. This used to read the last cell of EVERY table
    row in the file, which made the document's layout load-bearing for the check: any second table - a generated
    counts block, a legend, a summary added next month - became a silent coverage claim, and any word in its last
    column that looks like an id was read as one. The generated counts section had to be written as bullets to
    survive that. The check now owns one table and ignores the rest of the document.
    """
    out = {}
    owned = False
    for ln, line in enumerate(open(path, errors='ignore'), 1):
        s = line.strip()
        if not s.startswith('|'):
            owned = False
            continue
        cells = [c.strip() for c in s.strip('|').split('|')]
        if len(cells) < 3:
            continue
        last = cells[-1]
        if last.lower() == 'checks':
            owned = True
            continue
        if not owned or set(last) <= set('-: '):
            continue
        checks = last
        checks = re.sub(r'\([^)]*\)', ' ', checks)          # (f19_rows.sh) is a note, not an id
        for part in re.split(r'[,+/]| and | or ', checks):
            for piece in part.split():
                for t in expand(piece):
                    t = t.rstrip(':')
                    i = is_id(t)
                    if i:
                        out.setdefault(i, []).append((os.path.basename(path), ln))
    return out


MUT = re.compile(r'mutations/([A-Za-z0-9_.\-]+\.patch)')
GUARD = re.compile(r'\$\{([A-Z][A-Z0-9_]+):-0\}')


def heredoc_ranges(lines):
    """(first, last) 1-based line numbers of the text inside each heredoc.

    A fixture row is generated text: a self-test writes it into a harness it then runs, and that is the difference
    between a declaration a script makes about itself and one it generates for another program. A heredoc whose
    terminator never appears is ignored rather than swallowing the rest of the file."""
    out = []
    i = 0
    while i < len(lines):
        m = HEREDOC.search(lines[i])
        if not m:
            i += 1
            continue
        dash, word = m.group(1) == '-', m.group(3)
        j = i + 1
        while j < len(lines):
            body = lines[j].lstrip('\t') if dash else lines[j]
            if body.rstrip() == word:
                break
            j += 1
        if j >= len(lines):
            i += 1
            continue
        out.append((i + 2, j))          # 1-based; the terminator line is not part of the text
        i = j + 1
    return out


def script_rows(root):
    """Every declaration with what it is: asserting (res), manual (resm), control (row/CTRL ids), and the
    mutation or guard the same script hangs it on. Fixture ids a script declares for itself are left out and
    returned separately, so a caller can print the population it excluded instead of quietly shrinking it.
    A fixture list that is not allowed to be one comes back in the third list as a defect, never as a skip."""
    out = {}
    skipped = []
    defects = []
    for dirpath, _, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith('.sh'):
                continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, root)
            lines = open(p, errors='ignore').read().split('\n')
            hd = heredoc_ranges(lines)
            decl = decl_re(lines, p)

            def generated(ln):
                return any(a <= ln <= b for a, b in hd)

            fixtures = set()
            decl_line = 0
            for ln, l in enumerate(lines, 1):
                m = FIXTURE.match(l)
                if m:
                    decl_line = decl_line or ln
                    fixtures.update(t for t in re.split(r'[\s,]+', m.group(1)) if t)
            # The list is retired, and any list is now a defect that has to be deleted. It existed to take
            # generated fixture rows out of the population; a declaration inside a heredoc body is no longer a
            # declaration at all, so the list has nothing left to do - and a list is the fragile shape: it is
            # correct exactly as long as nobody forgets it. The rule that replaces it cannot be forgotten.
            if fixtures:
                defects.append({'script': rel, 'line': decl_line, 'id': ' '.join(sorted(fixtures)),
                                'why': 'a # qa-fixtures: list is retired: a declaration inside a heredoc body is not '
                                       'a declaration, so the list has nothing to skip. Delete the line.'})
                fixtures = set()
            muts = [(i + 1, m.group(1)) for i, l in enumerate(lines) for m in MUT.finditer(l)]
            guards = [(i + 1, m.group(1)) for i, l in enumerate(lines) for m in GUARD.finditer(l)]
            for ln, line in enumerate(lines, 1):
                for m in decl.finditer(line):
                    if not code_position(line, m.start()):         # commented out, or inside a quoted string
                        continue
                    arg = m.group(1)
                    if arg.startswith('"') or arg.startswith('$') or arg in ('"$1"',):
                        continue
                    i = is_id(arg)
                    if not i:
                        continue
                    if generated(ln):
                        # A heredoc body is text this script writes for another program to run. It is not a row of
                        # this script, whatever it says: the self-test harness at verdict_selftest.sh:77 declares
                        # seven rows that belong to a throwaway file, and counting them inflated every population
                        # this tool printed until a hand-kept list removed them again. No list now.
                        continue
                    if i in fixtures:
                        defects.append({'script': rel, 'line': ln, 'id': i,
                                        'why': 'this script declares the id for real in its own body as well as '
                                               'listing it as a fixture, so the skip would hide the real row'})
                        continue
                    call = re.match(r'(res|resm|row)$', line[max(0, m.start() - 4):m.start()].strip()) if False else None
                    kind = 'asserting'
                    # resm and resn both write MANUAL; they are one verdict under two names, and this
                    # reader used to know only the first, so every row declared through resn was
                    # invisible here and in ROW_INDEX. Counted as manual, which is what they are.
                    if line[m.start():m.start() + 4] in ('resm', 'resn'):
                        kind = 'manual'
                    elif re.search(r'(CTRL|CTL)', i):
                        kind = 'control'
                    near_mut = [x for x in muts if 0 <= ln - x[0] <= 25]
                    near_grd = [x for x in guards if 0 <= ln - x[0] <= 25]
                    out.setdefault(i, []).append({
                        'script': os.path.relpath(p, root), 'line': ln, 'kind': kind,
                        'mutation': near_mut[-1][1] if near_mut else '',
                        'guard': near_grd[-1][1] if near_grd else '',
                        'guard_basis': (_guard_basis(lines, ln, near_grd[-1][1]) if near_grd else '')})
    return out, skipped, defects


def print_defects(defects):
    """The declarations that were NOT allowed to be skips. Printed whenever they exist, and they fail the run:
    a skip the tool cannot stand behind is the hole this whole check exists to close."""
    if not defects:
        return
    print('fixture declarations that are defects, not skips: %d' % len(defects))
    for d in defects:
        print('  %-18s %s:%d %s' % (d['id'], d['script'], d['line'], d['why']))


def describe_fixtures(fixtures):
    if not fixtures:
        return ''
    return ' (' + ', '.join('%s:%d %s' % (f['script'], f['line'], f['id']) for f in fixtures) + ')'



def _guard_basis(lines, ln, guard):
    """DERIVED when the row's own emitter statement, the block that encloses it, or a helper it calls reads the guard;
    PROXIMITY when the guard came only from the 25-line rule.

    WHY THIS EXISTS. The rule above assigns a row the nearest `${NAME:-0}` within 25 lines. Measured on this tree: of 420
    rows carrying a guard, 127 name it on the emitter line, 108 more sit in a block whose condition reads it, and about
    199 read it nowhere in their own body - none of them contradicted by a different guard, so the verdicts are fine and
    what is wrong is the document claiming a certainty it does not have. Labelling the cell is the cheap half of that fix:
    it removes the false claim now, and it turns those rows into a worklist the later data-flow pass can move cell by cell.
    """
    def reads(txt):
        return re.search(r'\$\{?%s\b' % re.escape(guard), txt) is not None

    def indent(l):
        return len(l) - len(l.lstrip())

    i = ln - 1
    start = i
    base = indent(lines[i])
    while start > 0:
        p = start - 1
        s = lines[p].strip()
        if not s:
            start = p
            continue
        if indent(lines[p]) >= base and not re.match(r'(fi|done|esac|else)\b', s):
            start = p
            continue
        if re.match(r'(if|elif|else|while|for|case|\{)\b', s) and indent(lines[p]) <= base:
            start = p
        break
    body = '\n'.join(lines[start:ln])
    if reads(body):
        return 'derived'
    text = '\n'.join(lines)
    for name in {m.group(1) for m in re.finditer(r'\b([a-z_][a-z0-9_]*)\(\)', text)}:
        if not re.search(r'\b%s\b' % re.escape(name), body):
            continue
        m = re.search(r'^%s\(\)\s*\{' % re.escape(name), text, re.M)
        if not m:
            continue
        j = text.index('{', m.start())
        d = 0
        for k in range(j, len(text)):
            if text[k] == '{':
                d += 1
            elif text[k] == '}':
                d -= 1
                if d == 0:
                    if reads(text[j:k + 1]):
                        return 'derived'
                    break
    return 'proximity'


def render_index(rows):
    guarded = derived = proximity = 0
    for k in sorted(rows):
        for d in rows[k]:
            if d['guard']:
                guarded += 1
                if d.get('guard_basis') == 'proximity':
                    proximity += 1
                else:
                    derived += 1
    hdr = ['# ROW_INDEX - GENERATED FILE, DO NOT EDIT',
           '',
           'Generated from the scripts themselves: every row id, the script that declares it, its kind',
           '(asserting = fails on a broken build, manual = a human judges a picture, control = must go red on a',
           'mutation build), and the mutation or guard the same script hangs it on. Regenerate with:',
           '',
           '    python3 tools/qa/doc_rows_check.py --scripts tools/qa --emit-index tools/qa/ROW_INDEX.md',
           '',
           'Editing this file by hand changes nothing: the next generation overwrites it, and the check fails',
           'when it is stale.',
           '',
           'A guard marked (proximity) was assigned by the 25-line rule and is NOT read by the row own emitter line, the',
           'block that encloses it, or a helper it calls: it names a variable near the row, not necessarily one the row',
           'reads. An unmarked guard was read in one of those places.',
           '',
           # THE COUNTS ARE COMPUTED FROM THE TABLE THEY DESCRIBE. Written by hand they disagreed with it inside one
           # day - the header said 420 guards and 199 marked while the table held 422 and 200 - which is the same defect
           # as every other one this week: a document asserting a number no code verified.
           'Counts, computed from the rows below: %d carry a guard, %d derived, %d proximity (%.0f%%).'
           % (guarded, derived, proximity, (100.0 * proximity / guarded) if guarded else 0.0),
           '',
           '| Row | Script | Line | Kind | Mutation | Guard |',
           '| --- | --- | --- | --- | --- | --- |']
    body = []
    for k in sorted(rows):
        for d in rows[k]:
            g = d['guard'] or '-'
            if d.get('guard_basis') == 'proximity':
                g += ' (proximity)'
            body.append('| %s | %s | %d | %s | %s | %s |' % (k, d['script'], d['line'], d['kind'], d['mutation'] or '-', g))
    return '\n'.join(hdr + body) + '\n'


def inventory_ids(path):
    if not path or not os.path.exists(path):
        return {}
    out = {}
    for ln, line in enumerate(open(path, errors='ignore'), 1):
        if not line.lstrip().startswith('|'):     # only table cells; header prose is not an id list
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        # A table's header is not an id list: "| Row | Script | Line | ... |" made "Row" an id and the inventory
        # read 644 against 643 script rows, a count wrong by one for a reason nobody would guess from the number.
        if len(cells) > 1 and cells[0].lower() in ('row', 'rows') and cells[1].lower() in ('script', 'scripts'):
            continue
        first = cells[0]
        i = is_id(first)
        if i:
            out.setdefault(i, []).append('%s:%d' % (path, ln))
        else:
            for piece in re.split(r'[\s,;]+', first):
                j = is_id(piece)
                if j:
                    out.setdefault(j, []).append('%s:%d' % (path, ln))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--doc', action='append', default=[])
    ap.add_argument('--scripts', default='.')
    ap.add_argument('--inventory', default='')
    ap.add_argument('--direction', default='both', choices=['both', 'doc', 'rows'])
    ap.add_argument('--emit-index', default='')
    ap.add_argument('--index', default='')
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--quiet', action='store_true')
    a = ap.parse_args()
    if a.emit_index:                     # generating the index needs the scripts only, not a doc
        srows, fixtures, defects = script_rows(a.scripts)
        open(a.emit_index, 'w').write(render_index(srows))
        print('wrote %s: %d rows, %d manual, %d control'
              % (a.emit_index, len(srows),
                 sum(1 for v in srows.values() for d in v if d['kind'] == 'manual'),
                 sum(1 for v in srows.values() for d in v if d['kind'] == 'control')))
        print_defects(defects)
        print('fixtures skipped: %d%s' % (len(fixtures), describe_fixtures(fixtures)))
        return 1 if defects else 0
    docs = a.doc or ['QA_MATRIX.md']
    doc, per_doc = {}, {}
    for d in docs:
        if not os.path.exists(d):
            print('missing doc: ' + d); return 2
        got = doc_ids(d)
        per_doc[d] = got
        for k, v in got.items():
            doc.setdefault(k, []).extend(v)
    srows, fixtures, defects = script_rows(a.scripts)
    rows = {k: ['%s:%d' % (d['script'], d['line']) for d in v] for k, v in srows.items()}
    inv = inventory_ids(a.inventory)
    idx_path = a.index or os.path.join(a.scripts, 'ROW_INDEX.md')
    stale = False
    if os.path.exists(idx_path):   # read for ids, and compared against a fresh render for freshness
        inv.update(inventory_ids(idx_path))
        on_disk = open(idx_path, errors='ignore').read().rstrip('\n')
        if on_disk != render_index(srows).rstrip('\n'):
            stale = True
            print('STALE: %s does not match the scripts; regenerate with --emit-index and commit it' % idx_path)
    # A doc id is also satisfied by a row that extends it: the matrix names T03, the script declares
    # T03-VISUAL. Without this the tool reports naming differences as missing rows and becomes noise, and
    # noise is how a real miss (F19, which had no row at all) gets ignored.
    def covered_by(k, table):
        return k in table or any(r.startswith(k + '-') for r in table)
    missing_in_scripts = sorted(k for k in doc if not covered_by(k, rows))
    unlisted = sorted(k for k in rows if not covered_by(k, doc) and not covered_by(k, inv))
    res = {
        'doc_ids': len(doc), 'script_rows': len(rows), 'inventory_ids': len(inv),
        'doc_ids_with_no_row': missing_in_scripts, 'rows_in_no_doc': unlisted,
        'fixtures_skipped': len(fixtures), 'fixtures': fixtures, 'fixture_defects': defects,
    }
    if a.json:
        print(json.dumps(res, indent=1)); 
    else:
        if not a.quiet:
            print('doc: %d ids, scripts: %d rows, inventory: %d ids' % (len(doc), len(rows), len(inv)))
        if a.direction in ('both', 'doc'):
            print('doc ids with no row in any script: %d' % len(missing_in_scripts))
            for k in missing_in_scripts:
                print('  %-22s %s' % (k, ', '.join('%s:%d' % x for x in doc[k][:3])))
        if a.direction in ('both', 'rows'):
            print('script rows named in no doc%s: %d' % ('' if inv else ' and no inventory', len(unlisted)))
            for k in unlisted:
                print('  %-22s %s' % (k, ', '.join(rows[k][:2])))
        # Always printed, including zero: a skip count that only appears when it is non-zero cannot be told from a
        # run of an older tool, and this number is the difference between a population and a population with a hole.
        print_defects(defects)
        print('fixtures skipped: %d%s' % (len(fixtures), describe_fixtures(fixtures)))
        print('note: names only. Reachability, whether a row can fail, and whether it ever ran are not checked here.')
    bad = 0
    if defects: bad = 1     # a skip the tool cannot stand behind is a defect in any direction
    if a.direction in ('both', 'doc') and missing_in_scripts: bad = 1
    if a.direction in ('both', 'rows') and unlisted: bad = 1
    if stale: bad = 1   # a committed generated file that disagrees with the scripts is stale in any direction
    return bad


if __name__ == '__main__':
    sys.exit(main())
