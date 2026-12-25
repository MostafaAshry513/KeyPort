#!/usr/bin/env python3
"""A grep on a string that is a PREFIX of another string the tree greps for.

WHY. ts_settings_popup.sh counted its Esc evidence with `grep -c 'popup-hide'`, and `popup-hide-notshowing` is a line the
app writes for a different fact - a hide while nothing was on screen, which several guards call on every keystroke. The
row's evidence that Esc closed the popup was therefore satisfied by a line that says the popup was never open. The
pattern was not wrong about the substring; it was wrong about what the substring selects.

WHAT IT COMPARES. Every fixed-string grep pattern in the rows, against every other one in the tree. A pattern that is a
PROPER PREFIX of another pattern, and carries no delimiter of its own (no trailing space, '=' or ':'), is reported: the
longer string is a line the tree already distinguishes, so the shorter one cannot mean only what it says.

WHAT CLEARS A SITE: a word-boundary flag (-w), or anchors that make the prefix exact ('^X$'), or the pattern ending in a
delimiter. A regex pattern (one with metacharacters) is not compared, because a prefix relation between two regexes is
not a prefix relation between two strings.

USAGE  grep_prefix_check.py [--scripts DIR] [--check] [--self-test]
"""
import argparse
import os
import re
import sys

# grep [-flags] 'PATTERN'  or  grep [-flags] "PATTERN"  - flags captured so -w and -c can be read
GREP = re.compile(r'''\bgrep\b\s+(?P<flags>-[A-Za-z]+)?\s*(?P<q>['"])(?P<pat>(?:(?!(?P=q)).)*)(?P=q)''')
META = re.compile(r'[\\^$.\[\](){}*+?|]')


def patterns_in(path):
    """(line, pattern, flags) for every fixed-string grep in the file."""
    try:
        text = open(path, encoding='utf-8', errors='replace').read()
    except OSError:
        return []
    out = []
    for n, line in enumerate(text.split('\n'), 1):
        for m in GREP.finditer(line):
            pat = m.group('pat')
            flags = m.group('flags') or ''
            if not pat or META.search(pat):
                continue
            out.append((n, pat, flags))
    return out


def is_prefix(p, q):
    """True when p is a proper prefix of q, p carries no delimiter of its own, and q CONTINUES THE TOKEN.

    The continuation is what makes it a hazard: `popup-hide` against `popup-hide-notshowing` and `Ln 2` against `Ln 20`
    select a different line than the one the row means, while `text="&gt;` against `text="&gt; ` selects the same lines -
    the longer string only adds a delimiter. Measured on this tree: 51 findings without this rule, and the first three
    sampled were the delimiter case.
    """
    if len(p) < 4 or not q.startswith(p) or len(q) <= len(p):
        return False
    if p[-1] in ' =:.,':
        return False
    nxt = q[len(p)]
    return nxt.isalnum() or nxt in '-_'


def findings(root):
    per_file = {}
    universe = {}
    for base, _d, fs in os.walk(root):
        for f in sorted(fs):
            if not f.endswith(('.sh', '.py')) or f == os.path.basename(__file__):
                continue
            p = os.path.join(base, f)
            got = patterns_in(p)
            if got:
                per_file[p] = got
                for _n, pat, flags in got:
                    universe.setdefault(pat, set()).add(p)
    out = []
    for p, got in sorted(per_file.items()):
        for n, pat, flags in got:
            if 'w' in flags:
                continue
            # THE PARTNER IS CHOSEN DETERMINISTICALLY. Iterating a set made the reported partner flip between runs when a
            # pattern prefixed several - `popup-` against `popup-hide` and `popup-pos ` - which turns one finding into a new
            # one plus a stale one on every pass. The shortest partner wins, ties broken lexicographically.
            partners = sorted((len(o), o) for o in universe if o != pat and is_prefix(pat, o))
            if partners:
                out.append((os.path.relpath(p, root), n, pat, partners[0][1]))
    return out


def self_test():
    ok = fail = 0

    def ck(name, want, got):
        nonlocal ok, fail
        if want == got:
            print('  ok   %s (%s)' % (name, got))
            ok += 1
        else:
            print('  FAIL %s (want %s, got %s)' % (name, want, got))
            fail += 1

    import tempfile

    def run(files):
        d = tempfile.mkdtemp(prefix='prefix-')
        for name, body in files.items():
            open(os.path.join(d, name), 'w').write(body)
        return len(findings(d))

    ck('a pattern that prefixes another pattern in the tree is a finding', 1,
       run({'a.sh': "grep -c 'popup-hide' log\n", 'b.sh': "grep -o 'popup-hide-notshowing' log\n"}))
    ck('a word-boundary grep is not a finding', 0,
       run({'a.sh': "grep -wc 'popup-hide' log\n", 'b.sh': "grep -o 'popup-hide n=[0-9]*' log\n"}))
    ck('a pattern ending in a delimiter is not a finding', 0,
       run({'a.sh': "grep -c 'popup-hide ' log\n", 'b.sh': "grep -o 'popup-hide n=1' log\n"}))
    ck('a longer string that only adds a delimiter is not a finding', 0,
       run({'a.sh': "grep -c 'text=\"&gt;' log\n", 'b.sh': "grep -c 'text=\"&gt; ' log\n"}))
    ck('a longer string that continues the token is a finding', 1,
       run({'a.sh': "grep -c 'Ln 2' log\n", 'b.sh': "grep -c 'Ln 20' log\n"}))
    ck('a regex pattern is not compared', 0,
       run({'a.sh': "grep -c 'popup-hide.*n=' log\n", 'b.sh': "grep -o 'popup-hide n=1' log\n"}))
    ck('two unrelated patterns are not a finding', 0,
       run({'a.sh': "grep -c 'popup-pos' log\n", 'b.sh': "grep -o 'popup-hide n=1' log\n"}))

    # THE PARTNER MUST NOT MOVE BETWEEN RUNS. One pattern can prefix several, and reading them out of a set made the
    # reported partner flip - which reads as one new finding plus one stale one on every pass, and a baseline that
    # reorders itself is a baseline nobody can trust. The fixture has `popup-` prefixing two longer patterns; the
    # shortest wins and five passes must agree.
    def partners(files):
        d = tempfile.mkdtemp(prefix='prefix-')
        for name, body in files.items():
            open(os.path.join(d, name), 'w').write(body)
        return sorted((pat, other) for _f, _n, pat, other in findings(d))

    fx = {'a.sh': "grep -c 'popup-' log\n",
          'b.sh': "grep -o 'popup-pos items=1' log\n",
          'c.sh': "grep -o 'popup-hide n=1' log\n"}
    first = partners(fx)
    ck('the reported partner is the shortest one', [('popup-', 'popup-hide n=1')], first)
    ck('the reported partner does not move between runs', [first] * 5, [partners(fx) for _ in range(5)])
    print('grep_prefix_check self-test: %d ok, %d wrong' % (ok, fail))
    return 0 if not fail else 2


def main(argv):
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('--scripts', default=os.path.join(os.path.dirname(os.path.abspath(__file__))))
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--baseline', default=os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                                       'grep_prefix_baseline.txt'))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    got = findings(a.scripts)
    keys = {}
    for f, n, pat, other in got:
        key = '%s|%s|%s' % (f, pat, other)
        keys[key] = (f, n, pat, other)
    if not a.check:
        for f, n, pat, other in got:
            print('%s:%d  grep %r is a prefix of %r, which the tree greps for separately' % (f, n, pat, other))
        print('grep prefix: %d finding(s) in %d file(s)' % (len(got), len({f for f, _n, _p, _o in got})))
        return 0
    base = {}
    if os.path.exists(a.baseline):
        for line in open(a.baseline, encoding='utf-8'):
            # rstrip THE NEWLINE ONLY: a pattern can end in a space, and stripping it would make every such line stale on
            # the next run - measured: `popup-pos ` came back as `popup-pos` and the checker reported one new and one stale.
            line = line.rstrip('\n')
            if not line.strip() or line.lstrip().startswith('#'):
                continue
            base[line] = True
    new = sorted(k for k in keys if k not in base)
    stale = sorted(k for k in base if k not in keys)
    # A NEW ONE IS NAMED, NOT COUNTED. The number alone is what makes an instrument's signal unreadable: the reader sees
    # 14 where the baseline says 13 and has to go and find which. Every new site is printed with its file, pattern and
    # the longer string, and the exit is still 1 so a push stops.
    for k in new:
        f, n, pat, other = keys[k]
        print('NEW  %s:%d  grep %r is a prefix of %r' % (f, n, pat, other))
    for k in stale:
        print('STALE  %s  is in the baseline and is no longer found: remove the line, the list may only shrink' % k)
    print('grep prefix: %d finding(s), baseline %d, %d new, %d stale'
          % (len(keys), len(base), len(new), len(stale)))
    return 1 if (new or stale) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
