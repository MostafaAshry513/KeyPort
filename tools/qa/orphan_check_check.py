#!/usr/bin/env python3
"""A check under tools/qa that nothing runs.

WHY THIS EXISTS
    Two lists decide whether this tree is measured: the scripts that exist under tools/qa, and the subjects registered
    in host_all.CHECKS. Nothing compared them, and in one evening the gap cost three discoveries:

      lib_entries_check.py   a real check whose only registered subject is its own --self-test, so the "moves N gate
                             entries" rule was enforced by the precommit hook and by nothing the gate runs. Three
                             commits went into main without that line and were found afterwards.
      declaration_check.py   a registered subject that a lane's hand-written list of gate subjects did not include, so a
                             patch that lane called green redded on landing.

    A check nobody runs and a check nobody knows is registered are the same defect: the number a green prints is a
    population, and a population nobody maintains is a claim.

WHAT IT REFUSES
    A script under tools/qa that is executable on its own - a `__main__` in python, a `set -e`/`set -u` at the start of a
    shell file - and that host_all.CHECKS does not run as itself, and that no rule in tools/qa/subject_rules.txt covers.

    RUNNING AS ITSELF IS THE TEST, NOT BEING MENTIONED. An entry whose arguments carry `--self-test` runs the check's
    fixtures, not the check: it proves the instrument can fire, not that it fires on this tree. `lib_entries_check.py`
    is registered exactly that way, which is why it is the case this file was written against.

WHY A RULE TABLE AND NOT ONE LINE PER SCRIPT
    The exemption has to carry a reason a human reads at review, and 118 lines of per-script prose is a file nobody
    reads - which is the same failure one level down. A rule is `<glob>: <reason>` and the reason has to be prose about
    why that whole kind of file is not a host subject. A file matching no rule is a finding, so a new check cannot be
    added silently; a new KIND of file has to be described before it is exempt.

HOW TO READ A HIT, WHICH IS THE INSTRUCTION TO THE NEXT READER
    Each hit says which registry line it compared against, so a false hit is dismissed in one look. The two legitimate
    answers are: register it as a subject in host_all.CHECKS (if it can run here and its red would mean something), or
    add a rule to subject_rules.txt with a reason (if this kind of file cannot run here at all). Deleting the check is
    not one of them.

WHAT IT DOES NOT CATCH, so its count is read as a floor
    A check registered with a mode that never fires (an entry whose flags make it read nothing), a subject listed in
    GATE.md but absent from the registry, and a check that lives outside tools/qa. Those are silent here.

USAGE
    tools/qa/orphan_check_check.py            list the checks nothing runs (exit 0)
    tools/qa/orphan_check_check.py --fail     exit 1 when any exists
    tools/qa/orphan_check_check.py --self-test prove it reds on each shape and stays quiet on the rules
"""
import fnmatch
import glob
import os
import re
import sys

HOST_ALL = os.path.join('tools', 'qa', 'host_all.py')
RULES = os.path.join('tools', 'qa', 'subject_rules.txt')
QA = os.path.join('tools', 'qa')

# A SUBJECT ENTRY: a tuple in CHECKS whose argv names a script under tools/qa. The flags matter: `--self-test` means the
# entry runs the check's fixtures, not the check.
ENTRY = re.compile(r"\(\s*'[^']*'\s*,\s*\[(?P<argv>[^\]]*)\]", re.S)
SELF_TEST = '--self-test'


def registered(body):
    """(runs itself: set, self-test only: set) of script names from host_all's CHECKS."""
    full, selftest = set(), set()
    for m in ENTRY.finditer(body):
        argv = m.group('argv')
        names = re.findall(r"'tools/qa/([A-Za-z0-9_.-]+)'", argv)
        for n in names:
            (selftest if SELF_TEST in argv else full).add(n)
    return full, selftest


def population(root='.'):
    """Every script under tools/qa that can be run on its own: a python __main__, or a shell that sets -e/-u."""
    out = []
    for p in sorted(glob.glob(os.path.join(root, QA, '*.py'))) + sorted(glob.glob(os.path.join(root, QA, '*.sh'))):
        try:
            body = open(p, encoding='utf-8', errors='replace').read()
        except OSError:
            continue
        if p.endswith('.py') and '__main__' not in body:
            continue
        if p.endswith('.sh') and not re.search(r'^set -[eu]', body, re.M):
            continue
        out.append(os.path.basename(p))
    return out


def rules(root='.'):
    """[(glob, reason)] from subject_rules.txt. A rule with no prose reason is not a rule."""
    path = os.path.join(root, RULES)
    out = []
    if not os.path.exists(path):
        return out
    for line in open(path, encoding='utf-8'):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        if ':' not in line:
            continue
        pat, reason = line.split(':', 1)
        if len(reason.split()) < 6:
            continue            # a flag, not a reason: the site stays a finding
        out.append((pat.strip(), reason.strip()))
    return out


def findings(root='.'):
    """[(script, why, registry line)] for checks that nothing runs and nothing explains."""
    body = open(os.path.join(root, HOST_ALL), encoding='utf-8', errors='replace').read()
    full, selftest = registered(body)
    rs = rules(root)
    out = []
    for name in population(root):
        if name in full:
            continue
        if any(fnmatch.fnmatch(name, pat) for pat, _r in rs):
            continue
        if name in selftest:
            why = ('registered only as its --self-test, so the gate proves it can fire and never runs it on this tree '
                   '(host_all.py entry: [%s, --self-test])' % name)
        else:
            why = 'no host_all.CHECKS entry runs it, and no rule in subject_rules.txt covers it'
        out.append((name, why, 'host_all.CHECKS has %d subject(s) that run a script as itself' % len(full)))
    return out


def report(hits):
    for name, why, line in hits:
        print('tools/qa/%s: %s; compared against %s' % (name, why, line))
    print('orphan check: %d executable script(s) under tools/qa that nothing runs' % len(hits))


def _fixtures():
    host = ("CHECKS = [\n"
            "    ('a subject', [PY, 'tools/qa/runs.sh'], {}),\n"
            "    ('its self-test', [PY, 'tools/qa/selftest_only.py', '--self-test'], {}),\n"
            "]\n")
    return {
        # THE DEFECT: a check nothing runs.
        'unregistered_check': (host, '', 'orphan.py', '#!/usr/bin/env python3\nif __name__ == "__main__":\n    pass\n', 1),
        # THE SAME DEFECT ONE LEVEL IN: registered only as its fixtures.
        'self_test_only': (host, '', 'selftest_only.py', '#!/usr/bin/env python3\nif __name__ == "__main__":\n    pass\n', 1),
        # A SUBJECT IS QUIET.
        'registered_subject': (host, '', 'runs.sh', '#!/bin/sh\nset -eu\necho hi\n', 0),
        # A RULE WITH A REASON IS QUIET, AND THAT IS HOW A WHOLE KIND OF FILE IS EXEMPT.
        'covered_by_a_rule': (host, 'x_rows.sh: a device row script, it needs an emulator and runs in a workflow job\n',
                              'x_rows.sh', '#!/bin/sh\nset -eu\necho hi\n', 0),
        # A RULE WITHOUT A REASON IS NOT A RULE, and this case is what keeps the exemption honest.
        'rule_without_a_reason': (host, 'x_rows.sh: not a subject\n', 'x_rows.sh', '#!/bin/sh\nset -eu\necho hi\n', 1),
        # NOT EXECUTABLE ON ITS OWN IS NOT THE POPULATION: a lib or an include is not a check.
        'a_library': (host, '', 'lib.py', 'def f():\n    return 1\n', 0),
    }


def self_test():
    import shutil
    import tempfile
    fails = 0
    for name, (host, rule_text, fname, body, want) in _fixtures().items():
        d = tempfile.mkdtemp()
        try:
            os.makedirs(os.path.join(d, QA))
            open(os.path.join(d, HOST_ALL), 'w').write(host)
            if rule_text:
                open(os.path.join(d, RULES), 'w').write(rule_text)
            open(os.path.join(d, QA, fname), 'w').write(body)
            got = len(findings(d))
            if got != want:
                print('self-test %s: expected %d, got %d' % (name, want, got))
                fails += 1
        finally:
            shutil.rmtree(d)
    print('orphan check self-test: %d case(s) failed' % fails)
    return 0 if fails == 0 else 1


def main(argv):
    if '--self-test' in argv[1:]:
        return self_test()
    hits = findings('.')
    report(hits)
    return 1 if ('--fail' in argv[1:] and hits) else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
