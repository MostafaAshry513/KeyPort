#!/usr/bin/env python3
"""A reader that takes "the first" of something must refuse when there is more than one.

WHY THIS EXISTS
  gate_entry_check read a run ledger with namelist()[0] - the first results.md in the artifact archive. Gate artifacts
  hold exactly one, so every entry ever written was read correctly. A qa-multi gate_walk artifact holds ten: the walk
  root plus gap/results.md and reg-<script>/results.md for each nested script. The check opened gap/results.md and judged
  gate_walk against gap_rows' counts, and reported it as a stale entry when it was the reader opening the wrong file.

  The defect cannot show until a second producer exists, which is why it survived every run. So the rule is not "this
  line is wrong today" - it is that a first-of-many read has to say what it does when there is more than one: refuse,
  or be listed here as a place where taking the first is the intent.

WHAT IS OUT OF IT, AND WHY
  The wide class - every first-of-anything, including `grep ... | head -1` used to read one value off one screen (the
  status bar, wm size, a log line) - is deliberately not checked. There are 248 such sites in tools/qa and in nearly all of
  them more than one match is the normal case: the reader wants the first match of a pattern in a dump, and the alternative
  to it is not "the wrong file". A reader that refused because a screen held two matches would red every run and be turned
  off within a day, which is its own defect class. What guards that class is the evidence cell naming the value it read,
  not a refusal.

WHAT IT CHECKS
  A listing call followed by [0] in python, and a listing piped into head -1 or tail -1 in shell. Each site is a finding
  unless a refusal sits next to it (a count compared with 1 or 2, or the word refuse), or the site is on the baseline.
  The refusal has to name what it saw: pick_one in lib/pick.inc.sh prints every candidate and returns 3 (2 is reserved for
  a list that could not be read), and the three
  sites fixed with this check say in their own evidence which files they were choosing between.
  The baseline reds BOTH ways: a site that is not listed, and a listed site that no longer exists.

USAGE
  python3 tools/qa/first_of_many_check.py --scripts tools/qa
  python3 tools/qa/first_of_many_check.py --self-test
"""
import ast
import os
import re
import sys
import glob
import shutil
import tempfile

PY_PAT = re.compile(r'(glob\.glob|os\.listdir|listdir|namelist)\s*\([^)\n]*\)\s*\[\s*0\s*\]')
SH_PAT = re.compile(r'(?<![\w-])(ls|find)\s[^\n]*\|\s*(head|tail)\s+-?n?\s*1\b')
GUARD = re.compile(r'(-gt\s+1|-ge\s+2|>\s*1|!=\s*1|refus|more than one|two )')
BASELINE = 'first_of_many_baseline.txt'
WINDOW = 12



def doc_lines(path):
    """Line numbers inside a python docstring: prose about the defect is not the defect."""
    if not path.endswith('.py'):
        return set()
    try:
        tree = ast.parse(open(path, errors='replace').read())
    except SyntaxError:
        return set()
    out = set()
    for node in ast.walk(tree):
        if isinstance(node, (ast.Module, ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
            body = getattr(node, 'body', [])
            if body and isinstance(body[0], ast.Expr) and isinstance(body[0].value, ast.Constant) \
                    and isinstance(body[0].value.value, str):
                first = body[0].value
                for ln in range(first.lineno, (first.end_lineno or first.lineno) + 1):
                    out.add(ln)
    return out


def load_baseline(root):
    """{(file, trimmed command text): raw line} - KEYED ON THE COMMAND, NOT ON ITS LINE NUMBER.

    A line number is a coordinate that moves whenever anyone inserts a line above it. On 2026-12-11 kp-176 added lines
    to run_f01_f22.sh, the two ANR-SAMPLE entries stopped matching, and this check reddened over an edit that changed
    neither read - the entries were stale and the live sites were "new" in the same breath. A baseline that reds on an
    unrelated insertion gets turned off within a week, and then the check is gone and nobody remembers why. The command
    text survives edits that do not touch the command; the line number is kept in the trailing comment for the reader.
    """
    p = os.path.join(root, BASELINE)
    if not os.path.exists(p):
        return {}
    out = {}
    for l in open(p):
        body = l.split('#')[0].strip()
        if not body or '|' not in body:
            continue
        f, text = body.split('|', 1)
        out[(f.strip(), text.strip())] = l.rstrip('\n')
    return out


def scan(root):
    """(sites, findings): every first-of-many read, and the ones that are neither guarded nor listed."""
    sites, findings = [], []
    base = load_baseline(root)
    for path in sorted(glob.glob(os.path.join(root, '*.py')) + glob.glob(os.path.join(root, '*.sh'))):
        if os.path.basename(path) in (os.path.basename(__file__),):
            continue
        try:
            lines = open(path, errors='replace').read().splitlines()
        except OSError:
            continue
        rel = os.path.relpath(path, root)
        doc = doc_lines(path)          # a docstring that explains the defect is not a site
        for n, line in enumerate(lines):
            if (n + 1) in doc or line.lstrip().startswith('#'):
                continue
            pat = PY_PAT if path.endswith('.py') else SH_PAT
            if not pat.search(line):
                continue
            if not path.endswith('.py'):
                # a listing that names one exact path cannot have a second candidate, and a listing piped through tr only
                # reformats it: neither is a choice between files. A directory listing with -t IS a choice, but its intent
                # is the newest, and that is recorded on the baseline where it appears.
                seg = line.split('|')[0]
                if '*' not in seg and '?' not in seg and '-t' not in seg:
                    continue
            where = '%s:%d' % (rel, n + 1)
            sites.append((rel, line.strip()))
            near = '\n'.join(lines[max(0, n - WINDOW):n + WINDOW + 1])
            if GUARD.search(near) or (rel, line.strip()) in base:
                continue
            findings.append((where, line.strip()[:110]))
    for key in sorted(k for k in base if k not in set(sites)):
        findings.append(('%s|%s' % key,
                         'is on the baseline but no longer a first-of-many read: take the line out'))
    return sites, findings


def self_test():
    root = tempfile.mkdtemp()
    cases = []

    def build(files):
        shutil.rmtree(root)
        os.makedirs(root)
        for name, body in files.items():
            with open(os.path.join(root, name), 'w') as f:
                f.write(body)
        return scan(root)

    sites, bad = build({'a.py': 'x = glob.glob("*.md")[0]\n'})
    cases.append(([b[0] for b in bad] == ['a.py:1'], 'an unguarded first-of-many read is named (%r)' % (bad,)))

    sites, bad = build({'a.py': 'found = glob.glob("*.md")\nif len(found) > 1:\n    raise SystemExit("refuse")\nx = found[0]\n'})
    cases.append((bad == [], 'a guarded read is not a finding (%r)' % (bad,)))

    sites, bad = build({'a.py': 'x = glob.glob("*.md")[0]\n', BASELINE: 'a.py|x = glob.glob("*.md")[0]   # the first is the intent here\n'})
    cases.append((bad == [], 'a listed read is debt, not a finding (%r)' % (bad,)))

    sites, bad = build({'a.py': 'y = 1\n', BASELINE: 'a.py|x = glob.glob("*.md")[0]\n'})
    cases.append((len(bad) == 1 and 'no longer' in bad[0][1] and 'a.py|' in bad[0][0],
                  'a listed site that is gone is reported, so the list only shrinks (%r)' % (bad,)))

    # THE PROPERTY THE KEY EXISTS FOR: inserting lines above a listed read must not stale its entry. On 2026-12-11 a
    # 30-line insertion into run_f01_f22.sh did exactly that to a line-number key, and the check reddened over an edit
    # that changed neither read.
    sites, bad = build({'a.py': '# a new comment\n\nimport os\n\nx = glob.glob("*.md")[0]\n',
                        BASELINE: 'a.py|x = glob.glob("*.md")[0]   # the first is the intent here\n'})
    cases.append((bad == [] and len(sites) == 1, 'a line inserted above a listed read does not stale it (%r)' % (bad,)))

    sites, bad = build({'a.sh': 'src=$(ls -d "$HOME"/.android/avd/*.avd | head -1)\n'})
    cases.append(([b[0] for b in bad] == ['a.sh:1'], 'the shell form is caught too (%r)' % (bad,)))

    shutil.rmtree(root)
    n = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        n += 0 if ok else 1
    print('first_of_many_check self-test: %d passed, %d failed' % (len(cases) - n, n))
    return 1 if n else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = 'tools/qa'
    if '--scripts' in argv:
        root = argv[argv.index('--scripts') + 1]
    sites, bad = scan(root)
    print('first-of-many reads: %d site(s), %d on the baseline' % (len(sites), len(load_baseline(root))))
    if not bad:
        print('first of many: every read is guarded or listed')
        return 0
    for key, why in bad:
        print('%s: %s' % (key, why))
    print('first of many: %d finding(s)' % len(bad))
    return 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
