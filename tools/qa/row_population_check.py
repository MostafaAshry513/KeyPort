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
    'f16_preview_rows.sh',
    'md_link_rows.sh',
    'md_task_rows.sh',
    'md_ident_complete_rows.sh',
    'md_snippet_rows.sh',
    'md_image_rows.sh',
    'indent_sel_rows.sh',
    'pty_rows.sh',
    'r03_tab_rows.sh',
    'caret_rows.sh',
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
    """Remove shell comments, quote-aware, so a commented-out declaration is not a declaration.

    A '#' starts a comment only where a word can start - at the beginning of the line or after whitespace or a
    control operator. Inside a word it is data: `${g#*x}` strips a prefix, `$#` is the argument count. Reading every
    '#' as a comment cut bracket_rows.sh's landof() in half at `${g#*x}`, which left one unmatched brace, which made
    every function after it part of that function's body - so the script's own res/resm/resn were never seen, the
    ledger's rows had no declarations to match, and the check could only say "no emitter function found".
    """
    out = []
    for line in text.splitlines():
        buf, q = [], None
        for i, ch in enumerate(line):
            if q:
                if ch == q:
                    q = None
                buf.append(ch)
                continue
            if ch in ('"', "'"):
                q = ch
                buf.append(ch)
                continue
            if ch == '#' and (i == 0 or line[i - 1] in ' \t;&|()'):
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


def emitter_names(lines, path=None, _seen=None):
    """Functions that can write a row: the script's own, plus those of the files it sources.

    Braces inside a heredoc (the scripts embed python) are not shell structure, so a heredoc body is skipped
    whole; a one-line function is closed on its own definition line, not by the next `}` anywhere below it.
    The names are the keys of emitter_positions(), so the two readers of "is this an emitter" cannot drift apart.
    """
    return list(emitter_positions(lines, path, _seen).keys())


# A script's rows are usually declared through a helper it sources: bracket_rows.sh and arabic_ime_rows.sh define no
# emitter of their own, and every row they write goes through one that lives in an include. A reader that reads only
# the script's own body finds no emitter there at all - so the index carried none of those rows, and the population
# check could only say "declared by nothing" while the ledger held 26 of them. The set follows what the script
# sources, by the file name it names, looked for beside the script and in its lib/.
# The whole remainder of the line, not just the first quoted run: `. "$(dirname "$0")/lib/anr.inc.sh"` nests one
# quote inside another, and a pattern that stopped at the inner quote resolved the include to `$(dirname `.
INCLUDE = re.compile(r'^\s*(?:\.|source)\s+(\S.*)$')
# Unanchored: the include usually ends in a closing quote (`. "$(dirname "$0")/lib/anr.inc.sh"`), and an anchored
# pattern found no file in a line that names one plainly.
SH_TAIL = re.compile(r'([A-Za-z0-9_.-]+\.sh)')


def _sourced_files(lines, path):
    """The files this script sources that exist on disk, resolved by basename beside it and in its lib/."""
    base = os.path.dirname(os.path.abspath(path))
    out = []
    for line in lines:
        m = INCLUDE.match(line)
        if not m:
            continue
        tails = SH_TAIL.findall(m.group(1))
        if not tails:
            continue
        name = tails[-1]
        for cand in (os.path.join(base, name), os.path.join(base, 'lib', name)):
            if os.path.isfile(cand):
                out.append(cand)
                break
    return out


def writes_row(line):
    """True when this line appends a row - a quoted pipe then a cell - to results.md."""
    return 'results.md' in line and LEDGER_WRITE.search(line) is not None


ARG_STOP = ' \t;&|<>()'


def _call_args(rest):
    """The shell arguments of a call site's tail, quote-aware: `shot.png "$2" W01` -> ['shot.png', '"$2"', 'W01'].

    A WRAPPER'S ID IS NOT ALWAYS ITS FIRST ARGUMENT. gate_walk.sh's frame() passes the row id as "$2" because its "$1" is
    the screenshot name, and this reader counted only a first argument, so eleven rows that script writes unconditionally
    entered the population as nothing at all - the reader was conservative in a way that was simply wrong about where the
    id lives. Reading the argument at a position needs the tail split the way the shell splits it, not on whitespace: a
    quoted argument may hold spaces, and a redirection is not an argument.
    """
    args, buf, q, i = [], '', None, 0
    while i < len(rest):
        ch = rest[i]
        if q:
            buf += ch
            if ch == q:
                q = None
            i += 1
            continue
        if ch in ('"', "'"):
            q = ch
            buf += ch
            i += 1
            continue
        if ch == '\\' and i + 1 < len(rest):
            buf += rest[i:i + 2]
            i += 2
            continue
        if ch in '<>':
            if buf.isdigit():          # 2> is a file descriptor, not an argument
                buf = ''
            break
        if ch in ARG_STOP:
            if buf:
                args.append(buf)
                buf = ''
            if ch in ';&|()':
                break
            i += 1
            continue
        buf += ch
        i += 1
    if buf:
        args.append(buf)
    return args


ID_PARAM = re.compile(r'^\$(?:(\d+)|\{(\d+)\})$|^"\$(?:(\d+)|\{(\d+)\})"$')


def _id_param(arg):
    """The position this argument forwards, when it is a bare positional parameter: `"$2"` -> 2, else None.

    THE WHOLE POINT OF THE WIDENING IS WHAT THIS RETURNS None FOR. A wrapper that builds the id ("$1-CTRL"), or passes a
    literal, or passes a variable that is not the caller's own parameter, does not forward the caller's row: its call
    sites declare nothing, and that is the answer, not a guess.
    """
    m = ID_PARAM.match(arg or '')
    if not m:
        return None
    return int(next(g for g in m.groups() if g))


def _func_bodies(lines):
    """[(name, body_lines)] for every function in these lines, heredoc bodies skipped whole."""
    funcs, cur, depth, body, heredoc = [], None, 0, [], None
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
                funcs.append((cur, list(body)))
                cur = None
            if h:
                heredoc = h.group(1)
            continue
        body.append(line)
        depth += line.count('{') - line.count('}')
        if depth <= 0:
            funcs.append((cur, list(body)))
            cur, body = None, []
            continue
        if h:
            heredoc = h.group(1)
    return funcs


_INCLUDE_PARSED = {}


def _include_parsed(inc):
    """(stripped lines, _func_bodies(lines)) for an included lib, parsed ONCE per run.

    THE INCLUDE WAS RE-READ AND RE-PARSED FOR EVERY SCRIPT THAT SOURCED IT. 189 scripts against about five includes each
    is ~950 open+strip_comments+function-body parses of the same handful of files, and it was the largest single cost in
    the index emission: 2.1s of a 4.5s run at 892 rows. A lib does not change while one run reads it, so the parse is
    cached by absolute path; both halves are only read afterwards - writes_row() walks the bodies, _sourced_files walks
    the lines - and neither is mutated.
    """
    key = os.path.abspath(inc)
    got = _INCLUDE_PARSED.get(key)
    if got is None:
        try:
            inc_lines = strip_comments(open(inc, errors='replace').read())
            got = (tuple(inc_lines), tuple(_func_bodies(inc_lines)))
        except OSError:
            got = ((), ())
        _INCLUDE_PARSED[key] = got
    return got


_CALLEE_RE = {}


def _callee_re(name):
    """The call pattern for one callee name, compiled once for the run.

    THE FIXPOINT BELOW ESCAPED AND COMPILED ONE REGEX PER (FUNCTION, LINE, CALLEE). At 892 rows that was 539k re.escape
    calls and the largest single cost in the index emission - the per-row work that grew with the population instead of
    the population. Nothing about the pattern depends on the line, so it is built once per name.
    """
    pat = _CALLEE_RE.get(name)
    if pat is None:
        pat = re.compile(r'(?<![\w.-])' + re.escape(name) + r'\s+(.*)$')
        _CALLEE_RE[name] = pat
    return pat


ID_SLOT = re.compile(r"\|([^|]*)\|")


def _id_slot(line):
    """The text between the first two pipes of a row-writing line: where the id lives in the ledger it writes."""
    m = ID_SLOT.search(line)
    return m.group(1).strip() if m else ''


def _id_slot_is_positional(line):
    """True when the wrapper writes the CALLER's id there rather than a literal of its own.

    A printf FORMAT IS ALSO A PARAMETER: env_precondition.inc.sh's env_row writes '| %s | %s | ...' "$1" "$2" ..., so the
    id slot reads %s and the id arrives as an argument. Reading only '$' there dropped ENV-KVM, ENV-ADB, ENV-APP and
    ENV-SSHD out of the population - four real rows lost to a rule aimed at a wrapper that writes a literal.
    """
    slot = _id_slot(line)
    return '$' in slot or '%s' in slot


def _literal_id(line):
    """The id a row-writing line writes as a literal, or None. The first cell of a ledger line, when it is an id."""
    slot = _id_slot(line)
    if not slot or '$' in slot:
        return None
    return slot if re.fullmatch(r'[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*', slot) else None


def emitter_positions(lines, path=None, _seen=None, extra=None):
    """{emitter name: the argument position its own id arrives in}.

    THE POSITION COMES FROM THE WRAPPER'S OWN BODY, not from a table someone maintains: a function that calls an emitter
    with a bare positional parameter at that emitter's id position declares the caller's row at that position. The
    fixpoint makes a wrapper of a wrapper work without a second name written by hand, and the two shapes that must NOT
    count are excluded by construction rather than by a list:
      - a helper that builds the id ("$1-CTRL") forwards no bare parameter, so it has no position and declares nothing;
      - a helper that passes a literal at the id position has no position either, so its call sites declare nothing.
    A function that forwards different positions to different emitters has no single answer, so it has none: silence is
    the honest reading, and inventing one would put rows in the index that no call site writes.

    ONE FIXPOINT OVER THE SCRIPT AND EVERY INCLUDE IT SOURCES, not one per file. A helper in a library can forward into
    an emitter that a DIFFERENT library defines - lib/text_attrs.inc.sh's text_attrs_row calls res() from
    lib/row_cells.inc.sh - and resolving each file alone left that helper with no position, so the eight rows written
    through it vanished from the index while nothing failed. Measured: the tree's id count fell 883 to 875.
    """
    seen = _seen if _seen is not None else set()
    if path:
        seen.add(os.path.abspath(path))
    bodies = list(_func_bodies(lines))
    if path:
        for inc in _sourced_files(lines, path):
            if os.path.abspath(inc) in seen:
                continue
            bodies.extend(_include_parsed(inc)[1])
            seen.add(os.path.abspath(inc))
    # A ROW-WRITING WRAPPER THAT WRITES A LITERAL ID DECLARES THAT ID ONCE, NOT ONE PER CALL SITE. This line used to give
    # every row-writing function position 1, so gate_walk.sh's adb() - a timeout wrapper that writes one GATE-DEVICE row
    # when a call hangs - made every `adb <subcommand>` call site a row: logcat, shell, exec-out, get-state,
    # wait-for-device, and the words inside their quoted arguments ("the", "a", "can", "is", "under") all became declared
    # ids, and the gate then reported five of them as NOT MEASURED. The row id a wrapper writes is read off its own body:
    # a bare positional parameter is a position, a quoted literal is the id it declares.
    pos = {}
    for name, body in bodies:
        rows = [l for l in body if writes_row(l)]
        if not rows:
            continue
        if any(_id_slot_is_positional(l) for l in rows):
            pos[name] = 1
    for name, k in (extra or {}).items():
        pos.setdefault(name, k)
    if path:
        for inc in _sourced_files(lines, path):
            inc_lines = list(_include_parsed(inc)[0])
            if not inc_lines:
                continue
            for name, k in emitter_positions(inc_lines, inc, set(seen), extra=pos).items():
                pos.setdefault(name, k)
    changed = True
    while changed:
        changed = False
        for name, body in bodies:
            if name in pos:
                continue
            ks = set()
            for line in body:
                if line.lstrip().startswith('#'):
                    continue
                # THE SAME RULE AS declared_ids, so the two readers cannot drift: a match inside a quoted run is prose
                # and forwards nothing. Measured on the same tree it changes no script's positions, so it is a no-op
                # today - which is exactly why it is cheap to keep them in agreement rather than relying on agreement by
                # accident.
                spans = _quoted_spans(line)
                for callee in pos:
                    for m in _callee_re(callee).finditer(line):
                        if any(a <= m.start() < b for a, b in spans):
                            continue
                        args = _call_args(m.group(1))
                        k = pos[callee]
                        if len(args) >= k and args[k - 1] in ('"$@"', '$@', '"${@}"'):
                            ks.add(k)
                        else:
                            ks.add(_id_param(args[k - 1]) if len(args) >= k else None)
            if len(ks) == 1 and None not in ks:
                pos[name] = ks.pop()
                changed = True
    # A ROW A SCRIPT HAS TO ASK FOR IS NOT DECLARED BY EVERY SCRIPT THAT OPENS A FILE. openfile() writes DOPEN only when
    # the caller sets OPENFILE_RECORD_TREE=1 (lib/openfile.inc.sh), and its first argument is a FILE PATTERN, not an id.
    # Read as a plain emitter, `openfile 'two.txt'` declares a row whose id is two.txt and whose feature is empty - which
    # is how r11a_hunk_rows.sh's ledger came to carry a row named after its own fixture file. Read at the top level only:
    # the flag lives in the script, and the recursion here is over includes that have no call sites of their own.
    if _seen is None and 'openfile' in pos and not re.search(r'^\s*OPENFILE_RECORD_TREE=1\b', '\n'.join(lines), re.M):
        pos.pop('openfile', None)
    return pos


def _composed_id(line):
    """True when this row-writing line builds its id instead of stating it: `echo "| L6$T | ..." >> results.md`.

    A FORWARDING WRAPPER IS NOT THIS. `echo "| $1 | ..."` states the caller's id, and it is handled by _forwards; treating it
    as composed would make every call site of res() dynamic and the reader would see nothing at all.
    """
    m = re.search(r'''["']\|\s*([^|]*)''', line)
    if not m:
        return False
    cell = m.group(1).strip().strip('"\'')
    return '$' in cell and cell != '$1'


def composed_emitters(lines):
    """Emitter names whose own row id is composed rather than literal, so their call sites pass a TAG and not an id.

    l6_row writes `L6$T` and landscape_rows.sh calls it as `l6_row C`, so reading that literal as a row id invented a row
    called C that no ledger can hold: run 49804953384's own landscape ledger came back 12 declared, 21 emitted, and after
    the suffix rule was wired in the single remaining defect was "C declared, never emitted" - a complete run, still red,
    for a row the script cannot write. The row those calls write is L6C, and L6 is already declared by the res/resn call
    sites inside the function, so nothing is lost by reading the call site as dynamic.
    """
    out, cur, body, depth = set(), None, [], 0
    for line in lines:
        if cur is None:
            m = FUNC_DEF.match(line)
            if not m:
                continue
            cur, body = m.group(1), [line]
            depth = line.count('{') - line.count('}')
            if depth <= 0:
                if writes_row(line) and _composed_id(line):
                    out.add(cur)
                cur = None
            continue
        body.append(line)
        depth += line.count('{') - line.count('}')
        if depth <= 0:
            if any(writes_row(b) and _composed_id(b) for b in body[1:]):
                out.add(cur)
            cur, body = None, []
    return out


def _quoted_spans(line):
    """[(start, end)] of the single- and double-quoted runs on one line, escapes respected.

    THE READER MUST NOT MATCH A CALL INSIDE A QUOTED ARGUMENT. It searched every line for an emitter name, so prose in an
    evidence string declared rows: at 342e7275 python_lsp_rows.sh's "...the row never reached..." declared a row called
    `never` (five occurrences, on real call lines - the prose is the second argument of a `precond` call) and its wrapped
    "a row that still passes..." declared `that`, which --from-workflow reported as "RED declared, never emitted (the row
    did not run)": a false red on a script that can never emit it. A real call site's emitter name is never inside a
    quote, so the spans are the boundary between code and prose, and they are computable rather than guessable - which is
    why this is a reader fix and not a lint over evidence strings.
    """
    spans, i, q, start = [], 0, None, 0
    while i < len(line):
        ch = line[i]
        if q:
            if ch == '\\' and q == '"':
                i += 2
                continue
            if ch == q:
                spans.append((start, i))
                q = None
        elif ch in ('"', "'"):
            q, start = ch, i
        i += 1
    if q is not None:
        spans.append((start, len(line)))
    return spans


def declared_ids(lines, emitters, composed=(), positions=None):
    """Row ids at the call sites of the emitters, plus call sites whose id is not a literal.

    THE ID IS READ AT THE POSITION THAT EMITTER TAKES IT. gate_walk.sh's frame() takes the screenshot name first and the
    row id second, so reading only a first argument saw none of its eleven rows while the script wrote every one of them;
    a reader that cannot see where the id lives is not conservative, it is wrong about the ledger it is checking. The
    position comes from the wrapper's own body (emitter_positions), never from a per-helper table.

    A CALL SITE WHOSE ARGUMENT AT THAT POSITION IS NOT SHAPED LIKE A ROW ID CLAIMS NOTHING - a variable, a built string or
    a prose word declares no row, and it is reported as a call site this reader could not read rather than turned into an
    id or a status.
    """
    pos = positions or {}
    ids, dynamic = [], []
    for n, line in enumerate(lines, 1):
        # A COMMENT IS NOT A CALL SITE. "Each step writes a frame and a row" declares nothing, and neither does "resn is
        # resm under a second name": gate_walk.sh's own commentary named five words the reader counted as rows.
        if line.lstrip().startswith('#'):
            continue
        # AND A WRAPPER'S OWN LITERAL ROW IS DECLARED BY THE WRAPPER, not by its call sites: adb() writes GATE-DEVICE when
        # a call hangs, and that row belongs in the population even though no call site names it.
        # AN APPEND IS A WRITE. `grep -c '| PASS |' "$OUT/results.md"` matches writes_row's shape without writing
        # anything, and its first cell is a verdict word, so the id is taken only from a line that appends.
        lit = _literal_id(line) if (writes_row(line) and '>>' in line) else None
        if lit:
            ids.append(lit)
        spans = _quoted_spans(line)
        for name in emitters:
            k = pos.get(name, 1)
            for m in re.finditer(r'(?<![\w.])' + re.escape(name) + r'\s+(.*)$', line):
                # A MATCH INSIDE A QUOTED RUN IS PROSE, NOT A CALL SITE. A real call's emitter name is never quoted, and
                # the span is a fact about the line rather than a guess about which words are prose.
                if any(a <= m.start() < b for a, b in spans):
                    continue
                args = _call_args(m.group(1))
                if not args or len(args) < k or name in composed:
                    dynamic.append((n, name))
                    continue
                arg = args[k - 1]
                if arg[:1] in ('"', "'", '$'):
                    dynamic.append((n, name))
                    continue
                # A BUILT ID AT THE CALL SITE STILL NAMES ITS BASE. `res L1$T` declares L1, and unsatisfied()'s suffix
                # rule is what makes L1 cover the L1A/L1B rows a per-pass script writes; requiring the argument to be a
                # whole literal id threw that away and redded a run that wrote every row it has.
                lit = re.match(r'(' + ROW_ID + r')\b', arg)
                if lit:
                    ids.append(lit.group(1))
                else:
                    dynamic.append((n, name))
    return ids, dynamic


def ledger_rows(path):
    """(id, cells) for every data row in the ledger, skipping header rows.

    ONE READER, TWO CALLERS. ledger_ids wants the ids and double_reports wants the verdicts, and a second copy of the
    header rule is how the two readers would start disagreeing about which line is a row. NOT CALLED ledger_data_rows:
    that name already belongs to the counter at the bottom of this file, and a second definition of it would shadow the
    counter at the call site that asks whether the ledger holds any row at all.
    """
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
            yield m.group(1), cells


def ledger_ids(path):
    """Row ids in the ledger, skipping the header row (its first two cells are the column names)."""
    return [i for i, _cells in ledger_rows(path)]


def double_reports(path):
    """[(id, [verdicts in file order])] for the ids this ledger reports more than once.

    A ROW THAT REPORTS TWICE IN ONE RUN HAS TWO ANSWERS AND NO READER SHOULD HAVE TO PICK ONE. The ledger is deduped on
    (run, job, row, verdict), so two records for one id survive only when the verdicts differ: on 2026-12-21 the branch
    carried 70 such pairs, every one of them from 6-17 Dec and every one sharing a ts to the second. This reads the run's
    own results.md and nothing else - it never opens the ledger - so history cannot red a run that produced one answer
    per row, and a run that produced two is refused on its own output.
    """
    out = {}
    for i, cells in ledger_rows(path):
        out.setdefault(i, []).append(cells[2] if len(cells) > 2 else '')
    return [(i, v) for i, v in sorted(out.items()) if len(v) > 1]


def _covers(d, w):
    """True when the written id `w` is the row a declaration `d` names, possibly with a pass tag appended.

    ONE RULE, TWO CALLERS. This predicate is the whole of the suffix rule (L1 declares L1A and L1B, L3b declares L3bA) and
    it is used in both directions: a declaration is satisfied by a tagged row, and a tagged row is explained by its
    declaration. It lived only in unsatisfied() until 2026-12-16, and check() - the function that actually runs - compared
    exact sets, so the rule was dead code: the landscape ledger from a run that passed every row came back as 12 declared,
    21 emitted, 31 defects (run 49804973384's own ledger reproduces it here), and the fixer's split run redded a complete
    landscape pass with "L3 is declared by the script and the run never wrote it".
    """
    if w == d:
        return True
    if not w.startswith(d) or len(w) == len(d):
        return False
    tail = w[len(d):]
    return tail[0] in '-._:' or re.match(r'^[A-Za-z]{1,3}$', tail) is not None


def unsatisfied(declared, written):
    """Declared ids with no row. A row may carry a suffix on a declared id: a script that builds the id by
    concatenation (`res L1$T`) declares L1 and writes L1-PORT. Each declared id still needs its own row, and
    the longest declaration claims the row first, so one row cannot satisfy two declarations.

    THE TAG A SCRIPT CONCATENATES NEED NOT BE SEPARATED. landscape_rows.sh declares L1 and writes L1A and L1B, one per
    pass, and the separator rule read all ten of its declared ids as never reached: run 49131414464 wrote 20 rows with
    0 FAIL and its job was red on "0 of 10 row ids the index declares have a row" - an instrument that could not pass,
    reddening a green ledger, which is the shape this whole day has been removing. A suffix of one to three LETTERS is a
    tag; a suffix that starts with a digit is not, so L1 still cannot claim L10.

    THE ORDER BELOW IS LOAD-BEARING, NOT TIDINESS. Allowing a bare letter tail means one declared id can be a prefix of
    another in the same script, and 31 such pairs exist in 12 of the 122 scripts here (ACCEPT-Z/ACCEPT-ZZ, D06/D06P,
    PTY0/PTY0a|b|f, PY2/PY2N, L3/L3b). What stops a longer id's row from being consumed by the shorter declaration is
    the longest-declaration-first sort and the `used` set beside it. Sorting this ascending, or dropping `used`, silently
    lets L3 take L3b's row and report the script complete with L3b unmeasured - so change the order only together with a
    self-test that shows both rows still needed.
    """
    used, missing = set(), []
    for d in sorted(declared, key=len, reverse=True):
        hit = None
        for w in sorted(written, key=len, reverse=True):
            if w in used:
                continue
            if _covers(d, w):
                hit = w
                break
        if hit is None:
            missing.append(d)
        else:
            used.add(hit)
    return sorted(missing)


def ledger_data_rows(path):
    """How many rows a ledger holds: the table's data lines, not its header or its separator.

    A file with a header and nothing else is not a short run, it is a run that never wrote a row. The population
    message used to call that "the run stopped before" the declared ids, which names a cause it has not seen: run
    48427528884 stopped inside its first arm and the ids it names had not been reached OR written.
    """
    n = 0
    try:
        with open(path, encoding='utf-8', errors='ignore') as f:
            for line in f:
                if line.startswith('| ') and not line.startswith('| Step |') and not line.startswith('| --- |'):
                    n += 1
    except OSError:
        return 0
    return n


def declared_elsewhere(ids, root):
    """id -> sorted files under `root` that declare it, from the same parser the index is built from.

    A row emitted by a sourced include is declared by the include, not by the script that sources it. Naming the file is
    the difference between "an index gap" - this line used to say that, and it was wrong - and "this mode counts one file".
    """
    import doc_rows_check as drc
    if not os.path.isdir(root):
        return {}
    rows, _skipped, _defects = drc.script_rows(root)
    out = {}
    for i in ids:
        files = sorted({e.get('script', '') for e in (rows.get(i) or []) if e.get('script')})
        if files:
            out[i] = files
    return out


def probe_rows(script, raw):
    """{ids} for the rows a script's INVOKED PROBES write, read from the include's own mapping line.

    THE ROWS AN INVOKED PROBE WRITES ARE PART OF THE POPULATION, AND THE INCLUDE SAYS WHICH. A script's ledger carries
    rows its sourced includes write: caret_rows.sh calls `env_precondition kvm adb`, lib/env_precondition.inc.sh writes
    ENV-KVM and ENV-ADB for those two probes, and its ledger therefore holds 33 rows where a reader that copied only the
    script saw 31. The mapping is READ from the include's own `# probe rows: kvm=ENV-KVM ...` line rather than derived
    from its env_row calls: a derivation looks right until a probe's row becomes conditional, and then the population
    quietly disagrees with the ledger again.

    BOTH MODES CALL IT. It lived only in the index mode, so the body-only mode counted a script that invokes two probes
    as declaring none of them and reported its own two rows as "emitted, not declared" - folder_open_rows.sh on
    50500672061 was six PASS rows and a red, while the index mode read the same ledger as 5 of 5. One reader, two
    callers: a population a check cannot see is the same defect as a claim wider than its population.
    """
    out = set()
    for m in re.finditer(r'^\s*\.\s+"?\$\(dirname "\$0"\)/lib/([A-Za-z0-9_.-]+)\.inc\.sh"?', raw, re.M):
        # THE SCRIPT ARRIVES AS A BARE NAME IN --from-workflow, so the include is looked for beside the CWD as well.
        lib = os.path.join(os.path.dirname(script) or '.', 'lib', m.group(1) + '.inc.sh')
        if not os.path.exists(lib):
            continue
        text = open(lib, encoding='utf-8', errors='ignore').read()
        mm = re.search(r'^\s*#\s*probe rows:\s*(.+)$', text, re.M)
        if not mm:
            continue
        mapping = dict(p.split('=', 1) for p in mm.group(1).split() if '=' in p)
        # THE CALL LINE CARRIES MORE THAN ITS PROBES: `env_precondition kvm adb || exit 2` is how every script writes it,
        # so the probe list ends at the first shell operator rather than at the end of the line.
        for call in re.finditer(r'^\s*' + re.escape(m.group(1)) + r'\s+([a-z0-9_ -]+?)\s*(?:\|\||;|&&|$)', raw, re.M):
            for probe in call.group(1).split():
                if probe in mapping:
                    out.add(mapping[probe])
    return out


def check_index(script, results, excepted=None):
    """The population every runner can name: the row ids the index declares for the script.

    The emitter-based check above is the strict one and it only knows a script whose own body writes the ledger: a
    script that emits through a sourced helper has no emitter here, and a wrapper like qa_touch.sh's resl hides its
    call sites. This mode asks the one parser that already answers "what rows does this script declare" - the same
    one ROW_INDEX and the gate entries are built from (the index is generated from the scripts, so a row deleted
    from both agrees with itself - see WHAT IT CANNOT SEE) - and compares that set with the ids in the ledger. Every
    declared id must have a row: PASS, MANUAL, FAIL and NO-SIGNAL all count, because a row that measured nothing
    still says so. A row written that this script's own body does not declare is printed and is not a failure by
    itself, AND THE LINE NAMES WHO DOES DECLARE IT: this mode parses a copy of the one script, so a row emitted through
    a sourced include (f19_pair.inc.sh, lib/env_precondition.inc.sh) looks undeclared here while the index carries it
    under the include. The old line said "the index does not carry" and that sentence was false: it cost a certificate
    entry a claim that F19-CRLF and F19-LF were index gaps when ROW_INDEX carries both under f19_pair.inc.sh.
    --except names ids that another job owns and writes; they are removed from the population by name, never by a
    pattern, and the job that writes them carries its own check.
    A `# conditional row: <ID> - <reason>` marker in the script removes that id from THIS run's population and prints
    it with its reason; the marker is the script's own statement that the row belongs to another build, and the check
    that owns that build (control_assert.py) is what requires it there.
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
    # THE ROWS AN INVOKED PROBE WRITES ARE PART OF THE POPULATION, AND THE INCLUDE SAYS WHICH. A script's ledger carries
    # rows its sourced includes write: caret_rows.sh calls `env_precondition kvm adb`, lib/env_precondition.inc.sh writes
    # ENV-KVM and ENV-ADB for those two probes, and its ledger therefore holds 33 rows where a reader that copied only the
    # script saw 31. The mapping is READ from the include's own `# probe rows: kvm=ENV-KVM ...` line rather than derived
    # from its env_row calls: a derivation looks right until a probe's row becomes conditional, and then the population
    # quietly disagrees with the ledger again.
    declared |= probe_rows(script, body)
    if excepted:
        # A row that another job owns is named here, not dropped: the caller has to say which ids it expects from
        # somewhere else, and the place that writes them has its own check. Silence would be the short-run hole.
        for x in excepted:
            declared.discard(x)
    declared_all = set(declared)
    # A ROW THE SCRIPT SAYS IT ONLY WRITES ON ANOTHER BUILD IS NOT A RUN THAT STOPPED EARLY. PYCTL is written when
    # LSP_OFF=1 and nowhere else, so a normal python_lsp_rows.sh ledger carries eleven of the twelve ids the index
    # declares for it and the twelfth was never due: run 50464500266 measured 11 of 11 PASS and its population line
    # still red, which is a red about the reader rather than about the run. The marker is the script's own - the same
    # one check() reads - its reason is required, and every id it removes is PRINTED WITH THAT REASON, because a
    # population that quietly drops a row is the defect this reader exists to catch. control_assert.py is what
    # requires PYCTL on the build it belongs to, and it is the only thing that can: this reader never sees a control
    # ledger, which is the same split row_population has always had for control ids.
    cond, cond_reasons, cond_defects = conditional_rows(body)
    for msg in cond_defects:
        print('  RED %s' % msg)
    if cond_defects:
        return 1
    cond_here = [i for i in cond if i in declared]
    for i in cond_here:
        declared.discard(i)
    if cond_here:
        print('  note %d row id(s) the script declares conditional, so this run is not required to write them: %s'
              % (len(cond_here), '; '.join('%s (%s)' % (i, cond_reasons.get(i, '')) for i in cond_here)))
    written = set(ledger_ids(results))
    # A ROW THAT REPORTS TWICE IN THIS RUN WITH TWO VERDICTS HAS TWO ANSWERS, and no reader should have to pick one. The
    # rule is row_dup_check's, read from row_dup_check rather than copied: different verdicts red, and a repeat that
    # agrees is a note, because a real ledger in this tree carries RFILE-FOCUS three times all agreeing and reddening
    # that is noise nobody can act on. Scoped to this run: the rule is applied to this results file and the ledger is
    # never opened, so history cannot red a green run.
    sys.path.insert(0, HERE)
    import row_dup_check as _dup
    conflicts, repeats = _dup.classify_file(results)
    dup_red = ''
    if conflicts:
        dup_red = ('  RED %d row id(s) report two verdicts in this run: %s'
                   % (len(conflicts), '; '.join('%s (%s)' % (i, ' then '.join(v for v, _e in cells))
                                                for i, cells in conflicts)))
        print(dup_red)
    if repeats:
        print('  note %d row id(s) repeat with one verdict, which hides nothing and is not a red: %s'
              % (len(repeats), '; '.join('%s (%s x%d)' % (i, cells[0][0], len(cells)) for i, cells in repeats)))
    evidence = ledger_evidence(results)
    for i in sorted(set(cond) & written):
        # A conditional row that DID run has to say what it did not measure; appearing with an empty evidence cell is
        # the row showing up without a subject, which is the one thing the marker must not excuse.
        if not evidence.get(i, '').strip():
            print('  RED conditional row %s is in the ledger with no evidence: it has to say what it did not measure'
                  % i)
            return 1
    missing = unsatisfied(declared, written)
    extra = sorted(written - declared_all)
    # THE HEADER COUNTS WHAT THE RULE COUNTED. It said "0 of 10 row ids the index declares have a row" over a ledger
    # whose ten declared ids all had one, because it intersected the raw sets and a templated id (L1 against L1A) is never
    # equal to the row it produces. The count is now the pairing the red line uses: declared ids minus the ones with no
    # row. A header that disagrees with the verdict under it is the same defect as a row that reports PASS over a
    # subject it could not reach.
    print('row population: %d of %d row ids the index declares have a row in %s'
          % (len(declared) - len(missing), len(declared), results))
    print('  declared by: the index (doc_rows_check on this script), %d id(s); %d written that this script\'s own body '
          'does not declare' % (len(declared), len(written - declared_all)))
    if extra:
        elsewhere = declared_elsewhere(extra, os.path.dirname(script))
        inc = [i for i in extra if i in elsewhere]
        nowhere = [i for i in extra if i not in elsewhere]
        if inc:
            print('  note %d row id(s) written here that a SOURCED INCLUDE declares, so the index carries them and this '
                  'mode counts one file: %s'
                  % (len(inc), ', '.join('%s (%s)' % (i, ' + '.join(elsewhere[i][:2])) for i in inc[:12])))
        if nowhere:
            print('  note %d row id(s) written here that nothing under tools/qa declares: %s'
                  % (len(nowhere), ', '.join(nowhere[:12])))
    if missing and ledger_data_rows(results) == 0:
        # THE EMPTY LEDGER IS ITS OWN FINDING. "The run stopped before R12-KT-CTL" is false when the file holds no row at
        # all: the run stopped before the FIRST row, and naming declared ids as the thing it never reached sends the next
        # reader looking for a row that was never due.
        print('  RED the arm stopped before it wrote any row: %s carries its header and nothing else, so none of the %d '
              'declared id(s) could have a row - this is not a run that reached some ids and stopped before others, it '
              'stopped before its first row; the arm\'s dumps and logcat are in its artifact'
              % (results, len(declared)))
        return 1
    if missing:
        print('  RED %d declared id(s) have no row, so the run stopped before them: %s'
              % (len(missing), ', '.join(missing[:20])))
        return 1
    return 1 if dup_red else 0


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


# A FAMILY BUILT AT RUN TIME IS DECLARED, NOT INTERPRETED. viewer_fit.sh emits `res "BDFIT-fs$fs"` inside
# `for fs in $FS_SCALES`, so its three rows are ids no static reader can see: ROW_INDEX lists nothing and this check used to
# report them as "3 dynamic call site(s) skipped by name". A script declares the family on a line a reader can parse -
# `# ROW-FAMILY: BDFIT-fs<fs> in FS_SCALES` - and this expands it from the assignment in the same file, so the declaration
# and the loop cannot drift. It is deliberately not a shell interpreter: the next loop takes its list from a file and the
# declaration still names it, while a reader that parsed `for` statements would have to learn the next idiom too.
FAMILY = re.compile(r'^#\s*ROW-FAMILY:\s*([A-Za-z][A-Za-z0-9._-]*)<(\w+)>\s+in\s+([A-Za-z_][A-Za-z0-9_]*)')
ASSIGN = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)=["\']([^"\']*)["\']')


def family_ids(text):
    """{id} a script declares through ROW-FAMILY lines, expanded from the variable the same file assigns."""
    out = set()
    lines = (text or '').splitlines()
    values = {}
    for line in lines:
        m = ASSIGN.match(line)
        if m:
            values[m.group(1)] = m.group(2).split()
    for line in lines:
        m = FAMILY.match(line.strip())
        if not m:
            continue
        prefix, _var, name = m.group(1), m.group(2), m.group(3)
        for v in values.get(name, ()):
            out.add('%s%s' % (prefix, v))
    return out


def check(script, results):
    with open(script, errors='ignore') as f:
        raw = f.read()
    lines = strip_comments(raw)
    positions = emitter_positions(lines, script)
    emitters = list(positions)
    if not emitters:
        # A script that writes rows through no function at all - a raw echo, or an emitter it only has at run time -
        # used to stop at this one message, which hid the rows behind it: the ledger could carry twenty-six and the
        # check reported "0 emitted". The rows it wrote are named instead, one defect each, so the population it
        # could not explain is the population it prints.
        emitted = ledger_ids(results)
        defects = ['no emitter function found: no function in %s appends to results.md' % script]
        defects += ['emitted, not declared (something other than a declaration wrote it): %s' % i for i in emitted]
        return defects, 0, len(emitted), [], []
    declared, dynamic = declared_ids(lines, emitters, composed_emitters(lines), positions)
    # THE FAMILY THE SCRIPT DECLARES IS PART OF ITS POPULATION. Without this the three BDFIT rows are invisible in both
    # directions: a ledger carrying them is reported as rows emitted but never declared, and a ledger without them says
    # nothing about a script that declares them.
    declared = list(declared) + [i for i in sorted(family_ids(raw)) if i not in declared]
    emitted = ledger_ids(results)
    # THE PROBES THE SCRIPT INVOKES DECLARE THEIR ROWS HERE TOO - see probe_rows(), which the index mode already called.
    dset, eset = set(declared) | probe_rows(script, raw), set(emitted)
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
    # the same rule, the same reader: a repeat that agrees is not a defect
    import row_dup_check as _dup2
    for i, cells in _dup2.classify_file(results)[0]:
        defects.append('reported twice in this run with two verdicts: %s (%s)'
                       % (i, ' then '.join(v for v, _e in cells)))
    for i in unsatisfied(dset - cset, eset):
        defects.append('declared, never emitted (the row did not run): %s' % i)
    for i in sorted(eset - dset - cset):
        # A ROW THAT CARRIES A PASS TAG IS EXPLAINED BY ITS DECLARATION. L1A is L1's row for pass A, so it is declared; only
        # a row no declaration covers is the "something else wrote this" defect the second direction exists for.
        if any(_covers(d, i) for d in dset):
            continue
        defects.append('emitted, not declared (something other than a declaration wrote it): %s' % i)
    return defects, len(dset), len(eset), dynamic, cond


def self_test():
    fixture = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
resm() { echo "| $1 | x | MANUAL | e |" >> "$OUT/results.md"; }
resn() { echo "| $1 | x | MANUAL | NO-SIGNAL: $3 |" >> "$OUT/results.md"; }
note() { echo "not a ledger"; }
# res COMMENTED "a commented-out declaration is not a declaration"
alive() { true; }   # one failed probe is not a death certificate, and resn turns that into FAIL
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
    run(head + '| A1 | f | PASS | e |\n| A2 | f | PASS | e |\n| A3 | f | MANUAL | e |\n| A1f | f | PASS | e |\n', 0,
        'a trailing comment that names an emitter declares nothing: "resn turns" in a comment is not a row called turns')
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

    # THE FORWARDING WRAPPER, and the raw echo beside it. qa_touch.sh's resl only forwarded to res/resn for seven rows
    # (LINK2-LINK7, LINK10), so it declared nothing any reader could see while the ledger carried all seven: the index
    # held 67 of the script's 75 rows and W14's "qa_touch:ok" certified the gap. TV0 was a raw echo, the same hole with
    # a different shape. These five cases are the control on that bug: the two shapes that hid rows must red, the
    # shape that replaced them must not, and an emitter that lives in a sourced include must be found.
    def run_decl(text, ledger, label, expect_defects, expect_ids=(), include=None, expect_declared=None):
        d = tempfile.mkdtemp()
        sp, rp = os.path.join(d, 'rows.sh'), os.path.join(d, 'results.md')
        open(sp, 'w').write(text)
        open(rp, 'w').write(ledger)
        if include:
            os.makedirs(os.path.join(d, 'lib'), exist_ok=True)
            open(os.path.join(d, 'lib', 'emit.inc.sh'), 'w').write(include)
        defects, nd, ne, dyn, cond = check(sp, rp)
        text_of = ' '.join(map(str, defects))
        ok = len(defects) == expect_defects and all(i in text_of for i in expect_ids)
        if expect_declared is not None:
            ok = ok and nd == expect_declared
        cases.append((ok, label, defects, nd, ne, dyn))

    forward = """#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
resn() { echo "| $1 | x | MANUAL | NO-SIGNAL: $4 |" >> "$OUT/results.md"; }
resl() { if [ "$3" = 1 ]; then res "$@"; else resn "$1" "$2 (needs a linked second device)" 0 "$4"; fi; }
resl L2 "f" 0 "e"
"""
    # THIS CASE ASSERTED THE OPPOSITE UNTIL 2026-12-14, and the inversion is the point. When a forwarding wrapper was
    # invisible to the reader, `resl L2 ...` was a row the index could not see: qa_touch's LINK2 went missing from the index
    # while it kept running, and this fixture encoded that as expected behaviour - one defect, L2 undeclared. The forwarding
    # rule makes resl a declaration, so the same fixture now has to be clean in both directions. A fixture that keeps
    # asserting the old rule is how a defect gets restored by the next person who trusts the suite.
    run_decl(forward, head + '| L2 | f | MANUAL | NO-SIGNAL: e |\n',
             'a row written through a forwarding wrapper IS declared - it was the shape that hid qa_touch row LINK2 until the '
             'forwarding rule, and the rule is what makes this fixture clean', 0)
    # AND THE WAY THE RULE COULD START INVENTING ROWS: a wrapper that forwards something other than the caller's own first
    # argument is not declaring the caller's row. `res "X$1"` writes a different id, so L2 stays undeclared.
    indirect = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
helper() { res "$2" "$3" 1 "$4"; }
helper X L2 "f" "e"
'''
    # THIS CASE ASSERTED THE OPPOSITE UNTIL 2026-12-20, and the inversion is the point of the position rule. `helper` passes
    # the row id as "$2" because its "$1" is a screenshot name, so the old rule - which counted only a wrapper forwarding
    # "$1" - saw no declaration and reported the row the call site writes as "emitted, not declared". gate_walk.sh's frame()
    # is the same shape, and eleven of its rows entered the population as nothing. A fixture that keeps asserting the old
    # rule is how a defect gets restored by the next person who trusts the suite.
    run_decl(indirect, head + '| L2 | f | PASS | e |\n',
             'a wrapper that forwards the id at "$2" IS a declaration: the position comes from its own body',
             0, (), expect_declared=1)
    # AND THE TWO SHAPES THAT MUST STILL DECLARE NOTHING, because the rule could otherwise invent rows no call site writes.
    suffix_wrapper = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
ctl() { res "$1-CTRL" "$2" 1 "$3"; }
ctl A1 "f" "e"
'''
    run_decl(suffix_wrapper, head,
             'a wrapper that builds the id forwards no bare parameter, so it declares nothing', 0, (),
             expect_declared=0)
    literal_wrapper = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
setup() { res SETUP "$2" 1 "$3"; }
setup A1 "f" "e"
'''
    # THE CALL SITE DECLARES NOTHING; THE LITERAL INSIDE THE BODY IS A REAL ROW. `res SETUP` writes a row called SETUP
    # whenever the wrapper runs, so SETUP is declared - what must not happen is the caller's A1 arriving in the population
    # from an argument the wrapper never forwards. One declared id, and it is the literal.
    run_decl(literal_wrapper, head,
             'a wrapper that passes a literal at the id position declares the literal, not the caller\'s row', 1,
             ('SETUP',), expect_declared=1)
    own = """#!/usr/bin/env bash
resl() { if [ "$3" = 1 ]; then echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; else echo "| $1 | x | MANUAL | NO-SIGNAL: $4 |" >> "$OUT/results.md"; fi; }
resl L2 "f" 0 "e"
"""
    run_decl(own, head + '| L2 | f | MANUAL | NO-SIGNAL: e |\n',
             'the same row written by the emitter itself is declared - the shape that replaced it', 0)
    run_decl('#!/usr/bin/env bash\necho "| TV0 | f | PASS | e |" >> "$OUT/results.md"\n',
             head + '| TV0 | f | PASS | e |\n',
             'a row written by a raw echo is emitted but not declared - the shape that hid qa_touch row TV0', 2, ('TV0',))
    run_decl('#!/usr/bin/env bash\n. "$(dirname "$0")/lib/emit.inc.sh"\nres L2 "f" 0 "e"\n',
             head + '| L2 | f | MANUAL | NO-SIGNAL: e |\n',
             'an emitter defined in a sourced include declares its call site (bracket_rows.sh and arabic_ime_rows.sh have no emitter of their own)',
             0, (), include='res() { echo "| $1 | x | MANUAL | NO-SIGNAL: $4 |" >> "$OUT/results.md"; }\n')
    run_decl('#!/usr/bin/env bash\nres L2 "f" 0 "e"\n', head + '| L2 | f | MANUAL | NO-SIGNAL: e |\n',
             'the same call site with the include removed is a call to nothing, so the row it writes is undeclared', 2, ('L2',))

    # A SCRIPT THAT WRITES ONE ROW PER PASS IS COMPLETE, NOT SHORT. landscape_rows.sh declares L1, L3, L3b through `res L1$T`
    # and writes L1A, L1B, L3A, L3bA; the comparison used exact sets, so a run that wrote every row it has came back
    # "declared, never emitted: L1, L3, L3b" beside "emitted, not declared: L1A, L1B, ..." and redded the job (run
    # 49808061801: 19 PASS, 0 FAIL, 2 MANUAL, job red). The suffix rule existed in unsatisfied() and check() never called it.
    per_pass = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
res L1$T "f"
res L3$T "f"
res L3b$T "f"
'''
    run_decl(per_pass, head + '| L1A | f | PASS | e |\n| L1B | f | PASS | e |\n| L3A | f | PASS | e |\n| L3bA | f | PASS | e |\n',
             'a run that wrote one row per pass and no base ids is complete, not short - the shape that redded a green '
             'landscape run', 0)
    # AND THE OTHER HALF, so the rule cannot become a check that always passes: take one pass out and the declaration it
    # leaves unreached is named. L3b's row is the one removed here.
    run_decl(per_pass, head + '| L1A | f | PASS | e |\n| L1B | f | PASS | e |\n| L3A | f | PASS | e |\n',
             'a per-pass script missing one of its passes still reds, naming the declared id that has no row', 1, ('L3b',))
    # A WRAPPER WHOSE OWN ID IS COMPOSED TAKES A TAG, NOT AN ID. l6_row writes L6$T and is called as `l6_row C`, so reading
    # that literal as a row id invented a row C that no ledger can hold - the last defect left on a passing landscape ledger.
    composed = '''#!/usr/bin/env bash
res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
l6_row() { local T=$1; res L6$T "f"; }
l6_row C
'''
    run_decl(composed, head + '| L6C | f | PASS | e |\n',
             'a wrapper that composes its own id takes a tag at the call site, and the composed id declares the row it writes',
             0)

    # PROSE INSIDE A QUOTED ARGUMENT IS NOT A CALL SITE. The reader searched every line for an emitter name, so an
    # evidence string that says "the row never reached..." declared a row called `never` - and at 342e7275
    # python_lsp_rows.sh did exactly that on five real call lines, through its own row() helper. A lint over evidence
    # strings would have to guess which words in a sentence are prose; the quoted span is a fact about the line.
    prose_arg = '''#!/usr/bin/env bash
row() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
precond() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
precond A1 "the row never reached the behaviour it measures"
'''
    run_decl(prose_arg, head + '| A1 | f | PASS | e |\n',
             'prose inside a quoted argument declares nothing: "the row never reached" is not a row called never, '
             'and the call it sits in is read at its own emitter', 0, (), expect_declared=1)
    # THE WRAPPED FORM OF THE SAME THING, which is how it was found: python_lsp_rows.sh:649's evidence string continues
    # onto a line of its own, and --from-workflow reported the phantom as "RED declared, never emitted (the row did not
    # run)" - a false red on a script that can never emit it.
    wrapped = '''#!/usr/bin/env bash
row() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
row A2 "two" \\
  "a row that still passes on this build cannot go red on the bug it claims to catch"
'''
    run_decl(wrapped, head + '| A2 | f | PASS | e |\n',
             'a wrapped evidence line declares nothing: the continuation is prose, not a call site', 0, (),
             expect_declared=1)
    # AND THE SHAPE THE RULE MUST NOT SWALLOW. fold_open_probe.sh:90 is a real call site on a line that begins with a
    # case pattern - a quoted run before the emitter - so a rule that skipped quote-led lines would lose a row that runs.
    case_pattern = '''#!/usr/bin/env bash
row() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }
case "$S" in
  "Python Ln "*) row A3 "opened" ;;
  *) : ;;
esac
'''
    run_decl(case_pattern, head + '| A3 | f | PASS | e |\n',
             'a call site after a case pattern is still declared: the quote before it is a pattern, not a continuation',
             0, (), expect_declared=1)
    # THE '#' INSIDE A WORD. bracket_rows.sh's landof() strips a prefix with ${g#*x}. A reader that treats every '#'
    # as the start of a comment cuts that line in half, leaves one unmatched brace, and makes every function below it
    # part of landof()'s body - so the script's own res/resm/resn were never seen and its ledger had no declarations
    # to match. Both scripts that read declarations now stop at a '#' only where a word can start.
    run_decl('#!/usr/bin/env bash\nlandof() { local g=1x2; echo "${g#*x}"; }\n'
             'res() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }\nres K1 "f" 1 "e"\n',
             head + '| K1 | f | PASS | e |\n',
             'a ${g#*x} inside a function does not swallow the emitters defined below it', 0)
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
    # THE PROBES A SCRIPT INVOKES DECLARE THEIR ROWS IN BOTH MODES. The mapping is the include's own line and the probe
    # list ends at the first shell operator, so a script that invokes two probes is not reported as having written two
    # rows nobody declared - the red that folder_open_rows.sh earned on 50500672061 with six PASS rows in its ledger.
    def probe_case(body, want, label, mapping=True):
        d = tempfile.mkdtemp()
        os.makedirs(os.path.join(d, 'lib'), exist_ok=True)
        open(os.path.join(d, 'lib', 'env_precondition.inc.sh'), 'w').write(
            ('# probe rows: kvm=ENV-KVM adb=ENV-ADB app=ENV-APP\n' if mapping else '') + 'env_row() { :; }\n')
        sp = os.path.join(d, 'rows.sh')
        open(sp, 'w').write(body)
        got = probe_rows(sp, body)
        cases.append((got == want, label, got, want, 0, 0))

    probe_case('. "$(dirname "$0")/lib/env_precondition.inc.sh"\nenv_precondition kvm adb || exit 2\n',
               {'ENV-KVM', 'ENV-ADB'}, 'two invoked probes declare their two rows')
    probe_case('. "$(dirname "$0")/lib/env_precondition.inc.sh"\nenv_precondition kvm || { exit 2; }\n',
               {'ENV-KVM'}, 'one invoked probe declares one row, and a brace group ends the probe list too')
    probe_case('. "$(dirname "$0")/lib/env_precondition.inc.sh"\n', set(),
               'sourcing the include without invoking a probe declares nothing')
    probe_case('env_precondition kvm adb || exit 2\n', set(),
               'invoking a probe the script never sourced declares nothing')
    probe_case('. "$(dirname "$0")/lib/env_precondition.inc.sh"\nenv_precondition kvm adb || exit 2\n', set(),
               'an include with no probe-rows line declares nothing rather than guessing', mapping=False)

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
    suf, sufshort, sufbare = (os.path.join(px, 'suffix.md'), os.path.join(px, 'suffixshort.md'),
                              os.path.join(px, 'suffixbare.md'))
    open(suf, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                         '| I1-A | one | PASS | e |\n| I2-B | two | PASS | e |\n')
    open(sufshort, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                              '| I1-A | one | PASS | e |\n| I1-C | one | PASS | e |\n')
    # A TAG CONCATENATED WITH NO SEPARATOR, which is what landscape_rows.sh does with $T. Run 49131414464 wrote 20 rows,
    # 0 FAIL, and this check read all ten declared ids as never reached because L1A does not start with "L1-".
    open(sufbare, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                             '| I1A | one | PASS | e |\n| I2B | two | PASS | e |\n')
    sufdigit = os.path.join(px, 'suffixdigit.md')
    open(sufdigit, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                              '| I10 | one | PASS | e |\n| I2 | two | PASS | e |\n')
    # THE CONDITIONAL MARKER IN INDEX MODE, which is the mode the rows job runs. PYCTL is written when LSP_OFF=1 and
    # nowhere else, so a normal python_lsp ledger carries eleven of the twelve ids the index declares and the twelfth
    # was never due - run 50464500266 measured 11 of 11 PASS and redded on its own population line.
    icond = os.path.join(px, 'icond.sh')
    open(icond, 'w').write('#!/bin/sh\n# conditional row: I2 - written only on the control build\n'
                           'res I1 "one" 1 1\nres I2 "two" 1 1\n')
    icondbad = os.path.join(px, 'icondbad.sh')
    open(icondbad, 'w').write('#!/bin/sh\n# conditional row: I2\nres I1 "one" 1 1\nres I2 "two" 1 1\n')
    icondempty = os.path.join(px, 'icondempty.md')
    open(icondempty, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                                '| I1 | one | PASS | e |\n| I2 | two | NO-SIGNAL |  |\n')
    # A ROW THAT REPORTS TWICE IN ONE RUN. The ledger keeps both records because it is deduped on (run, job, row,
    # verdict), so the pair only survives when the answers differ - 70 such pairs on the branch on 2026-12-21, every one
    # from 6-17 Dec and every one sharing a ts to the second. The check refuses the run's own output, and it reads the
    # results file rather than the ledger, so those 70 cannot red a green run.
    idup = os.path.join(px, 'idup.md')
    open(idup, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                          '| I1 | one | FAIL | e |\n| I2 | two | PASS | e |\n| I1 | one | PASS | e |\n')
    idupagree = os.path.join(px, 'idupagree.md')
    open(idupagree, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
                               '| I1 | one | PASS | e |\n| I2 | two | PASS | e |\n| I1 | one | PASS | e |\n')
    for label, got, want in (
        ('an id built by concatenation matches its row', check_index(isp, suf), 0),
        ('a tag with no separator is a suffix too', check_index(isp, sufbare), 0),
        ('a digit suffix is not a tag, so I1 cannot claim I10', check_index(isp, sufdigit), 1),
        ('two rows on one declaration do not stand in for two declarations', check_index(isp, sufshort), 1),
        ('every id the index declares has a row', check_index(isp, ifull), 0),
        ('an index id with no row is a red', check_index(isp, ishort), 1),
        ('an excepted id is not a missing row', check_index(isp, ishort, ['I2']), 0),
        ('a conditional row the script declares is not a missing row', check_index(icond, ishort), 0),
        ('a conditional marker with no reason is a red in index mode too', check_index(icondbad, ishort), 1),
        ('a conditional row that ran with no evidence is a red in index mode too', check_index(icond, icondempty), 1),
        ('a row that reports twice with two verdicts is a red', check_index(isp, idup), 1),
        ('a repeat that agrees hides nothing, so it is not a red', check_index(isp, idupagree), 0),
        ('every case in the list has a row', check_cases(cp, cfull), 0),
        ('a case that never produced a row is a red', check_cases(cp, cshort), 1),
    ):
        ok = got == want
        print(('  ok   ' if ok else '  FAIL ') + label)
        if not ok:
            print('       exit %d, want %d' % (got, want))
        cases.append((ok, label, [], 0, 0, []))
        # THE VERDICT HAS TO REACH THE EXIT. This appended the case and counted nothing, so a failing check_index or
        # check_cases case printed FAIL, raised the reported PASS count by one, and left the file exiting 0: two lines
        # reading FAIL over "self-test: 27 passed, 0 failed". Only the last check below incremented `failed`, which is the
        # same shape as gate_entry_check.py's self-test - a case that cannot fail. Found by mutation_harness.py's
        # per-case rule, not by reading.
        failed += 0 if ok else 1
    import contextlib, io
    # THE RETURN VALUE CANNOT SAY WHICH ROW REPORTED TWICE, and "reported twice" without the verdicts sends the next
    # reader looking for them. This reads the sentence, and it also proves the scoping: the same script and a ledger that
    # reports one answer per row stays green, so the red is about this run's output and not about the reader's history.
    _buf = io.StringIO()
    with contextlib.redirect_stdout(_buf):
        _rc_dup = check_index(isp, idup)
    _dup_said = 'report two verdicts' in _buf.getvalue() and 'I1 (FAIL then PASS)' in _buf.getvalue()
    _ok_dup = (_rc_dup == 1 and _dup_said)
    print('%-58s %s' % ('two verdicts on one row name the row and both verdicts', 'ok' if _ok_dup else 'FAIL'))
    if not _ok_dup:
        print('       exit %d, want 1; said: %s' % (_rc_dup, _buf.getvalue().strip().splitlines()[-1:]))
    cases.append((_ok_dup, 'double report sentence', [], 0, 0, []))
    failed += 0 if _ok_dup else 1

    # THE BODY-ONLY MODE CARRIES THE SAME FINDING through the same reader, because the rows job is not the only caller:
    # a script whose own body writes the ledger goes through check(), and a rule only one of the two modes applies is
    # the hole the conditional marker was fixed for.
    _bd = tempfile.mkdtemp()
    _bsp, _brp = os.path.join(_bd, 'dup.sh'), os.path.join(_bd, 'dup.md')
    open(_bsp, 'w').write('#!/bin/sh\nres() { echo "| $1 | x | PASS | e |" >> "$OUT/results.md"; }\nres I1 "one"\n')
    open(_brp, 'w').write(head + '| I1 | one | FAIL | e |\n| I1 | one | PASS | e |\n')
    _d, _nd, _ne, _dyn, _c = check(_bsp, _brp)
    _ok_body = any('two verdicts' in d and 'FAIL then PASS' in d for d in _d)
    print('%-58s %s' % ('the body-only mode names a double report too', 'ok' if _ok_body else 'FAIL'))
    if not _ok_body:
        print('       defects: %s' % _d)
    cases.append((_ok_body, 'double report in the body-only mode', [], 0, 0, []))
    failed += 0 if _ok_body else 1

    # THE EMPTY LEDGER IS A DIFFERENT FINDING FROM A PARTIAL ONE, AND THE RETURN CANNOT CARRY THE DIFFERENCE. Both branches
    # of check_index return 1 - "the run stopped before its first row" and "the run stopped before these ids" are both a red
    # population - so an assertion on the return value sees nothing, and nothing would stop the two branches being merged
    # into one. This case reads the sentence, which is the only thing that tells them apart. Do not merge them.
    empty_ledger = os.path.join(px, 'empty.md')
    open(empty_ledger, 'w').write('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n')
    _buf = io.StringIO()
    with contextlib.redirect_stdout(_buf):
        _rc_empty = check_index(isp, empty_ledger)
    _said = 'stopped before it wrote any row' in _buf.getvalue()
    # ONE VALUE FOR THE LABEL, THE CASE LIST AND THE COUNTER. The label used to re-evaluate the comparison inline, so a
    # mutation that inverted it printed FAIL while `failed` stayed as it was and the subject still exited 0.
    _ok_empty = (_rc_empty == 1 and _said)
    print('%-58s %s' % ('an empty ledger names its own finding', 'ok' if _ok_empty else 'FAIL'))
    cases.append((_ok_empty, 'empty ledger message', [], 0, 0, []))
    failed += 0 if _ok_empty else 1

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
        print('  note %s:%d: %s call site with a non-literal row id, skipped as dynamic, not checkable' % (script, n, name))
    # WHERE THE DECLARATIONS CAME FROM, so a reader can tell a phantom from a gap: every id in this path is a literal at
    # an emitter call site, and the dynamic call sites are named above rather than counted as unknown ids.
    print('  declared by: %d literal call site(s) in %s; %d dynamic call site(s) skipped by name'
          % (nd, os.path.basename(script), len(dynamic)))
    print('row population: %d declared, %d emitted, %d conditional (named by the script: %s), %d defect(s)'
          % (nd, ne, len(cond), ', '.join(cond) if cond else 'none', len(defects)))
    for d in defects:
        print('  RED ' + d)
    return 1 if defects else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
