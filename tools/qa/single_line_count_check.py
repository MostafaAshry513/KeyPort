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

USAGE
  python3 tools/qa/single_line_count_check.py            # check against the baseline, exit 1 on a new finding
  python3 tools/qa/single_line_count_check.py --report   # every finding, no verdict
  python3 tools/qa/single_line_count_check.py --write-baseline
  python3 tools/qa/single_line_count_check.py --self-test
"""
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
        # A COMMENT IS NOT A CALL SITE. lib/screen.inc.sh:64 explains the incident that produced this rule - "(grep -c f16c
        # tree.xml = 1, tapt returned 0) and the screen never moved" - and the check was reading that explanation as the
        # defect it explains, which reds a file whose only sin is describing the fix. The same shape as a witness read out
        # of a comment: the text is right there and it is not a measurement.
        if line.lstrip().startswith('#'):
            continue
        for m in GREP_C.finditer(line):
            rest = line[m.end():]
            # the file argument: the first token that ends in .xml, before any pipe
            head = rest.split('|')[0]
            if XML_ARG.search(head) is not None:   # an explicit comparison: the mutation harness inverts one inside the declared helper
                out.append((n, line.strip()[:160]))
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


def read_baseline():
    base = {}
    if not os.path.exists(BASELINE):
        return base
    for line in open(BASELINE, encoding='utf-8'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split()
        if len(parts) == 2 and parts[1].isdigit():
            base[parts[0]] = int(parts[1])
    return base


def write_baseline(pop):
    total = sum(len(v) for v in pop.values())
    with open(BASELINE, 'w', encoding='utf-8') as f:
        f.write('# A count that can never be anything else is not a measurement.\n')
        f.write('# findings: grep -c (a LINE count) against an .xml dump (a single line). Correct: grep -o PAT | wc -l\n')
        f.write('# total %d across %d file(s); rewrite only downwards, or when a row lands.\n' % (total, len(pop)))
        for k in sorted(pop):
            f.write('%s %d\n' % (k, len(pop[k])))
    return total


def self_test():
    import tempfile
    bad = 'C=$(grep -c \'<node\' "$OUT/d.xml")\n'
    good = 'C=$(grep -o \'<node\' "$OUT/d.xml" | wc -l)\n'
    ok = 'C=$(grep -c \'ERROR\' /tmp/log.txt)\n'
    exempt = 'C=$(grep -c \'x\' "$OUT/d.xml")  # count-lines-ok: this file is one node per line\n'
    comment = '# (grep -c f16c tree.xml = 1, tapt returned 0) - the incident this rule came from\n'
    d = tempfile.mkdtemp()
    def run(txt):
        p = os.path.join(d, 'x.sh')
        open(p, 'w').write(txt)
        return findings_in(p)
    cases = [('line count on a dump reds', len(run(bad)) == 1),
             ('occurrence count passes', len(run(good)) == 0),
             ('a real line count on a log passes', len(run(ok)) == 0),
             ('the exemption is honoured', len(run(exempt)) == 0),
             ('a comment that names the construct is not a call site', len(run(comment)) == 0)]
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
                print('%s:%d: %s' % (k, n, line))
        print('single_line_count: %d finding(s) across %d file(s)' % (total, len(pop)))
        return 0
    base = read_baseline()
    if not base:
        print('single_line_count: REFUSED - no baseline at %s; run --write-baseline once and commit it'
              % os.path.relpath(BASELINE))
        return 1
    worse = []
    for k in sorted(pop):
        have = len(pop[k])
        allowed = base.get(k, 0)
        if have > allowed:
            worse.append((k, allowed, have))
    gone = [k for k in base if k not in pop]
    print('single_line_count: %d finding(s) across %d file(s); baseline %d across %d file(s)'
          % (total, len(pop), sum(base.values()), len(base)))
    for k, a, h in worse:
        print('single_line_count: RED - %s has %d, baseline allows %d (new line counts on a dump)' % (k, h, a))
    if gone:
        print('single_line_count: %d file(s) now clean - lower the baseline: %s' % (len(gone), ', '.join(sorted(gone))))
    return 1 if worse else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
