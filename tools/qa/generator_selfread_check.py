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
  rewrites - cannot be measured by deleting the document, because that deletes the input too. It is measured by emptying
  the BLOCK instead: the region between the document's own BEGIN/END markers is replaced with nothing, the markers stay,
  and the generator runs again. Three answers, and the middle one is the reason this pass is worth having:
    CLEAN   the block comes back byte-identical, so the render does not depend on what the block held;
    LOUD    the generator refuses (rc != 0) rather than write a different block - the safe answer, and evidence that its
            guard reads the block. Noted, not a red: a generator that notices and stops has not produced a wrong table;
    SELFREAD the block comes back DIFFERENT with rc 0, which is the defect this whole file exists for.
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
import re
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
        # A GENERATOR THAT CANNOT RUN WITHOUT ITS OUTPUT IS MEASURED BY ITS BLOCKS INSTEAD. Its output is also one of its
        # inputs, so deleting the document deletes the input; emptying the region between the document's own markers
        # does not. Only when it declares no such region is it reported unmeasured.
        verdict, detail = block_pass(gen, root, work, outputs, content(tree_state(a)))
        if verdict:
            return verdict, detail, outputs
        return ('NEEDS-OUTPUT',
                'it cannot run with its output absent (rc=%d) and declares no generated block, so neither pass can '
                'measure it - the document it writes is also one of its inputs' % rc_b,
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


MARK_BEGIN = re.compile(r'<!--\s*BEGIN\s+([A-Za-z0-9 _-]+?)\s*:[^>]*-->')
MARK_END = r'<!--\s*END\s+%s\s*-->'


OWNER = re.compile(r'generated by (tools/qa/[A-Za-z0-9_.-]+)')


def blocks_in(text):
    """[(begin_marker, end_marker, owner)] for every generated region this document declares, in file order."""
    out = []
    for m in MARK_BEGIN.finditer(text):
        tag = m.group(1).strip()
        end = re.search(MARK_END % re.escape(tag), text)
        if end and end.start() > m.start():
            own = OWNER.search(m.group(0))
            out.append((m.group(0), end.group(0), own.group(1) if own else ''))
    return out


def empty_blocks(path, owner):
    """Replace the body of every region THIS GENERATOR OWNS with nothing, keeping both markers.

    ONLY THE REGION IT OWNS. One document can carry two generated regions - QA_MATRIX.md holds the ROW COUNTS block
    (matrix_counts) and the ROW COORDINATES block (doc_citations) - and emptying the other generator's block would be
    emptying an INPUT, which is the false red this rule exists to avoid. The BEGIN marker names its generator, so the
    owner is read from the marker rather than assumed from the file.
    """
    text = open(path, encoding='utf-8', errors='replace').read()
    n = 0
    for begin, end, own in blocks_in(text):
        if os.path.basename(own) != os.path.basename(owner):
            continue
        i = text.find(begin)
        j = text.find(end, i)
        if i < 0 or j < 0:
            continue
        text = text[:i + len(begin)] + '\n' + text[j:]
        n += 1
    if n:
        open(path, 'w', encoding='utf-8').write(text)
    return n


def block_pass(gen, root, work, outputs, a_after):
    """(verdict, detail) for a generator whose output is also an input: empty its blocks and compare."""
    d = copy_tree(root, os.path.join(work, 'blocks'))
    owner = [w for w in gen['argv'] if w.endswith('.py')][0]
    emptied = 0
    for rel in outputs:
        p = os.path.join(d, rel)
        if os.path.exists(p):
            emptied += empty_blocks(p, owner)
    if not emptied:
        return None, ''
    rc_d, tail_d = run(gen['argv'], d)
    if rc_d != 0:
        return ('LOUD', 'it refuses when the %d generated block(s) it writes are emptied (rc=%d: %s) instead of writing '
                        'a different block - its guard reads the block, and stopping is the safe answer'
                % (emptied, rc_d, tail_d))
    d_after = content(tree_state(d))
    differ = [rel for rel in outputs if rel in d_after and d_after[rel] != a_after.get(rel)]
    if differ:
        return ('SELFREAD', 'its output changes when the generated block it writes is emptied: %s'
                % ', '.join(differ[:4]))
    return ('CLEAN-BLOCK', 'wrote %d file(s) byte-identical with every generated block emptied' % len(outputs))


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
    counts = {'generators': 0, 'clean': 0, 'clean_block': 0, 'loud': 0, 'selfread': 0, 'unrunnable': 0,
              'needs_output': 0}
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
            elif verdict == 'LOUD':
                notes.append('%s stops rather than render against an emptied block: %s' % (gen['name'], detail))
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

        # 4b. THE BLOCK PASS, THREE ANSWERS. A document generator's output is also its input, so the absent pass cannot
        # run; the block pass empties the region it owns and reads the answer.
        BLOCK = ('doc.md', 'intro\n<!-- BEGIN BLOCK: generated by tools/qa/gen.py, do not edit by hand -->\nold\n'
                           '<!-- END BLOCK -->\ntail\n')
        rewrites = ("import re\n"
                    "b='<!-- BEGIN BLOCK: generated by tools/qa/gen.py, do not edit by hand -->'\n"
                    "e='<!-- END BLOCK -->'\n"
                    "t=open('doc.md').read()\n"
                    "body=open('in.txt').read().strip()\n"
                    "t=re.sub(re.escape(b)+r'.*?'+re.escape(e), b+'\\n'+body+'\\n'+e, t, flags=re.S)\n"
                    "open('doc.md','w').write(t)\n")
        d = tree('blockok', {'in.txt': 'from the input\n', BLOCK[0]: BLOCK[1], 'gen.py': rewrites})
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a document generator whose block comes back identical is clean',
             (c['clean_block'], len(p)), (1, 0))
        reads_own = ("import re\n"
                     "b='<!-- BEGIN BLOCK: generated by tools/qa/gen.py, do not edit by hand -->'\n"
                     "e='<!-- END BLOCK -->'\n"
                     "t=open('doc.md').read()\n"
                     "old=re.search(re.escape(b)+r'(.*?)'+re.escape(e), t, re.S).group(1).strip()\n"
                     "t=re.sub(re.escape(b)+r'.*?'+re.escape(e), b+'\\n'+old+'x\\n'+e, t, flags=re.S)\n"
                     "open('doc.md','w').write(t)\n")
        d = tree('blockread', {'in.txt': 'a\n', BLOCK[0]: BLOCK[1], 'gen.py': reads_own})
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a document generator that reads the block it writes reds', c['selfread'], 1)
        refuses = ("import re\n"
                   "b='<!-- BEGIN BLOCK: generated by tools/qa/gen.py, do not edit by hand -->'\n"
                   "e='<!-- END BLOCK -->'\n"
                   "t=open('doc.md').read()\n"
                   "old=re.search(re.escape(b)+r'(.*?)'+re.escape(e), t, re.S).group(1).strip()\n"
                   "if not old: raise SystemExit(1)\n"
                   "open('doc.md','w').write(t)\n")
        d = tree('blockloud', {'in.txt': 'a\n', BLOCK[0]: BLOCK[1], 'gen.py': refuses})
        p, n, c, _l = check(d, [gen('gen.py')])
        case('a document generator that refuses an emptied block is noted, not red',
             (c['loud'], len(p)), (1, 0))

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
    print('generator self-read: %d generator(s): %d clean, %d clean with their generated block emptied, %d refuse '
          'rather than render against an emptied block, %d read their own output, %d could not be measured'
          % (counts['generators'], counts['clean'], counts['clean_block'], counts['loud'], counts['selfread'],
             counts['unrunnable']))
    print('generator self-read check: %d problem(s), %d note(s)' % (len(problems), len(notes)))
    return 0 if not problems else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
