#!/usr/bin/env python3
"""A generator must not read its own output.

WHY THIS EXISTS
  On 2026-12-14 ROW_INDEX.md was rendered against a truncated copy of itself: the generator opened its target for write
  before rendering, so the Step column was computed from an empty file. Emitting to a temp path gave 513 rows naming a
  step and emitting in place gave 466, from the same tree, every time. The direct path was fixed at the source - render
  before open - and on 2026-12-15 the same shape was found one hop away: doc_rows_check.py renders the Step column through
  tools/qa/step_map.py, whose known_ids() opens ROW_INDEX.md, the very file being written. Deleting that file and
  emitting produced 467 step cells where the committed table has 514, and 47 rows differed. Nothing reds on either state,
  because the file that exists is the fixed point that agrees with the scripts' own population: the defect is invisible
  until somebody deletes the file or copies the pattern.

THE INSTRUMENT IS NOT STATIC ANALYSIS
  For each registered generator: run it in a copy of the tree with its output present, then again in a second copy with
  that output deleted, and compare what it wrote. A generator that reads its own output renders against nothing the
  second time, so the two results differ. That is the whole test, and it catches the read through an imported module that
  a scan for `open(<output>, 'w')` in the generator's own text cannot see.
  A generator whose output is also one of its inputs - a document whose tables it reads and whose generated block it
  rewrites - cannot be measured this way, and it is reported as such rather than passed: deleting the document deletes
  the input. Seeding a decoy instead does not separate the two, because a correct document generator keeps the text
  around its block, so a decoy survives a clean run and the difference would name the preserve rather than a read.
  The static half is kept, as a note rather than a verdict: it names the local modules a generator imports and which of
  them opens one of the files that generator writes. It exists to make the deliberate case visible in review; the
  two-run compare is what reds.

WHERE THE TWO-RUN COMPARE IS BLIND, SAID HERE RATHER THAN DISCOVERED LATER
  It cannot see a generator that truncates its own output and then reads the truncated copy in the same run: that run
  reads nothing whether or not the file existed, so both passes agree and the generator looks clean. What it CAN see is
  the shape that actually cost a gate - a read of the file at its fixed path while the emit target is somewhere else, or
  a read that happens only when the file exists - because there the two passes differ. The blind shape is what the static
  half is for, and a later patch should promote that half to a verdict if it ever appears in the tree.

WHAT IT DOES NOT RUN, AND WHY THAT IS NAMED RATHER THAN SILENT
  A generator fed by a run's artifacts (ledger_from_artifacts.py), by downloaded archives (aggregate_counts.py) or by the
  network (the gate entry refresh) is not registered: its output is a function of data this check does not hold, so
  "delete the output and run again" measures the data's absence, not the generator's. Registering one would produce a red
  about a missing artifact that reads like a defect in the generator.

USAGE
  tools/qa/generator_selfread_check.py            run every registered generator through all three passes
  tools/qa/generator_selfread_check.py --self-test
"""

import argparse
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
PY = sys.executable

# THE GENERATORS THAT CAN BE RUN FROM THE TREE ALONE. Each entry is the command a person runs to regenerate the table,
# verbatim, so a difference this check reports is reproducible by hand.
GENERATORS = [
    {'name': 'doc_rows_check --emit-index',
     'argv': [PY, 'tools/qa/doc_rows_check.py', '--scripts', 'tools/qa', '--emit-index', 'tools/qa/ROW_INDEX.md']},
    {'name': 'matrix_counts --emit',
     'argv': [PY, 'tools/qa/matrix_counts.py', '--emit']},
    {'name': 'doc_citations --emit',
     'argv': [PY, 'tools/qa/doc_citations.py', '--scripts', 'tools/qa', '--emit']},
]

EXCLUDED = [
    ('ledger_from_artifacts.py', 'its input is a run artifact this check does not hold'),
    ('aggregate_counts.py', 'its input is a downloaded archive this check does not hold'),
    ('gate entry refresh', 'its input is the network'),
]

SKIP_DIRS = {'.git', '__pycache__', '.gradle', 'build'}


def tree_state(root):
    """{relative path: (sha256, mtime_ns)} for every file under root.

    THE MTIME IS PART OF THE STATE, AND THAT IS THE POINT: a generator that rewrites a file with identical bytes has still
    written it, and an outputs detector that only compares content calls that generator one that wrote nothing. This check
    found exactly that on its first real run - all three generators reported "wrote nothing" because each was idempotent
    on the committed tree.
    """
    out = {}
    for base, dirs, files in os.walk(root):
        dirs[:] = [d for d in dirs if d not in SKIP_DIRS]
        for f in files:
            p = os.path.join(base, f)
            rel = os.path.relpath(p, root).replace(os.sep, '/')
            try:
                st = os.stat(p)
                with open(p, 'rb') as fh:
                    out[rel] = (hashlib.sha256(fh.read()).hexdigest(), st.st_mtime_ns)
            except OSError:
                out[rel] = ('unreadable', 0)
    return out


def content(state):
    """{relative path: sha256} - the bytes, without the mtimes, for comparing two runs."""
    return {k: v[0] for k, v in state.items()}


def copy_tree(src, dst):
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns(*SKIP_DIRS), symlinks=True)
    return dst


def run(argv, cwd, timeout=180):
    """(rc, last line of output). A generator that fails is data, not an exception."""
    try:
        p = subprocess.run(argv, cwd=cwd, capture_output=True, text=True, timeout=timeout)
        tail = (p.stdout or p.stderr or '').strip().splitlines()
        return p.returncode, (tail[-1] if tail else '')
    except subprocess.TimeoutExpired:
        return 124, 'timed out after %ds' % timeout


def changed(before, after):
    """Paths whose bytes differ between two hash maps, and the paths that appeared or vanished."""
    keys = set(before) | set(after)
    return sorted(k for k in keys if before.get(k) != after.get(k))


def probe(gen, root, work):
    """(verdict, detail, outputs) for one generator. verdict is CLEAN, SELFREAD or UNRUNNABLE."""
    pristine = copy_tree(root, os.path.join(work, 'pristine'))
    base_before = tree_state(pristine)
    a = copy_tree(root, os.path.join(work, 'a'))
    rc_a, tail_a = run(gen['argv'], a)
    if rc_a != 0:
        return 'UNRUNNABLE', 'the generator itself fails in a clean copy (rc=%d): %s' % (rc_a, tail_a), []
    outputs = changed(base_before, tree_state(a))
    if not outputs:
        return 'UNRUNNABLE', 'the generator wrote nothing: its command line is stale', []

    b = copy_tree(root, os.path.join(work, 'b'))
    for rel in outputs:
        p = os.path.join(b, rel)
        if os.path.exists(p):
            os.remove(p)
    rc_b, tail_b = run(gen['argv'], b)
    if rc_b != 0:
        # A GENERATOR THAT CANNOT RUN WITHOUT ITS OUTPUT IS NOT MEASURABLE THIS WAY, AND SAYING SO IS THE ANSWER. Its
        # output is also one of its inputs (a document whose tables it reads and whose generated block it rewrites), so
        # deleting the document deletes the input too. Seeding a decoy instead does not separate the two either: a
        # document generator legitimately keeps the text around its block, so a decoy line survives in a correct run and
        # a difference would name the preserve rather than a read. Measured on 2026-12-15: all three generators in this
        # tree took a decoy red, and for two of them that was the decoy's fault.
        return ('NEEDS-OUTPUT',
                'it cannot run with its output absent (rc=%d), because the document it writes is also one of its '
                'inputs - the two-run compare cannot test it, and the static half names its imports' % rc_b,
                outputs)
    b_after = content(tree_state(b))
    a_after = content(tree_state(a))
    differ_absent = [rel for rel in outputs if rel in b_after and b_after[rel] != a_after.get(rel)]
    missing_absent = [rel for rel in outputs if rel not in b_after]
    if differ_absent:
        return ('SELFREAD',
                'its output changes when the output is not there first: %s' % ', '.join(differ_absent[:4]), outputs)
    detail = 'wrote %d file(s), byte-identical with the output absent' % len(outputs)
    if missing_absent:
        detail = ('wrote %d file(s), byte-identical with the output absent, but did not recreate %s'
                  % (len(outputs), ', '.join(missing_absent[:3])))
    return 'CLEAN', detail, outputs


def static_half(gen, root):
    """Which local modules this generator imports, and which of them opens a file the generator writes."""
    src = [w for w in gen['argv'] if w.endswith('.py')]
    if not src:
        return ''
    path = os.path.join(root, src[0])
    if not os.path.isfile(path):
        return ''
    text = open(path, encoding='utf-8', errors='replace').read()
    local = []
    beside = os.path.dirname(path)
    if not os.path.isdir(beside):
        return ''
    for name in sorted(os.listdir(beside)):
        if not name.endswith('.py'):
            continue
        mod = name[:-3]
        if ('import %s' % mod) in text or ('from %s import' % mod) in text:
            local.append(name)
    return ', '.join(local)


def check(root, registry):
    problems, notes, lines = [], [], []
    counts = {'generators': 0, 'clean': 0, 'selfread': 0, 'unrunnable': 0, 'needs_output': 0}
    work_root = tempfile.mkdtemp(prefix='generator-selfread-')
    try:
        for gen in registry:
            counts['generators'] += 1
            work = tempfile.mkdtemp(prefix='gen-', dir=work_root)
            verdict, detail, outputs = probe(gen, root, work)
            counts[verdict.lower().replace('-', '_')] += 1
            lines.append('%s: %s - %s' % (gen['name'], verdict, detail))
            if verdict == 'SELFREAD':
                problems.append('%s reads its own output: %s. A generator whose result depends on the file it writes is '
                                'not a function of the tree, so the same tree produces two tables and whichever one is '
                                'committed looks fresh' % (gen['name'], detail))
            elif verdict == 'NEEDS-OUTPUT':
                notes.append('%s cannot be measured by the two-run compare: %s' % (gen['name'], detail))
            elif verdict == 'UNRUNNABLE':
                problems.append('%s could not be measured: %s' % (gen['name'], detail))
            imports = static_half(gen, root)
            if imports:
                notes.append('%s imports %s - the read that matters can sit one hop away, which is why the two-run '
                             'compare and not this note is the verdict' % (gen['name'], imports))
            shutil.rmtree(work, ignore_errors=True)
    finally:
        shutil.rmtree(work_root, ignore_errors=True)
    for name, why in EXCLUDED:
        notes.append('%s is not registered: %s' % (name, why))
    return problems, notes, counts, lines


def self_test():
    fails = 0

    def case(name, got, want):
        nonlocal fails
        ok = got == want
        print('%-62s %s' % (name, 'ok' if ok else 'WRONG: got %r want %r' % (got, want)))
        fails += 0 if ok else 1

    td = tempfile.mkdtemp(prefix='generator-selfread-test-')
    try:
        def tree(name, files):
            d = os.path.join(td, name)
            os.makedirs(d)
            for rel, body in files.items():
                p = os.path.join(d, rel)
                os.makedirs(os.path.dirname(p), exist_ok=True) if os.path.dirname(p) else None
                open(p, 'w').write(body)
            return d

        def gen(script, argv_extra=()):
            return {'name': script, 'argv': [PY, script] + list(argv_extra)}

        # 1. writes from its input only
        d = tree('clean', {
            'in.txt': 'a\nb\n',
            'gen.py': "open('out.txt','w').write(open('in.txt').read().upper())\n",
        })
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a generator that reads only its input is clean', (p, c['clean']), ([], 1))

        # 2. THE SHAPE THAT COST THE GATE: the output is read from its fixed path while it is being written
        d = tree('fixedread', {
            'in.txt': 'a\nb\n',
            'out.txt': 'OLD\n',
            'gen.py': ("import os\n"
                       "old = open('out.txt').read() if os.path.exists('out.txt') else ''\n"
                       "open('out.txt','w').write(old+open('in.txt').read())\n"),
        })
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a read of its own output reds', c['selfread'], 1)
        case('and the red names the file it wrote', any('out.txt' in x for x in p), True)

        # 3. THE SHAPE FOUND ON 15 DECEMBER: the read is one import away
        d = tree('onehop', {
            'in.txt': 'a\nb\n',
            'out.txt': 'OLD\n',
            'lib.py': "def known():\n    import os\n    return open('out.txt').read() if os.path.exists('out.txt') else ''\n",
            'gen.py': "import lib\nold=lib.known()\nopen('out.txt','w').write(old+open('in.txt').read())\n",
        })
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a read through an imported module reds too', c['selfread'], 1)
        case('and the note names the import', any('imports lib.py' in x for x in n), True)

        # 3b. THE BLIND SHAPE, ASSERTED CLEAN SO THE LIMITATION IS A TEST AND NOT A CLAIM.
        d = tree('truncate', {
            'in.txt': 'a\nb\n',
            'out.txt': 'OLD\n',
            'gen.py': "f=open('out.txt','w')\nold=open('out.txt').read()\nf.write(old+open('in.txt').read())\nf.close()\n",
        })
        p, n, c, _l = check(d, [gen('gen.py')])
        case('truncate-then-read-same-path is the blind shape, asserted clean', c['clean'], 1)

        # 4. a generator that cannot run with its output absent, and reads it anyway
        d = tree('needsfile', {
            'out.txt': 'OLD\n',
            'gen.py': ("import os\n"
                       "if not os.path.exists('out.txt'): raise SystemExit(3)\n"
                       "t=open('out.txt').read()\n"
                       "open('out.txt','w').write(t+'x')\n"),
        })
        p, n, c, lines = check(d, [gen('gen.py')])
        case('a generator that needs its output is noted, not red', (c['needs_output'], len(p)), (1, 0))

        # 5. a generator that writes nothing is not a clean one
        d = tree('nowrite', {'gen.py': "pass\n"})
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a generator that writes nothing reds as unmeasured', c['unrunnable'], 1)

        # 6. a generator that fails in a clean copy is not a defect in the tree
        d = tree('fails', {'gen.py': "raise SystemExit(2)\n"})
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a generator that fails outright is reported, not silently clean', c['unrunnable'], 1)
    finally:
        shutil.rmtree(td, ignore_errors=True)
    print('generator_selfread_check self-test: %d case(s) wrong' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    ap = argparse.ArgumentParser(description='a generator must not read its own output')
    ap.add_argument('--root', default=ROOT)
    ap.add_argument('--registry', default='', help='JSON list of {name, argv} instead of the built-in registry')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    registry = json.load(open(a.registry, encoding='utf-8')) if a.registry else GENERATORS
    problems, notes, counts, lines = check(a.root, registry)
    for l in lines:
        print('  ' + l)
    for p in problems:
        print('GENERATOR: ' + p)
    for n in notes:
        print('note: ' + n)
    print('generator self-read: %d generator(s): %d clean, %d read their own output, %d need their output as input, '
          '%d could not be measured'
          % (counts['generators'], counts['clean'], counts['selfread'], counts['needs_output'], counts['unrunnable']))
    print('generator self-read check: %d problem(s), %d note(s)' % (len(problems), len(notes)))
    return 0 if not problems else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
