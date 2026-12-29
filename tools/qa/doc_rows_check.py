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
import time as _time

ID = re.compile(r'^[A-Z][A-Za-z0-9]*(?:[-_][A-Za-z0-9]+)*$')
# A DOT IS NOT PART OF AN ID IN THIS TREE, AND THE BLIND SPOT NAMES ITSELF RATHER THAN WIDENING. Measured on
# 2026-12-29: QA_MATRIX carries 778 distinct bracketed ids and not one of them contains a dot, so accepting a
# dotted id would buy nothing today and would re-open a shape the tree has stopped using - the first prose
# "1.0" or version string after a capitalised word would become a claimed id with no row, which is a gate
# inventing debt. What a reader CAN do is say when it looked at something id-shaped and refused it, so the next
# person to write a dotted id is told why it is invisible instead of being silently ignored.
ID_DOTTED = re.compile(r'^[A-Z][A-Za-z0-9]*(?:[-_.][A-Za-z0-9]+)*$')

# THE EXCLUSION IS PRINTED FOR THE PERSON RUNNING THE CHECK, AND FOR NOBODY ELSE. This module is also imported as a
# reader by other checks (matrix_counts among them), and a reader that prints is a reader that puts its own lines in
# somebody else's output: the first version printed straight to stdout, which showed up inside matrix_counts --self-test
# as four printed lines that were neither a case nor a declared detail and failed its "a fresh copy checks clean" case.
# So the lines are collected always and printed only when this file is the thing being run.
PRINT_EXCLUSIONS = False
EXCLUSIONS = []
DOTTED = []


def _dotted_not_id(tok, path, ln):
    """Say that this token was id-shaped and refused for its dot, once per token, by file and line.

    THE SENTENCE IS THE FIX. A gate that cannot see a shape and does not say so makes its own blind spot permanent: the
    next person writes BDFIT-fs1.0, nothing counts it, and the silence reads as agreement. This prints only when this
    file is the thing being run, for the reason PRINT_EXCLUSIONS exists - it is imported as a reader by other checks.
    """
    rec = (tok, os.path.basename(path), ln)
    if rec in DOTTED:
        return
    DOTTED.append(rec)
    if PRINT_EXCLUSIONS:
        print('doc: DOTTED-NOT-ID %s at %s:%d - a dot is not part of an id in this tree, so this reader cannot see it in '
              'either direction: it neither demands a row for it nor counts a script that declares it. A family built at '
              'run time is declared beside the loop that emits it, "# ROW-FAMILY: <stem><var> in <VARS>", which '
              'row_population_check.py expands (viewer_fit.sh:80).'
              % (tok, os.path.basename(path), ln))


def _excluded(msg):
    EXCLUSIONS.append(msg)
    if PRINT_EXCLUSIONS:
        print(msg)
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
# THE FLOOR, AND WHY IT NEEDS A LINE FOR A WRAPPER. row_population_check.emitter_names() derives an emitter from a body that
# APPENDS a row, so a wrapper that forwards to a derived emitter is invisible to the derivation - the row still runs and the
# reader stops seeing its call sites. resl was the first (that is why this set exists); resnc is the second, and it went blind
# on 2026-12-14 when it was refactored to `precondition_row "$1" "$2" "$3" "$r"`: four call sites (TV1, TV2, TV3, TV5 in
# qa_touch.sh) stopped being counted, the matrix's F01 row fell 53 -> 50 emissions and the script total 1234 -> 1230, and no
# row stopped running. A wrapper that delegates is a declaration; the floor is where that is said.
KNOWN_EMITTERS = {'res', 'resm', 'resn', 'resnc', 'row'}


TOKEN = re.compile(r'[A-Za-z0-9_.\-]+')


def _rpc():
    import row_population_check as _mod        # no cycle: that module imports this one only inside a function
    return _mod


def decl_positions(lines, path=None):
    """{emitter: the argument position its own id arrives in}, derived, plus the floor.

    THE SAME MAP THE POPULATION READER USES, so the index and the ledger comparison cannot disagree about where an id
    lives. gate_walk.sh's frame() takes the screenshot name first and the row id second; reading a first argument saw none
    of its eleven rows, and both readers said so in the same silence.
    """
    return _rpc().emitter_positions(lines, path, extra={n: 1 for n in KNOWN_EMITTERS})


_ONE_PATTERN = {}


def _pattern(name):
    """The compiled call-site pattern for one emitter name, built once for the whole run.

    KEYED BY NAME, NOT BY THE POSITIONS MAP. The first version of this cache keyed on the map, and every script produces a
    slightly different map, so it missed 189 times out of 189: 37,947 calls each escaping and compiling ~23 patterns, 868k
    re.escape calls to read 892 rows. The pattern depends on the name alone.
    """
    pat = _ONE_PATTERN.get(name)
    if pat is None:
        pat = re.compile(r'(?<![A-Za-z0-9_.$-])' + re.escape(name) + r'\s+(.*)$')
        _ONE_PATTERN[name] = pat
    return pat


_ORDER = {}


def _compiled(positions):
    """[(name, id-position, compiled pattern)] in longest-name-first order, ordered once per map."""
    key = tuple(sorted(positions.items(), key=lambda kv: -len(kv[0])))
    got = _ORDER.get(key)
    if got is None:
        got = [(name, k, _pattern(name)) for name, k in key]
        _ORDER[key] = got
    return got


def call_sites(line, positions):
    """[(start, name, the token at that emitter's id position or '')] for every emitter call on this line.

    The token is the leading id-shaped run of that argument, which is how a call site that builds its id (`res L1$T`)
    still declares its base id: the suffix rule in row_population_check.unsatisfied() is what makes L1 cover L1A and L1B.
    A quoted argument, a variable or a position the call does not reach yields '' and declares nothing.
    """
    out = []
    mod = _rpc()
    for name, k, pat in _compiled(positions):
        for m in pat.finditer(line):
            args = mod._call_args(m.group(1))
            arg = args[k - 1] if len(args) >= k else ''
            t = TOKEN.match(arg)
            out.append((m.start(), name, t.group(0) if t else ''))
    return out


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
    # A WORD IS NOT AN ID UNLESS IT IS AN ID'S SHAPE: a digit or all capitals. The Checks cell carries prose as well as
    # ids - R18's reads "File: Open Subfolder moves the project root into the child folder" - and the splitter below hands
    # over each word as a token. "File", "Open" and "Subfolder" passed every rule above (id charset, one capital letter),
    # so the check reported three doc ids that no row could ever declare and reded direction 2 on a correct tree.
    # THE RULE IS QA'S, AND IT WAS VERIFIED BY REGENERATING THE INDEX UNDER IT: ROW_INDEX.md comes back byte-identical, so
    # no row's coordinates move, and every id with a digit (R15a-VIEW-TEXT, EF08c, GT5c) or without one but all-uppercase
    # (ALL, BOOT, TREE) is untouched. A title-case test alone would have let "File2" through; this does not.
    if not tok.isupper() and not re.search(r'[0-9]', tok):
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


def is_doc_id(tok):
    """An id a DOCUMENT may name: the script-side test, then the id shape.

    THE DOCUMENT IS PROSE AND A SCRIPT IS NOT. A Checks cell carries sentences, and the words in those sentences are
    acronyms: F03's first clause reads "the picker opens inside the project folder from the launch's own document URI
    and lists flow.py", and the plain test took URI for a row id - no script emits URI, so the doc named an orphan and
    both directions reded on a correct tree. HTTP, JSON, API, APK, CSV, SSH and LSP would each have done the same the
    first time one was written. Lowercasing the sentence clears one instance and leaves the next one, so the reader
    changed instead.
    THE RULE IS THAT AN ID LOOKS LIKE AN ID, AND THE POSITION IS WHAT MAKES IT ONE: a token carries a digit or a hyphen,
    or it is an all-caps word that stands alone in its comma-separated segment or sits beside a shaped id in that
    segment. That admits every word id this tree declares (TREE, ALL, BOOT, DOC, OPEN ...) with no list to keep in step,
    and it admits the next acronym never. doc_ids() applies the position; this function is the shared shape test.
    THE SCRIPT SIDE KEEPS THE PERMISSIVE TEST ON PURPOSE: "res WORD ..." is a declaration whatever the word is, and a
    stricter test there would silently drop a row out of the inventory and out of ROW_INDEX.md. If a document cannot
    name a declared word id, direction 2 reds and names it, which is the visible failure.
    """
    i = is_id(tok)
    if not i:
        return None
    return i


def doc_ids(path, known=None):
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
        # A CLAUSE IN BRACKETS IS A DECLARATION, NOT PROSE, AND THIS READER COULD NOT SEE ONE. The Checks cell's dominant
        # form is "a clause [ID]; another clause [ID]", and the splitter below hands a bracketed id to is_doc_id with the
        # bracket still on it, which is not an id's shape - so every criterion-level declaration was invisible here. What
        # kept the tree green was the inventory: the comparison falls back to ROW_INDEX's ids, which are the SCRIPT's
        # declarations, so for those rows the document was never checked against the scripts at all. Measured at
        # d10a4dcc: 978 ids are declared inside brackets, and 91 of them appear nowhere else in the matrix, so 91
        # declarations were being dropped in silence - one of them per row is what a reader sees as "the last id".
        brackets = [m.group(1) for m in re.finditer(r'\[([^\]]*)\]', checks)]
        checks = re.sub(r'\[([^\]]*)\]', ' ', checks)
        for part in brackets + re.split(r'[,+/]| and | or ', checks):
            # AN ALL-CAPS WORD IS AN ID ONLY WHEN IT STANDS AS ONE. A Checks cell is a sentence as well as a list, and
            # the words in the sentence are acronyms: F03's first clause reads "the picker opens inside the project
            # folder from the launch's own document URI and lists flow.py", and the plain test took URI for a row id.
            # No script emits URI, so the document named an orphan and both directions reded on a correct tree; HTTP,
            # JSON, API, APK, CSV, SSH and LSP would each have done the same the first time one was written.
            # THE POSITION IS THE EVIDENCE, not a list of allowed words: an id either carries a digit or a hyphen, or
            # it is an all-caps word that stands alone in its comma-separated segment or sits beside a shaped id in it.
            # "MIDROW" alone in a cell and "F03 TREE MA08" are declarations; "document URI" is prose. That admits every
            # word id this tree declares (TREE, ALL, BOOT, DOC, OPEN ...) without a list to keep in step, and it admits
            # the next acronym never, which is what a hardcoded exception list would have failed to do.
            tokens = part.split()
            shaped = any(re.search(r'[0-9-]', (is_id(x) or '')) for x in tokens)
            for piece in tokens:
                for t in expand(piece):
                    t = t.rstrip(':')
                    i = is_doc_id(t)
                    if not i:
                        bare = t.strip().strip('`*')
                        if '.' in bare and ID_DOTTED.match(bare):
                            _dotted_not_id(bare, path, ln)
                        continue
                    if not re.search(r'[0-9-]', i) and len(tokens) > 1 and not shaped:
                        continue
                    # A WORD BESIDE A SHAPED ID IS THE AMBIGUOUS CASE: "UTF-16LE BOM" put BOM in the doc population
                    # because a shaped id stood in the same segment, so a clause about an encoding named a row no
                    # script declares. Position cannot settle it - "TREE, MA08" is a real pair - so the inventory
                    # does: a word no script declares, standing beside a shaped id, is prose. A word alone in its
                    # segment is still a declaration, so a genuinely new all-caps id is still reported.
                    if (not re.search(r'[0-9-]', i)) and len(tokens) > 1 and shaped and known is not None and i not in known:
                        continue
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
            # A SCRIPT THAT IS NOT MEASURING THE APP IS NOT A ROW POPULATION. One shape says so about itself and is
            # excluded here, BY NAME AND WITH THE REASON PRINTED: a script whose header declares MEASUREMENT ONLY
            # (preview_scale.sh: timings, no verdict). Claiming it in a feature row would rename an id into a passing
            # shape, and leaving it in the population makes the coverage number describe something the gate does not
            # measure. The exclusion is printed rather than silent: a script that left the population without a stated
            # reason is a script somebody hid.
            #
            # A *_selftest.sh IS NO LONGER EXCLUDED WHOLESALE, and this line is why five of this tool's own cases were
            # red. The blanket skip was written when a self-test's ids were all fixtures and the reader could not tell a
            # generated one from a real one; it then ran BEFORE the heredoc rule below and made that rule unreachable in
            # exactly the files it was written for. A self-test's heredoc bodies are not declarations (generated()), and a
            # declaration in the self-test's own body is a row of that self-test, which is what fixture 9 asserts. The
            # fixture-list defect below is how a self-test used to say "these are not mine"; it is retired.
            _head = '\n'.join(lines[:12]).upper()
            if 'MEASUREMENT ONLY' in _head:
                _excluded('EXCLUDED: %s - declares MEASUREMENT ONLY in its header: it reports timings, not a verdict' % rel)
                continue
            hd = heredoc_ranges(lines)
            positions = decl_positions(lines, p)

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
            text = '\n'.join(lines)
            helpers = _helpers(text)
            for ln, line in enumerate(lines, 1):
                for start, name, arg in call_sites(line, positions):
                    if not code_position(line, start):            # commented out, or inside a quoted string
                        continue
                    if not arg or arg.startswith('$'):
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
                    kind = 'asserting'
                    # resm writes MANUAL and resn writes NO-SIGNAL - two states, not one verdict under two names, which
                    # is what this comment used to say. What matters here is unchanged: neither is an assertion, and this
                    # reader used to know only res, so every row declared through resm or resn was invisible here and in
                    # ROW_INDEX. Counted as non-asserting, which is what both are.
                    # THE KIND COMES FROM THE EMITTER'S NAME now, not from four characters of the line: the name is
                    # what decides the verdict, and slicing the line at the match would read a wrapper's name instead.
                    if name in ('resm', 'resn'):
                        kind = 'manual'
                    elif re.search(r'(CTRL|CTL)', i):
                        kind = 'control'
                    near_mut = [x for x in muts if 0 <= ln - x[0] <= 25]
                    near_grd = [x for x in guards if 0 <= ln - x[0] <= 25]
                    gname = near_grd[-1][1] if near_grd else ''
                    gbasis = _guard_basis(lines, text, helpers, ln, gname) if near_grd else ''
                    out.setdefault(i, []).append({
                        'script': os.path.relpath(p, root), 'line': ln, 'kind': kind,
                        'mutation': near_mut[-1][1] if near_mut else '',
                        'guard': near_grd[-1][1] if near_grd else '',
                        'guard_basis': gbasis,
                        'guard_read': (_read_guard(lines, text, helpers, guards, ln, gname)
                                       if gbasis == 'proximity' else ''),
                        'guard_narrow': (_guard_basis_narrow(lines, text, helpers, ln, gname)
                                         if gbasis == 'derived' else '')})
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



def _helpers(text):
    """name -> the body of each shell function in [text], built ONCE per script.

    THE COST THIS EXISTS TO REMOVE. The guard readers below were written per row and each of them re-joined the file
    and re-scanned it for function definitions, so a 759-row tree paid for the whole text three times per row: index
    emission went 0.74s -> 19.84s on the same tree, 27x, measured before and after on one box. The resolution is per
    SCRIPT now - one join, one pass for the helpers - and each row's question is answered from those two, which is the
    difference between linear in scripts and linear in rows."""
    out = {}
    for m in re.finditer(r'^([a-z_][a-z0-9_]*)\(\)\s*\{', text, re.M):
        j = text.index('{', m.start())
        d = 0
        for k in range(j, len(text)):
            if text[k] == '{':
                d += 1
            elif text[k] == '}':
                d -= 1
                if d == 0:
                    out[m.group(1)] = text[j:k + 1]
                    break
    return out


def _row_body(lines, ln):
    """The lines a row's verdict is computed in: the emitter statement plus the block that encloses it.

    A row's guard is read somewhere in its own block, not anywhere in the file, so the block is what a reading of the
    guard is measured against. Extracted from _guard_basis when the second reader (what the row DOES read) needed the
    same walk: two copies of this walk would drift, and the two answers would then disagree for a reason that has
    nothing to do with the rows."""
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
    return start, '\n'.join(lines[start:ln])


_READ_RE = {}


def _read_re(name):
    """(declaration pattern, read pattern) for one name, compiled once.

    _reads_in runs once per (row, guard) and _reads once per (row, guard, helper): 21,566 and 307,965 re.escape calls on
    this tree, all of them rebuilding the same two patterns for the same handful of names. The patterns depend on the
    name alone.
    """
    got = _READ_RE.get(name)
    if got is None:
        got = (re.compile(r'^\s*(?:export\s+|local\s+|readonly\s+)?%s=' % re.escape(name)),
               re.compile(r'\$\{?%s\b' % re.escape(name)))
        _READ_RE[name] = got
    return got


def _reads_in(txt, name):
    """True when [txt] READS [name] - as opposed to declaring it.

    THE DECLARATION IS NOT A READ, and treating it as one is what made this label lie. `NAME=${NAME:-0}` contains
    `${NAME`, so the plain substring test answered "the row reads NAME" for every row whose guard was declared inside
    the block the walk returned - which for a row at column 0 is everything above it up to the last `fi`. The test
    below skips a line that IS that declaration, so what is left is a read: `"${NAME:-0}"` in a condition, `$NAME`,
    `${NAME}`, or the name inside a helper the row calls."""
    decl, read = _read_re(name)
    for l in txt.split('\n'):
        if decl.match(l):
            continue
        if read.search(l):
            return True
    return False


EMITTERS = ('res', 'resn', 'resm')


_WORD_SET = {}


def _words(text):
    """The identifier-shaped words in a body, as a set, computed once per distinct body.

    THE HELPER LOOP SEARCHED THE SAME BODY ONCE PER HELPER. _reads runs once per (row, guard) and then walks every helper
    the file defines - about thirty-five - running a word-boundary regex against the row's body each time: 308k regex
    searches, 0.83s of a 2.6s emission, to answer "does this body name this helper". The body does not change inside that
    loop, so its words are read once and membership is a set lookup.
    """
    got = _WORD_SET.get(id(text))
    if got is None or got[0] is not text:
        got = (text, frozenset(re.findall(r'[A-Za-z_][A-Za-z0-9_]*', text)))
        _WORD_SET[id(text)] = got
    return got[1]


_WORD_RE = {}


def _word_re(name):
    pat = _WORD_RE.get(name)
    if pat is None:
        pat = re.compile(r'\b%s\b' % re.escape(name))
        _WORD_RE[name] = pat
    return pat


def _reads(text, helpers, body, guard, skip_emitters=False):
    """True when [guard] is read by the row's body, or by a helper that body calls.

    The helper half is the weak one and it is why the answer is a label rather than a fact: a name that appears in a
    called helper is read by SOMETHING the row reaches, not necessarily by the branch that produced its verdict."""
    if _reads_in(body, guard):
        return True
    for name, hbody in helpers.items():
        # THE EMITTERS ARE THE WRITERS, NOT THE ROW'S LOGIC. res() reads ${ANRROW:-0} to decide whether the crash rows
        # judge a capture, so counting it as a helper makes EVERY row in the file read ANRROW - which is how CARET-READY
        # was reported as hanging on ANRROW, a name its verdict never touches. The read side skips them; the derived
        # side keeps them for now, because dropping them there moves existing labels and that is its own measurement.
        if skip_emitters and name in EMITTERS:
            continue
        if name not in _words(body):
            continue
        if _reads_in(hbody, guard):
            return True
    return False


def _guard_basis(lines, text, helpers, ln, guard):
    """DERIVED when the row's own emitter statement, the block that encloses it, or a helper it calls reads the guard;
    PROXIMITY when the guard came only from the 25-line rule.

    WHY THIS EXISTS. The rule above assigns a row the nearest `${NAME:-0}` within 25 lines. Measured on this tree: of 420
    rows carrying a guard, 127 name it on the emitter line, 108 more sit in a block whose condition reads it, and about
    199 read it nowhere in their own body - none of them contradicted by a different guard, so the verdicts are fine and
    what is wrong is the document claiming a certainty it does not have. Labelling the cell is the cheap half of that fix:
    it removes the false claim now, and it turns those rows into a worklist the later data-flow pass can move cell by cell.
    """
    _, body = _row_body(lines, ln)
    return 'derived' if _reads(text, helpers, body, guard) else 'proximity'


def _enclosing_conditions(lines, ln):
    """The if/elif/while headers that actually enclose the row, innermost first, found by indent."""
    out = []
    cur = len(lines[ln - 1]) - len(lines[ln - 1].lstrip())
    for p in range(ln - 2, -1, -1):
        l = lines[p]
        if not l.strip():
            continue
        ind = len(l) - len(l.lstrip())
        if ind < cur and re.match(r'\s*(if|elif|while)\b', l):
            out.append(l)
            cur = ind
            if cur == 0:
                break
    return out


def _guard_basis_narrow(lines, text, helpers, ln, guard):
    """The same question as _guard_basis, asked over the emitter line and its enclosing conditions only.

    WHY BOTH ARE COMPUTED. _row_body returns everything above the row up to the last `fi` when the row sits at
    column 0, so a name read ANYWHERE in that span makes the row 'derived'. That is how a row can be labelled derived
    by a read forty lines above it that has nothing to do with its verdict. The difference between the two readings is
    the size of that debt, so it is counted in the index rather than described in prose - a number in a sentence goes
    stale, and this one has to move by itself when the walk is narrowed."""
    body = '\n'.join([lines[ln - 1]] + _enclosing_conditions(lines, ln))
    return 'derived' if _reads(text, helpers, body, guard) else 'proximity'


def _read_guard(lines, text, helpers, guards, ln, assigned):
    """The `${NAME:-0}` the row DOES read, when the 25-line rule assigned it a different one. Empty when it reads none.

    THE TWO CAN DISAGREE, and this is the reader that says so rather than hedging. The rule names the nearest default
    above the row, which is a fact about the file's layout; when the row's body reads a different default, that one is
    what the row actually hangs on, and the index names it: `DECOY (proximity; the row reads REAL)`. When the body
    reads no default at all the cell keeps the bare `(proximity)`, which is the honest statement that this file cannot
    name what the row read - not that the row read nothing."""
    text = '\n'.join(lines)
    # THE EMITTER LINE, AND ONLY THE EMITTER LINE. Three wider readings were measured on this tree and each named a
    # name the row does not hang on: the whole block above the row (61 of 200 proximity rows "read" something, most of
    # them through an unrelated top-level `if`), the block plus the enclosing if/elif/while headers (64), and either of
    # those with the emitters skipped (7 - but two of the seven were an OUTER precondition, so "the row reads X" was
    # still a half-truth). The emitter statement is where the verdict's input is computed, so a name found there is the
    # one claim this file can make without hedging, and 4 rows have one.
    body = lines[ln - 1]
    best, bestd = '', None
    for cln, name in guards:
        if name == assigned or cln > ln:
            continue              # only a default at or above the row can be one it hangs on
        if not _reads(text, helpers, body, name, skip_emitters=True):
            continue
        d = ln - cln
        if bestd is None or d < bestd:
            best, bestd = name, d
    return best


def step_lookup():
    """{id: (cell, kind)} for the Step column: the step a row evidences, read from its feature row's declaration.

    A LOOKUP, NOT A GUESS. step_map reads each feature row's declared clauses; an id claimed by exactly one step gets
    that step, an id claimed by two at criterion level gets both and says CONFLICT, an id that appears only in the plain
    id lists of several rows gets no step at all and says so with the rows that name it, and an id no feature row names
    gets "-". The Guard column's 206 "(proximity)" cells are the counter-example: those are a rule's guess, and a guessed
    step would be exactly as free.

    A CONFLICT IS PRINTED AND COUNTED, NEVER FAILED, and that is the whole reason this paragraph exists. The count in
    ROW_INDEX's header is the only place it surfaces and no gate exits non-zero on it, so a second claim on one id lands
    quietly: a cell that declares an id another cell already declares is how it happens (UX2-SETTINGS, declared by UX2
    and proposed for F17b, measured at 290d415e), and the reader is the only thing that catches it. Two steps claiming one
    row is a claim that the row evidences both, so treat a rising count as a defect to read rather than a table to trust.
    """
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import step_map
    rows = step_map.feature_rows()
    claims, conflicts, ambiguous = step_map.step_of_id(rows)
    out = {}
    for i, steps in claims.items():
        if len(steps) > 1:
            out[i] = ('CONFLICT: ' + ' and '.join(sorted(steps)), 'conflict')
        else:
            out[i] = (next(iter(steps)), 'step')
    for i, steps in ambiguous:
        out[i] = ('ambiguous (%s)' % ', '.join(sorted(steps)), 'ambiguous')
    return out


def render_index(rows):
    guarded = derived = proximity = named = broad_only = 0
    for k in sorted(rows):
        for d in rows[k]:
            if d['guard']:
                guarded += 1
                if d.get('guard_basis') == 'proximity':
                    proximity += 1
                    if d.get('guard_read'):
                        named += 1
                else:
                    derived += 1
                    if d.get('guard_narrow') == 'proximity':
                        broad_only += 1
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
           'reads. An unmarked guard was read in one of those places. Where the row reads a DIFFERENT default the cell',
           'names it after the mark - "the row reads X" - so the two disagreeing is stated rather than hedged; the rows',
           'with a bare (proximity) read no default at all, and that is a fact about the row, not about this reader.',
           '',
           # THE COUNTS ARE COMPUTED FROM THE TABLE THEY DESCRIBE. Written by hand they disagreed with it inside one
           # day - the header said 420 guards and 199 marked while the table held 422 and 200 - which is the same defect
           # as every other one this week: a document asserting a number no code verified.
           ('Counts, computed from the rows below: %d carry a guard, %d derived, %d proximity (%.0f%%), and %d of the'
            ' proximity rows name the default the row does read. Of the derived rows, %d are derived only because the'
            ' walk reached a read above them - a narrower reading (the emitter line and its enclosing conditions) says'
            ' proximity for those, and that count is the size of the tightening this label is waiting on.')
           % (guarded, derived, proximity, (100.0 * proximity / guarded) if guarded else 0.0, named, broad_only),
           '',
           '| Row | Script | Line | Kind | Mutation | Guard | Step |',
           '| --- | --- | --- | --- | --- | --- | --- |']
    steps = step_lookup()
    counts = {'step': 0, 'ambiguous': 0, 'conflict': 0, 'none': 0}
    body = []
    for k in sorted(rows):
        for d in rows[k]:
            g = d['guard'] or '-'
            if d.get('guard_basis') == 'proximity':
                g += ' (proximity; the row reads %s)' % d['guard_read'] if d.get('guard_read') else ' (proximity)'
            cell, kind = steps.get(k, ('-', 'none'))
            counts[kind] = counts.get(kind, 0) + 1
            body.append('| %s | %s | %d | %s | %s | %s | %s |'
                        % (k, d['script'], d['line'], d['kind'], d['mutation'] or '-', g, cell))
    # THE STEP COLUMN'S OWN COUNTS, computed from the cells below it and stated in the header.
    hdr.insert(-3, 'The Step column is a lookup: the step whose feature row declares this id as the asserting row for one'
                   ' of its criteria, read by tools/qa/step_map.py from QA_MATRIX.md. Of the %d rows below, %d name a'
                   ' step, %d say ambiguous with the rows that name the id and no step, %d say CONFLICT, and %d are "-"'
                   ' because no feature row claims the id. A "-" is a row no step evidences; it is not a row assigned to'
                   ' the nearest step.'
                   % (sum(counts.values()), counts.get('step', 0), counts.get('ambiguous', 0), counts.get('conflict', 0),
                      counts.get('none', 0)))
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
    global PRINT_EXCLUSIONS
    PRINT_EXCLUSIONS = True
    ap = argparse.ArgumentParser()
    ap.add_argument('--doc', action='append', default=[])
    # THE SCRIPTS DEFAULT RESOLVES BESIDE THIS FILE, for the same reason the doc default does: '.' is the caller's
    # working directory, so from outside the tree the walk found zero scripts and reported every doc id as unrowed -
    # fail-closed, but a verdict about where the command was run rather than about the tree. dev B measured it from an
    # empty directory: "doc: 740 ids, scripts: 0 rows", 740 ids with no row, exit 1.
    ap.add_argument('--scripts', default=os.path.dirname(os.path.abspath(__file__)))
    ap.add_argument('--inventory', default='')
    ap.add_argument('--direction', default='both', choices=['both', 'doc', 'rows'])
    ap.add_argument('--emit-index', nargs='?', const='@default', default='')
    ap.add_argument('--index', default='')
    ap.add_argument('--json', action='store_true')
    ap.add_argument('--quiet', action='store_true')
    a = ap.parse_args()
    if a.emit_index:                     # generating the index needs the scripts only, not a doc
        # THE INDEX HAS ONE HOME, AND THIS REFUSES TO WRITE ANYWHERE ELSE. `--emit-index ROW_INDEX.md` run from the
        # repo root wrote a second, root-level ROW_INDEX.md that nothing reads: this checker reads
        # <scripts>/ROW_INDEX.md, so the real index stayed stale while a 2228-line copy sat in the tree looking
        # current. A derived file in the wrong path is worse than a missing one, because it looks like the answer.
        _idx = os.path.join(a.scripts, 'ROW_INDEX.md')
        _target = _idx if a.emit_index == '@default' else a.emit_index
        if os.path.realpath(_target) != os.path.realpath(_idx):
            # A SECOND INDEX INSIDE THE TREE IS THE DEFECT; A SCRATCH COPY OUTSIDE IT IS HOW A DIFF IS TAKEN. This guard
            # used to refuse every path but the canonical one, which also refused the two callers that need a scratch
            # file: index_stage.sh --check emits into a temp file and diffs it, and this checker's own selftest emits
            # into its fixture directory. The first made `derived_tables.sh --stage` fail on its own instruction
            # ("ROW_INDEX.md is stale - regenerate with --stage") with no way forward, and the second left six cases of
            # doc_rows_check_selftest red. The rule the guard states is about the TREE - one home, no look-alike beside
            # it - and a temp path outside the tree is not a home.
            # THREE DIRNAMES: tools/qa/doc_rows_check.py -> tools/qa -> tools -> the repo root. Two gave `tools`,
            # which let a root-level ROW_INDEX.md through - the exact copy this guard was written about.
            _tree = os.path.realpath(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
            _t = os.path.realpath(_target)
            if _t == _tree or _t.startswith(_tree + os.sep):
                print('doc_rows_check: refusing to write %s - a second index inside the tree is what this guard '
                      'exists for, and the one this checker reads is %s. Emit there, or emit outside the tree when '
                      'you are taking a diff.' % (_target, _idx))
                return 2
        a.emit_index = _target
        # THE DURATION IS PART OF WHAT THIS PRINTS. Index emission is paid by every landing, every prepush
        # regeneration and every doc check in the host set, so its cost is a property of the tool that a reader has to
        # be able to compare: a number in the log can be compared next time, and a duration nobody sees is discovered
        # by a killed landing. emit_cost_check.py ratchets this line's time against the last accepted one.
        _t0 = _time.monotonic()
        srows, fixtures, defects = script_rows(a.scripts)
        # RENDER BEFORE YOU OPEN THE TARGET, BECAUSE THE TARGET IS AN INPUT. `open(path, 'w')` runs before the argument
        # to write() is evaluated, so the file is truncated first and render_index then runs against an EMPTY
        # ROW_INDEX.md - which step_map reads for the Step column. Emitting to a temp path produced 513 rows naming a
        # step and emitting in place produced 466, every time, from the same tree: the generator was corrupting the
        # input it renders from, and then the checker called the file it had just written stale. That is why "ROW_INDEX
        # is fresh" kept reding on trees whose rows were fine.
        # THE POPULATION IS THE SCRIPTS', NOT THE INDEX'S. Seeded before the render, so the Step column is computed from
        # the ids this run has just read out of the scripts rather than from whatever ROW_INDEX.md happened to hold.
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import step_map as _step_map
        _step_map.seed(srows.keys())
        rendered = render_index(srows)
        open(a.emit_index, 'w').write(rendered)
        _dt = _time.monotonic() - _t0
        print('wrote %s: %d rows, %d manual, %d control in %.2fs'
              % (a.emit_index, len(srows),
                 sum(1 for v in srows.values() for d in v if d['kind'] == 'manual'),
                 sum(1 for v in srows.values() for d in v if d['kind'] == 'control'), _dt))
        print_defects(defects)
        print('fixtures skipped: %d%s' % (len(fixtures), describe_fixtures(fixtures)))
        return 1 if defects else 0
    # THE DEFAULT DOC RESOLVES BESIDE THIS FILE, NOT BESIDE THE CALLER. With a bare 'QA_MATRIX.md' the check answered
    # "missing doc: QA_MATRIX.md" and returned 2 whenever it was run from anywhere but the repo root, so the verdict
    # depended on the working directory and a run that meant to check the rows reported a missing file instead. A path
    # relative to this script is the only default that means the same thing from every directory.
    docs = a.doc or [os.path.join(os.path.dirname(os.path.abspath(__file__)), 'QA_MATRIX.md')]
    # THE SCRIPT ROWS COME FIRST SO THE DOC READER CAN TELL A WORD FROM A ROW: a word beside a shaped id is prose unless
    # some script declares it, and only the scripts can answer that. The two halves do not depend on each other.
    srows, fixtures, defects = script_rows(a.scripts)
    known = set(srows) | set(inventory_ids(a.inventory))
    doc, per_doc = {}, {}
    for d in docs:
        if not os.path.exists(d):
            print('missing doc: ' + d); return 2
        got = doc_ids(d, known)
        per_doc[d] = got
        for k, v in got.items():
            doc.setdefault(k, []).extend(v)
    rows = {k: ['%s:%d' % (d['script'], d['line']) for d in v] for k, v in srows.items()}
    inv = inventory_ids(a.inventory)
    idx_path = a.index or os.path.join(a.scripts, 'ROW_INDEX.md')
    stale = False
    if os.path.exists(idx_path):   # read for ids, and compared against a fresh render for freshness
        # THE TARGET IS NOT AN INPUT. When this run is writing the index, reading the file it is about to overwrite feeds
        # the OLD file's inventory into the new render, so writing in place never converges: `--emit-index ROW_INDEX.md`
        # produced 466 rows naming a step where an emit to a temp path produced 513, and every checker then called the
        # file stale. The inventory is for the freshness comparison, not for the render, so it is read only when this run
        # is not the one writing the file.
        if not getattr(a, 'emit_index', None):
            inv.update(inventory_ids(idx_path))
        on_disk = open(idx_path, errors='ignore').read().rstrip('\n')
        sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
        import step_map as _step_map
        _step_map.seed(srows.keys())
        want = render_index(srows).rstrip('\n')
        if on_disk != want:
            stale = True
            # DIAGNOSE THE TABLE RENDERED AGAINST NOTHING RATHER THAN CALL IT STALE. A Step column computed with no id
            # population is what a tree without this file produces, and the old message sent the reader to regenerate in
            # place - which happens to work and hides that the generator read its own output.
            _step_map.seed(())
            without = render_index(srows).rstrip('\n')
            _step_map.seed(srows.keys())
            if on_disk == without:
                print('STALE: %s was rendered with no id population, so its Step column was computed as if no row '
                      'existed - that is the table a tree without this file produces, not a table of this tree. '
                      'Regenerate with --emit-index from a tree that has this file, and if you are regenerating from a '
                      'tree where it is absent, the generator is reading its own output '
                      '(tools/qa/generator_selfread_check.py)' % idx_path)
            else:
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
