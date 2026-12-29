#!/usr/bin/env python3
"""Every baseline file is loaded by exactly one caller, and the caller is named.

A COUNTER OF CALLERS COUNTS FIXTURES AND DOCSTRINGS UNLESS IT IS TAUGHT NOT TO, and this one was wrong three times before
it was right: it matched the NAME (and counted its own script as a baseline), it missed a workflow flag and a variable
assignment, and it accepted a bare quote only when the filename came immediately after it - so every host_all.py entry, which
names its baselines as 'tools/qa/<file>', read as an orphan. Each correction came from reading the line the count disagreed
with, never from the count.

WHY. Two of these files differ by word order (swallowed_read_check_baseline.txt and read_swallow_check_baseline.txt), belong to two
different checks, and a person hunting a line in the wrong one is told "the entry is not there" - which reads as a stale
entry somebody already removed. That cost this lane an hour on 2026-12-29. A file loaded by none is the same trap with an
extra step: it sits in the tree looking maintained while nothing reads it, and the day it is edited nothing changes.

WHAT IT COUNTS. Every file in tools/qa whose name matches *baseline*, and for each one the number of distinct callers that
name it: the python and shell scripts under tools/qa, and the workflow files under .github/workflows. WORKFLOWS ARE CALLERS
TOO, and leaving them out is how this check would have reported a false orphan on its first run: row_ids_baseline.txt is
named by no script at all and passed as --baseline by qa-multi.yml:1096.

ONE IS THE ANSWER. Zero is an orphan - authored by mistake, or abandoned by the check that used to name it. Two or more is a
shared ceiling, which is the shape where two checks move the same number and neither owns it.

This is a report, not a gate entry yet: it prints the count and exits 0 while the tree is being read, and its own findings
are the number the gate would start from.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
QA = os.path.join(ROOT, 'tools', 'qa')
WORKFLOWS = os.path.join(ROOT, '.github', 'workflows')


def baseline_files():
    # A BASELINE FILE IS ONE A CHECK OPENS, NOT ONE WHOSE NAME CONTAINS THE WORD. The first cut matched the name, so it
    # counted this check's own tools/qa/baseline_owner_check.py as an orphaned baseline. Scripts are excluded here; whether
    # they are loaded is a different question, asked by a different rule.
    return sorted(f for f in os.listdir(QA)
                  if 'baseline' in f and os.path.isfile(os.path.join(QA, f))
                  and not f.endswith(('.py', '.sh')))


def callers():
    """[(name, text)] for every file that could name a baseline: the QA scripts and the workflow steps."""
    out = []
    for base in (QA, WORKFLOWS):
        if not os.path.isdir(base):
            continue
        for f in sorted(os.listdir(base)):
            p = os.path.join(base, f)
            if not os.path.isfile(p):
                continue
            if not (f.endswith('.py') or f.endswith('.sh') or f.endswith('.yml') or f.endswith('.yaml')):
                continue
            out.append((os.path.join(os.path.basename(base), f), open(p, errors='ignore').read()))
    return out


def survey():
    files = baseline_files()
    who = callers()
    out = []
    for f in files:
        pat = re.compile(r'(?<![\w.-])' + re.escape(f) + r'(?![\w.-])')
        hits = set()
        for name, text in who:
            if os.path.basename(name) == f or os.path.basename(name) == 'baseline_owner_check.py':
                continue
            for line in text.splitlines():
                if not pat.search(line):
                    continue
                s = line.strip()
                # A MENTION IS NOT A LOAD. A comment naming a baseline, or a docstring explaining one, is how this check
                # first reported twenty-one shared files: host_all.py and apply_patch.sh were counted for sentences about
                # files they never read. A line is a load when it opens the file, passes it as --baseline, or assigns it to
                # a path constant.
                if s.startswith('#'):
                    continue
                # A LINE THAT IS JUST A QUOTED FILENAME IS A PATH CONSTANT - the second half of an os.path.join split across
                # two lines, which is how read_swallow_check.py names its baseline.
                # A QUOTED PATH, WHATEVER DIRECTORY PREFIX IT CARRIES: host_all.py names this tree's baselines as
                # 'tools/qa/<file>' on a line of their own, and the first version of this rule only accepted a quote
                # followed immediately by the filename, so every host_all.py entry read as an orphan.
                if re.match(r"^['\"][^'\"]*" + re.escape(f) + r"['\"]", s):
                    hits.add(name)
                    break
                # THE MARKERS MISSED TWO LOADS IN THE FIRST RUN, in opposite directions from the pattern's error: a workflow
                # flag (--fingerprint, --allow) and a plain variable assignment holding the path (`BASEF=tools/qa/...` in
                # diff_frames.sh, `R16BASE="$(dirname "$0")/r16_baseline.txt"` in r16_rows.sh). So the test is now the shape
                # of a line that USES a path: a command with a flag, an open, a join, a redirect, or an assignment.
                if not re.search(r'open\(|--baseline|--fingerprint|--allow|BASELINE\s*=|baseline\s*=|load_baseline|load_decisions'
                                 r'|os\.path\.join|DEFAULT|Path\(|cat |<\s|tee |\b[A-Za-z_][A-Za-z0-9_]*\s*=', s):
                    continue
                hits.add(name)
                break
        hits = sorted(hits)
        out.append((f, hits))
    return out


def last_commit(f):
    """The commit that last touched this file, in one line, so the failure names which repair applies."""
    try:
        r = subprocess.run(['git', 'log', '-1', '--format=%h %ad %s', '--date=short', '--',
                            os.path.join('tools', 'qa', f)], capture_output=True, text=True, timeout=20)
        return (r.stdout or '').strip().splitlines()[0] if r.stdout.strip() else 'no commit touches it'
    except Exception as e:
        return 'the last commit could not be read (%s)' % type(e).__name__


def main(argv):
    rows = survey()
    orphans = [f for f, hits in rows if not hits]
    shared = [(f, hits) for f, hits in rows if len(hits) > 1]
    print('baseline files: %d' % len(rows))
    for f, hits in rows:
        if not hits:
            # THE SENTENCE HAS TO SAY WHICH REPAIR APPLIES, or a reader has to open the script to find out. An orphan is
            # either a file whose check was renamed or deleted - wire it or delete it - or one authored by mistake.
            print('  ORPHAN  %s - no script and no workflow names it; last commit touching it: %s. Either wire it to the '
                  'check it was written for or delete it' % (f, last_commit(f)))
        elif len(hits) > 1:
            print('  SHARED  %s - named by %s' % (f, ', '.join(hits)))
    print('  %d orphan(s), %d shared, %d with exactly one caller'
          % (len(orphans), len(shared), len(rows) - len(orphans) - len(shared)))
    # STRICT FAILS ON AN ORPHAN, NOT ON A SHARED COUNT. Every one of the five shared files was read on 2026-12-29 and each
    # has exactly one subject: three are a registry entry plus the check it runs, one is a caller passing the owner's own
    # default, and one is a docstring citing another file as precedent. Failing on "more than one mention" would red this
    # tree for five sentences that are correct, which is how a new check teaches people to baseline it.
    return 0 if '--strict' not in argv else (1 if orphans else 0)


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
