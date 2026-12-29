#!/usr/bin/env python3
"""Which roadmap step a row id evidences, read from the feature row that declares it.

WHY THE FEATURE ROW AND NOT THE SCRIPT. The bar's rule is per CRITERION: a step counts when every acceptance criterion has
a passing asserting row. Only the feature row can say which id asserts which clause - R18's Checks cell writes its eight
clauses out and names the asserting id in brackets after each. A per-script declaration would give row-to-step and not
criterion-to-row, so a step with eight clauses and one passing row would read complete: a column that cannot see the thing
the rule is about.

LOOKUP, NOT GUESS. This reads an id out of the criterion it is written against. It is not the Guard column's 206
"(proximity)" cells, which a 25-line rule assigned to rows that do not read them. A row id that no feature row claims is
reported as unclaimed rather than assigned to the nearest step.

WHAT IT REFUSES. Two feature rows claiming the same id is a conflict when their steps differ - one id cannot evidence two
steps - and it is reported with both steps rather than resolved by which came first in the file.

WHAT "CLAIMED" MEANS, WRITTEN DOWN BECAUSE TWO READINGS OF IT DISAGREED BY FIFTY. An id is claimed when it appears in a
feature row's Checks cell, in a bracketed clause group OR in that row's declared population list, and the union of those
two places is the rule. Read only the brackets and the population list a row writes out is invisible; read only the
population and every clause's bracket is. Both half-rules were tried on 3950fd40 and neither is the number: bracketed
groups alone leave 317 ids unclaimed, declared lists alone leave 338, and the union leaves 290 of the 955 ids the scripts
emit in 1635 emissions. The 21 Dec figure of 269 was measured on c5c08333 under a third rule that is no longer
reconstructible, which is exactly why the rule is here and not in a message. If a future reading disagrees, it is this
paragraph that says which reading is wrong.

USAGE
  python3 tools/qa/step_map.py                     every id, its step, and the conflicts
  python3 tools/qa/step_map.py --step R18          one step's clauses and the ids asserting each
  python3 tools/qa/step_map.py --self-test
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import matrix_counts  # the one reader of the feature table; see its feature_rows docstring

MATRIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'QA_MATRIX.md')

# A ROW ID: an upper-case token with at least one hyphenated part. Anchored so a bare word in prose is not one.
ID_RE = re.compile(r'\b([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)\b')
# A CRITERION'S IDS ARE THE BRACKETED GROUP AFTER IT, and the clauses are separated by semicolons:
#   "clause text [SUB-OPEN]; clause text [RD-SWITCH, RD-RESTART]; ..."
# A parenthetical group was tried first and could not work: R18's clause text itself contains commas and parentheses, and
# its id group was not at the end of the clause ("RD-SWITCH is the leg that moves the root before the kill, RD-RESTART the
# restore"), so anything splitting on commas or a trailing parenthesis mis-joins clauses.
GROUP_RE = re.compile(r'\[([^\[\]]*)\]')
# A GROUP IS A CLAIM ONLY WHEN IT HOLDS NOTHING BUT ROW IDS AND COMMAS. Two rows of this matrix are ABOUT literal
# brackets ("Ctrl+Shift+[ ]" on F13, "the 's' of s$U(p[q]r)" on F18), so a bracket in prose must not be read as a claim:
# without this, prose brackets became clauses and their contents were searched for ids.
ID_ONLY_RE = re.compile(r'^(?:MANUAL:\s*)?[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+(?:\s*,\s*[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)*$')
# A CLAUSE A HUMAN SIGNS RATHER THAN A ROW ASSERTS IS DECLARED "MANUAL:" INSIDE ITS OWN BRACKET, and nothing else marks it:
#   "his phone shows the folder granted by one finger [MANUAL: R19-GRANT]"
# A clause declared manual-only is satisfied by a MANUAL row in the ledger and lands in a separate attested subtotal, never
# in the instrument one. A prose sentence saying "manual only" would be read by nothing, which is how R19's row carried no
# ids at all: the declaration has to be machine-readable or it is a comment.
MANUAL_PREFIX = 'MANUAL:'

# A ROW ID DOES NOT HAVE TO HOLD A HYPHEN, AND UNTIL THIS EXISTED THE READER WENT BLIND ON EVERY ONE THAT DID NOT.
# GT5, HF4, TT0, TXT0, MA02 are row ids this tree emits, and ROW_INDEX.md lists them. The hyphen requirement in ID_RE and
# ID_ONLY_RE exists for a reason - two rows of this matrix are ABOUT literal brackets, so a bracket in prose must not be
# read as a claim - and the way to keep that reason without losing the ids is to read them against the index: a token is an
# id when the index says a row with that name exists. Widening the shape alone would make [PASS] and [READY] into claims.
INDEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ROW_INDEX.md')
_KNOWN = None


def known_ids(path=None, population=None):
    """{id} for every row ROW_INDEX.md lists - the population a hyphen-less id is checked against.

    A POPULATION CAN BE HANDED IN, AND THE EMIT PATH MUST HAND IT IN. This set decides whether a bracketed group in a
    QA_MATRIX criteria cell is a claim at all (group_is_claim), so it decides which Step cells the index gets - and it
    was answered by opening ROW_INDEX.md, the file the index generator writes. Two fixed points followed: emitting in
    place gave 514 rows naming a step and emitting from a tree without the file gave 467, 47 Step cells apart, and the
    one that was committed looked fresh either way. The ids are already known to the caller: doc_rows_check holds every
    row the scripts emit as srows before it renders. Handing them in makes the render a function of the tree.
    """
    global _KNOWN
    if population is not None:
        _KNOWN = set(population)
        return _KNOWN
    if path is None and _KNOWN is not None:
        return _KNOWN
    out = set()
    p = path or INDEX
    if os.path.exists(p):
        for line in open(p, encoding='utf-8'):
            if not line.startswith('|'):
                continue
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if len(cells) < 2 or cells[0] in ('Row', '') or set(cells[0]) <= set('-: '):
                continue
            out.add(cells[0])
    if path is None:
        _KNOWN = out
    return out


def seed(population):
    """Set the known population for the rest of this process - what an emit path does before it renders."""
    return known_ids(population=population)


RANGE_RE = re.compile(r'^([A-Z][A-Z0-9]*?)(\d+)-([A-Z][A-Z0-9]*?)(\d+)$')


def expand_token(tok, known):
    """[ids] for one comma-separated token: itself, or the range it writes when the index holds every member.

    THE RANGE IS A DECLARATION SHORTHAND AND IT IS NOT AN ID. F06's cell writes TT0-TT6 and GT5-GT8, and a reader that
    kept the range as one token compared a population of ten against clauses naming fifty. Expanding against the index
    rather than by arithmetic keeps it honest: TT0-TT9 does not become ten ids unless the index lists them.
    """
    tok = tok.strip()
    if not tok:
        return []
    m = RANGE_RE.match(tok)
    if m and m.group(1) == m.group(3):
        members = ['%s%s' % (m.group(1), i) for i in range(int(m.group(2)), int(m.group(4)) + 1)]
        if all(x in known for x in members):
            return members
        return [tok]
    return [tok]


def id_tokens(text, known):
    """[ids] for the id tokens in one stretch of text, ranges expanded, hyphen-less ids kept when the index has them."""
    out = []
    for raw in re.split(r'[,\s]+', text or ''):
        raw = raw.strip(' .;:()')
        if not raw:
            continue
        for tok in expand_token(raw, known):
            if ID_RE.fullmatch(tok) or tok in known:
                out.append(tok)
    return out


def group_is_claim(group, known):
    """True when a bracketed group holds nothing but row ids and commas - hyphen-less ids read from the index."""
    body = group.strip()
    if body.startswith(MANUAL_PREFIX):
        body = body[len(MANUAL_PREFIX):].strip()
    if not body:
        return False
    for tok in [t.strip() for t in body.split(',')]:
        if not tok:
            return False
        if ID_ONLY_RE.match(tok):
            continue
        if expand_token(tok, known) and all(x in known for x in expand_token(tok, known)):
            continue
        return False
    return True
STEP_RE = re.compile(r'^((?:[FR]\d{1,2}[a-z]?|UX\d+))\b')


def feature_rows(path=MATRIX):
    """(step, name, checks_cell) for every feature row that names a roadmap step, in file order.

    Rows that name no step are not dropped: no_step_rows() reports them, so the population this tool used is printed
    beside the one matrix_counts prints.
    """
    out = []
    for name, checks in matrix_counts.feature_rows(path):
        m = STEP_RE.match(name)
        if m:
            out.append((m.group(1), name, checks))
    return out


def no_step_rows(path=MATRIX):
    """Feature rows whose name is not a roadmap step: real rows, carrying no step claim."""
    return [name for name, _checks in matrix_counts.feature_rows(path) if not STEP_RE.match(name)]


def declared_ids(cell):
    """The row's own id list: the ids in its Checks cell that are NOT inside a bracketed clause.

    THIS IS THE POPULATION THE CLAUSES MUST COVER. Without it a row could declare an id, write clauses that name every id
    but that one, and the step would count - which is the failure mode the whole declaration exists to remove, arriving
    through the one member of the population nothing compared.
    """
    # A POPULATION LIST IS COMMA-SEPARATED, AND PROSE IS NOT A LIST. Reading every id-shaped token out of the cell turned
    # F03's parenthetical "(F03 TREE MA08 are the script ids this row carries)" into three declared ids that no clause
    # named, which is a red invented by the reader rather than found in the matrix. So a segment counts as the list only
    # when it holds a comma and every comma-separated token is an id the index has: that is what "SUB-OPEN, SUB-BACK" and
    # "TT0-TT6, GT5-GT8" are, and what a sentence about the ids is not.
    # A PARENTHETICAL IS A NOTE ABOUT THE LIST, NOT PART OF IT, and it comes out BEFORE the cell is split on semicolons:
    # F06 writes "TXT0-TXT5 (terminal text off the pane's accessibility node)" and one of its notes contains a semicolon of
    # its own, which cut a parenthetical in half and made the whole population unreadable.
    # INNERMOST FIRST, because a note can hold a call of its own: F06's says "emitted through its prow() wrapper, which the
    # reader could not see until the forwarding rule", and a single pass over \([^)]*\) closed at the prow() and left the
    # rest of the sentence - plus a stray bracket - inside the population.
    text = GROUP_RE.sub(' ', cell or '')
    while True:
        stripped = re.sub(r'\([^()]*\)', ' ', text)
        if stripped == text:
            break
        text = stripped
    out = []
    for seg in text.split(';'):
        seg = seg.strip()
        if not seg or not group_is_claim(seg, known_ids()):
            continue
        out.extend(id_tokens(seg, known_ids()))
    return out


def criterion_pairs(checks):
    """([(criterion_text, [ids])], [problems]) for the bracketed claims in one Checks cell.

    A cell that is a plain list of ids has no criteria in it: it names what the row asserts but not which clause of which
    step each one answers, and that is reported as a cell with no criterion-level declaration rather than read as one
    criterion holding every id.

    TWO REPORTS, TWO BRANCHES, and they are not interchangeable: "did not parse" fires when no bracket in the cell parses
    at all (an id in a bracket that never closed), while "a clause names no id" fires per clause once the cell is a
    declaration. A cell that holds one valid claim and one unclosed bracket reds as the latter; both reds are correct and
    only the wording differs, so a reader must not read them as the same branch.

    THE PROBLEMS ARE THE TOTALLITY CHECKS, and they are what makes a declared step as trustworthy as it looks: a clause with
    no id, an id in two clauses of the same row, and a bracketed group that holds no row id at all. Without them a
    declaration is exactly as free as a guess.
    """
    cell = checks or ''
    # A CELL WITH NO BRACKETS IS NOT TRYING TO DECLARE A CRITERION - it is a plain list of ids, and reporting "a clause
    # names no id" against every one of the 40 rows that use that form would bury the real findings.
    if '[' not in cell:
        return [], []
    known = known_ids()
    claims = [g for g in GROUP_RE.finditer(cell) if group_is_claim(g.group(1), known)]
    if not claims:
        # NOT A DECLARATION. Unless it is an id in a bracket that never closed, which is reported rather than dropped.
        # A BRACKET THAT NAMES ID-SHAPED TOKENS AND PARSES AS NO CLAIM IS A RED, NOT A SILENCE. Before this, a cell
        # writing "clause [KFLOW-OPEN, HF4]" lost the whole clause: the group failed the shape test, no claim was built,
        # and nothing was reported - a declaration that vanishes is worse than one that is wrong, because it reads as
        # written. Only tokens that LOOK like ids fire it, so a prose bracket ("Ctrl+Shift+[ ]", "s$U(p[q]r)") stays quiet.
        for g in GROUP_RE.finditer(cell):
            body = g.group(1).strip()
            if group_is_claim(body, known):
                continue
            body2 = body[len(MANUAL_PREFIX):].strip() if body.startswith(MANUAL_PREFIX) else body
            if re.fullmatch(r'[A-Z][A-Za-z0-9_-]*(?:\s*,\s*[A-Z][A-Za-z0-9_-]*)*', body2 or 'x'):
                bad = [t for t in [x.strip() for x in body2.split(',')] if not (ID_ONLY_RE.match(t) or t in known)]
                if bad:
                    return [], ['a bracketed group names %s and ROW_INDEX.md has no row with that id, so no clause '
                                'could be read from it: %r' % (', '.join(bad), g.group(0)[:60])]
        broken = re.search(r'\[\s*([A-Z][A-Z0-9]*(?:-[A-Z0-9]+)+)[^\]]*$', cell)
        if broken:
            return [], ['the cell carries a bracketed id that did not parse as a clause: %r' % cell[:80]]
        return [], []
    clauses, problems = [], []
    for seg in cell.split(';'):
        groups = [g for g in GROUP_RE.finditer(seg) if group_is_claim(g.group(1), known)]
        if not groups:
            # A SEGMENT THAT HOLDS NOTHING BUT IDS IS THE ROW'S OWN ID LIST, not a clause that forgot its bracket: the
            # cell writes "SUB-OPEN, SUB-BACK; clause [SUB-OPEN]; clause [SUB-BACK]", and the list is the population the
            # fourth problem compares the clauses against.
            # THE ROW'S OWN LIST CAN CARRY A NOTE, and the note is not a clause: F06 writes "TXT0-TXT5 (terminal text off
            # the pane's accessibility node)". Stripped here the same way declared_ids strips it, so the two readers agree
            # about which segment is the population - otherwise the list reds as "a clause names no id" in one and is read
            # as 50 ids in the other.
            bare = seg.strip()
            while True:
                nxt = re.sub(r'\([^()]*\)', ' ', bare)
                if nxt == bare:
                    break
                bare = nxt
            if group_is_claim(bare.strip(), known):
                continue
            if seg.strip():
                problems.append('a clause names no id: %r' % seg.strip()[:80])
            continue
        if len(groups) > 1:
            problems.append('a clause carries more than one bracketed group: %r' % seg.strip()[:80])
        group = groups[0].group(1).strip()
        manual = group.startswith(MANUAL_PREFIX)
        ids = id_tokens(group[len(MANUAL_PREFIX):] if manual else group, known)
        if not ids:
            problems.append('a bracketed group holds no row id: %r' % groups[0].group(0)[:60])
            continue
        # AN ID NO ROW EMITS IS THE SAME BLINDNESS AS AN ID THE SHAPE CANNOT READ, from the other side: the clause would be
        # declared against a row that does not exist and could never be satisfied, and nothing would say why. ROW_INDEX.md
        # is the population that answers it, and every id this matrix names today is in it.
        for i in ids:
            if i not in known:
                problems.append('%s is declared and ROW_INDEX.md has no row with that id' % i)
        clauses.append((seg[:groups[0].start()].strip(' ,;'), ids, manual))
    # THE FOURTH PROBLEM, and the only one that needs a population the clauses do not supply: a row that carries an id
    # list must have every id in that list named by exactly one clause. Both directions are checked, and both are gated on
    # the row HAVING a list - a row that declares no ids at all is a different finding with its own name, and firing this
    # against it would bury the real ones.
    declared = declared_ids(cell)
    if declared:
        named = {i for _t, ids, _m in clauses for i in ids}
        for i in declared:
            if i not in named:
                problems.append('the row declares %s and no clause names it' % i)
        for i in sorted(named - set(declared)):
            problems.append('a clause names %s, which the row\'s own id list does not' % i)
    seen = {}
    for text, ids, _manual in clauses:
        for i in ids:
            if i in seen:
                problems.append('the id %s appears in two clauses: %r and %r' % (i, seen[i][:40], text[:40]))
            seen[i] = text
    return clauses, problems


def step_of_id(rows):
    """({id: {steps}}, conflicts, ambiguous) - every claim, the criterion-level conflicts, and the ambiguous lists.

    ONLY A CRITERION-LEVEL CLAIM CAN CONFLICT. A cell that is a plain list of ids says "this feature row also carries
    these", not "this id's step is mine" - the same id legitimately appears in several lists (F11-BRACKET is in F07, F09,
    F11 and R04), and reading that as a conflict would red the tree for a fact about the table rather than about the bar.
    An id that appears in plain lists under more than one step is reported as ambiguous and gets no Step cell: the column
    holds a lookup, and where the lookup has two answers it says so instead of picking one.
    """
    crit_claims, list_claims = {}, {}
    for step, _name, checks in rows:
        pairs, _problems = criterion_pairs(checks)
        for _crit, ids, _manual in pairs:
            for i in ids:
                crit_claims.setdefault(i, set()).add(step)
        if not pairs:
            for i in ID_RE.findall(checks):
                list_claims.setdefault(i, set()).add(step)
    conflicts = [(i, sorted(s)) for i, s in sorted(crit_claims.items()) if len(s) > 1]
    claims = {i: set(s) for i, s in crit_claims.items()}
    ambiguous = []
    for i, s in sorted(list_claims.items()):
        if i in claims:
            claims[i] |= s
        elif len(s) > 1:
            ambiguous.append((i, sorted(s)))
        else:
            claims[i] = set(s)
    return claims, conflicts, ambiguous


def criteria_of_step(rows, step):
    """[(criterion, [ids])] declared for one step, in cell order."""
    out = []
    for s, _name, checks in rows:
        if s == step:
            out.extend(criterion_pairs(checks)[0])
    return out


def self_test():
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   ' + str(detail)))
        if not ok:
            fails += 1

    text = ('| Row | What | kbd | touch | sh | Checks |\n| --- | --- | --- | --- | --- | --- |\n'
            '| R18 the step | what it does | y | - | y | clause one [SUB-OPEN]; clause two [RD-SWITCH, RD-RESTART]; clause three [TERM-NEWROOT] |\n'
            '| F06 terminal | ids only | y | - | - | PWD-SHOWN, LS-SHOWN |\n')
    import tempfile
    with tempfile.NamedTemporaryFile('w', suffix='.md', delete=False, encoding='utf-8') as f:
        f.write(text)
        tmp = f.name
    rows = feature_rows(tmp)
    case('the table is read by row name, with its Checks cell', [r[0] for r in rows] == ['R18', 'F06'], rows)
    pairs, probs = criterion_pairs(rows[0][2])
    case('a clause with one id is one criterion', pairs[0][1] == ['SUB-OPEN'], pairs)
    case('a well-formed cell raises no totality problem', probs == [], probs)
    case('a clause with no id is a problem, not a silent gap',
         criterion_pairs('clause one [SUB-OPEN]; clause two with no id')[1][0].startswith('a clause names no id'))
    case('an id in two clauses is a problem naming it',
         any('appears in two clauses' in p for p in criterion_pairs('a [SUB-OPEN]; b [SUB-OPEN]')[1]))
    case('a bracket that holds no row id is prose, not a defect', criterion_pairs('a [not an id]') == ([], []))
    case('brackets that do not parse are reported apart from no declaration',
         any('did not parse' in p for p in criterion_pairs('clause one [SUB-OPEN')[1]))
    case('a clause with two ids is one criterion holding both', pairs[1][1] == ['RD-SWITCH', 'RD-RESTART'], pairs)
    case('the criterion text is what precedes its group', 'clause two' in pairs[1][0], pairs)
    # THE ID GRAMMAR, IN BOTH DIRECTIONS, because a row named outside it can never be claimed by any feature row: L3c
    # sat in R15's id list and then in a clause of its own and stayed unclaimed both times - the reader's grammar wants
    # uppercase and a hyphen, and 'L3c' is neither. It is L3-BAND now and claimed. These two cases keep the grammar from
    # drifting silently in either direction, and the plain-list case is the rule that bit: a cell with no clause claims
    # every id it lists, so a row id only has to appear in the right cell.
    case('an uppercase hyphenated id is one the map can see', bool(ID_RE.search('L3-BAND')))
    case('a lowercase-suffixed id is not one the map can see, which is why L3c could never be claimed',
         ID_RE.search('L3c') is None)
    case('a plain list claims its ids when the cell holds no clause',
         step_of_id([('R18', 'x', 'A-B, C-D')])[0] == {'A-B': {'R18'}, 'C-D': {'R18'}})
    case('a baseline comparison names an id that arrived unclaimed',
         check_unclaimed({'A', 'B'}, {'A'})[0] == ['B'])
    case('a baseline comparison reports an id that became claimed', check_unclaimed({'A'}, {'A', 'B'})[1] == ['B'])
    case('a MANUAL: clause is marked as manual-only, not read as an ordinary claim',
         criterion_pairs('his phone grants it [MANUAL: SUB-OPEN]')[0] == [('his phone grants it', ['SUB-OPEN'], True)])
    case('an ordinary clause is not marked manual-only',
         criterion_pairs('a clause [SUB-OPEN]')[0][0][2] is False)
    # BOTH DIRECTIONS OF THE FOURTH PROBLEM, and the gate that keeps it quiet on a row with no list of its own.
    case('an id the row declares and no clause names is a problem naming the id',
         criterion_pairs('SUB-OPEN, SUB-BACK; a [SUB-OPEN]')[1]
         == ['the row declares SUB-BACK and no clause names it'],
         criterion_pairs('SUB-OPEN, SUB-BACK; a [SUB-OPEN]')[1])
    case('naming it in a clause clears the problem with the rest of the cell untouched',
         criterion_pairs('SUB-OPEN, SUB-BACK; a [SUB-OPEN]; b [SUB-BACK]')[1] == [],
         criterion_pairs('SUB-OPEN, SUB-BACK; a [SUB-OPEN]; b [SUB-BACK]')[1])
    case('a clause naming an id the row list does not is the same class, said the other way',
         criterion_pairs('SUB-OPEN; a [SUB-OPEN]; b [SUB-BACK]')[1]
         == ['a clause names SUB-BACK, which the row\'s own id list does not'])
    case('the fourth problem does not fire on a row that declares no id list at all',
         criterion_pairs('a [SUB-OPEN]; b [SUB-BACK]')[1] == [])
    case('a plain id list declares no criterion', criterion_pairs(rows[1][2]) == ([], []), rows[1][2])
    case('a literal bracket in prose is not a claim', criterion_pairs('Ctrl+Shift+[ ] and s$U(p[q]r)') == ([], []))
    case('a bracket in prose cannot smuggle an id into a clause',
         criterion_pairs('a clause [SUB-OPEN] then s$U(p[q]r) [RD-DIRTY]')[0][0][1] == ['SUB-OPEN'])
    case('an unclosed bracket holding an id is reported, not dropped',
         any('did not parse' in p for p in criterion_pairs('clause one [SUB-OPEN')[1]))
    claims, conflicts, ambiguous = step_of_id(rows)
    case('an id is claimed by the step whose clause names it', claims.get('TERM-NEWROOT') == {'R18'}, claims)
    case('an id in a plain list is still claimed, by that row', claims.get('PWD-SHOWN') == {'F06'}, claims)
    case('one id under two different steps at criterion level is a conflict naming both',
         step_of_id([('R18', 'a', 'x [SUB-OPEN]'), ('F06', 'b', 'y [SUB-OPEN]')])[1] == [('SUB-OPEN', ['F06', 'R18'])])
    case('the same id under the same step twice is not a conflict',
         step_of_id([('R18', 'a', 'x [SUB-OPEN]'), ('R18', 'b', 'y [SUB-OPEN]')])[1] == [])
    case('the same id in plain lists under two steps is ambiguous, not a conflict',
         step_of_id([('F07', 'a', 'SUB-OPEN'), ('F09', 'b', 'SUB-OPEN')])
         == ({}, [], [('SUB-OPEN', ['F07', 'F09'])]),
         step_of_id([('F07', 'a', 'SUB-OPEN'), ('F09', 'b', 'SUB-OPEN')]))
    case('a step name is not a row id', ID_RE.findall('the row ids are named here, R18 is not an id') == [])
    # THE READER THAT WENT BLIND. Every case below is about an id the old shape could not see: GT5, HF4, TT0, MA02 have no
    # hyphen, and F06's population wrote them as ranges. The old reader returned [] for all of them and reported nothing,
    # so a declaration naming them vanished - and a vanished clause reads as a written one.
    case('a hyphen-less id in a clause is read', criterion_pairs('c [GT5, HF4]')[0][0][1] == ['GT5', 'HF4'],
         criterion_pairs('c [GT5, HF4]'))
    case('a hyphen-less id beside a hyphenated one is read',
         criterion_pairs('c [KFLOW-OPEN, HF4]')[0][0][1] == ['KFLOW-OPEN', 'HF4'],
         criterion_pairs('c [KFLOW-OPEN, HF4]'))
    case('a range in the population expands against the index',
         declared_ids('TT0-TT6, HF4; c [TT0, TT1, TT2, TT3, TT4, TT5, TT6, HF4]') ==
         ['TT0', 'TT1', 'TT2', 'TT3', 'TT4', 'TT5', 'TT6', 'HF4'],
         declared_ids('TT0-TT6, HF4; c [TT0, TT1, TT2, TT3, TT4, TT5, TT6, HF4]'))
    case('a declared id no clause names is still the problem it was',
         any('declares HF4 and no clause names it' in p for p in
             criterion_pairs('GT5, HF4; c [GT5]')[1]), criterion_pairs('GT5, HF4; c [GT5]'))
    case('a prose bracket is not a claim and raises nothing',
         criterion_pairs('Ctrl+Shift+[ ] opens it; the s of s$U(p[q]r)')[1] == [],
         criterion_pairs('Ctrl+Shift+[ ] opens it; the s of s$U(p[q]r)'))
    case('a bracket naming an id the index has no row for is a red, not a silence',
         any('ROW_INDEX.md has no row' in p for p in criterion_pairs('c [ZZ9-UNKNOWN]')[1]),
         criterion_pairs('c [ZZ9-UNKNOWN]'))
    # THE GUARD WAS AN `else True` AND THE EXPECTATION WAS NEVER TRUE. It read
    #     declared_ids(...) == ['A1','B1','HF4'] if all(x in known_ids() for x in ('A1','B1')) else True
    # and the index holds no 'A1' or 'B1' at all - the ids it lists look like AB1 and ACCEPT-AL - so the guard was
    # always False and the case passed without running. Run directly, declared_ids keeps an unknown range whole:
    # 'A1-B1, HF4 (...)' is ['A1-B1', 'HF4']. That is what the case now asserts, and it still tests the thing it is
    # named for: if the parenthetical ate the population, HF4 would be missing from it.
    case('a parenthetical holding a call does not eat the population',
         declared_ids('A1-B1, HF4 (emitted through prow() wrapper, which the note explains)') == ['A1-B1', 'HF4'],
         declared_ids('A1-B1, HF4 (emitted through prow() wrapper, which the note explains)'))
    print('step_map self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


INDEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ROW_INDEX.md')
BASELINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'step_baseline.txt')


def unclaimed_from_index(path=INDEX):
    """{id} for every row of ROW_INDEX.md whose Step cell is '-' - the rows no feature row claims.

    A NEW ROW MUST DECLARE A STEP. The count of rows no step evidences is a baseline, not a licence: this returns the set
    so --check can red and name an id that arrived unclaimed, the same rule matrix_counts applies to a script's unlisted
    ids. Without it the 772 '-' rows could grow one row at a time and every total would keep reading as if nothing had
    been added.
    """
    out = set()
    if not os.path.exists(path):
        return None
    for line in open(path, encoding='utf-8'):
        if not line.startswith('|'):
            continue
        cells = [c.strip() for c in line.strip().strip('|').split('|')]
        if len(cells) < 7 or cells[0] in ('Row',) or set(cells[0]) <= set('-: '):
            continue
        if cells[-1] == '-':
            out.add(cells[0])
    return out


def baseline_read(path=BASELINE):
    if not os.path.exists(path):
        return set()
    return {l.strip() for l in open(path, encoding='utf-8') if l.strip() and not l.startswith('#')}


def check_unclaimed(now, was):
    """(new ids, gone ids) - what a baseline comparison reports, so a red names the row that arrived unclaimed."""
    return sorted(now - was), sorted(was - now)


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--check' in argv or '--accept' in argv:
        now = unclaimed_from_index()
        if now is None:
            print('step check: no ROW_INDEX.md to read - NO-SIGNAL, nothing was checked')
            return 2
        if '--accept' in argv:
            open(BASELINE, 'w', encoding='utf-8').write(
                '# ids no feature row claims, as of the tree that wrote this file. A row that arrives unclaimed reds\n'
                '# step_map.py --check and has to be either declared in a feature row or added here on purpose.\n'
                + '\n'.join(sorted(now)) + '\n')
            print('step check: baseline written with %d unclaimed id(s)' % len(now))
            return 0
        new, gone = check_unclaimed(now, baseline_read())
        print('step check: %d unclaimed id(s) against a baseline of %d' % (len(now), len(baseline_read())))
        for i in new:
            print('  NEW UNCLAIMED %-28s no feature row claims this id' % i)
        for i in gone:
            print('  now claimed   %-28s the baseline may drop it (--accept)' % i)
        return 1 if new else 0
    text = open(MATRIX, encoding='utf-8').read()
    import tempfile
    with tempfile.NamedTemporaryFile('w', suffix='.md', delete=False, encoding='utf-8') as f:
        f.write(text)
        tmp = f.name
    rows = feature_rows(tmp)
    if '--step' in argv:
        step = argv[argv.index('--step') + 1]
        crit = criteria_of_step(rows, step)
        for c, ids, manual in crit:
            print('%-12s %s -> %s%s' % (step, c[:90] or '(no criterion text)', ', '.join(ids),
                                        '   [manual-only: satisfied by a MANUAL row, attested]' if manual else ''))
        if not crit:
            print('%s declares no criterion-level ids in its Checks cell' % step)
        return 0
    claims, conflicts, ambiguous = step_of_id(rows)
    # WHICH ROW SET THIS SUMMED, because matrix_counts prints 46 for the same table and the two numbers must never be
    # quoted against each other: it counts every feature row, and only a row whose name is a roadmap step can carry one.
    no_step = no_step_rows(MATRIX)
    print('row set: %d feature rows in QA_MATRIX.md (matrix_counts.py\'s reader); %d name a roadmap step, %d name none: %s'
          % (len(rows) + len(no_step), len(rows), len(no_step), ', '.join(no_step)))
    # AN ID THE MATRIX CLAIMS AND THE INDEX DOES NOT LIST IS SILENCE, AND THE COUNT IS THE ONLY THING THAT BREAKS IT.
    # Measured on 2026-12-28: ZZ9-PROBE-ONLY added to a feature row's id list without regenerating ROW_INDEX.md left this
    # line at 925 ids and said nothing, because the claims come from QA_MATRIX and the population comes from the index.
    # "green" then meant either "the index matches" or "the index is old and nobody looked", and the two were not
    # distinguishable from outside. The number prints at zero as well: a line that appears only when it is non-zero makes
    # its own absence the signal, and absence is exactly what a stale index produces.
    # declaration_check.py asks the same question per cell, from its own reader; this is the second place it is asked,
    # because that one imports this module and importing it back would be a cycle.
    # THE RAW TOKENS, NOT THE CLAIMS. A claim is filtered through group_is_claim, which drops a whole bracketed group
    # when one id in it is not in the index - so a stale id does not become an error, it makes its group stop being a
    # claim and the ids beside it stop being counted. The tokens in the Checks cells are the matrix's own declaration;
    # every one of them has to have a row in the index, or the index is older than the matrix.
    idx = known_ids()
    raw = set()
    # THE TOKEN IS THE WHOLE ID, LOWERCASE SEGMENTS INCLUDED. ID_RE starts at a word boundary and its first segment is
    # upper-case only, so `R16a-QUICKOPEN-1S` was read as `QUICKOPEN-1S` - the `a` ends the first segment and the match
    # restarts after the hyphen. Sixteen ids looked like drift against the index when the matrix had been naming them
    # correctly all along, and the reader was the thing that was wrong.
    # THE PERMISSIVE SCANNER IS PERMISSIVE ABOUT ONE THING ONLY: a mixed-case part. R16a-COLD-MEDIAN is a real id whose
    # first part carries a lower-case letter, which ID_RE cannot read, and this list exists to find ids the shape cannot
    # read. It was permissive about everything, so it read the prose "MANUAL-only" as an id and reported it as a claim on
    # a row that has no row - two of them, in F04 and F08. A token is an id here when every hyphen part is upper-case, OR
    # when it carries a digit: MANUAL-only has a lower-case part and no digit, so it is prose, and R16a-COLD-MEDIAN has
    # digits so it stays.
    RAW_ID = re.compile(r'(?<![A-Za-z0-9_-])([A-Z][A-Za-z0-9]*(?:-[A-Za-z0-9]+)+)(?![A-Za-z0-9_-])')

    def _raw_is_id(tok):
        if re.search(r'[0-9]', tok):
            return True
        return all(part == part.upper() for part in tok.split('-'))
    for _s, _n, checks in rows:
        raw.update(t for t in RAW_ID.findall(checks) if _raw_is_id(t))
    # THE EXCLUSIONS ARE A FILE, NOT A TOLERANCE. Everything taken out of this count is named in step_map_notation.txt
    # with the reason it is not a row, so a reader can argue with the rule instead of with a number.
    NOTATION = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'step_map_notation.txt')
    notation = {}
    if os.path.exists(NOTATION):
        for line in open(NOTATION, encoding='utf-8'):
            line = line.rstrip('\n')
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            if ' :: ' in line:
                tok, why = line.split(' :: ', 1)
                notation[tok.strip()] = why.strip()
    no_row_all = sorted(i for i in raw if i not in idx) if idx else []
    no_row = [i for i in no_row_all if i not in notation]
    noted = [i for i in no_row_all if i in notation]
    print('step map: %d step row(s), %d id(s) claimed, %d with no row in the index, %d criterion-level conflict(s), '
          '%d ambiguous list id(s)' % (len(rows), len(claims), len(no_row), len(conflicts), len(ambiguous)))
    for i in no_row:                      # BY NAME, ALL OF THEM: a count nobody can act on is not a measurement
        print('  NO ROW   %-28s a feature row claims it and ROW_INDEX.md has no row with that id' % i)
    print('  (%d of the %d tokens are notation named in step_map_notation.txt: %s)'
          % (len(noted), len(no_row_all), ', '.join(noted) if noted else 'none'))
    # THE DEBT IS NAMED, NOT HIDDEN AND NOT MADE THE GATE'S PROBLEM ON THE DAY IT IS FOUND. 22 tokens in the matrix have
    # no row in the index on 2026-12-28: some are notation (L1-L9, GT5-GT7), some are prefixes (SH-1), and some look like
    # real drift (QUICKOPEN-1S against R16a-QUICKOPEN-1S). Telling them apart is a reading, not a rule, so the count is
    # held at its measured value and may only fall.
    NO_ROW_BASELINE = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'step_map_no_row_baseline.txt')
    ceiling = None
    if os.path.exists(NO_ROW_BASELINE):
        for line in open(NO_ROW_BASELINE, encoding='utf-8'):
            if line.startswith('no_row='):
                ceiling = int(line.split('=', 1)[1].split()[0])
    if ceiling is not None and len(no_row) > ceiling:
        print('  RED %d > %d - the matrix declares ids the index has no row for, and the ceiling may only fall'
              % (len(no_row), ceiling))
    for i, steps in conflicts:
        print('  CONFLICT %-24s claimed at criterion level by %s' % (i, ' and '.join(steps)))
    for i, steps in ambiguous[:10]:
        print('  AMBIGUOUS %-23s in the plain lists of %s, so no Step cell' % (i, ' and '.join(steps)))
    by_step = {}
    for i, steps in claims.items():
        for s in steps:
            by_step[s] = by_step.get(s, 0) + 1
    print('  steps with claimed ids: %s' % ', '.join('%s=%d' % (k, by_step[k]) for k in sorted(by_step)))
    return 1 if conflicts or (ceiling is not None and len(no_row) > ceiling) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
