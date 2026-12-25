#!/usr/bin/env python3
"""A LINE COUNT IS NOT A NODE COUNT.

uiautomator's dump is ONE LINE: every <node> in it sits on the same line of the file. `grep -c '<node' dump.xml`
therefore returns 1 for a screen with one node and 1 for a screen with two hundred, and a row built on it passes or
fails on a number that can never be anything else. The same is true of any pattern counted that way against a dump -
`grep -c 'text="Files'`, `grep -c 'content-desc='`, a tab count, a cell count.

The correct count is `grep -o PATTERN FILE | wc -l`, which counts occurrences.

This is a lint, not a sweep: it names every `grep -c` in tools/qa whose file argument is an .xml dump, so the
population is found rather than guessed. A row that genuinely wants the number of LINES in a file says so on the
line, with `# count-lines-ok:` and its reason, and the lint accepts it.

RATCHET. The population is larger than one night's work, so a baseline records the count per file. The lint reds
when a file goes ABOVE its baseline or a file not in the baseline carries a finding, and prints the total so the
number can be watched down. `--write-baseline` rewrites it; it should only ever be rewritten downwards except when
a new row lands.

A COUNT ALONE CANNOT SEE A SWAP, so each baseline line also carries a short hash of WHAT is carried. A file at its
baseline of 12 can delete one `grep -c` and add another in the same commit and every number here would still agree;
the hash moves when a finding is added, removed or rewritten and stays put when a line merely moves down the file, so
a replacement reds with the file named. A line written before the hash existed keeps the count rule alone.

USAGE
  python3 tools/qa/single_line_count_check.py            # check against the baseline, exit 1 on a new finding
  python3 tools/qa/single_line_count_check.py --report   # every finding, no verdict
  python3 tools/qa/single_line_count_check.py --write-baseline
  python3 tools/qa/single_line_count_check.py --self-test
"""
import hashlib
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASELINE = os.path.join(HERE, 'single_line_count_baseline.txt')
EXEMPT = '# count-lines-ok:'

# grep, some flags, a pattern, then a file argument that is a dump
GREP_C = re.compile(r'\bgrep\b([^|;\n]*?)\s(-[A-Za-z]*c[A-Za-z]*)\b')
XML_ARG = re.compile(r'''["']?[^\s"']*\.xml["']?''')
LINE_COUNT_OK = re.compile(r'\bgrep -c\s+["\']?\$')  # placeholder, unused


def findings_in(path):
    out = []
    try:
        text = open(path, encoding='utf-8', errors='ignore').read()
    except OSError:
        return out
    for n, line in enumerate(text.split('\n'), 1):
        if EXEMPT in line:
            continue
        for m in GREP_C.finditer(line):
            rest = line[m.end():]
            # the file argument: the first token that ends in .xml, before any pipe
            head = rest.split('|')[0]
            if XML_ARG.search(head) is not None:   # an explicit comparison: the mutation harness inverts one inside the declared helper
                out.append((n, line.strip()))
                break
    return out


def population():
    files = []
    for name in sorted(os.listdir(HERE)):
        if name.endswith('.sh'):
            files.append(os.path.join(HERE, name))
    lib = os.path.join(HERE, 'lib')
    if os.path.isdir(lib):
        for name in sorted(os.listdir(lib)):
            if name.endswith('.inc.sh'):
                files.append(os.path.join(lib, name))
    pop = {}
    for f in files:
        fs = findings_in(f)
        if fs:
            pop[os.path.relpath(f, HERE)] = fs
    return pop


def set_sha(findings):
    """A short hash of WHAT the findings are, not how many there are.

    THE COUNT ALONE CANNOT SEE A SWAP, and a swap is the way this list would rot while staying green: a file at its
    baseline of 12 could delete one `grep -c` and add another in the same commit, and every number in this file would
    still agree. The hash is taken over the findings' own text with whitespace collapsed, sorted, so it moves when a line
    is added, removed or rewritten and stays put when a line merely moves down the file.
    """
    h = hashlib.sha1()
    for text in sorted(re.sub(r'\s+', ' ', t).strip() for _n, t in findings):
        h.update(text.encode('utf-8'))
        h.update(b'\n')
    return h.hexdigest()[:12]


def read_baseline():
    base = {}
    if not os.path.exists(BASELINE):
        return base
    for line in open(BASELINE, encoding='utf-8'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split()
        if len(parts) >= 2 and parts[1].isdigit():
            base[parts[0]] = (int(parts[1]), parts[2] if len(parts) > 2 else '')
    return base


def write_baseline(pop):
    total = sum(len(v) for v in pop.values())
    with open(BASELINE, 'w', encoding='utf-8') as f:
        f.write('# A count that can never be anything else is not a measurement.\n')
        f.write('# findings: grep -c (a LINE count) against an .xml dump (a single line). Correct: grep -o PAT | wc -l\n')
        f.write('# total %d across %d file(s); rewrite only downwards, or when a row lands.\n' % (total, len(pop)))
        for k in sorted(pop):
            f.write('%s %d %s\n' % (k, len(pop[k]), set_sha(pop[k])))
    return total


def self_test():
    import tempfile
    bad = 'C=$(grep -c \'<node\' "$OUT/d.xml")\n'
    good = 'C=$(grep -o \'<node\' "$OUT/d.xml" | wc -l)\n'
    ok = 'C=$(grep -c \'ERROR\' /tmp/log.txt)\n'
    exempt = 'C=$(grep -c \'x\' "$OUT/d.xml")  # count-lines-ok: this file is one node per line\n'
    swap_a = [(1, "C=$(grep -c 'a' x.xml)")]
    swap_b = [(1, "C=$(grep -c 'b' x.xml)")]
    d = tempfile.mkdtemp()
    def run(txt):
        p = os.path.join(d, 'x.sh')
        open(p, 'w').write(txt)
        return findings_in(p)
    cases = [('line count on a dump reds', len(run(bad)) == 1),
             ('occurrence count passes', len(run(good)) == 0),
             ('a real line count on a log passes', len(run(ok)) == 0),
             ('the exemption is honoured', len(run(exempt)) == 0),
             # THE SWAP, which the count alone cannot see: same number of findings, one line replaced by another. The
             # hash must move, and it must NOT move when the same findings are merely in a different order.
             ('a replaced finding moves the hash', set_sha(swap_a) != set_sha(swap_b)),
             ('the same findings in another order do not', set_sha(swap_a + swap_b) == set_sha(swap_b + swap_a)),
             # WHITESPACE IS NOT A CHANGE: the hash collapses runs of spaces, so re-indenting a line or a wider gap
             # between the arguments does not red. Only the finding's own text matters.
             ('a whitespace-only rewrite does not move the hash',
              set_sha([(1, "C=$(grep -c 'a' x.xml)")]) == set_sha([(1, "C=$(grep  -c  'a'  x.xml)  ")]))]
    for name, good_ in cases:
        print(('ok   ' if good_ else 'FAIL ') + name)
    return 0 if all(g for _, g in cases) else 1


def main(argv):
    if '--self-test' in argv:
        return self_test()
    pop = population()
    total = sum(len(v) for v in pop.values())
    if '--write-baseline' in argv:
        n = write_baseline(pop)
        print('single_line_count: baseline written, %d finding(s) across %d file(s)' % (n, len(pop)))
        return 0
    if '--report' in argv:
        for k in sorted(pop):
            for n, line in pop[k]:
                print('%s:%d: %s' % (k, n, line[:160]))
        print('single_line_count: %d finding(s) across %d file(s)' % (total, len(pop)))
        return 0
    base = read_baseline()
    if not base:
        print('single_line_count: REFUSED - no baseline at %s; run --write-baseline once and commit it'
              % os.path.relpath(BASELINE))
        return 1
    worse = []
    swapped = []
    for k in sorted(pop):
        have = len(pop[k])
        allowed, want_sha = base.get(k, (0, ''))
        if have > allowed:
            worse.append((k, allowed, have))
        elif have == allowed and want_sha and set_sha(pop[k]) != want_sha:
            # THE COUNT AGREED AND THE LINES DID NOT. A file at its baseline can delete one finding and add another in
            # the same commit, and every number in this file still agrees - so the number alone cannot keep the list
            # honest. The hash pins WHAT is carried, not how much.
            swapped.append((k, have))
    gone = [k for k in base if k not in pop]
    base_total = sum(n for n, _sha in base.values())
    print('single_line_count: %d finding(s) across %d file(s); baseline %d across %d file(s)'
          % (total, len(pop), base_total, len(base)))
    for k, a, h in worse:
        print('single_line_count: RED - %s has %d, baseline allows %d (new line counts on a dump)' % (k, h, a))
    if gone:
        print('single_line_count: %d file(s) now clean - lower the baseline: %s' % (len(gone), ', '.join(sorted(gone))))
    for k, have in swapped:
        print('single_line_count: RED - %s still carries %d, but not the same %d: a finding was replaced rather than '
              'removed, so the line that left and the line that arrived have to be named in the same commit'
              % (k, have, have))
    return 1 if (worse or swapped) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
