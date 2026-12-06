#!/usr/bin/env python3
"""Compare the rows a QA script declares with the rows it actually wrote.

A QA row exists only if its call site ran. A script that silently stopped
running, or a row skipped by an early return, leaves nothing behind in
results.md, and that looks exactly like a row that was never written. The
static count of `res` call sites cannot see the difference either: it is the
same number in both worlds.

So this compares ID SETS, not counts. Each `res`/`resm`/`moved` call site names
a feature id literally (`res F05 "..."`), and each written row carries that id
in its first column. Declared minus emitted is the list of rows that did not
run, by name.

Usage
  row_count.py --self-test
  row_count.py --root DIR          # DIR/<script-name>/results.md, script-name.sh under tools/qa
  row_count.py --pair tools/qa/x.sh out/results.md [--pair ...]
  row_count.py --declared tools/qa/x.sh    # just the declared ids

Exit: 0 when every declared id was emitted, 1 when any is missing, 2 on usage
or read errors. Machine lines are ROWCOUNT_* and go to stdout as well as to
--summary FILE when given.
"""
import argparse
import os
import re
import sys

CALL = re.compile(r'(?:^|;|&&|\|\|)\s*(res|resm|moved)\s+([A-Za-z][A-Za-z0-9_]*)')
ROW = re.compile(r'^\|\s*([^|]+?)\s*\|')          # first cell of a results.md row
HEADER = {'step', '---', ':---', '---:'}


def declared(path):
    """Ids a script declares, in file order, with repeats."""
    out = []
    with open(path, encoding='utf-8', errors='replace') as fh:
        for line in fh:
            if line.lstrip().startswith('#'):
                continue
            for _, ident in CALL.findall(line):
                out.append(ident)
    return out


def emitted(path):
    """Ids a results.md actually carries, in file order, with repeats."""
    out = []
    if not os.path.exists(path):
        return out
    with open(path, encoding='utf-8', errors='replace') as fh:
        for line in fh:
            if not line.startswith('|'):
                continue
            cell = ROW.match(line)
            if not cell:
                continue
            ident = cell.group(1)
            if ident.lower() in HEADER:
                continue
            out.append(ident)
    return out


def compare(decl, emit):
    """Multiset difference: which declared ids never appeared, and how many extra."""
    pool = {}
    for i in emit:
        pool[i] = pool.get(i, 0) + 1
    missing = []
    for i in decl:
        if pool.get(i, 0) > 0:
            pool[i] -= 1
        else:
            missing.append(i)
    extra = sum(pool.values())
    return missing, extra


def report(name, decl, emit, summary):
    missing, extra = compare(decl, emit)
    line = ('ROWCOUNT script=%s declared=%d emitted=%d missing=%d repeated=%d'
            % (name, len(decl), len(emit), len(missing), extra))
    print(line)
    if missing:
        print('ROWCOUNT_MISSING %s: %s' % (name, ', '.join(missing)))
    if summary:
        with open(summary, 'a', encoding='utf-8') as fh:
            fh.write(line + '\n')
            if missing:
                fh.write('ROWCOUNT_MISSING %s: %s\n' % (name, ', '.join(missing)))
    return not missing


def pairs_from_root(root, script_dir):
    pairs = []
    for name in sorted(os.listdir(root)):
        res = os.path.join(root, name, 'results.md')
        script = os.path.join(script_dir, name + '.sh')
        if os.path.exists(res) and os.path.exists(script):
            pairs.append((script, res))
        elif os.path.exists(res):
            print('ROWCOUNT_UNMATCHED %s: results.md with no tools/qa/%s.sh' % (res, name))
    return pairs


ACCEPT = re.compile(r'^(F\d\d|R\d\d[a-z]?)$')


def by_id(script_dir, ids_filter):
    """Per feature id: asserting (res), manual (resm) and moved rows, across every script.

    This is NOT a population and the tool says so. It is the list that makes a manual row visible:
    a manual row is a check somebody intended to write, it can never pass, and until now the only
    way to find one was to grep the harness. Counts are call sites; a call site inside a function
    called twice writes two rows.
    """
    tally = {}
    scripts = sorted(f for f in os.listdir(script_dir) if f.endswith('.sh'))
    for name in scripts:
        path = os.path.join(script_dir, name)
        with open(path, encoding='utf-8', errors='replace') as fh:
            for lineno, line in enumerate(fh, 1):
                if line.lstrip().startswith('#'):
                    continue
                for kind, ident in CALL.findall(line):
                    t = tally.setdefault(ident, {'res': [], 'resm': [], 'moved': []})
                    t[kind].append('%s:%d' % (name, lineno))
    print('ROWCOUNT_SCOPE %d shell scripts under %s; counts are call sites, not a population.'
          % (len(scripts), script_dir))
    only_manual = []
    for ident in sorted(tally):
        if ids_filter and ident not in ids_filter:
            continue
        t = tally[ident]
        mark = '' if ACCEPT.match(ident) else ' (not an acceptance id)'
        print('ROWCOUNT_ID %s asserting=%d manual=%d moved=%d%s'
              % (ident, len(t['res']), len(t['resm']), len(t['moved']), mark))
        if t['resm'] and not t['res']:
            only_manual.append('%s (%s)' % (ident, ', '.join(t['resm'])))
    if only_manual:
        print('ROWCOUNT_ONLY_MANUAL %d ids have manual rows and no asserting row: %s'
              % (len(only_manual), '; '.join(only_manual)))
    return 0


def orphans(script_dir, repo_root):
    """Scripts that exist and that nothing invokes, with the row ids they would add.

    A vacuous row at least lands in a results file and can be caught by reading it. An orphan script
    produces no result AND nothing reports its absence, so the rows inside it are invisible twice. This
    is a static reachability check: it does not claim a referenced script actually runs, only that an
    unreferenced one cannot.
    """
    index = {}
    for root, dirs, files in os.walk(repo_root):
        dirs[:] = [d for d in dirs if d not in ('.git', 'build', '.gradle', 'node_modules')]
        for f in files:
            if f.endswith(('.sh', '.py', '.yml', '.yaml', '.md', '.kts', '.gradle', '.json', '.txt')):
                path = os.path.join(root, f)
                try:
                    with open(path, encoding='utf-8', errors='replace') as fh:
                        index[path] = fh.read()
                except OSError:
                    continue
    scripts = sorted(f for f in os.listdir(script_dir) if f.endswith('.sh'))
    found = []
    for name in scripts:
        if not [p for p, t in index.items() if name in t and os.path.basename(p) != name]:
            found.append((name, sorted(set(declared(os.path.join(script_dir, name))))))
    print('ROWCOUNT_ORPHANS %d of %d scripts under %s are referenced by nothing in the tree.'
          % (len(found), len(scripts), script_dir))
    for name, ids in found:
        print('ROWCOUNT_ORPHAN %s declares %d rows: %s' % (name, len(ids), ' '.join(ids) or '(none)'))
    return 0


GUARD = re.compile(r'\$\{([A-Z][A-Z0-9_]+):-0\}')
MUTATION = re.compile(r'mutations/[A-Za-z0-9._-]+\.patch')
CONTROLISH = re.compile(r'(CTRL|CTL|_OFF|CONTROL)')


def controls(script_dir):
    """Per script: the control builds its rows depend on, and the control row ids it emits.

    A row whose green depends on a second build existing is not a result without that build: r06_focus_rows:109
    cannot tell "Ctrl+2 moved the focus" from "the right pane was already focused" except under FOCUS_OFF.
    This reports the dependency at SCRIPT level because that is how the harness sets it - the flag is exported
    for the whole run, not per row.
    """
    scripts = sorted(f for f in os.listdir(script_dir) if f.endswith('.sh'))
    guarded = 0
    for name in scripts:
        path = os.path.join(script_dir, name)
        text = open(path, encoding='utf-8', errors='replace').read()
        guards = sorted(set(GUARD.findall(text)))
        muts = sorted(set(MUTATION.findall(text)))
        ids = [i for i in sorted(set(declared(path))) if CONTROLISH.search(i)]
        if not (guards or muts or ids):
            continue
        guarded += 1
        print('ROWCOUNT_CONTROL %s guards=%s mutations=%s control_rows=%s'
              % (name, ','.join(guards) or '-', ','.join(muts) or '-', ' '.join(ids) or '-'))
    print('ROWCOUNT_CONTROL_SCOPE %d of %d scripts depend on a control build or emit a control row.'
          % (guarded, len(scripts)))
    return 0


def self_test():
    """The tool must separate a complete run from a run that lost a row."""
    import tempfile
    ok = True
    script = 'a.sh\nres F01 "one" $ok "e"\nresm F02 "two" "e"\nSN=$(x); moved F03 "three" REPL "why"\n'
    full = ('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
            '| F01 | one | PASS | e |\n| F02 | two | MANUAL | e |\n| F03 | three | MOVED | e |\n')
    lost = ('| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n'
            '| F01 | one | PASS | e |\n| F02 | two | MANUAL | e |\n')
    with tempfile.TemporaryDirectory() as d:
        sp = os.path.join(d, 'a.sh')
        open(sp, 'w').write(script)
        dcl = declared(sp)
        cases = [('complete', full, []), ('lost', lost, ['F03']), ('empty', '', ['F01', 'F02', 'F03'])]
        for label, body, want in cases:
            rp = os.path.join(d, label + '.md')
            open(rp, 'w').write(body)
            got, _ = compare(dcl, emitted(rp))
            good = got == want
            ok = ok and good
            print('self-test %-9s declared=%d emitted=%d missing=%s want=%s %s'
                  % (label, len(dcl), len(emitted(rp)), got or 'none', want or 'none',
                     'OK' if good else 'WRONG'))
        # A comment line must not declare a row, and a header must not count as emitted.
        cp = os.path.join(d, 'c.sh')
        open(cp, 'w').write('# res F09 "commented out"\nres F10 "real"\n')
        good = declared(cp) == ['F10']
        ok = ok and good
        print('self-test %-9s declared=%s want=[F10] %s' % ('comment', declared(cp), 'OK' if good else 'WRONG'))
    print('self-test: %d cases, %s' % (4, 'all OK' if ok else 'FAILURES'))
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--self-test', action='store_true')
    ap.add_argument('--pair', nargs=2, action='append', default=[], metavar=('SCRIPT', 'RESULTS'))
    ap.add_argument('--root')
    ap.add_argument('--script-dir', default='tools/qa')
    ap.add_argument('--declared')
    ap.add_argument('--by-id', action='store_true')
    ap.add_argument('--orphans', action='store_true')
    ap.add_argument('--controls', action='store_true')
    ap.add_argument('--repo-root', default='.')
    ap.add_argument('--ids', help='comma separated filter for --by-id')
    ap.add_argument('--summary')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    if a.controls:
        return controls(a.script_dir)
    if a.orphans:
        return orphans(a.script_dir, a.repo_root)
    if a.by_id:
        return by_id(a.script_dir, set(filter(None, (a.ids or '').split(','))))
    if a.declared:
        ids = declared(a.declared)
        print('ROWCOUNT_DECLARED %s %d: %s' % (a.declared, len(ids), ' '.join(ids)))
        return 0
    pairs = list(a.pair)
    if a.root:
        pairs += pairs_from_root(a.root, a.script_dir)
    if not pairs:
        print('ROWCOUNT_NOTHING: no script/results pairs were given or found. That is not a pass.')
        return 2
    ok = True
    for script, res in pairs:
        name = os.path.basename(script)[:-3]
        ok = report(name, declared(script), emitted(res), a.summary) and ok
    print('ROWCOUNT_VERDICT=%s' % ('complete' if ok else 'missing_rows'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
