#!/usr/bin/env python3
"""A count over a dump must name the subtree it means, and this refuses a count that does not.

WHY. A preview dump is two surfaces in one window: the pane, and the editor the pane is composed over.
Run 51754119846 measured both. `grep -o 'text="[^"]*\\[[ xX]\\]'` over md-task.xml matched the Sora
CodeEditor node - the document behind the pane - once, so MD-TASK-BOX could never read 0 while a
correct pane was up; and a bare `shot%20two.png` over mdi-preview.xml would have matched the fixture's
own buffer, redding a build that decoded the name correctly. Both were found by reading three scripts
and thinking hard, which is not a mechanism. This is the mechanism.

WHAT IT CHECKS. Every grep in tools/qa/*.sh whose input is one of the dumps a markdown pane is drawn into
(mdl-preview, mdi-preview, mdi-before, mdi-after-esc, md-task) must carry one of two shapes: a whole-attribute literal - `text="X"`, `content-desc="X"`, `href="X"`, where X does not
start with a wildcard, so the match is anchored at the start of an attribute and cannot reach inside
one - or nothing at all, because the count came from the pane-scoped reader in python. A pattern with
no attribute anchor (a bare substring) or an anchor followed by a wildcard is a finding, reported with
file and line.

WHY THE SHAPE AND NOT THE VALUE. This cannot know whether a substring happens to be in some fixture.
It knows that a pattern which can match inside a node's text will read whichever surface holds it, and
that is the defect. Deciding the two shapes is mechanical; deciding the values is not.

WHAT IT DOES NOT DO. It does not read the app, the dumps, or the fixtures, and it does not know which
node is the pane. A count written in python is not inspected at all - that is where the pane-scoped
reader lives, and a reader there can still be wrong.

THE WHITELIST IS BY CALL SITE. texts(), descs() and status() dump every attribute on purpose: they
are how a dump becomes text, not a claim about what is on screen. They are named here, and a finding
inside one of them is refused rather than reported - but a whitelist entry that names a function the
scripts do not define is itself an error, so the list cannot grow to silence a real finding without
someone deleting a name that has to exist.

WHAT IT CANNOT DECIDE. The other half of the same defect is a row that reads an editor node's text and
reports a zero for something the editor never rendered - which no pattern shape can see, because the
pattern is fine and the population is wrong. The convention that covers it is a row of its own per
script: MD-IMG-EDITOR-TEXT reads the editor node out of the pane's dump and requires its text to end
with the fixture's last line before any count is believed. md_task_rows.sh and md_snippet_rows.sh
read editor dumps and do not carry that guard yet; this check does not force it, and saying so here is
cheaper than a check that pretends to.

AN EMPTY POPULATION IS A FAILURE. A lint over no greps passes, and that is how a check dies quietly
when a dump file is renamed. The population size is printed on every run and a population below the
recorded floor is refused.
"""
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
QA = os.path.join(ROOT, 'tools', 'qa')
BASELINE = os.path.join(QA, 'pane_scope_check_baseline.txt')
WHITELIST = ('texts', 'descs', 'status')
MIN_POPULATION = 10
ANCHOR = re.compile(r'^[A-Za-z_-]+="')
WILDCARD = re.compile(r'^[A-Za-z_-]+="[\[.*]')
GREP = re.compile(r'\bgrep\b')
PATTERN = re.compile(r"""grep\s+(?:-[A-Za-z]+\s+)*(?:-e\s+)?(['"])(.+?)\1""")
XMLDUMP = re.compile(r'"\$OUT/(?:mdl-preview|mdi-preview|mdi-before|mdi-after-esc|md-task)\.xml"')
FUNC = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)\s*\{')


def scripts():
    for name in sorted(os.listdir(QA)):
        if name.endswith('.sh'):
            yield name, os.path.join(QA, name)


def classified(pattern):
    """True when the pattern is anchored at the start of an attribute and cannot reach inside one."""
    p = pattern.replace('\\"', '"').replace("\\'", "'")
    return bool(ANCHOR.match(p)) and not WILDCARD.match(p)


def scan():
    population, findings, whitelisted = 0, [], 0
    seen_functions = set()
    for name, path in scripts():
        body, fn = open(path, errors='ignore').read().splitlines(), None
        for i, line in enumerate(body, 1):
            m = FUNC.match(line)
            if m:
                fn = m.group(1)
                seen_functions.add(fn)
                continue
            if line.startswith('}'):
                fn = None
                continue
            if not (GREP.search(line) and XMLDUMP.search(line)):
                continue
            if fn in WHITELIST:
                whitelisted += 1
                continue
            population += 1
            pm = PATTERN.search(line)
            pattern = pm.group(2) if pm else line.strip()
            if not classified(pattern):
                findings.append((name, i, pattern))
    return population, findings, whitelisted, seen_functions


def baseline():
    if not os.path.exists(BASELINE):
        return set()
    out = set()
    for line in open(BASELINE, errors='ignore'):
        line = line.strip()
        if line and not line.startswith('#'):
            out.add(line)
    return out


def main():
    population, findings, whitelisted, seen = scan()
    bad = 0
    for name in WHITELIST:
        if name not in seen:
            print('pane scope: whitelist entry %r names no function in tools/qa/*.sh - delete it or fix the name' % name)
            bad = 1
    if population < MIN_POPULATION:
        print('pane scope: POPULATION %d - no grep over an .xml dump was found, so this check measured nothing' % population)
        bad = 1
    accepted = baseline()
    current, seen = set(), {}
    for name, line, pattern in findings:
        n = seen.get((name, pattern), 0) + 1
        seen[(name, pattern)] = n
        key = '%s\t%s\t%d' % (name, pattern, n)
        current.add(key)
        if key not in accepted:
            print('pane scope: %s:%d counts over a whole dump with a pattern that can match inside a node: %s'
                  % (name, line, pattern))
            bad = 1
    for key in sorted(accepted - current):
        print('pane scope: baseline entry no longer matches any finding, so it is stale: %s'
              % key.replace('\t', '  '))
        bad = 1
    print('pane scope: population %d, whitelisted %d, findings %d, baselined %d'
          % (population, whitelisted, len(findings), len(accepted)))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
