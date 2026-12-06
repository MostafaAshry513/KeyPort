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

USAGE
    tools/qa/wf_lint.py                       lint every .github/workflows/*.yml
    tools/qa/wf_lint.py FILE...               lint the named files
    tools/qa/wf_lint.py --self-test           prove it goes red on each defect

    Exit 0 clean, 1 on any defect, 2 on a self-test failure.
"""
import sys, glob, os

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
    print('%d files, %d with defects' % (len(paths), bad))
    return 0 if bad == 0 else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv))
