#!/usr/bin/env python3
"""A workflow that reads context.payload.inputs.X must read it as inputs?.X.

WHY THIS EXISTS
  Run 51274797056 died before any row: the build-guard step threw `TypeError: Cannot read properties of undefined
  (reading 'build_run_id')` and the run reported a JavaScript stack trace where the fact was "there is no build run for
  this commit". `context.payload.inputs` is undefined on every event that is not a workflow_dispatch - a schedule, a push,
  a workflow_call - so the unguarded read is a crash waiting for a trigger it does not control.

  qa-multi.yml was fixed on 2026-12-23 (048e2c8f: `context.payload.inputs?.build_run_id || 0`). The shape is not gone
  from the tree: it is in 46 places across 12 other workflows, every one of them dispatch-only today, which is the only
  reason none of them has thrown. A trigger is a one-line change in the file that owns the workflow, and nothing would
  notice the day one of those twelve gains a schedule or a caller - the read is safe by accident, not by construction.

WHY THE RULE DOES NOT DEPEND ON THE TRIGGER
  The tempting rule is "flag an unguarded read only in a workflow that has a schedule or a workflow_call". That reads
  clean today (0 of the 46 are in such a file) and would stay silent on the day a file gains a trigger, because the same
  commit that adds the trigger is the one nobody checks. So the rule is unconditional and the 46 are carried in the
  baseline: it can only shrink, and a new unguarded read reds wherever it appears.

BASELINE
  tools/qa/wf_inputs_guard_baseline.txt, one line per file: "<path> <count> # why". A count that rose is a finding, and
  an entry that no longer reproduces is stale - the debt comes down in the same commit that pays it.

USAGE
  wf_inputs_guard.py [--root .] [--baseline PATH] [--list] [--self-test]
"""
import argparse
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASELINE = os.path.join(HERE, 'wf_inputs_guard_baseline.txt')

# `inputs.X` is the unguarded read; `inputs?.X` is the guarded one. A read through a variable (`inputs[...]`) is not
# matched, and neither is a mention inside a comment, which is stripped before the scan.
READ = re.compile(r'context\.payload\.inputs(\??)\.([A-Za-z_][A-Za-z0-9_]*)')


def sites(root):
    """{workflow path: [(line, text)]} for every unguarded context.payload.inputs read."""
    out = {}
    for path in sorted(glob.glob(os.path.join(root, '.github', 'workflows', '*.yml')) +
                       glob.glob(os.path.join(root, '.github', 'workflows', '*.yaml'))):
        hits = []
        for n, line in enumerate(open(path, encoding='utf-8', errors='replace'), 1):
            # A COMMENT IS NOT A READ, in either of the two comment syntaxes a workflow holds: `#` for the YAML and `//`
            # for the javascript inside a step. The first self-test caught the second one missing.
            if line.lstrip().startswith('#') or line.lstrip().startswith('//'):
                continue
            for m in READ.finditer(line):
                if m.group(1) != '?':
                    hits.append((n, line.strip()[:120]))
        if hits:
            out[os.path.relpath(path, root)] = hits
    return out


def load_baseline(path):
    out = {}
    if not path or not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.split('#', 1)[0].strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) != 2:
            continue
        try:
            out[parts[0]] = int(parts[1])
        except ValueError:
            continue
    return out


def judge(found, base):
    """(new, stale) - a file above its allowed count, and an entry with nothing left to allow."""
    new = []
    for path, hits in sorted(found.items()):
        allowed = base.get(path, 0)
        if len(hits) > allowed:
            new.append((path, allowed, len(hits), hits[:3]))
    stale = [p for p, n in sorted(base.items()) if n and len(found.get(p, [])) < n]
    return new, stale


def self_test():
    import tempfile
    fails = 0

    def case(name, ok, detail=''):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name + ('' if ok else '   %s' % (detail,)))
        if not ok:
            fails += 1

    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, '.github', 'workflows'))
    wf = os.path.join(d, '.github', 'workflows', 'a.yml')
    with open(wf, 'w', encoding='utf-8') as fh:
        fh.write('jobs:\n  g:\n    steps:\n'
                 '      - run: |\n'
                 '          let a = Number(context.payload.inputs.build_run_id || 0);\n'
                 '          let b = Number(context.payload.inputs?.build_run_id || 0);\n'
                 '          // context.payload.inputs.commented_out is not a read\n')
    found = sites(d)
    hits = found.get(os.path.join('.github', 'workflows', 'a.yml'), [])
    case('the unguarded read is found and the guarded one is not', len(hits) == 1, hits)
    case('a read inside a comment is not a read', all('commented_out' not in h[1] for h in hits), hits)
    new, stale = judge(found, {})
    case('an unbaselined unguarded read is new', len(new) == 1 and new[0][1] == 0 and new[0][2] == 1, new)
    new, stale = judge(found, {os.path.join('.github', 'workflows', 'a.yml'): 1})
    case('a file at its allowed count is quiet', (new, stale) == ([], []), (new, stale))
    new, stale = judge({}, {os.path.join('.github', 'workflows', 'a.yml'): 1})
    case('an entry with nothing left to allow is stale, so the debt must come down', stale == [
        os.path.join('.github', 'workflows', 'a.yml')], stale)
    new, stale = judge({'x.yml': [(1, 'a'), (2, 'b')]}, {'x.yml': 1})
    case('a file above its allowed count is new, with the count it was allowed', new and new[0][1:] == (1, 2, [
        (1, 'a'), (2, 'b')]), new)
    print('wf inputs guard self-test: %d passed, %d failed' % (6 - fails, fails))
    return 0 if fails == 0 else 1


def main(argv=None):
    ap = argparse.ArgumentParser(description='a workflow reads context.payload.inputs?.X, never inputs.X')
    ap.add_argument('--root', default=os.path.dirname(os.path.dirname(HERE)))
    ap.add_argument('--baseline', default=BASELINE)
    ap.add_argument('--list', action='store_true')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    found = sites(a.root)
    total = sum(len(h) for h in found.values())
    if a.list:
        for path, hits in sorted(found.items()):
            for n, text in hits:
                print('%s:%d %s' % (path, n, text))
        return 0
    base = load_baseline(a.baseline)
    new, stale = judge(found, base)
    print('workflow inputs: %d unguarded read(s) in %d file(s), %d carried in the baseline, %d new, %d stale'
          % (total, len(found), sum(base.values()), len(new), len(stale)))
    for path, allowed, count, sample in new:
        print('NEW   %s has %d unguarded read(s), the baseline allows %d' % (path, count, allowed))
        for n, text in sample:
            print('        %s:%d %s' % (path, n, text))
        print('        read it as context.payload.inputs?.<name>: on a schedule, a push or a workflow_call there is no '
              'inputs object, and the unguarded read throws where a sentence belongs')
    for path in stale:
        print('STALE %s is carried at %d and now has fewer - lower the baseline in this commit' % (path, base[path]))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main())
