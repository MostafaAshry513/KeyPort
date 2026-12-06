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


def _reachable(root):
    """Names under tools/qa that some workflow, or a script they reach, invokes."""
    qa = os.path.join(root, 'tools', 'qa')
    names = sorted(os.path.basename(p) for p in glob.glob(os.path.join(qa, '*.sh')))
    wf = []
    for p in glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')):
        wf.append(_without_comments(open(p, encoding='utf-8', errors='replace').read()))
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
                    body = _without_comments(open(os.path.join(qa, g), encoding='utf-8', errors='replace').read())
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
    print('%d cases, %d failed' % (len(cases), failed))
    return 0 if failed == 0 else 2


def main(argv):
    if '--self-test' in argv:
        return self_test()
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
    print('%d files, %d with defects' % (len(paths), bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
