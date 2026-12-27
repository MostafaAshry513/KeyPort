#!/usr/bin/env python3
"""A STEP BEHIND ANOTHER CHECK CAN BE SKIPPED, AND A SKIPPED CHECK LOOKS LIKE A PASSING ONE.

A step with no `if: always()` is skipped when a step above it in the same job fails. The job is red for the other
reason, the page says one red step, and nothing says that this check never measured a tree. That is the shape that hid
env_reads_check for weeks: it sat in the `gate-entry` job below the step that reads the entries, so every run with a
stale entry skipped it, and run 51877193959 is the proof - step 3 red, env_reads skipped, nothing saying so. It is also
the shape of run 51894428011's aggregate: the evidence-token step above it redded, the aggregate step was skipped, and
the run page showed a red aggregate that had read no job's result at all.

THE RULE, and it is the only one. A skip is ACCEPTABLE when the step before it is what prepares the thing the check
measures - a checkout, a build, an APK download, a mutation, a cache the check reads. It is NOT ACCEPTABLE when the step
before it is itself a check: then the two measure independent things and one hides the other.

WHY THIS FILE EXISTS. `tools/qa/skippable_steps.md` carried this rule as a hand-kept table and a hand-kept count, and
nothing read it - so every move of a step needed a person to notice the table was now wrong. A record nothing reads is
not a record. The population here is found in the workflows, the count is printed by the run, and the debt is a
baseline that may only shrink: a step that GAINS `if: always()` makes its baseline line stale and reds, and a step that
LOSES it is a new finding and reds. Both directions, because either one means the tree changed and the count did not.

USAGE
  python3 tools/qa/skippable_steps_check.py               # check against the baseline, exit 1 on a finding
  python3 tools/qa/skippable_steps_check.py --report      # every step behind another check, no verdict
  python3 tools/qa/skippable_steps_check.py --write-baseline
  python3 tools/qa/skippable_steps_check.py --self-test
  python3 tools/qa/skippable_steps_check.py --self-test --sabotage   # one expectation false, to watch it fail
"""
import glob
import os
import re
import sys

import yaml

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BASELINE = os.path.join(HERE, 'skippable_steps_baseline.txt')
ALWAYS = re.compile(r'always\s*\(\s*\)')


def checker_names(root):
    """The checkers this tree carries, so "a step with a check in it" is a named population rather than a guess.

    The definition is wf_lint's, deliberately: two files disagreeing about what a checker is would put a step in this
    population and out of that one, and the disagreement itself would be invisible.
    """
    qa = os.path.join(root, 'tools', 'qa')
    out = set()
    for p in sorted(glob.glob(os.path.join(qa, '*.py')) + glob.glob(os.path.join(qa, '*.sh'))):
        n = os.path.basename(p)
        try:
            t = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if n.endswith(('_check.py', '_check.sh', '_lint.py', '_lint.sh', '_selftest.py', '_selftest.sh')) \
                or '--self-test' in t or '--selftest' in t:
            out.add(n)
    return out


def strip_comments(text):
    """A checker named in a comment is not an invocation."""
    return '\n'.join(l for l in text.splitlines() if not l.lstrip().startswith('#'))


def names_in(run, checkers):
    """The checkers a run block INVOKES - not the ones it names as data.

    A NAME IN A MATRIX IS NOT A CALL. qa-multi's prep job builds its dispatch groups in a python heredoc, and every row
    script it lists there appeared to this check as a step that runs it: 'lsp_highlight_rows.sh' inside
    `'highlight': ['lsp_highlight_rows.sh']` is a string in a dict, and the step it "sat behind" was a check two steps
    above it that it has nothing to do with. A command word is unquoted and stands at the start of a command or after a
    path prefix; a quoted name is data. That is the rule here, and it is the same distinction the workflow makes.
    """
    body = strip_comments(run or '')
    out = []
    for n in checkers:
        if re.search(r'(?:^|[\s;&|(])(?:bash|sh|python3|python|\./)?(?:tools/qa/)?%s\b' % re.escape(n), body, re.M):
            out.append(n)
    return sorted(out)


PREPARES = re.compile(r'^\s*#\s*prepares:\s*(.+?)\s*$')


def declarations(path):
    """{step identity: [inputs it declares it prepares]} read from the workflow TEXT.

    YAML drops comments, so the declaration is read from the file and attached to the next step below it - by name, or
    by `uses:` when the producer has no name, which is what a checkout is. A declaration is not evidence on its own:
    the tie in tie() is what makes it one, and a declaration naming an input nothing produces is the defect this rule
    exists to catch, not an exemption from it.
    """
    out = {}
    pending = []
    job = ''
    for line in open(path, encoding='utf-8', errors='replace'):
        # THE JOB IS PART OF THE KEY. Every job in a workflow has a `- uses: actions/checkout@v4` with no name, so a
        # declaration keyed by the `uses:` string alone made one job's checkout the producer for all of them - which is
        # exactly the "comment that declares itself" this rule exists to refuse.
        jm = re.match(r'^  ([A-Za-z0-9_.-]+):\s*$', line)
        if jm:
            job = jm.group(1)
            pending = []
            continue
        m = PREPARES.match(line)
        if m:
            pending.extend(x.strip() for x in m.group(1).split(',') if x.strip())
            continue
        m2 = re.match(r'\s*-\s+name:\s*(.+?)\s*$', line)
        if m2 and pending:
            out.setdefault((job, m2.group(1).strip().strip('"\'')), []).extend(pending)
            pending = []
            continue
        m3 = re.match(r'\s*-\s+uses:\s*(.+?)\s*$', line)
        if m3 and pending:
            out.setdefault((job, 'uses:' + m3.group(1).strip()), []).extend(pending)
            pending = []
    return out


def tie(checker_run, checker_with, earlier):
    """(producer name, input) when an earlier step declares an input this step actually reads, else None.

    THE TIE IS THE EVIDENCE. A path a producer declares has to appear in the consumer's own run block; a step id has to
    be referenced through `steps.<id>`. Without this, "prepares" is a comment a step writes about itself, which is the
    shape of every defect this check is here for.
    """
    text = '%s\n%s' % (checker_run or '', checker_with or '')
    for name, sid, declared, _is_check, _soft in earlier:
        for d in declared:
            if d.startswith('id:'):
                ref = d[3:].strip()
                if sid == ref and re.search(r'steps\.%s\b' % re.escape(ref), text):
                    return (name, d)
            elif d and d in text:
                return (name, d)
    return None


def walk(root):
    """[(workflow, job, step name, behind_a_check, why)] for every step that carries a checker and no if: always()."""
    checkers = checker_names(root)
    out = []
    for path in sorted(glob.glob(os.path.join(root, '.github', 'workflows', '*.yml'))):
        wf = os.path.basename(path)
        try:
            doc = yaml.safe_load(open(path, encoding='utf-8', errors='replace').read()) or {}
        except yaml.YAMLError as e:
            out.append((wf, '?', '?', True, 'the workflow does not parse (%s)' % e))
            continue
        decl = declarations(path)
        for job, spec in (doc.get('jobs') or {}).items():
            steps = (spec or {}).get('steps') or []
            earlier = []
            for step in steps:
                if not isinstance(step, dict):
                    earlier = []
                    continue
                run = step.get('run') or ''
                named = names_in(run, checkers)
                is_check = len(named) > 0
                name = str(step.get('name') or (named[0] if named else 'unnamed step'))
                always = bool(ALWAYS.search(str(step.get('if') or '')))
                if is_check and not always:
                    soft = bool(earlier) and earlier[-1][4]
                    t = tie(run, str(step.get('with') or ''), earlier)
                    if t:
                        why = 'it sits behind "%s", which declares %s and this step reads it' % (t[0], t[1])
                    elif soft:
                        why = ('the step above it cannot fail the job, but nothing above declares an input this check '
                               'reads, so an earlier red still skips it')
                    else:
                        why = 'nothing above it declares an input this check reads'
                    # behind_a_check is about HIDING; tie is about PREPARING. They are different questions and the old
                    # code answered the second with the first, which is why 27 unproven steps read as prepared.
                    out.append((wf, str(job), name, bool(earlier) and earlier[-1][3] and not soft, why, t))
                ident = name if step.get('name') else 'uses:' + str(step.get('uses') or '')
                # A STEP THAT CANNOT FAIL THE JOB CANNOT HIDE THE NEXT ONE: continue-on-error means this step's failure
                # does not stop the job, so the step below runs whatever happened. That is about hiding, not preparing.
                earlier.append((name, str(step.get('id') or ''), decl.get((str(job), ident), []), is_check,
                                is_check and bool(step.get('continue-on-error'))))
    return out


def read_baseline(path=BASELINE):
    """{key: why} for the steps this tree has decided to carry as debt."""
    base = {}
    if not os.path.exists(path):
        return base
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        parts = line.split('|')
        if len(parts) < 3:
            continue
        base[tuple(p.strip() for p in parts[:3])] = (parts[3].strip() if len(parts) > 3 else '')
    return base


def key(t):
    return (t[0], t[1], t[2])


def judge(root=ROOT, baseline=None):
    """(behind, prepared, unprepared, findings, count line) - the populations, what is wrong, the number printed."""
    rows = walk(root)
    behind = [r for r in rows if r[3]]
    prepared = [r for r in rows if not r[3] and r[5]]
    unprepared = [r for r in rows if not r[3] and not r[5]]
    base = read_baseline() if baseline is None else baseline
    findings = []
    for wf, job, name, _b, why, _t in behind:
        if (wf, job, name) not in base:
            findings.append('%s job %s: step "%s" carries a check and no if: always(), and %s - a red above it hides '
                            'it, and a skipped check reads like a passing one' % (wf, job, name, why))
    for wf, job, name, _b, why, _t in unprepared:
        if (wf, job, name) not in base:
            findings.append('%s job %s: step "%s" carries a check and no if: always(), and %s - declare what it reads '
                            'with `# prepares:` on the step that produces it and read it in this step, or give this '
                            'step if: always()' % (wf, job, name, why))
    present = {key(r) for r in behind + unprepared}
    for k in sorted(base):
        if k not in present:
            findings.append('%s job %s: %s is named in %s and is no longer unproven - it gained if: always(), or a '
                            'producer that declares what it reads; delete the entry'
                            % (k[0], k[1], k[2], os.path.basename(BASELINE)))
    line = ('skippable steps: %d step(s) carry a checker and no if: always(): %d behind another check (%d carried as '
            'debt), %d prepared by a declared input this step reads, %d with no declared producer (%d carried as debt)'
            % (len(rows), len(behind), len([r for r in behind if key(r) in base]), len(prepared),
               len(unprepared), len([r for r in unprepared if key(r) in base])))
    return behind, prepared, unprepared, findings, line


def write_baseline(root=ROOT, path=BASELINE):
    """The debt: steps behind another check, and steps with no declared producer. Keyed by selector, never by line."""
    rows = [r for r in walk(root) if r[3] or not r[5]]
    with open(path, 'w', encoding='utf-8') as f:
        f.write('# Steps that carry a checker, have no if: always(), and are not PROVEN prepared.\n')
        f.write('# Written by tools/qa/skippable_steps_check.py --write-baseline. The list may only SHRINK: a step that\n')
        f.write('# gains if: always(), or gains a declared producer whose input it reads, makes its line stale and reds.\n')
        f.write('# The key is a SELECTOR - <workflow>|<job>|<step name> - and not a line number: a line recorded against\n')
        f.write('# a step name goes stale the first time somebody adds a comment above the if:.\n')
        for wf, job, name, b, why, _t in sorted(rows):
            f.write('%s|%s|%s|%s|%s\n' % (wf, job, name, 'behind-a-check' if b else 'no-declared-producer', why))
    return len(rows)


def self_test():
    """Four jobs over a fixture tree: the same check is behind a preparer, behind a check, and with if: always()."""
    import tempfile
    bad = 0
    cases = []

    def ok(cond, label):
        cases.append((bool(cond), label))

    root = tempfile.mkdtemp()
    qa = os.path.join(root, 'tools', 'qa')
    wfd = os.path.join(root, '.github', 'workflows')
    os.makedirs(qa)
    os.makedirs(wfd)
    open(os.path.join(qa, 'check_a.py'), 'w').write('#!/usr/bin/env python3\n# --self-test\n')
    open(os.path.join(qa, 'check_b.py'), 'w').write('#!/usr/bin/env python3\n# --self-test\n')
    open(os.path.join(qa, 'helper.py'), 'w').write('#!/usr/bin/env python3\n')
    open(os.path.join(wfd, 'w.yml'), 'w').write(
        'jobs:\n'
        '  chained:\n'
        '    steps:\n'
        '      # prepares: tools/qa\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: first check\n'
        '        run: python3 tools/qa/check_a.py\n'
        '      - name: second check\n'
        '        run: python3 tools/qa/check_b.py\n'
        '      - name: third check\n'
        '        run: python3 tools/qa/check_a.py --report\n'
        '      - name: a tool, not a check\n'
        '        run: python3 tools/qa/helper.py\n'
        '  prepared:\n'
        '    steps:\n'
        '      # prepares: tools/qa\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: alone\n'
        '        run: python3 tools/qa/check_a.py\n'
        '  undeclared:\n'
        '    steps:\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: no producer declared\n'
        '        run: python3 tools/qa/check_b.py\n'
        '  soft:\n'
        '    steps:\n'
        '      # prepares: tools/qa\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: a check that cannot fail the job\n'
        '        continue-on-error: true\n'
        '        run: python3 tools/qa/check_a.py\n'
        '      - name: behind a soft check\n'
        '        run: python3 tools/qa/check_b.py\n'
        '  data:\n'
        '    steps:\n'
        '      # prepares: tools/qa\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: a check\n'
        '        run: python3 tools/qa/check_a.py\n'
        '      - name: a matrix that names a row script\n'
        '        run: |\n'
        '          python3 - <<\'PYM\'\n'
        '          GROUPS = {\'g\': [\'check_b.py\']}\n'
        '          PYM\n'
        '  always:\n'
        '    steps:\n'
        '      # prepares: tools/qa\n'
        '      - uses: actions/checkout@v4\n'
        '      - name: one\n'
        '        if: always()\n'
        '        run: python3 tools/qa/check_a.py\n'
        '      - name: two\n'
        '        if: always()\n'
        '        run: python3 tools/qa/check_b.py\n'
        '      # a comment naming tools/qa/check_b.py is not an invocation\n')
    rows = walk(root)
    behind = [r for r in rows if r[3]]
    prepared = [r for r in rows if not r[3] and r[5]]
    unprepared = [r for r in rows if not r[3] and not r[5]]
    ok([r[2] for r in behind] == ['second check', 'third check'],
       'a check behind a check is the finding, and a check behind a checkout is not (%r)' % ([r[2] for r in behind],))
    # THE TWO DIRECTIONS THE CEILING WORK IS ABOUT, on the same fixture: a producer that declares the path the check
    # reads makes it prepared, and the identical job without that declaration is unprepared. A declaration with nothing
    # behind it is the defect, not an exemption from it.
    ok('alone' in [r[2] for r in prepared],
       'a check whose producer declares the path it reads is prepared (%r)' % ([r[2] for r in prepared],))
    ok('no producer declared' in [r[2] for r in unprepared],
       'the same check with nothing declared above it is unprepared (%r)' % ([r[2] for r in unprepared],))
    ok('alone' not in [r[2] for r in unprepared],
       'and the declared one is not also counted unprepared (%r)' % ([r[2] for r in unprepared],))
    ok(len(rows) == 8, 'if: always() takes a step out of the population entirely (%d)' % len(rows))
    # A STEP THAT CANNOT FAIL THE JOB CANNOT HIDE THE NEXT ONE, so the check behind a continue-on-error step is prepared,
    # not hidden. This was a false finding on qa-ledger's collector before the rule existed.
    # continue-on-error is about HIDING, not about PREPARING: the step below cannot be hidden by it, and it is prepared
    # only because the checkout above declares the tree. Both facts are asserted, because the old code answered the
    # second question with the first.
    ok('behind a soft check' not in [r[2] for r in behind],
       'a check behind a continue-on-error step is not hidden by it (%r)' % ([r[2] for r in behind],))
    ok('behind a soft check' in [r[2] for r in prepared],
       'and it is prepared by the declared checkout, not by the soft step (%r)' % ([r[2] for r in prepared],))
    ok('behind a soft check' not in [r[2] for r in behind],
       'continue-on-error takes the step above out of the hiders')
    # A NAME IN A MATRIX IS NOT A CALL: qa-multi's prep job lists every row script it dispatches inside a python dict,
    # and the step that builds that dict runs none of them. Quoted, it is data.
    ok('a matrix that names a row script' not in [r[2] for r in rows],
       'a checker named as data inside a heredoc is not a step that runs it (%r)' % ([r[2] for r in rows],))
    ok('a matrix that names a row script' not in [r[2] for r in behind],
       'and it is not counted as hidden behind the check above it')
    ok([r[2] for r in rows].count('a tool, not a check') == 0,
       'a step that runs a tool which is not a checker is in neither population')
    ok([r[2] for r in rows].count('a comment naming tools/qa/check_b.py is not an invocation') == 0,
       'a checker named in a comment is not an invocation')
    # THE RATCHET, BOTH DIRECTIONS: an undeclared finding reds, and a declared one that is no longer behind a check is
    # stale and reds. The second is what makes a fix visible instead of leaving the debt line to rot.
    empty = {}
    _b, _pr, _un, f_new, line = judge(root, baseline=empty)
    ok(len(f_new) == 3 and 'carries a check and no if: always()' in f_new[0],
       'with an empty baseline the two chained checks and the undeclared one are findings (%d)' % len(f_new))
    ok('2 behind another check (0 carried' in line and '1 with no declared producer' in line,
       'the count line states every population and the debt (%r)' % line)
    declared = {('w.yml', 'chained', 'second check'): 'why', ('w.yml', 'chained', 'third check'): 'why',
                ('w.yml', 'undeclared', 'no producer declared'): 'why'}
    _b, _pr, _un, f_base, _line = judge(root, baseline=declared)
    ok(f_base == [], 'declaring both is green (%r)' % (f_base,))
    # THE FIX DIRECTION: a step that gains if: always() leaves the population, so its line is stale.
    open(os.path.join(wfd, 'w.yml'), 'a').write('')
    text = open(os.path.join(wfd, 'w.yml')).read().replace(
        '      - name: second check\n        run:', '      - name: second check\n        if: always()\n        run:')
    open(os.path.join(wfd, 'w.yml'), 'w').write(text)
    _b, _pr, _un, f_fixed, _line = judge(root, baseline=declared)
    ok(len(f_fixed) == 1 and 'delete the entry' in f_fixed[0],
       'a step that gains if: always() makes its baseline line stale and reds (%r)' % (f_fixed,))
    # AND THE BREAK DIRECTION: the same step losing it again is a finding, not a silent return to debt.
    open(os.path.join(wfd, 'w.yml'), 'w').write(text.replace(
        '      - name: second check\n        if: always()\n        run:', '      - name: second check\n        run:'))
    _b, _pr, _un, f_back, _line = judge(root, baseline={('w.yml', 'chained', 'third check'): 'why',
                                                       ('w.yml', 'undeclared', 'no producer declared'): 'why'})
    ok(len(f_back) == 1 and 'second check' in f_back[0],
       'a step that loses if: always() is a new finding (%r)' % (f_back,))
    # --sabotage makes one expectation false, so a person can watch the file fail. It is a FLAG and not an environment
    # variable on purpose: a check that reads an unmapped variable is a defect env_reads_check is right to red, and this
    # one landed red on it once (run 51906059155: "runs skippable_steps_check.py, which reads SABOTAGE, and nothing maps
    # it there"). The mutation harness does not need the switch - it inverts a comparison inside walk() - so the flag is
    # for a human proving the file can fail, which is the only reader that wants it.
    if '--sabotage' in sys.argv[1:]:
        cases.append((False, 'sabotage: this case is deliberately false'))
    for good, label in cases:
        print(('  ok   ' if good else '  FAIL ') + label)
        bad += 0 if good else 1
    print('skippable_steps_check self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--write-baseline' in argv:
        n = write_baseline()
        print('skippable steps: wrote %d unproven step(s) to %s' % (n, os.path.basename(BASELINE)))
        return 0
    behind, prepared, unprepared, findings, line = judge()
    if '--report' in argv:
        for wf, job, name, b, why, t in behind + prepared + unprepared:
            print('%-10s %s / %s: %s' % ('behind' if b else ('prepared' if t else 'undeclared'), wf, job, name))
    for f in findings:
        print('  ' + f)
    print(line)
    return 1 if findings else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
