#!/usr/bin/env python3
"""Refuse a row that can only run on some other tree.

WHY THIS EXISTS
    .github/workflows/qa-control-builds.yml builds its matrix in `prepare` from a
    literal list of entries, and the fifth element of an entry is a ref: the tree
    the entry was written for. `prepare` skips every entry whose ref is set and
    not equal to the dispatched tree, prints one skip line, and fails nothing.
    That is right while the branch is still being written. It is a silent
    disappearance the day the branch lands: the entry arrives on main with its
    ref still set, no dispatch on main ever matches it, the job stays green, and
    the row stops existing with nothing in the output that says a row was lost.
    A row that was skipped and a row that was never written look identical in the
    output, which is why this is a check and not a paragraph in a review.

WHAT IT REFUSES
    1. A stale ref: an entry whose ref is set while every file it names - the
       script and every patch - is already on this tree. Preflight would pass,
       the row would run, and the ref skips it instead. This is the landing
       defect, and it is the one a branch merge introduces.
    2. A landmine: an entry with no ref whose script or patch is missing from
       this tree. Preflight fails that leg on every dispatch here, so the job is
       red for a file that was never on this tree. A branch row that lands
       without its files is this defect, and so is a hold someone cleared by
       deleting the ref instead of deleting the entry.
    3. A ref on a YAML matrix row (a `- ref:` item, or `ref:` inside an
       `include:` list). A YAML row cannot carry a hold this lint can see, so a
       hold has to be a python entry or it does not exist.
    4. Reaching nothing: a file with no entries block, an empty block, or a block
       that does not parse as a list of tuples. A lint that inspected nothing is
       not a pass; it is the same silence it was written to end.
    5. A deferral to a file this tree does not carry: a row whose own text names a
       script that is not here. EF08 read "Undo/redo ... do not crash; text judged
       via e2e_flows" and e2e_flows.sh was in no commit, so the row ran, reported
       MANUAL, and the judgement it pointed at did not exist. A row that defers to
       an absent file asserts nothing while looking like it asserts something, and
       nothing in the tree could say so. Only a row's verdict text is read, not the
       whole script: a script mentioning a path in a comment or in a guard is not a
       claim about where its judgement lives.

WHAT IT ALLOWS, AND COUNTS
    A ref whose files are absent from this tree is a hold, and a hold is
    legitimate: it is how a branch's rows run before they land. Every hold is
    printed with its ref, its script and its line, so the number of holds is on
    every run page and a hold that turns into a stale ref is the only thing that
    has to change to make this red.

USAGE
    tools/qa/ref_lint.py                lint .github/workflows/*.yml against the
                                        tree this script is run from
    tools/qa/ref_lint.py FILE...        lint the named files
    tools/qa/ref_lint.py --root DIR     resolve entry files against DIR
    tools/qa/ref_lint.py --self-test    prove it goes red on each defect

    --rows-dir DIR (default tools/qa) is where defect 5 looks for row scripts;
    every *.sh there is read for row texts, so the count line says how many rows
    were read and a tree with no rows in it is not silently a pass.

    Exit 0 clean, 1 on any defect, 2 when the lint could not reach its subject or
    a self-test case failed.
"""
import ast
import glob
import os
import re
import sys
import tempfile
import textwrap

# The matrix lives in tools/qa/control_matrix.py, where the list is a module constant; the workflow's own inline
# `entries = [` form is still read, because a workflow may carry one and a parser that stops seeing the old shape
# would silently stop checking the entries it used to check.
ENTRIES_RE = re.compile(r'^(\s*)(?:ENTRIES|entries)\s*=\s*\[')

# A row declaration and its verdict text: `res EF08 "text" ...`, `resm ID "text" 1 "-"`. The id is optional-looking
# on purpose (`"?`), because some scripts quote it and some do not; the text is the first double-quoted argument.
ROW_CALL = re.compile(r'\b(?:res|resm|resn)\s+"?([A-Za-z][A-Za-z0-9_.-]*)"?\s+"([^"\n]*)"')
# What counts as naming a script: a .sh path, or a bare suite name of the shape every row script here has. Device
# fixtures are .py and are not scripts this tree would carry - measured on 8e68155, adding .py turned 1 real
# deferral into 33 hits, 32 of them fixture names like sp.py and gate.py that live on the device, not here.
ROW_REF = re.compile(r'[A-Za-z0-9_./-]+\.sh\b|[A-Za-z0-9_]+_(?:flows|rows)\b')


def _depth_delta(line):
    """Bracket depth change of one line, ignoring brackets in strings and comments."""
    depth, quote = 0, None
    for ch in line:
        if quote:
            if ch == quote:
                quote = None
            continue
        if ch == '#':
            break
        if ch in '\'"':
            quote = ch
        elif ch in '([{':
            depth += 1
        elif ch in ')]}':
            depth -= 1
    return depth


def entries_blocks(text):
    """Yield (line_of_block, items, 'derived' or None) for every `entries = [` in text.

    items is a list of (line, tuple_value_or_None). None means the block or one of
    its rows could not be read, which is a defect rather than a skip: the lint has
    to be able to say how many rows it looked at.
    """
    lines = text.splitlines()
    found = []
    for i, line in enumerate(lines):
        if not ENTRIES_RE.match(line):
            continue
        chunk, depth, j = [], 0, i
        while j < len(lines):
            chunk.append(lines[j])
            depth += _depth_delta(lines[j])
            j += 1
            if depth <= 0:
                break
        try:
            # the block is written indented inside a workflow's `run: |`, so dedent it
            # before parsing; dedent keeps the line count, so reported lines stay real.
            module = ast.parse(textwrap.dedent('\n'.join(chunk)), mode='exec')
        except SyntaxError:
            found.append((i + 1, None))
            continue
        node, derived = None, False
        for stmt in module.body:
            if not isinstance(stmt, ast.Assign):
                continue
            if isinstance(stmt.value, ast.List):
                node = stmt.value
            elif isinstance(stmt.value, (ast.ListComp, ast.Call, ast.GeneratorExp)):
                # `entries = [tuple(list(e) + [''] * (6 - len(e))) for e in entries]` is the
                # matrix widened from the literal above it, not a second matrix. Counting it as
                # one would report every tree that widens its rows as unreadable.
                derived = True
        if node is None:
            found.append((i + 1, None if not derived else 'derived'))
            continue
        items = []
        for elt in node.elts:
            try:
                value = ast.literal_eval(elt)
            except Exception:
                value = None
            items.append((i + getattr(elt, 'lineno', 1), value))
        found.append((i + 1, items))
    return found


def declared_holds(text):
    """(script, patches) -> reason, from a HOLDS map in the same file as the entries.

    A hold whose files are all on this tree is otherwise a stale ref. The map is the one place an entry can say that
    the skip is the decision, and it has to say why; an entry in it that matches no held row is a defect, so the map
    cannot become a set of excuses.
    """
    m = re.search(r'^HOLDS\s*=\s*\{', text, re.M)
    if not m:
        return {}
    depth, j, chunk = 0, m.end() - 1, []
    lines = text[m.start():].splitlines(True)
    for line in lines:
        chunk.append(line)
        depth += _depth_delta(line)
        if depth <= 0:
            break
    body = ''.join(chunk).split('=', 1)[1]
    try:
        value = ast.literal_eval(body)
    except Exception:
        return {}
    return {k: v for k, v in value.items() if isinstance(k, tuple) and len(k) == 2}


def yaml_matrix_refs(text):
    """Yield (line, value) for a ref that sits on a matrix row instead of the dispatch input."""
    out, matrix_indent, include_indent = [], None, None
    for n, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if not stripped or stripped.startswith('#'):
            continue
        indent = len(line) - len(line.lstrip())
        if re.match(r'^matrix:\s*$', stripped):
            matrix_indent, include_indent = indent, None
            continue
        if matrix_indent is not None and indent <= matrix_indent:
            matrix_indent, include_indent = None, None
        if matrix_indent is None:
            continue
        if re.match(r'^include:\s*$', stripped):
            include_indent = indent
            continue
        m = re.match(r'^-\s*ref:\s*(\S.*)$', stripped)
        if m:
            out.append((n, m.group(1).strip()))
            continue
        if include_indent is not None and indent > include_indent:
            m = re.match(r'^ref:\s*(\S.*)$', stripped)
            if m:
                out.append((n, m.group(1).strip()))
    return out


def script_present(script, root):
    """Whether the entry's subject is on this tree. A row script is a file under tools/qa; a unit-test leg's subject is a
    class, and the file that has to be here is its source under app/src/test. Without this the unit leg reads as a
    landmine on every tree that carries its class, which is the opposite of what this lint is for."""
    if script.startswith('unit:'):
        rel = script[5:].replace('.', '/') + '.kt'
        return any(os.path.exists(os.path.join(root, os.path.join('app', 'src', 'test', flavour, rel)))
                   for flavour in ('kotlin', 'java'))
    return os.path.exists(os.path.join(root, os.path.join('tools', 'qa', script)))


def lint_file(path, root, tree_ref=''):
    """Return (entries_seen, holds, defects, on_this_tree) for one file. Holds and defects are strings.

    [tree_ref] is the branch this tree is. An entry whose ref IS that branch is not stale: it names this tree, so a
    dispatch here keeps it and the row runs. Without it the lint judged every tree as if it were main and reported a
    branch's own entries as stale refs - the check could not see its own subject, and on 9b2ff8527 that red killed
    the eighteen checks behind it in the same job before any of them ran.
    """
    text = open(path, encoding='utf-8', errors='replace').read()
    blocks = entries_blocks(text)
    declared = declared_holds(text)
    used = set()
    seen, holds, defects, here = 0, [], [], 0

    for block_line, items in blocks:
        if items == 'derived':
            continue
        if items is None:
            defects.append('%s:%d entries block does not read as a list of tuples, '
                           'so this lint cannot see the rows in it' % (path, block_line))
            continue
        if not items:
            defects.append('%s:%d entries block is empty: a matrix that lists no rows '
                           'runs nothing and says nothing' % (path, block_line))
            continue
        for line, value in items:
            seen += 1
            if not isinstance(value, tuple) or len(value) < 5:
                defects.append('%s:%d entry is not a 5-field tuple, so its ref cannot be '
                               'read (script, patches, guards, why_no_guard, ref)' % (path, line))
                continue
            script, patches, _guards, _why, ref = value[0], value[1], value[2], value[3], value[4]
            ref = (ref or '').strip()
            if not ref:
                # the flip side: no ref and a file that is not here breaks every dispatch
                absent = ([] if script_present(script, root) else [script])
                # A rule is a declaration, not a file: control_legs_check is what proves it names a declared rule and that
                # a leg applies it, so a rule: entry is not a landmine here.
                absent += [q for q in patches.split(',') if q.strip() and not q.startswith('rule:')
                           and not os.path.exists(os.path.join(root, q))]
                if absent:
                    defects.append(
                        '%s:%d landmine: %s has no ref and %s is not on this tree, so preflight '
                        'fails this leg on every dispatch here'
                        % (path, line, script, ', '.join(absent)))
                continue
            named = [p for p in patches.split(',') if p.strip()]
            present = [f for f in named if os.path.exists(os.path.join(root, f))]
            missing = [f for f in named if f not in present]
            if not script_present(script, root):
                missing.append(script)
            if not missing and tree_ref and ref == tree_ref:
                # This entry names the tree it is being read on: it runs here, so there is nothing to hold and
                # nothing stale. Counted so the line below says how many rows this tree owns. A HOLDS declaration
                # for it is marked used rather than reported: that note is about the OTHER tree (on main this row
                # is the one whose row() inverts), and the entry it describes still exists.
                here += 1
                used.add((script, patches.strip()))
                continue
            if not missing:
                key = (script, patches.strip())
                if key in declared:
                    used.add(key)
                    holds.append('%s:%d declared hold: %s runs only on %r and this tree carries its files - %s'
                                 % (path, line, script, ref, declared[key]))
                else:
                    defects.append(
                        '%s:%d stale ref: %s is written for %r but every file it names is on this '
                        'tree (%s), so the row is skipped on every dispatch here and nothing fails'
                        % (path, line, script, ref, ', '.join(named)))
            else:
                holds.append('%s:%d hold: %s runs only on %r, %s not on this tree'
                             % (path, line, script, ref, ', '.join(missing)))
            continue

    for key in sorted(declared):
        if key not in used:
            defects.append(
                '%s: HOLDS declares a hold for %s (%s) and no entry is held there, so the reason on it '
                'describes a row that no longer exists' % (path, key[0], key[1]))

    for line, value in yaml_matrix_refs(text):
        defects.append(
            '%s:%d a YAML matrix row carries ref: %s. A YAML row cannot hold a row the way '
            'a python entry can, so this filter hides a row with no count beside it' % (path, line, value))

    return seen, holds, defects, here


def tree_names(root):
    """Every file name in the tree, so a row that names a script by bare name resolves wherever it lives."""
    names = set()
    for dirpath, dirnames, filenames in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ('.git', '__pycache__', '.gradle', 'build')]
        for f in filenames:
            names.add(f)
    return names


def resolves(token, root, names):
    """True when a token a row names is a file this tree carries."""
    candidates = [token, token + '.sh', os.path.join('tools', 'qa', token),
                  os.path.join('tools', 'qa', token + '.sh'),
                  os.path.join('tools', 'qa', 'lib', token)]
    if any(os.path.exists(os.path.join(root, c)) for c in candidates):
        return True
    base = os.path.basename(token)
    return base in names or base + '.sh' in names


def row_deferrals(rows_dir, root, names=None):
    """(rows_read, scripts_read, defects) for every row text that names a script this tree does not carry.

    Only the verdict text is read. A script that mentions a path in a comment, or tests for one before running
    something (`if [ -f tools/qa/e2e_flows.sh ]`), is not claiming that a row's judgement lives there.
    """
    names = tree_names(root) if names is None else names
    rows, scripts, defects = 0, 0, []
    for path in sorted(glob.glob(os.path.join(root, rows_dir, '*.sh'))):
        scripts += 1
        shown = path[2:] if path.startswith('./') else path
        text = open(path, encoding='utf-8', errors='replace').read()
        for n, line in enumerate(text.splitlines(), 1):
            m = ROW_CALL.search(line)
            if not m:
                continue
            rows += 1
            row_id, verdict_text = m.group(1), m.group(2)
            for token in sorted(set(ROW_REF.findall(verdict_text))):
                if resolves(token, root, names):
                    continue
                defects.append(
                    '%s:%d deferral: row %s says its judgement is %r and this tree carries no such file, '
                    'so the row runs, reports a verdict and asserts nothing the text points at'
                    % (shown, n, row_id, token))
    return rows, scripts, defects


def lint_paths(paths, root, tree_ref=''):
    seen, holds, defects, here = 0, [], [], 0
    for p in paths:
        s, h, d, t = lint_file(p, root, tree_ref)
        seen += s
        holds += h
        defects += d
        here += t
    return seen, holds, defects, here


def selftest():
    cases = []

    def run(files, root=None, tree_ref=''):
        """Write files {name: text} into a temp dir, lint them, return (rc, out)."""
        d = tempfile.mkdtemp()
        paths = []
        for name, text in files.items():
            full = os.path.join(d, name)
            os.makedirs(os.path.dirname(full), exist_ok=True)
            open(full, 'w', encoding='utf-8').write(text)
            if name.endswith('.yml') or name.endswith('control_matrix.py'):
                paths.append(full)
        if root:
            for rel in root:
                full = os.path.join(d, rel)
                os.makedirs(os.path.dirname(full), exist_ok=True)
                open(full, 'w', encoding='utf-8').write('')
        seen, holds, defects, _here = lint_paths(paths, d, tree_ref)
        rows, scripts, deferrals = row_deferrals('tools/qa', d)
        defects += deferrals
        if seen == 0 and not defects:
            return 2, 'reached no matrix entries'
        return (1 if defects else 0), '\n'.join(holds + defects)

    wf = ('jobs:\n  prepare:\n    steps:\n      - id: m\n        run: |\n'
          '          python3 - <<\'PY\'\n'
          '          import os\n'
          '          entries = [\n'
          "            ('a_rows.sh', '', '', '', ''),\n"
          "            ('b_rows.sh', 'tools/qa/mutations/b.patch', '',\n"
          "             'no row is inverted, so no guard exists',\n"
          "             'kp-b-rows'),\n"
          '          ]\n'
          '          PY\n')

    # 1. the landing defect: a ref set while every file the entry names is on the tree
    rc, out = run({'w.yml': wf}, root=['tools/qa/b_rows.sh', 'tools/qa/mutations/b.patch'])
    cases.append(('stale ref on a tree that carries the whole row is red',
                  rc == 1 and 'stale ref' in out and 'b_rows.sh' in out, out))

    # 2. the same entry on a tree that does not carry the row is a counted hold
    rc, out = run({'w.yml': wf}, root=['tools/qa/a_rows.sh'])
    cases.append(('a hold whose files are absent is green and counted',
                  rc == 0 and 'hold: b_rows.sh' in out and 'kp-b-rows' in out, out))

    # 3. a script that landed while its patch did not is a hold, not a stale ref:
    #    preflight would still fail on this tree, so the ref is doing its job.
    rc, out = run({'w.yml': wf}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh'])
    cases.append(('a partly landed row is a hold, not a stale ref',
                  rc == 0 and 'hold: b_rows.sh' in out and 'stale' not in out, out))

    # 4. the flip side: no ref and a file that is not on this tree breaks every dispatch
    rc, out = run({'w.yml': wf.replace("'kp-b-rows'", "''")}, root=['tools/qa/a_rows.sh'])
    cases.append(('no ref with a missing file is a landmine',
                  rc == 1 and 'landmine' in out, out))

    # 4. an entries block the lint cannot read is a defect, not a pass
    rc, out = run({'w.yml': 'entries = [\n  (\'a\', \n]\n'})
    cases.append(('an unreadable entries block is red', rc == 1 and 'does not read' in out, out))

    # 4b. the entries block lives in the control matrix now, and it is still read: a ref whose files are absent is a
    #     hold, not "reached nothing".
    rc, out = run({'control_matrix.py': "ENTRIES = [\n  ('rows.sh', '', '', '', 'br', 'green:1'),\n]\n"})
    cases.append(('an entries block in the control matrix is read', rc == 0 and 'hold' in out, out))

    # 4c. a hold whose files are on this tree is green when the matrix declares it, and the reason is printed
    held = ("HOLDS = {('b_rows.sh', 'tools/qa/mutations/b.patch'): 'the red is the row defect this branch replaces'}\n"
            + wf)
    rc, out = run({'w.yml': held}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh', 'tools/qa/mutations/b.patch'])
    cases.append(('a declared hold on a tree that carries its files is green and states its reason',
                  rc == 0 and 'declared hold: b_rows.sh' in out and 'row defect' in out and 'stale ref' not in out, out))

    # 4d. and the same entry without the declaration is still the landing defect
    rc, out = run({'w.yml': wf}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh', 'tools/qa/mutations/b.patch'])
    cases.append(('an undeclared hold on a tree that carries its files is still a stale ref',
                  rc == 1 and 'stale ref' in out, out))

    # 4e. a declaration that names no held row is red: a hold nobody can find is an excuse, not a reason
    stale = ("HOLDS = {('z_rows.sh', 'tools/qa/mutations/z.patch'): 'gone'}\n" + wf)
    rc, out = run({'w.yml': stale}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh', 'tools/qa/mutations/b.patch'])
    cases.append(('a declared hold that matches no held entry is red',
                  rc == 1 and 'no entry is held there' in out, out))

    # 5. an empty entries block is red
    rc, out = run({'w.yml': 'entries = [\n]\n'})
    cases.append(('an empty entries block is red', rc == 1 and 'empty' in out, out))

    # 6. a file with no matrix at all cannot be a pass
    rc, out = run({'w.yml': 'on: push\n'})
    cases.append(('a file with no matrix reaches nothing and is not green', rc == 2, out))

    # 7. a YAML matrix row with a ref is red
    yaml_wf = ('jobs:\n  c:\n    strategy:\n      matrix:\n        include:\n'
               '          - script: a_rows.sh\n            ref: kp-a\n')
    rc, out = run({'w.yml': yaml_wf})
    cases.append(('a YAML matrix row carrying a ref is red', rc == 1 and 'YAML matrix row' in out, out))

    # 8. the dispatch input and the checkout step both carry a ref and neither is a row
    dispatch = ('on:\n  workflow_dispatch:\n    inputs:\n      ref:\n'
                '        description: tree to test\n        default: main\n'
                'jobs:\n  c:\n    steps:\n      - uses: actions/checkout@v4\n'
                '        with:\n          ref: ${{ inputs.ref }}\n'
                '          entries = []\n')
    rc, out = run({'w.yml': dispatch})
    cases.append(('a dispatch input and a checkout ref are not row holds',
                  rc == 1 and 'YAML matrix row' not in out, out))

    # 9. a matrix widened from the literal above it is not a second, unreadable matrix
    widened = wf.replace('          only = os.environ', """
          entries = [tuple(list(e) + [''] * (6 - len(e))) for e in entries]
          only = os.environ""")
    rc, out = run({'w.yml': widened}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh',
                                           'tools/qa/mutations/b.patch'])
    cases.append(('a widened matrix is not read as an unreadable one',
                  rc == 1 and 'does not read' not in out and 'stale ref' in out, out))

    # THE TREE'S OWN REF. An entry that names the branch it is read on is not stale - it runs there - and one that
    # names a different branch while its files are here is still the landing defect. Both directions, or the first
    # case would be a hole rather than a reading.
    rc, out = run({'control_matrix.py': wf}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh',
                                                   'tools/qa/mutations/b.patch'], tree_ref='kp-b-rows')
    cases.append(('an entry naming the tree it is read on is not stale',
                  rc == 0 and 'stale ref' not in out, out))
    rc, out = run({'control_matrix.py': wf}, root=['tools/qa/a_rows.sh', 'tools/qa/b_rows.sh',
                                                   'tools/qa/mutations/b.patch'], tree_ref='kp-other-branch')
    cases.append(('an entry naming another tree, with its files here, is still a stale ref',
                  rc == 1 and 'stale ref' in out, out))

    # 10. THE DEFERRAL. A row whose verdict text names a script this tree does not carry asserts nothing, and the
    #     row can sit in a script no entry dispatches - EF08 is in qa_features.sh, which the control matrix never
    #     names - so the subject has to be the row text itself, not the matrix.
    deferring = 'resm EF08 "Undo/redo do not crash; text judged via e2e_flows" 1 "-"\n'
    rc, out = run({'w.yml': wf, 'tools/qa/a_rows.sh': deferring}, root=['tools/qa/b_rows.sh'])
    cases.append(('a row deferring to a script this tree does not carry is red',
                  rc == 1 and 'deferral: row EF08' in out and 'e2e_flows' in out, out))

    # 10b. the same row is green once the file it names is here: the check is about absence, not about the words
    rc, out = run({'w.yml': wf, 'tools/qa/a_rows.sh': deferring, 'tools/qa/e2e_flows.sh': ''},
                  root=['tools/qa/b_rows.sh'])
    cases.append(('a deferral to a file that is here is green',
                  rc == 0 and 'deferral' not in out, out))

    # 10c. a bare suite name resolves with .sh appended, or every row that writes gap_rows instead of gap_rows.sh
    #      would be reported against a file that is on the tree under its real name
    rc, out = run({'w.yml': wf, 'tools/qa/a_rows.sh': 'res G1 "five findings, see gap_rows" 1 "-"\n',
                   'tools/qa/gap_rows.sh': ''}, root=['tools/qa/b_rows.sh'])
    cases.append(('a bare suite name resolves to the script that carries it',
                  rc == 0 and 'deferral' not in out, out))

    # 10d. a device fixture is not a script this tree carries, and naming one is not a deferral: 32 of the 33 hits
    #      a .py-inclusive pattern produced on 8e68155 were fixture names like sp.py that live on the device
    rc, out = run({'w.yml': wf, 'tools/qa/a_rows.sh': 'res SP9 "split x RTL long line (line 32 of sp.py)" 1 "-"\n'},
                  root=['tools/qa/b_rows.sh'])
    cases.append(('a row naming a device fixture is not a deferral',
                  rc == 0 and 'deferral' not in out, out))

    bad = 0
    for name, ok, out in cases:
        print('%-4s %s' % ('PASS' if ok else 'FAIL', name))
        if not ok:
            bad += 1
            print('     output was: %s' % (out.replace('\n', ' | ') or '(nothing)'))
    print('self-test: %d/%d' % (len(cases) - bad, len(cases)))
    return 0 if bad == 0 else 2


def main(argv):
    args = argv[1:]
    if '--self-test' in args:
        return selftest()
    root = '.'
    if '--root' in args:
        i = args.index('--root')
        root = args[i + 1]
        del args[i:i + 2]
    # The tree's own ref. In Actions GITHUB_REF_NAME is the branch or tag; --ref overrides it for a local run on a
    # checkout of another branch. Empty means "judge every ref as foreign", which is what main wants and what this
    # lint assumed for every tree before it could see this.
    tree_ref = (os.environ.get('TREE_REF') or os.environ.get('GITHUB_REF_NAME') or '').strip()
    if '--ref' in args:
        i = args.index('--ref')
        tree_ref = (args[i + 1] if i + 1 < len(args) else '').strip()
        del args[i:i + 2]
    rows_dir = 'tools/qa'
    if '--rows-dir' in args:
        i = args.index('--rows-dir')
        rows_dir = args[i + 1] if i + 1 < len(args) else rows_dir
        del args[i:i + 2]
    paths = args or sorted(glob.glob('.github/workflows/*.yml') + glob.glob('.github/workflows/*.yaml'))
    if not args:
        # The control matrix moved out of the workflow and into a script, and it is still the thing this lint is
        # about: reading only the workflows found no entries at all and said so ("the parser is looking at nothing"),
        # which is the right alarm and the wrong subject.
        matrix = os.path.join('tools', 'qa', 'control_matrix.py')
        if os.path.exists(matrix):
            paths.append(matrix)
    if not paths:
        print('ref_lint: no workflow files found; a lint that reads nothing is not a pass')
        return 2
    seen, holds, defects, here = lint_paths(paths, root, tree_ref)
    names = tree_names(root)
    rows, scripts, deferrals = row_deferrals(rows_dir, root, names)
    defects += deferrals
    for h in holds:
        print(h)
    for d in defects:
        print(d)
    print('%d file(s), %d matrix entries, %d with a ref (%d hold(s), %d on this tree), %d defect(s)'
          % (len(paths), seen, len(holds) + len([d for d in defects if 'stale ref' in d]), len(holds), here,
             len(defects)))
    print('%d row(s) read in %d script(s) under %s, %d deferral(s) to a file this tree does not carry'
          % (rows, scripts, rows_dir, len(deferrals)))
    if tree_ref:
        print('ref_lint: this tree is %r; an entry naming it runs here and is not stale' % tree_ref)
    if seen == 0 and not defects:
        print('ref_lint: no matrix entries reached in %d file(s); the parser is looking at nothing'
              % len(paths))
        return 2
    return 0 if not defects else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
