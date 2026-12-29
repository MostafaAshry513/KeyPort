#!/usr/bin/env python3
"""Refuse the defects YAML permits, in every workflow file.

WHY THIS EXISTS
    A workflow file with two `control` jobs was landed on main and could not be
    parsed by GitHub, so every dispatch was refused. The check that was supposed
    to catch it, yaml.safe_load, reported a clean two-job file: YAML permits a
    duplicate key and silently keeps the last one. So the verifier was green on
    the broken object, which is the same failure as a control row that passes
    exactly when the control failed.

WHAT IT REFUSES
    - a duplicate mapping key anywhere in the file (the defect above)
    - a document that does not parse at all
    - a job with no steps, which is what a botched splice leaves behind
    - a script under tools/qa that nothing invokes and that no baseline names,
      which is how a control row stops running without anyone noticing

USAGE
    tools/qa/wf_lint.py                       lint every .github/workflows/*.yml
    tools/qa/wf_lint.py FILE...               lint the named files
    tools/qa/wf_lint.py --self-test           prove it goes red on each defect

    Exit 0 clean, 1 on any defect, 2 on a self-test failure.
"""
import sys, glob, os, re

try:
    import yaml
except ImportError:  # the tools box has no PyYAML; CI and the workspace box do
    yaml = None


def _strict_loader():
    class Strict(yaml.SafeLoader):
        pass

    def mapping(loader, node, deep=False):
        seen = set()
        for k, _ in node.value:
            key = loader.construct_object(k, deep=deep)
            if key in seen:
                raise ValueError('duplicate key %r at line %d' % (key, k.start_mark.line + 1))
            seen.add(key)
        return yaml.SafeLoader.construct_mapping(loader, node, deep)

    Strict.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG, mapping)
    return Strict


def lint_text(text):
    """Return a list of defects in this workflow text. Empty means clean."""
    if yaml is None:
        return ['PyYAML is not installed, so nothing was checked']
    try:
        doc = yaml.load(text, Loader=_strict_loader())
    except Exception as e:  # duplicate key, parse error, both are defects
        return [str(e)]
    if not isinstance(doc, dict):
        return ['the file is not a mapping']
    jobs = doc.get('jobs') or doc.get(True) or {}
    bad = []
    for name, job in (jobs.items() if isinstance(jobs, dict) else []):
        if not isinstance(job, dict):
            bad.append('job %r is not a mapping' % (name,))
        elif not job.get('steps'):
            bad.append('job %r has no steps' % (name,))
    return bad


BASELINE = os.path.join('tools', 'qa', 'unreachable_baseline.txt')


def _without_comments(text):
    """Drop whole-line comments: a name in a comment is not an invocation.

    Without this the check called a script reachable when another script merely mentioned its name in
    a comment - rt_mc_status_selftest.sh was "reachable" only because split_rows.sh said so in a
    comment, and python_lsp_selftest.sh only because python_lsp_rows.sh did. Both were scripts that
    nothing ran, which is the defect this check exists to find.
    """
    return '\n'.join(l for l in text.splitlines() if not l.lstrip().startswith('#'))


def _runs_rows(body):
    """Drop the references that name a script without running its row body.

    A selftest that sources a rows script with a predicate-only guard is testing
    the verdict helpers, not dispatching the rows: f13_grammar_selftest.sh sources
    f13_grammar_rows.sh under F13_PREDICATES_ONLY=1, which turns the row body off.
    Counting that as an invocation is the same mistake as counting a comment - it
    made a script that has never run a row look reached.
    """
    out = []
    for line in body.splitlines():
        if re.search(r'(^|\s)(\.|source)\s', line) and re.search(r'_(?:ONLY|PREDICATES)[A-Z0-9_]*=', line, re.I):
            continue
        out.append(line)
    return '\n'.join(out)


def _reachable(root):
    """Names under tools/qa that some workflow, or a script they reach, invokes."""
    qa = os.path.join(root, 'tools', 'qa')
    names = sorted(os.path.basename(p) for p in glob.glob(os.path.join(qa, '*.sh')))
    wf = []
    for p in glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')):
        wf.append(_without_comments(open(p, encoding='utf-8', errors='replace').read()))
    # The control matrix names the row scripts its legs run, and the control-builds workflow dispatches every entry
    # in it: that is an invocation in the same sense a workflow line is. Without reading it here, moving the matrix
    # out of the workflow and into tools/qa/control_matrix.py made three row scripts look unreachable.
    matrix = os.path.join(root, 'tools', 'qa', 'control_matrix.py')
    if os.path.exists(matrix):
        wf.append(_without_comments(open(matrix, encoding='utf-8', errors='replace').read()))
    # The host runner is an invoker in the same sense: since 2026-12-07 the host job calls one script that runs
    # every host check, so the scripts it names are invoked even though no workflow line names them. Reading it
    # here keeps "nothing invokes it" meaning what it says instead of turning into "no workflow line names it".
    runner = os.path.join(root, 'tools', 'qa', 'host_all.py')
    if os.path.exists(runner):
        wf.append(_without_comments(open(runner, encoding='utf-8', errors='replace').read()))
    wf = '\n'.join(wf)
    reach = set()
    for f in names:
        stem = f[:-3]
        if re.search(r'\b' + re.escape(f) + r'\b', wf) or re.search(r'\b' + re.escape(stem) + r'\b', wf):
            reach.add(f)
    changed = True
    while changed:
        changed = False
        for f in names:
            if f in reach:
                continue
            stem = f[:-3]
            for g in sorted(reach):
                try:
                    body = _runs_rows(_without_comments(open(os.path.join(qa, g), encoding='utf-8', errors='replace').read()))
                except OSError:
                    continue
                if re.search(r'\b' + re.escape(f) + r'\b', body) or re.search(r'\b' + re.escape(stem) + r'\b', body):
                    reach.add(f)
                    changed = True
                    break
    return set(names), reach


def unreachable_defects(root='.'):
    """A tools/qa script nothing invokes is a defect unless the baseline names it.

    The baseline is the list of scripts already known to be unreachable. It may
    only shrink: an entry that has become reachable, or that no longer exists,
    is a defect too, so the list cannot rot into a permanent excuse.
    """
    names, reach = _reachable(root)
    path = os.path.join(root, BASELINE)
    base = set()
    if os.path.exists(path):
        for line in open(path, encoding='utf-8'):
            line = line.strip()
            if line and not line.startswith('#'):
                base.add(line)
    bad = []
    for f in sorted(names - reach):
        if f not in base:
            bad.append('tools/qa/%s: nothing invokes it (no workflow, no matrix entry, no reachable '
                       'script) and it is not in %s' % (f, BASELINE))
    for f in sorted(base):
        if f not in names:
            bad.append('%s: baseline names %s, which no longer exists' % (BASELINE, f))
        elif f in reach:
            bad.append('%s: baseline names %s, which is now reachable; drop the entry' % (BASELINE, f))
    return bad


def _reach_self_test():
    """Three trees that differ only in how a rows script is named.

    Case A is the control for the bug this guards: a selftest that sources the
    rows script under a predicate-only guard. Without the _runs_rows filter it
    reads as reachable and the case goes red.
    """
    import shutil
    import tempfile
    cases = [
        ('predicate-only source is not a dispatch',
         'F13_PREDICATES_ONLY=1 . "$HERE/rows.sh" /dev/null', False),
        ('plain source does dispatch', '. "$HERE/rows.sh" /dev/null', True),
    ]
    failed = 0
    for name, line, want_reach in cases:
        root = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(root, 'tools', 'qa'))
            os.makedirs(os.path.join(root, '.github', 'workflows'))
            open(os.path.join(root, 'tools', 'qa', 'rows.sh'), 'w').write('echo row\n')
            open(os.path.join(root, 'tools', 'qa', 'rows_selftest.sh'), 'w').write(line + '\n')
            open(os.path.join(root, '.github', 'workflows', 'x.yml'), 'w').write(
                'jobs:\n  a:\n    steps:\n      - run: bash tools/qa/rows_selftest.sh\n')
            names, reach = _reachable(root)
            got = 'rows.sh' in reach
            ok = got == want_reach
            print('%-40s %s (expected %s)' % (name, 'reachable' if got else 'unreachable',
                                              'reachable' if want_reach else 'unreachable'))
            if not ok:
                failed += 1
        finally:
            shutil.rmtree(root)
    # The control matrix is an invoker too: a script named only in an entry is reachable, and one named only in a
    # comment inside the matrix is not.
    for name, body, want in [
        ('named only in a control matrix entry', "ENTRIES = [('rows.sh', '', '', '', '', 'green:1')]\n", True),
        ('named only in a comment inside the matrix', "# rows.sh is the script this leg runs\nENTRIES = []\n", False),
    ]:
        root = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(root, 'tools', 'qa'))
            os.makedirs(os.path.join(root, '.github', 'workflows'))
            open(os.path.join(root, 'tools', 'qa', 'rows.sh'), 'w').write('echo row\n')
            open(os.path.join(root, 'tools', 'qa', 'control_matrix.py'), 'w').write(body)
            open(os.path.join(root, '.github', 'workflows', 'x.yml'), 'w').write(
                'jobs:\n  a:\n    steps:\n      - run: python3 tools/qa/control_matrix.py\n')
            names, reach = _reachable(root)
            got = 'rows.sh' in reach
            ok = got == want
            print('%-40s %s (expected %s)' % (name, 'reachable' if got else 'unreachable',
                                              'reachable' if want else 'unreachable'))
            if not ok:
                failed += 1
        finally:
            shutil.rmtree(root)
    return failed


def _groups_table_keys(text):
    """The group names in a workflow's prep step GROUPS = { ... } table.

    The table lives inside an inline `python3 - <<'PYM'` heredoc, so it is read as text: find the
    assignment and walk the braces. A YAML parse cannot see it, which is why the two lists this
    check compares live in two different languages in the same file.
    """
    i = text.find('GROUPS = {')
    if i < 0:
        return None
    i = text.find('{', i)
    depth = 0
    for j in range(i, len(text)):
        c = text[j]
        if c == '{':
            depth += 1
        elif c == '}':
            depth -= 1
            if depth == 0:
                body = text[i + 1:j]
                return re.findall(r"""['"]([A-Za-z0-9_]+)['"]\s*:""", body)
    return None


def _dispatch_group_options(text):
    """The workflow_dispatch group input's options list, or None when the file has no such input."""
    if yaml is None:
        return None
    try:
        doc = yaml.safe_load(text)
    except Exception:
        return None
    if not isinstance(doc, dict):
        return None
    on = doc.get('on', doc.get(True))
    if not isinstance(on, dict):
        return None
    wd = on.get('workflow_dispatch')
    if not isinstance(wd, dict):
        return None
    g = ((wd.get('inputs') or {}).get('group') or {})
    opts = g.get('options')
    return list(opts) if isinstance(opts, list) else None


def group_pairing_defects(root='.'):
    """A group the table knows and the dispatch cannot name - or the other way round.

    A choice input rejects a value it does not list, so a group in the prep table but not in the
    options list is a group no dispatch can name: the same unreachable shape unreachable_defects()
    exists to catch, one layer out. The reverse is a dispatch that fails at the prep step with
    'unknown group'. Neither shows up in a reachability census, because the scripts are named.
    """
    bad = []
    for p in sorted(glob.glob(os.path.join(root, '.github', 'workflows', '*.yml'))):
        text = open(p, encoding='utf-8', errors='replace').read()
        keys = _groups_table_keys(text)
        if keys is None:
            continue
        opts = _dispatch_group_options(text)
        rel = os.path.relpath(p, root)
        if opts is None:
            bad.append('%s: a GROUPS table with %d group(s) but no workflow_dispatch group input, so none of them '
                       'can be named' % (rel, len(keys)))
            continue
        for k in keys:
            if k not in opts:
                bad.append('%s: group %r is in the prep table but not in the workflow_dispatch group options, so no '
                           'dispatch can name it' % (rel, k))
        for o in opts:
            if o == 'none':
                continue
            if o not in keys:
                bad.append('%s: group option %r is dispatchable but the prep table has no such group, so that '
                           'dispatch fails with unknown group' % (rel, o))
    return bad


def _group_pairing_self_test():
    """Three files that differ only in whether the two group lists agree."""
    import shutil
    import tempfile
    head = ('on:\n  workflow_dispatch:\n    inputs:\n      group:\n        type: choice\n'
            '        options: [%s]\n')
    body = ('jobs:\n  prep:\n    steps:\n      - run: |\n          python3 - <<\'PYM\'\n'
            '          GROUPS = {\n%s          }\n          PYM\n')
    cases = [
        ('agreeing lists', 'none, a, b', "              'a': ['x.sh'],\n              'b': ['y.sh'],\n", 0),
        ('table has a group the options lack', 'none, a', "              'a': ['x.sh'],\n              'b': ['y.sh'],\n", 1),
        ('options name a group the table lacks', 'none, a, c', "              'a': ['x.sh'],\n", 1),
    ]
    failed = 0
    for name, opts, groups, want in cases:
        root = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(root, '.github', 'workflows'))
            open(os.path.join(root, '.github', 'workflows', 'w.yml'), 'w').write(head % opts + body % groups)
            got = len(group_pairing_defects(root))
            ok = got == want
            print('%-40s %d defect(s) (expected %d)' % (name, got, want))
            if not ok:
                failed += 1
        finally:
            shutil.rmtree(root)
    return failed


JUDGING_BASELINE = os.path.join('tools', 'qa', 'judging_baseline.txt')

# A CHECKER PROVING IT CAN FAIL IS NOT A CHECKER JUDGING THE TREE. A push can only be stopped by a check that runs in a
# mode which reads the tree and returns a verdict on it: `--self-test` proves the fixture reds, and `--list` prints ids.
# Both are useful and neither can stop a push, which is the whole difference this pass exists to measure.
NON_JUDGING_FLAG = re.compile(r'--(?:self-test|self_test|list|only)\b')


def _triggers(text):
    """The workflow's trigger names, read from the YAML and not from a regex over the file."""
    try:
        doc = yaml.safe_load(text) or {}
    except Exception:
        return set()
    on = doc.get(True, doc.get('on'))
    if isinstance(on, str):
        return {on}
    if isinstance(on, list):
        return set(str(x) for x in on)
    if isinstance(on, dict):
        return set(str(x) for x in on)
    return set()


def _checkers(root):
    """Every file under tools/qa that is a checker or carries a self-test.

    THE POPULATION IS NAMED, NOT GUESSED: a file whose name ends _check/_lint/_selftest, or one that mentions
    --self-test, is a thing that can return a verdict. Anything else under tools/qa is a tool or a lib and is not
    counted, so the denominator is the checkers the tree has rather than every file it carries.
    """
    qa = os.path.join(root, 'tools', 'qa')
    out = []
    for p in sorted(glob.glob(os.path.join(qa, '*.py')) + glob.glob(os.path.join(qa, '*.sh'))):
        n = os.path.basename(p)
        try:
            t = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if re.search(r'_(?:check|lint|selftest)\.(?:py|sh)$', n) or '--self-test' in t or '--self_test' in t:
            out.append(n)
    return out


def _host_entries(root):
    """{name: [mode, ...]} for every file a host_all.CHECKS entry names, with the mode each occurrence uses.

    THE MODE BELONGS TO THE COMMAND, NOT TO THE ENTRY. An entry is often two commands - the self-test and then the bare
    run - and it comes in two shapes: one string holding both ("... --self-test && ... X"), or a list where the flag is
    its own literal ([PY, 'tools/qa/X', '--self-test']). So the tail of an occurrence runs to the next occurrence, not
    to the end of the line and not to the closing quote: either of those loses the flag in one shape or the bare
    invocation in the other.
    """
    runner = os.path.join(root, 'tools', 'qa', 'host_all.py')
    out = {}
    if not os.path.exists(runner):
        return out
    # A NAME IN A COMMENT INSIDE THE BLOCK IS NOT A SUBJECT, by the same rule the workflow reader already applies: the
    # block's own prose names checkers it does not run - this file's comments point at the checkers they explain - and
    # reading those as entries made a checker look gated because a comment beside it mentioned its name. gate_coverage
    # compares this list to the tree, so a comment counted here hides an ungated checker in both instruments at once.
    text = _without_comments(open(runner, encoding='utf-8', errors='replace').read())
    blk = text[text.index('CHECKS = ['):] if 'CHECKS = [' in text else text
    hits = [(m.start(), m.group(1)) for m in re.finditer(r'tools/qa/([A-Za-z0-9_.-]+\.(?:py|sh))', blk)]
    for i, (pos, name) in enumerate(hits):
        end = hits[i + 1][0] if i + 1 < len(hits) else len(blk)
        tail = blk[pos + len('tools/qa/') + len(name):min(end, pos + 240)]
        # THE ENTRY ENDS AT ITS OWN CLOSING BRACE. Running the tail to the next occurrence let one entry's flags decide the
        # mode of the entry before it: [PY, 'tools/qa/step_map.py', '--check'] was read as a self-test because the NEXT
        # entry's '--self-test' fell inside its tail, so a checker that judges the tree was counted as one that does not.
        tail = tail.split('}')[0]
        out.setdefault(name, []).append('self' if NON_JUDGING_FLAG.search(tail) else 'judge')
    # A NAME THE ENTRY BUILDS IS STILL A NAME IT RUNS. The device-free step is `'bash tools/qa/%s.sh' % t for t in
    # ['rt_mc_status_selftest', ...]`, so no literal path appears anywhere and fourteen self-tests read as run by nothing -
    # the same defect as a census that could not read a Python list, one level in. A bare stem inside the CHECKS block,
    # where the block also carries a tools/qa/%s format, is an entry running that script, and it runs it bare: the format
    # carries no self-test flag of its own.
    builds = ("tools/qa/$t.sh" in blk) or (re.search(r"tools/qa/%s\.(?:py|sh)", blk) is not None)
    if builds:
        for m in re.finditer(r"'([a-z0-9_]+_selftest)'", blk):
            for ext in ('.sh', '.py'):
                if m.group(1) + ext in out or True:
                    pass
            stem = m.group(1)
            for cand in (stem + '.sh', stem + '.py'):
                out.setdefault(cand, []).append('judge')
    return out


def _judging(root):
    """(population, judges, runs, why) - and the two questions are asked separately on purpose.

    WHO RUNS IT AT ALL, and WHO JUDGES IT ON A PUSH. `runs` is the first: any job on this tree, any trigger, any mode.
    An empty answer there is the defect judging_defects reds on - a checker no job runs can be wrong for months and stop
    nothing, which is what row_population_check.py and row_dup_check.py were until 2026-12-21. `judges` is the second: a
    push-triggered job running it in a mode that returns a verdict on the tree. That answer is where a checker CAN be
    stopped, and a checker whose subject does not exist on a push is not debt and does not belong in a baseline -
    row_ids_check.py reads the ledgers a device run writes and this tree commits none, so its home is the job that
    produces them, and the push answer about it is information rather than a fault in the file.

    Two routes to `judges`, both read structurally. A workflow that triggers on push or pull_request and whose run
    block names the checker without a self-test/list flag; and the host runner, which qa-host.yml runs on push, where an
    entry counts when any of its commands invokes the checker bare. A name in a comment counts for neither -
    _without_comments() is applied first, the same rule the reachability pass already learned.
    """
    qa = os.path.join(root, 'tools', 'qa')
    pop = _checkers(root)
    judges, runs, why = set(), set(), {}
    push_wf = set()
    for p in glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')):
        text = open(p, encoding='utf-8', errors='replace').read()
        # EVERY WORKFLOW ANSWERS `runs`; ONLY A PUSH ONE ANSWERS `judges`. A schedule or a dispatch is a job that runs a
        # checker - row_ids_check.py in the nightly merge is the case that made the two questions different.
        push = bool({'push', 'pull_request'} & _triggers(text))
        if push:
            push_wf.add(os.path.basename(p))
        body = _without_comments(text)
        for line in body.splitlines():
            for m in re.finditer(r'tools/qa/([A-Za-z0-9_.-]+\.(?:py|sh))([^\n]*)', line):
                if m.group(1) not in pop:
                    continue
                runs.add(m.group(1))
                if push and not NON_JUDGING_FLAG.search(m.group(2)):
                    judges.add(m.group(1))
    # A CHECKER A QA SCRIPT NAMES IS RUN BY THAT SCRIPT. `runs` was read from workflows and host_all's registry only, so
    # a checker invoked from inside a row script - anr_trace_read.py from run_f01_f22.sh, hotenc_bytes.py from
    # restore_enc_rows.sh - read as run by nothing, and a module another checker imports (lib_src_lines.py) read the same
    # way. Neither is dead: one is a row's instrument and the other is a library. This pass follows a name into the tree's
    # own scripts, which is the same fix the census needed one level up.
    _qa_texts = {}
    for p_ in glob.glob(os.path.join(root, 'tools', 'qa', '**', '*'), recursive=True):
        if os.path.isfile(p_) and p_.endswith(('.sh', '.py')):
            try:
                _qa_texts[os.path.basename(p_)] = _without_comments(open(p_, errors='ignore').read())
            except OSError:
                pass
    for n in pop:
        if n in runs:
            continue
        stem = n.rsplit('.', 1)[0]
        for other, text in _qa_texts.items():
            if other == n:
                continue
            if re.search(r'(^|[^A-Za-z0-9_.-])' + re.escape(stem) + r'([^A-Za-z0-9_-]|$)', text, re.M):
                runs.add(n)
                why.setdefault(n, 'a qa script names it')
                break
    entries = _host_entries(root)
    for name, modes in entries.items():
        if name not in pop:
            continue
        # A HOST ENTRY RUNS THE CHECKER WHATEVER THE MODE. `--self-test` is not a verdict on the tree, so it answers
        # `runs` and not `judges` - and that difference is now the whole distinction between debt and a wrong home.
        runs.add(name)
        if 'judge' in modes:
            judges.add(name)
    for name in pop:
        if name in judges:
            continue
        if name in entries:
            why[name] = 'the host job runs it only as --self-test or --list'
        else:
            named = [w for w in sorted(push_wf)
                     if re.search(re.escape(name), _without_comments(open(os.path.join(root, '.github', 'workflows', w),
                                                                          encoding='utf-8', errors='replace').read()))]
            why[name] = ('named in %s, but only in a mode that does not judge' % ', '.join(named)) if named else \
                'no push-triggered job names it'
    return pop, judges, runs, why


def judging_defects(root='.'):
    """A checker that NO JOB ON THIS TREE RUNS is a defect unless the baseline names it.

    THE SAME DEFECT AS A ROW THAT MEASURES NOTHING, ONE LEVEL UP. A checker nothing runs can be red for months and stop
    nothing, which is what row_population_check.py and row_dup_check.py were until 2026-12-21, both of which had caught
    real defects from a position where they could not stop a run.

    THE QUESTION WAS ONE AND IS NOW TWO. "No push-triggered job judges it" is a true statement about most of this tree
    and is not a fault in any of it: 57 files are named in the baseline for exactly that, and the answer to it is where a
    checker can be stopped, not whether it should exist. "No job runs it at all" is the fault. Asking only the first
    taught the tree to answer a red by adding a line, which is how a baseline becomes a place for special cases: a
    checker whose subject does not exist on a push - row_ids_check.py reads the ledgers a device run writes, and this
    tree commits none - was being recorded as debt when the fault was the missing job, not the file.

    The baseline is debt with a name and a reason. It may only shrink: an entry that now judges, or that no longer names
    a checker, is a defect too, so the list cannot rot into a permanent excuse.
    """
    pop, judges, runs, why = _judging(root)
    path = os.path.join(root, JUDGING_BASELINE)
    base = set()
    if os.path.exists(path):
        for line in open(path, encoding='utf-8'):
            line = line.strip()
            if line and not line.startswith('#'):
                base.add(line.split()[0])
    bad = []
    for f in sorted(set(pop) - runs):
        if f not in base:
            bad.append('tools/qa/%s: %s, so nothing on this tree can stop on it, and it is not in %s'
                       % (f, why.get(f, 'no job on this tree runs it'), JUDGING_BASELINE))
    for f in sorted(base):
        if f not in pop:
            bad.append('%s: names %s, which is not a checker on this tree' % (JUDGING_BASELINE, f))
        elif f in judges:
            bad.append('%s: names %s, which a push-triggered job now judges; drop the entry' % (JUDGING_BASELINE, f))
    return bad


def _judging_self_test():
    """A tree where the same checker is reached four ways, so each route is proven on its own."""
    import tempfile
    root = tempfile.mkdtemp()
    try:
        qa = os.path.join(root, 'tools', 'qa')
        wfd = os.path.join(root, '.github', 'workflows')
        os.makedirs(qa)
        os.makedirs(wfd)
        for n in ('bare_check.py', 'selftest_check.py', 'dispatch_check.py', 'orphan_check.py', 'runner.py'):
            open(os.path.join(qa, n), 'w').write('#!/usr/bin/env python3\nimport sys\nif "--self-test" in sys.argv: pass\n')
        open(os.path.join(qa, 'not_a_checker.py'), 'w').write('#!/usr/bin/env python3\n')
        open(os.path.join(wfd, 'push.yml'), 'w').write(
            'on: [push]\njobs:\n  a:\n    steps:\n      - run: python3 tools/qa/bare_check.py\n'
            '      - run: python3 tools/qa/selftest_check.py --self-test\n'
            '      # python3 tools/qa/orphan_check.py\n')
        open(os.path.join(wfd, 'disp.yml'), 'w').write(
            'on:\n  workflow_dispatch:\njobs:\n  a:\n    steps:\n      - run: python3 tools/qa/dispatch_check.py\n')
        open(os.path.join(qa, 'host_all.py'), 'w').write(
            'CHECKS = [\n'
            "    ('one', [PY, 'tools/qa/bare_check.py'], {}),\n"
            "    ('two', [PY, 'tools/qa/selftest_check.py', '--self-test'], {}),\n"
            ']\n')
        pop, judges, runs, why = _judging(root)
        # THE TWO SETS ARE ASSERTED SEPARATELY, because the whole change is that they answer different questions: a
        # dispatch-only job RUNS a checker and does not judge it, and the fixture would pass either way if only the
        # judging set were read.
        cases = [
            ('a bare invocation in a push workflow judges', 'bare_check.py' in judges, True),
            ('a self-test in a push workflow does not judge', 'selftest_check.py' in judges, False),
            ('a dispatch-only workflow does not judge', 'dispatch_check.py' in judges, False),
            ('a name in a comment is not a route', 'orphan_check.py' in judges, False),
            ('a self-test in a push workflow still RUNS it', 'selftest_check.py' in runs, True),
            ('a dispatch-only workflow RUNS it without judging it', 'dispatch_check.py' in runs, True),
            ('a name in a comment runs nothing', 'orphan_check.py' in runs, False),
            ('a file that is not a checker is not in the population', 'not_a_checker.py' in pop, False),
            ('the population is the checkers', len([p for p in pop if p.endswith('_check.py')]), 4),
        ]
        failed = 0
        for label, got, want in cases:
            ok = got == want
            print('%-58s %s' % (label, 'ok' if ok else 'FAIL (got %r want %r)' % (got, want)))
            failed += 0 if ok else 1
        # THE RED IS NOW "NO JOB RUNS IT", AND THE EXPECTED SET IS TWO. host_all.py and runner.py are checkers no
        # fixture job names - host_all.py is the runner this fixture stands in for, and runner.py is named by nothing -
        # so they are the population the red is for. selftest_check.py and dispatch_check.py are RUN by a job and not
        # judged by a push, which is the pair this change exists to stop redding: a fixture that still expected four
        # would be the old question written down as an expectation.
        open(os.path.join(root, JUDGING_BASELINE), 'w').write('orphan_check.py\n')
        bad = judging_defects(root)
        reds = {b.split(':')[0].split('/')[-1] for b in bad}
        ok = reds == {'host_all.py', 'runner.py'}
        print('%-58s %s' % ('a checker no job runs reds, the run-but-not-judged one does not', 'ok' if ok else 'FAIL %r' % bad))
        failed += 0 if ok else 1
        open(os.path.join(root, JUDGING_BASELINE), 'w').write('orphan_check.py\nbare_check.py\n')
        bad = judging_defects(root)
        ok = any('bare_check.py' in b and 'drop the entry' in b for b in bad)
        print('%-58s %s' % ('a baseline entry that now judges reds', 'ok' if ok else 'FAIL %r' % bad))
        failed += 0 if ok else 1
        open(os.path.join(root, JUDGING_BASELINE), 'w').write('orphan_check.py\ngone_check.py\n')
        bad = judging_defects(root)
        ok = any('gone_check.py' in b and 'not a checker' in b for b in bad)
        print('%-58s %s' % ('a baseline entry naming nothing reds', 'ok' if ok else 'FAIL %r' % bad))
        failed += 0 if ok else 1
    finally:
        import shutil
        shutil.rmtree(root, ignore_errors=True)
    return failed


def self_test():
    cases = [
        ('clean file', 'on: push\njobs:\n  a:\n    steps:\n      - run: echo hi\n', False),
        ('duplicate job', 'jobs:\n  a:\n    steps:\n      - run: x\n  a:\n    steps:\n      - run: y\n', True),
        ('duplicate key deep inside', 'jobs:\n  a:\n    steps:\n      - run: x\n    runs-on: u\n    runs-on: v\n', True),
        ('job with no steps', 'jobs:\n  a:\n    runs-on: u\n', True),
    ]
    failed = 0
    for name, text, want_red in cases:
        got_red = bool(lint_text(text))
        ok = got_red == want_red
        print('%-32s %s (expected %s)' % (name, 'RED' if got_red else 'clean',
                                          'red' if want_red else 'clean'))
        if not ok:
            failed += 1
    failed += _reach_self_test()
    failed += _group_pairing_self_test()
    failed += _judging_self_test()
    print('%d failed across the cases above' % failed)
    return 0 if failed == 0 else 2


def unjudged_listing(root='.'):
    """Every checker no push-triggered job judges, by name, with the reason the measurement gives it.

    THE CENSUS A COUNT CANNOT CARRY. "162 of 223 judged by a push-triggered job" says how many and not which, and a number
    nobody can act on is not a measurement: the answer to it is a list of files with a reason each, sorted so two runs can
    be compared. The reasons are this file's own, not a second classification invented beside them - a checker can be
    judged, unjudged because no push-triggered job names it, or unjudged because the host job only asks it a self-test.
    """
    pop, judges, runs, why = _judging(root)
    out = sorted(set(pop) - set(judges))

    def device_bound(name):
        """A checker is device-bound when it INVOKES adb or names an APK in a command, not when it mentions them.

        THE TEXT RULE ABSORBED HOST CHECKERS. composed_pass.py asks whether a checker's own text invokes adb, and read as a
        substring that is true of a script that reasons about devices: editor_ready.sh classifies a screen and
        row_population_check.py reads ledgers, and both were counted as device-bound and parked in the group that can never
        be push-judged. A heuristic that over-claims the device group makes the honest edge dishonest - the group stops
        being "cannot be judged on a push" and becomes "names a word".

        The rule now strips comments and quoted strings first, then looks for adb in a command position (bare, or through
        $ADB/$ADB_BIN), and for an APK named as an argument rather than mentioned in prose.
        """
        p = os.path.join(root, 'tools', 'qa', name)
        try:
            t = open(p, errors='ignore').read()
        except OSError:
            return False
        body = _without_comments(t)
        # SINGLE-QUOTED RUNS ARE PROSE AND FIXTURES, DOUBLE-QUOTED ONES ARE COMMANDS: a shell command may be written
        # "$ADB" shell ..., and stripping that would hide the very invocation this asks about. So only the single-quoted
        # text goes.
        body = re.sub(r"'[^']*'", ' ', body)
        # A VARIABLE REFERENCE IS AN INVOCATION WHEREVER IT SITS - "$ADB" shell ..., ${ADB_BIN}, $ADB - so it is looked
        # for without a word boundary, quotes and all. A bare `adb` counts only in a command position, which is what keeps
        # "the adb call" in a comment or a single-quoted string out.
        return bool(re.search(r'\$\{?ADB', body)
                    or re.search(r'(^|[;|&(]\s*|\s)adb\s', body, re.M)
                    or re.search(r'\.apk\b', body))

    groups = {'device': [], 'dead': [], 'host': []}
    for n in out:
        if device_bound(n):
            groups['device'].append(n)
        elif n not in runs:
            groups['dead'].append(n)
        else:
            groups['host'].append(n)
    lines = []
    for g, title in (('host', 'HOST-SIDE, no emulator: these can and should be judged by a push-triggered job'),
                     ('device', 'DEVICE: cannot be push-judged - an emulator on a runner is minutes per row'),
                     # THE LABEL SAID "RUN BY NO JOB AT ALL", WHICH READS AS THE SAME PREDICATE AS THE HEADER'S "run by
                     # nothing: N" - and the two disagreed on 2026-12-29: the header counted six (pop - runs, no workflow
                     # line names it) while this group printed (0), because it is built from the unreachable walk, which
                     # sees a script invoked from a matrix entry or from another script. Both numbers were true about
                     # different questions, which is the defect: one population printed under two labels that read alike.
                     ('dead', 'NOT INVOKED ANYWHERE IN THE TREE (unreachable walk, matrix and script calls included): wire it '
                              'or delete it, and say which')):
        lines.append('%s (%d)' % (title, len(groups[g])))
        for n in groups[g]:
            lines.append('  %s  %s' % (n, why.get(n, 'no reason recorded')))
    return out, lines, groups


def main(argv):
    if '--self-test' in argv:
        return self_test()
    if '--unjudged' in argv:
        out, lines, groups = unjudged_listing('.')
        for l in lines:
            print(l)
        print('checkers no push-triggered job judges: %d (host %d, device %d, run by nothing %d)'
              % (len(out), len(groups['host']), len(groups['device']), len(groups['dead'])))
        return 0
    paths = [a for a in argv[1:] if not a.startswith('-')]
    if not paths:
        paths = sorted(glob.glob('.github/workflows/*.yml') + glob.glob('.github/workflows/*.yaml'))
    bad = 0
    for p in paths:
        defects = lint_text(open(p).read())
        if defects:
            bad += 1
            for d in defects:
                print('%s: %s' % (p, d))
        else:
            print('%s: clean' % p)
    if not argv[1:]:
        unreachable = unreachable_defects('.')
        for d in unreachable:
            print(d)
        if unreachable:
            bad += 1
        print('tools/qa reachability: %d defect(s)' % len(unreachable))
        pairing = group_pairing_defects('.')
        for d in pairing:
            print(d)
        if pairing:
            bad += 1
        print('workflow group pairing: %d defect(s)' % len(pairing))
        pop, judges, runs, _why = _judging('.')
        judging = judging_defects('.')
        for d in judging:
            print(d)
        if judging:
            bad += 1
        # TWO NUMBERS, BECAUSE THEY ANSWER TWO QUESTIONS. The first is where a push can stop on a checker; the second is
        # the one that reds when it is short of the population, and it prints beside it so a reader never reads the first
        # as the defect. The gap between them is the set of checkers whose subject is not a push: they are counted, named
        # in the baseline where they are debt, and green because they measure where their subject lives.
        # THE NAMES COME WITH THE NUMBER. "(run by nothing: 6)" with no list is a line nobody can check, and it was the
        # half of the contradiction that could not be settled without opening the module.
        unrun = [p for p in pop if p not in runs]
        print('checkers a PUSH-TRIGGERED workflow line names on this tree: %d of %d (not named by any push-triggered line: %d)'
              % (len([p for p in pop if p in runs]), len(pop), len(unrun)))
        for n in unrun:
            print('  NOT-NAMED-BY-A-PUSH %s' % n)
        if unrun:
            # THE DECISION, PRINTED WHERE THE QUESTION IS ASKED. Five of these are device rows named only in qa-rows.yml,
            # which is dispatch-only on purpose: a push does not reliably have an emulator, and a row that runs against the
            # wrong device or no device produces a verdict-shaped nothing. That is a decision, not a gap, and a reader who
            # has just been handed six names will otherwise re-open it every time.
            print('  a device row named only in a dispatch-only workflow is a decision, not a gap: a push has no emulator, '
                  'and a row that runs against the wrong device or none produces a verdict-shaped nothing')
        print('checkers judged by a push-triggered job: %d of %d (the rest are named in %s)'
              % (len([p for p in pop if p in judges]), len(pop), JUDGING_BASELINE))
        # A CHECK THAT JUDGES WIRING HAS TO BE WIRED ITSELF, AND THE FIRST VERSION OF THIS ASSERTION PROVED WHY THAT
        # SENTENCE NEEDS A QUALIFIER. It asked whether ANY push-triggered workflow named this file, which was true of a
        # workflow that triggers only on main - and a step there runs after the landing, so it reds a commit that is
        # already on main and refuses nothing. On 2026-12-29 that wiring came back green on the deliberate red. So the
        # question is the one that matters: is this named by a workflow that triggers on gate/*, the namespace
        # build_gate.sh pushes a candidate to before main moves. That is where a step refuses a landing.
        def _triggers_on(text, ref_pattern):
            lines = text.split('\n')
            for i, ln in enumerate(lines):
                if ln.strip() == 'on:':
                    depth = None
                    for nxt in lines[i + 1:]:
                        if not nxt.strip() or nxt.strip().startswith('#'):
                            continue
                        if not nxt.startswith((' ', '\t')):
                            return False
                        if nxt.strip().startswith('push:'):
                            depth = len(nxt) - len(nxt.lstrip())
                            continue
                        if depth is not None:
                            if len(nxt) - len(nxt.lstrip()) > depth and ref_pattern in nxt:
                                return True
                            if len(nxt) - len(nxt.lstrip()) <= depth:
                                depth = None
                    return False
            return False
        wired = []
        for p in glob.glob('.github/workflows/*.yml') + glob.glob('.github/workflows/*.yaml'):
            text = open(p, encoding='utf-8', errors='replace').read()
            if 'wf_lint.py' in text and _triggers_on(text, 'gate/*'):
                wired.append(os.path.basename(p))
        if wired:
            print('wf_lint runs in the workflow that refuses a landing (triggers on gate/*): %s' % ', '.join(sorted(wired)))
        else:
            print('wf_lint is named by no workflow that triggers on gate/*, so nothing a landing reads consults it')
            bad += 1
    print('%d files, %d with defects' % (len(paths), bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
