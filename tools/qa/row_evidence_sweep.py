#!/usr/bin/env python3
"""Rewrite, at the end of a run, every row whose evidence cites a file the run never wrote.

WHY THIS IS A SWEEP AND NOT A WRITER GATE. lib/row_evidence.inc.sh already says a row may not stand on a file this run
never wrote, and row_cells' res/resn/resm apply it - but 54 of the 100 writers that append to results.md are local
copies in their own scripts and never call it. Wiring each copy is 54 edits with 54 chances to change a row's shape; the
ledger they all write is one file with one shape. So the rule is applied once, to the ledger, at the end of the run: a
row that cites what the run did not produce stops being a PASS or a FAIL and becomes NO-SIGNAL naming the name.

WHAT COUNTS AS A CITATION. A bare name with an artifact extension, as evidence_token_check reads them. A token with a
slash is a device path or a path inside the app and is skipped; a token that exists anywhere under the repository root is
a source file and is skipped; a token that exists in the run's output directory and is non-empty is the claim the row
makes and passes. Only a bare artifact name that is neither - a name nothing in this run wrote - is a citation of bytes
that are not there.

WHAT IT DOES NOT DO. It does not delete or reorder rows, and it does not touch a row that already says NO-SIGNAL: the
reason is appended to that row's cell and its verdict is left as it is. Every rewrite is printed, so a run's log says
which rows were rewritten and why, and the count is printed even when it is zero.

USAGE  row_evidence_sweep.py --results OUT/results.md --out OUT [--repo-root .] [--check]
       --check reports what it would rewrite and exits 1 if anything would be, without writing.
"""
import argparse
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

ARTIFACT_RE = re.compile(r'(?<![\w./-])([A-Za-z0-9_][A-Za-z0-9_.-]*\.(?:png|xml|txt|json|log|md|py|apk|sh))(?![\w-])')
# A NAME THE CELL USES AS A VERB IS NOT A CITATION. Cells say "read pty0.xml" (a citation) and also "the saved file
# .py" in prose; the extension list above is what keeps the second kind out, and this list keeps out the words that end
# in one of those extensions but name a language rather than a file.
NOT_A_FILE = {'a.py', 'b.py', 'c.py', 'sp.py', 'notes.txt'}


def repo_names(root):
    names = set()
    for _dirpath, _dirs, files in os.walk(root):
        for f in files:
            names.add(f)
    return names


def cells(line):
    return [c.strip() for c in line.strip().strip('|').split('|')]


EMITTER = re.compile(r'(^|[^A-Za-z0-9_])(res|resn|resm|resl|res_srv)[ \t]+\S')
SHARED = ('lib/row_cells.inc.sh', 'lib/row_evidence.inc.sh')


def writer_population(repo_root):
    """(scripts under tools/qa, row scripts, through the shared rule, through a local writer).

    THE SWEEP'S OWN BLIND SPOT, COUNTED AND PRINTED. "N row(s) would be rewritten" with no denominator cannot be told
    apart from a sweep that read nothing - the same shape as a cell that prints nothing where it should print "none". So
    every run says how many scripts there are, how many of them write rows at all, and how many of those write through the
    shared rule (lib/row_cells.inc.sh or lib/row_evidence.inc.sh) against how many keep a local writer the rule never
    reaches. The last number is the population this sweep stands in for, and it is printed even when it is zero.
    """
    qa = os.path.join(repo_root, 'tools', 'qa')
    scripts = []
    if os.path.isdir(qa):
        scripts = sorted(n for n in os.listdir(qa)
                         if n.endswith('.sh') and os.path.isfile(os.path.join(qa, n)))
    shared, local, mixed = [], [], []
    local_defs = 0
    for n in scripts:
        try:
            body = open(os.path.join(qa, n), encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        if not EMITTER.search(body) and '>> "$OUT/results.md"' not in body:
            continue
        if any(k in body for k in SHARED):
            shared.append(n)
            # A SCRIPT CAN HAVE BOTH, AND THEN THE COVERAGE IS NOT COVERAGE. A script that sources the shared rule and
            # also defines its own res/resn/resm writes some rows through a copy the rule never reaches - the same blind
            # spot, inside the number that says there is none. Counted here rather than argued about.
            if re.search(r'(?m)^\s*(?:function\s+)?(?:res|resn|resm|resl|res_srv)\s*\(\)', body):
                mixed.append(n)
        else:
            local.append(n)
            local_defs += len(re.findall(r'(?m)^\s*(?:function\s+)?(?:res|resn|resm|resl|res_srv)\s*\(\)', body))
    return scripts, shared, local, local_defs, mixed


def self_test():
    import tempfile, shutil
    tmp = tempfile.mkdtemp()
    try:
        qa = os.path.join(tmp, 'tools', 'qa')
        os.makedirs(qa)
        open(os.path.join(qa, 'shared_rows.sh'), 'w').write('. lib/row_cells.inc.sh\nres X "f" 1 "e"\n')
        open(os.path.join(qa, 'local_rows.sh'), 'w').write('res() { :; }\nres Y "f" 1 "e"\n')
        open(os.path.join(qa, 'no_rows.sh'), 'w').write('echo hi\n')
        scripts, shared, local, _defs, mixed = writer_population(tmp)
        fails = 0
        cases = 0   # THE COUNT IS THE POPULATION, NOT A NUMBER SOMEONE WROTE DOWN: it said 5 while this self-test had grown

        def check(name, ok):
            nonlocal fails, cases
            cases += 1
            print(('  ok   ' if ok else '  FAIL ') + name)
            if not ok:
                fails += 1

        check('every script under tools/qa is counted', len(scripts) == 3)
        check('a script that writes through the shared rule is counted as covered',
              [os.path.basename(x) for x in shared] == ['shared_rows.sh'])
        check('a script that keeps a local writer is counted in the blind spot - the number that has to move',
              [os.path.basename(x) for x in local] == ['local_rows.sh'])
        check('a script that both sources the rule and defines a local writer is counted in the mixed number',
              [os.path.basename(x) for x in mixed] == [])
        check('a script that writes no row is neither', 'no_rows.sh' not in
              [os.path.basename(x) for x in shared + local])
        # THE DECLARED TARGET IS main(), SO THE FIXTURE HAS TO READ main(). The cases above drive
        # writer_population(), which is a different function: the mutation harness flipped a comparison inside main() and
        # every one of them left this self-test green, which is what "the comparison exists and the fixture does not depend
        # on it" looks like. These drive the sweep itself on a ledger it writes.
        def sweep(rows, files, check_only=False, bare_root=False):
            d = tempfile.mkdtemp()
            try:
                out = os.path.join(d, 'out')
                os.makedirs(out)
                repo = os.path.join(d, 'repo')
                os.makedirs(repo)
                # THE FIXTURE PASSES A ROOT A CALLER COULD PASS: a repository has tools/qa in it. The case below passes
                # a bare root on purpose, which is the shape the wrong `dirname/../..` produced.
                if not bare_root:
                    os.makedirs(os.path.join(repo, 'tools', 'qa'))
                for name, body in files.items():
                    with open(os.path.join(out, name), 'w') as f:
                        f.write(body)
                rp = os.path.join(out, 'results.md')
                with open(rp, 'w') as f:
                    f.write(rows)
                argv = ['--results', rp, '--out', out, '--repo-root', repo]
                if check_only:
                    argv.append('--check')
                import contextlib
                import io
                with contextlib.redirect_stdout(io.StringIO()):
                    rc = main(argv)
                return rc, open(rp).read()
            finally:
                shutil.rmtree(d, ignore_errors=True)

        HDR = '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n'
        rc, txt = sweep(HDR + '| R-A | something | PASS | saw missing.png |\n', {})
        check('a citation of a file the run never wrote stops being a verdict',
              'NO-SIGNAL' in txt and 'missing.png' in txt)
        rc, txt = sweep(HDR + '| R-B | something | PASS | saw wrote.png |\n', {'wrote.png': 'x'})
        check('a citation of a file the run wrote keeps its verdict', 'NO-SIGNAL' not in txt)
        rc, txt = sweep(HDR + '| R-C | something | PASS | saw empty.png |\n', {'empty.png': ''})
        check('a file the run wrote EMPTY is not a file the run wrote', 'NO-SIGNAL' in txt)
        rc, txt = sweep(HDR + '| --- | --- | --- | gone.png |\n', {})
        check('a separator row is not a row, even when it ends in a name', 'NO-SIGNAL' not in txt)
        rc, txt = sweep(HDR + '| R-D | something | PASS | saw gone.png |\n', {}, check_only=True)
        check('--check reports a rewrite and exits 1 without writing it', rc == 1 and 'NO-SIGNAL' not in txt)
        rc, txt = sweep(HDR + '| R-E | something | PASS | saw wrote2.png |\n', {'wrote2.png': 'x'}, check_only=True)
        check('--check exits 0 when nothing would be rewritten', rc == 0)
        # A ROOT WITH NO tools/qa IS REFUSED, NOT SWEPT. This is the shape that made a real run print "0 script(s) under
        # tools/qa" about a tree with 206: the sweep read a directory that was not the repository, counted nothing, and
        # printed the nothing as a population.
        rc, txt = sweep(HDR + '| R-F | something | PASS | saw gone2.png |\n', {}, bare_root=True)
        check('a root with no tools/qa is refused and no row is judged', rc == 2 and 'PASS | saw gone2.png' in txt)
        print('row evidence sweep self-test: %d case(s), %d failed' % (cases, fails))
        return 1 if fails else 0
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


def main(argv):
    if '--self-test' in argv:   # before argparse: the self-test needs no results file
        return self_test()
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--results', required=True)
    ap.add_argument('--out', required=True)
    ap.add_argument('--repo-root', default='.')
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)

    if not os.path.isfile(a.results):
        print('row evidence sweep: %s is not there, so no row was read and this is not a clean result' % a.results,
              file=sys.stderr)
        return 2
    produced = set()
    for f in os.listdir(a.out):
        p = os.path.join(a.out, f)
        try:
            if os.path.getsize(p) > 0:
                produced.add(f)
        except OSError:
            continue
    # A ROOT WITH NO tools/qa IS NOT A TREE WITH NO SCRIPTS. The population line exists so a zero cannot be read as a
    # clean tree; a wrong root makes that line itself the lie, because it prints the zero with the same confidence as a
    # real count - measured on f5f01809 at `--repo-root tools`, where this sweep said 0 script(s) and 0 write rows about
    # a tree that has 206 and 131. It also shrank the source-file set to tools/, so a row citing a real file outside it
    # was rewritten to NO-SIGNAL. So the sweep refuses before it reads a row, and says which root it could not use.
    if not os.path.isdir(os.path.join(a.repo_root, 'tools', 'qa')):
        print('row evidence sweep: NOT RUN - there is no tools/qa under the repository root it was given (%s), so no '
              'script was read and no row was checked; a population of zero printed from here would be a zero it never '
              'measured, not a tree without scripts' % os.path.abspath(a.repo_root), file=sys.stderr)
        return 2
    in_repo = repo_names(a.repo_root)
    scripts, shared, local, local_defs, mixed = writer_population(a.repo_root)
    lines = open(a.results, encoding='utf-8', errors='ignore').read().split('\n')
    out, rewritten = [], 0
    for line in lines:
        if not line.startswith('|'):
            out.append(line)
            continue
        c = cells(line)
        if len(c) < 4 or c[0].lower() in ('step', 'id') or set(c[0]) <= set('-: '):
            out.append(line)
            continue
        evidence, verdict = c[3], c[2]
        missing, empty = [], []
        for tok in ARTIFACT_RE.findall(evidence):
            if '/' in tok or tok in NOT_A_FILE:
                continue
            if tok in produced or tok in in_repo:
                continue
            if os.path.exists(os.path.join(a.out, tok)):
                empty.append(tok)   # written, and zero bytes: a name that is there is not evidence of anything
                continue
            missing.append(tok)
        # A ROW THAT ALREADY SAYS NO-SIGNAL IS ALREADY SAYING THIS. The abstention shape is MANUAL with NO-SIGNAL in the
        # cell, so both cells are read: rewriting one would bury the row's own sentence under this one's.
        if not (missing or empty) or 'NO-SIGNAL' in verdict.upper() or 'NO-SIGNAL' in evidence.upper():
            out.append(line)
            continue
        rewritten += 1
        said = []
        if missing:
            said.append('cites %s and this run wrote no such file in %s' % (', '.join(sorted(set(missing))), a.out))
        if empty:
            said.append('cites %s, which this run wrote empty' % ', '.join(sorted(set(empty))))
        note = ('NO-SIGNAL: this row %s, so the verdict it carried was not read from the bytes it names; its own cell '
                'said: %s' % (' and '.join(said), evidence))
        print('rewrote %s: %s' % (c[0], '; '.join(said)))
        out.append('| %s | %s | NO-SIGNAL | %s |' % (c[0], c[1], note.replace('|', '/')))
    # THE POPULATION IS PRINTED EVERY RUN, BEFORE THE COUNT, so a zero cannot be read as a clean tree: "N rows would be
    # rewritten" with no denominator cannot be told apart from a sweep that read nothing.
    print('row evidence sweep: %d script(s) under tools/qa, %d write rows: %d through the shared rule, %d through a local '
          'writer this sweep stands in for (%d local writer definition(s) between them), and %d of the %d "through the '
          'shared rule" also define a local writer - so the covered number is not clean either'
          % (len(scripts), len(shared) + len(local), len(shared), len(local), local_defs, len(mixed), len(shared)))
    if a.check:
        print('row evidence sweep: %d row(s) would be rewritten in %s' % (rewritten, a.results))
        return 1 if rewritten else 0
    if rewritten:
        open(a.results, 'w', encoding='utf-8').write('\n'.join(out))
    print('row evidence sweep: %d row(s) rewritten in %s' % (rewritten, a.results))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
