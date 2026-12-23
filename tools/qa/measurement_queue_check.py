#!/usr/bin/env python3
"""Prove the measurement lane's order against the tree, so the order cannot go stale in either direction.

WHY. The daily order lived in a recurring prompt and by 2026-12-23 three of five items had been landed for days - two
runs were spent rediscovering that. A backlog written into a prompt is a second source of truth with no check on it.

THE RULE. One item per line: `- [x| ] <id> <what> | evidence: <text the tree must contain>`. `[x]` requires the
evidence to be FOUND somewhere under tools/qa; `[ ]` requires it to be ABSENT. A `[x]` whose evidence is gone is work
that was reverted, and a `[ ]` whose evidence has arrived is work that landed and was never marked. Both red.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
QUEUE = os.path.join(HERE, 'MEASUREMENT_QUEUE.md')


def items(path=QUEUE):
    out = []
    with open(path, encoding='utf-8') as fh:
        for n, line in enumerate(fh, 1):
            s = line.strip()
            if not s.startswith('- ['):
                continue
            done = s[3] == 'x'
            if '| evidence: ' not in s:
                out.append((n, done, s[3:40], None))
                continue
            head, ev = s.split('| evidence: ', 1)
            out.append((n, done, head[6:].strip(), ev.strip()))
    return out


def tree_text():
    """Every .sh, .py and .md under tools/qa, joined - the evidence is searched for as a substring, not a regex."""
    parts = []
    for base, _dirs, files in os.walk(HERE):
        for f in files:
            if f.endswith(('.sh', '.py', '.md')):
                p = os.path.join(base, f)
                # THE QUEUE ITSELF IS NOT EVIDENCE. Its own lines contain the strings it looks for, so searching it made
                # every item match itself and the first run of this check redded both of its own owed items.
                if os.path.abspath(p) in (os.path.abspath(__file__), os.path.abspath(QUEUE)):
                    continue
                try:
                    parts.append(open(p, encoding='utf-8', errors='replace').read())
                except OSError:
                    pass
    return '\n'.join(parts)


def problems(path=QUEUE):
    blob = tree_text()
    out = []
    for n, done, label, ev in items(path):
        if ev is None:
            out.append('line %d: %s has no "| evidence: " - an item whose state nothing can check is a note, not an item' % (n, label))
            continue
        found = ev in blob
        if done and not found:
            out.append('line %d: %s is marked done and its evidence is gone from tools/qa - either it was reverted or the evidence text moved; fix whichever is true' % (n, label))
        if not done and found:
            out.append('line %d: %s is marked owed and its evidence is already in tools/qa - it landed and was never marked, which is what made two runs re-read this list' % (n, label))
    return out


def self_test():
    import tempfile
    ok = True
    d = tempfile.mkdtemp()
    q = os.path.join(d, 'q.md')
    body = ('- [x] a done item | evidence: def problems\n'
            '- [ ] an owed item | evidence: NOT-IN-THE-TREE-AT-ALL\n')
    open(q, 'w').write(body)
    if problems(q) == []:
        print('PASS a list that agrees with the tree is quiet')
    else:
        print('FAIL a list that agrees with the tree red'); ok = False
    open(q, 'w').write('- [x] a done item | evidence: NOT-IN-THE-TREE-AT-ALL\n')
    if any('evidence is gone' in p for p in problems(q)):
        print('PASS a done item whose evidence is gone reds')
    else:
        print('FAIL a done item whose evidence is gone did not red'); ok = False
    open(q, 'w').write('- [ ] an owed item | evidence: def problems\n')
    if any('already in tools/qa' in p for p in problems(q)):
        print('PASS an owed item whose evidence has arrived reds')
    else:
        print('FAIL an owed item whose evidence arrived did not red'); ok = False
    open(q, 'w').write('- [x] an item with no evidence field\n')
    if any('no "| evidence: "' in p for p in problems(q)):
        print('PASS an item with no evidence field reds')
    else:
        print('FAIL an item with no evidence field did not red'); ok = False
    print('measurement queue self-test: %s' % ('PASS' if ok else 'FAIL'))
    return 0 if ok else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    probs = problems()
    for p in probs:
        print('RED ' + p)
    print('measurement queue: %d item(s), %d problem(s)' % (len(items()), len(probs)))
    return 1 if probs else 0


if __name__ == '__main__':
    raise SystemExit(main(sys.argv[1:]))
