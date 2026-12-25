#!/usr/bin/env python3
"""Every control-matrix leg must have a subject: a script that exists, rows that script really declares.

WHY THIS EXISTS
  tools/qa/control_matrix.py carried a leg whose script was not in the tree at all:
  ('r03_tab_rows.sh', '', '', '', 'kp-r03-tab-rows', 'rows:R03-TABRENAME=PASS,...'). There is no r03 script anywhere,
  so the leg could not run, and its four named rows - three PASS, one MANUAL - were coverage the matrix claimed and
  nothing produced. The matrix's own check() validates what a leg SAYS (the expect parses, a mutation leg names a
  FAIL) and never looks at whether the thing it is about exists.

  A leg that names a missing subject is the exact defect the whole row-counting exercise was about: a number that
  reads like coverage with nothing behind it. So this checks the two things a leg cannot state for itself:
    1. the script the leg names is in the tree, and a mutation leg's patch is in the tree,
    2. every row id a named-form leg states is declared BY THAT SCRIPT.

  Instance-scoped entries are checked too. A leg written for another instance is skipped at dispatch, which is
  exactly how the r03 leg stayed invisible: skipping means it never ran, not that it is somebody else's problem.

Usage:
  control_legs_check.py            check the real matrix, exit 1 on any defect
  control_legs_check.py --self-test   fixtures with known answers
"""
import datetime
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import control_matrix as cm  # noqa: E402
import doc_rows_check as d  # noqa: E402  one reader of a declaration, not two

ROWS = re.compile(r'^rows:(.*)$')
BASELINE = os.path.join(HERE, 'mutation_patch_baseline.txt')
COVERAGE = os.path.join(HERE, 'control_coverage_baseline.txt')


sys.path.insert(0, HERE)
import rule_mutation as rm  # one parser for the rule declarations, not a second copy


def named_ids(spec):
    """The row ids a named-form expect states, in order. Raises ValueError on a form it cannot read."""
    m = ROWS.match(spec)
    if not m:
        return []
    out = []
    for part in m.group(1).split(','):
        if '=' not in part:
            raise ValueError('%r is not ID=STATUS' % part)
        rid = part.split('=')[0].strip()
        if not rid:
            raise ValueError('an empty row id in %r' % part)
        out.append(rid)
    return out


def check(entries, exists, declared, applies=None, rules=None):
    """Defects as sentences. exists(path)->bool, declared(script)->set of ids that script declares,
    applies(path)->None when the patch still applies to this tree, or the reason it does not."""
    bad = []
    for s, p, g, w, r, x in entries:
        leg = '%s (%s%s)' % (s, p or 'no mutation', ', instance %s' % r if r else '')
        # A UNIT-TEST LEG'S SUBJECT IS A CLASS, NOT A ROW SCRIPT. unit:<fully.qualified.Class> is run by
        # unit_test_rule_leg.py, which asserts both directions on that one class in a single run, so the population is the
        # class itself and there are no row ids to look up in ROW_INDEX. What this file can still check is that the class
        # is in the tree: a leg naming a class that does not exist would run nothing and abstain forever.
        if s.startswith('unit:'):
            cls = s[5:]
            rel = cls.replace('.', '/') + '.kt'
            if not (exists(os.path.join('app', 'src', 'test', 'kotlin', rel))
                    or exists(os.path.join('app', 'src', 'test', 'java', rel))):
                bad.append('%s names a test class that is not in the tree' % leg)
                continue
        elif not exists(s):
            bad.append('%s names a script that is not in the tree' % leg)
            continue
        # A MUTATION FIELD IS A SPEC: rule:<name> or patch:<path>, and a bare path is a patch, so the 48 entries written
        # before rules existed mean what they always meant. A rule is not a file, so the two checks below - is it in the
        # tree, does it still apply - are the patch's, and the rule's own two are in rule_defects().
        if p.startswith('rule:'):
            if p[5:] not in (rules or {}):
                bad.append('%s names mutation rule %r, which mutation_rules.txt does not declare' % (leg, p[5:]))
        elif p and not exists(p):
            bad.append('%s names a mutation patch that is not in the tree' % leg)
        elif p and applies is not None:
            # A PATCH IN THE TREE IS NOT A PATCH THAT APPLIES. bracket-off-target.patch sat in tools/qa/mutations
            # against a jumpTarget that has since been rewritten, so its first dispatch died at "patch does not apply"
            # and the leg never ran a row - 40 minutes of runner to discover a context line. Nothing checked this: the
            # rule above stops at whether the file exists.
            why = applies(p)
            if why:
                bad.append('%s names a mutation patch that no longer applies to this tree: %s' % (leg, why))
        if s.startswith('unit:'):
            continue
        try:
            ids = named_ids(x or '')
        except ValueError as e:
            bad.append('%s states an expect this check cannot read: %s' % (leg, e))
            continue
        have = declared(s)
        for rid in ids:
            if rid.endswith('*'):
                if not any(k.startswith(rid[:-1]) for k in have):
                    bad.append('%s names %s and %s declares no row with that prefix' % (leg, rid, s))
                continue
            if rid not in have:
                bad.append('%s names %s, which %s does not declare' % (leg, rid, s))
    return bad


def rule_defects(rules, entries):
    """The two requirements a declared rule must satisfy, both mandatory and neither exemptible.

    1. its pattern still matches at least one line under its root - a rule about a construct that has left the tree is a
       stale claim, and a stale claim that passes is the silence this whole file exists to end;
    2. at least one leg applies it - a rule no leg applies is a mutation nobody runs, which is the same defect one level
       up from a patch no leg applies.
    There is deliberately no "waiting" state: a declaration with no consumer is a red, not a note, because a note is how
    a check stays green forever while saying it is waiting for something.
    """
    bad = []
    applied = set()
    for _s, p, _g, _w, _r, _x in entries:
        if p.startswith('rule:'):
            applied.add(p[5:])
    for name, (pattern, _replacement, root) in sorted(rules.items()):
        hits = 0
        for path in rm.walk(os.path.join(rm.ROOT, root)):
            try:
                hits += len(pattern.findall(open(path, encoding='utf-8').read()))
            except (UnicodeDecodeError, OSError):
                continue
        if not hits:
            bad.append('rule %r matches nothing under %r, so the declaration describes a tree that is not here'
                       % (name, root or 'the whole tree'))
        if name not in applied:
            bad.append('rule %r is declared and no leg applies it, so nothing runs that mutation' % name)
    return bad


def load_coverage(path=COVERAGE):
    """{script: (declared ids, allowance date)} from control_coverage_baseline.txt, and its ratchet start.

    The file answers the one question this check never asked: does every script that declares row ids have a leg that
    tries to break it? It is a list of the ones that do not, with a date on each, because the alternative measured on
    2026-12-25 was 88 of 110 scripts - a red on 88 subjects is wallpaper, and a green with no list is the silence the
    list exists to end.
    """
    out, start = {}, None
    if not os.path.exists(path):
        return out, start
    for line in open(path, encoding='utf-8'):
        line = line.rstrip('\n')
        if line.startswith('#'):
            m = re.search(r'ratchet:\s*start\s+(\S+)\s+scripts\s+(\d+)', line)
            if m:
                start = (m.group(1), int(m.group(2)))
            continue
        body = line.split('#')[0].strip()
        if not body:
            continue
        parts = body.split()
        if len(parts) < 2 or not parts[1].isdigit():
            continue
        m = re.search(r'Allowance until (\d{4}-\d{2}-\d{2})', line)
        out[parts[0]] = (int(parts[1]), m.group(1) if m else '')
    return out, start


def coverage_defects(declared_by_script, entries, baseline, start=None, today=None):
    """The row scripts no leg runs, and the entries that stopped being true.

    A leg is an entry naming a row script; unit:<class> legs are not row legs and are skipped. The rules are the list's
    own: an unlisted script with ids is a defect, a listed script with a leg is stale, a count that disagrees is a
    defect, an expired allowance is a defect, and the list may never grow past its recorded start.
    """
    bad = []
    leged = set()
    for e in entries:
        if not e[0].startswith('unit:'):
            leged.add(e[0])
    today = today or datetime.date.today().isoformat()
    for script, ids in sorted(declared_by_script.items()):
        if not ids or script in leged:
            continue
        if script not in baseline:
            bad.append('%s declares %d row id(s) and no leg runs it, and it is not in control_coverage_baseline.txt - '
                       'a row script outside the mutation mechanism is a green with no way to be red'
                       % (script, len(ids)))
    for script, (count, until) in sorted(baseline.items()):
        if script in leged:
            bad.append('%s has a leg now and is still listed in control_coverage_baseline.txt - the list may only '
                       'shrink, so delete the line' % script)
            continue
        if script not in declared_by_script:
            bad.append('%s is listed in control_coverage_baseline.txt and declares no row ids - the entry describes a '
                       'script that is not here any more' % script)
            continue
        have = len(declared_by_script[script])
        if have != count:
            bad.append('%s is listed as %d row id(s) and declares %d - the entry describes a different script'
                       % (script, count, have))
        if until and until < today:
            bad.append('%s: the allowance ran out on %s and the script still has no leg' % (script, until))
    if start and len(baseline) > start[1]:
        bad.append('control_coverage_baseline.txt holds %d entries against a recorded start of %d on %s - the list '
                   'may only shrink' % (len(baseline), start[1], start[0]))
    return bad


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

    def declared(script):
        return {'A1', 'A2'} if script == 'a.sh' else set()

    exists = lambda p: p in ('a.sh', 'tools/qa/mutations/x.patch')
    ck('a leg with a real script and real rows', 0,
       len(check([('a.sh', '', '', '', '', 'rows:A1=PASS,A2=MANUAL')], exists, declared)))
    ck('a leg naming a script that does not exist', 1,
       len(check([('gone.sh', '', '', '', '', 'rows:A1=PASS')], exists, declared)))
    ck('a leg naming a row its script does not declare', 1,
       len(check([('a.sh', '', '', '', '', 'rows:A1=PASS,B9=FAIL')], exists, declared)))
    ck('a leg naming a missing mutation patch', 1,
       len(check([('a.sh', 'tools/qa/mutations/nope.patch', '', '', '', 'green:1')], exists, declared)))
    ck('an instance-scoped leg is checked too', 1,
       len(check([('gone.sh', '', '', '', 'kp-old', 'rows:A1=PASS')], exists, declared)))
    ck('a prefix names a family', 0,
       len(check([('a.sh', '', '', '', '', 'rows:A*=PASS')], exists, declared)))
    applies_ok = lambda p: None
    applies_bad = lambda p: 'error: patch failed: app/X.kt:93'
    ck('a patch that still applies is clean', 0,
       len(check([('a.sh', 'tools/qa/mutations/x.patch', 'G=1', '', '', 'red:1')], exists, declared, applies_ok)))
    ck('a patch that no longer applies is a defect, named', 1,
       len(check([('a.sh', 'tools/qa/mutations/x.patch', 'G=1', '', '', 'red:1')], exists, declared, applies_bad)))
    disk = ['tools/qa/mutations/x.patch', 'tools/qa/mutations/y.patch']
    ck('a stale patch on no known-stale line is a defect', 1,
       len(baseline_defects(disk, [('tools/qa/mutations/y.patch', 'moved')], {})))
    ck('a stale patch named in the baseline is tolerated and not a defect', 0,
       len(baseline_defects(disk, [('tools/qa/mutations/y.patch', 'moved')], {'tools/qa/mutations/y.patch': 'moved'})))
    ck('a known-stale line whose patch applies now is a defect, so the list can only shrink', 1,
       len(baseline_defects(disk, [], {'tools/qa/mutations/y.patch': 'moved'})))
    ck('a known-stale line naming a patch that is not on disk is a defect', 1,
       len(baseline_defects(disk, [], {'tools/qa/mutations/gone.patch': 'moved'})))
    # THE RULE WALK IS PROVEN ON A SYNTHETIC RULE, not on logtag. logtag is the reason the walk exists, but a self-test
    # that needs logtag to be present stops proving anything the day logtag is retired, and then the two requirements
    # would be exercised by nothing at all.
    real = re.compile(r'\bdef \b')
    empty = re.compile(r'\bzzzz_nothing_here_zzzz\b')
    entry = ('a.sh', 'rule:synth', '', '', '', 'red:1')
    ck('a rule with a match and a leg has no defect', [],
       rule_defects({'synth': (real, 'x', 'tools/qa')}, [entry]))
    ck('a rule whose pattern matches nothing is a red', 1,
       len(rule_defects({'synth': (empty, 'x', 'tools/qa')}, [entry])))
    ck('a rule no leg applies is a red', 1,
       len(rule_defects({'synth': (real, 'x', 'tools/qa')}, [('a.sh', 'patch:x.patch', '', '', '', 'red:1')])))
    ck('both requirements fire on one rule', 2,
       len(rule_defects({'synth': (empty, 'x', 'tools/qa')}, [])))
    # THE COVERAGE RULE. Each case is one way the list can lie: a script outside it, an entry whose script has a leg, a
    # count that moved, a date that passed, and a list that grew past its start.
    pop = {'a.sh': {'A1', 'A2'}, 'b.sh': {'B1'}}
    one = [('a.sh', '', '', '', '', 'rows:A1=PASS')]
    ck('a script with ids, no leg and no entry is a defect', 1,
       len(coverage_defects(pop, one, {}, today='2026-12-25')))
    ck('a script with ids, no leg and a dated entry is clean', 0,
       len(coverage_defects(pop, one, {'b.sh': (1, '2027-01-31')}, today='2026-12-25')))
    ck('an entry whose script has a leg now is stale', 1,
       len(coverage_defects(pop, one, {'a.sh': (2, '2027-01-31'), 'b.sh': (1, '2027-01-31')}, today='2026-12-25')))
    ck('an entry whose count moved is a defect', 1,
       len(coverage_defects(pop, one, {'b.sh': (9, '2027-01-31')}, today='2026-12-25')))
    ck('an entry whose date passed is a defect', 1,
       len(coverage_defects(pop, one, {'b.sh': (1, '2026-12-01')}, today='2026-12-25')))
    ck('a list that grew past its recorded start is a defect', 1,
       len(coverage_defects(pop, one, {'b.sh': (1, '2027-01-31')}, start=('2026-12-25', 0), today='2026-12-25')))
    print('self-test: %d passed, %d failed' % (ok, fail))
    return 0 if fail == 0 else 1


def main():
    rows, _, _ = d.script_rows(HERE)
    by_script = {}
    for rid, decls in rows.items():
        for decl in decls:
            by_script.setdefault(decl['script'], set()).add(rid)

    def exists(path):
        # A script is named relative to tools/qa; a mutation patch is named relative to the repo root.
        return (os.path.exists(os.path.join(HERE, path))
                or os.path.exists(os.path.join(HERE, '..', '..', path)))

    def declared(script):
        return by_script.get(script, set())

    def applies(path):
        """None when the patch applies to this tree, else git's own first complaint."""
        root = os.path.dirname(os.path.dirname(HERE))
        r = subprocess.run(['git', '-C', root, 'apply', '--check', path],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if r.returncode == 0:
            return None
        out = [l for l in r.stdout.decode('utf-8', 'replace').splitlines() if l.strip()]
        return out[0] if out else 'git apply --check failed with no output'

    bad = check(cm.entries(), exists, declared, applies, rules=rm.load_rules())
    cov, cov_start = load_coverage()
    cov_bad = coverage_defects(by_script, cm.entries(), cov, cov_start)
    bad.extend(cov_bad)
    for b in bad:
        print('  ' + b)
    if bad:
        print('control legs: %d defect(s) in %d entries' % (len(bad), len(cm.entries())))
        return 1
    print('control legs: %d entries, every subject present, every named row declared by it, and every named patch still '
          'applies' % len(cm.entries()))
    # AND EVERY DECLARED RULE HAS A POPULATION AND A CONSUMER. A rule is cheaper to declare than a patch, so the thing
    # that keeps it honest is not its own file but these two sentences.
    rbad = rule_defects(rm.load_rules(), cm.entries())
    for b in rbad:
        print('  ' + b)
    if rbad:
        print('control legs: %d defect(s) in the mutation rules' % len(rbad))
        return 1
    print('control legs: %d declared rule(s), each matching the tree and applied by a leg' % len(rm.load_rules()))
    # THE COVERAGE LINE. A count of legs says nothing about which scripts have none, and that gap is how run_f01_f22.sh
    # carried 19 of the bar's ids outside the mechanism while this check stayed green.
    print('control legs: %d script(s) declare row ids; %d have a leg, %d are carried with a dated entry in %s'
          % (len(by_script), len(by_script) - len(cov), len(cov), os.path.basename(COVERAGE)))
    # AND THE PATCHES NO LEG NAMES, BECAUSE ROT DOES NOT NEED A LEG TO HAPPEN. The rule above only reaches the patches an
    # entry names, and on 2026-12-16 that was 10 of 29: measuring the other 19 by hand found SEVEN that no longer apply
    # (esc-keeps-cursors, f9-off, logtag-off, split-focus-off, view-log-off against lines that moved, and go-scope-wrong
    # and statusline-off against Languages.kt, which is not in the tree at all). A patch no leg APPLIES is not checked by
    # anything, and the next person to write a leg for one of them inherits the rot and spends a 40-minute dispatch
    # discovering it - which is exactly how bracket-off-target.patch was found. (No leg applies them, which is not the same
    # as no script naming them: closure_redcheck.sh names logtag-off, statusline-off and view-log-off in its echo lines and
    # debug_row_selftest.sh:36 uses f9-off as a case name. Those are prose references, and a sentence that called them "no
    # leg names" would have a reader conclude the legs are dead.)
    #
    # THE KNOWN-STALE LIST IS DEBT, THE SAME SHAPE AS helper_targets_baseline.txt: a patch may be named there with the
    # reason it is stale, the list can only shrink (an entry that now applies is a stale entry and reds), and a stale
    # patch that is on neither list is a defect. It is a baseline rather than seven repairs because each repair needs the
    # source it patches to be read and the mutation re-expressed against it - seven items, not one - and because a list
    # with names on it is the thing that keeps the eighth from appearing quietly.
    mdir = os.path.join(HERE, 'mutations')
    on_disk = sorted('tools/qa/mutations/' + n for n in os.listdir(mdir) if n.endswith('.patch')) if os.path.isdir(mdir) else []
    known = known_stale()
    stale = [(p, applies(p)) for p in on_disk]
    stale = [(p, w) for p, w in stale if w]
    defects = baseline_defects(on_disk, stale, known)
    print('control legs: %d of %d patch(es) in tools/qa/mutations apply to this tree; %d known-stale, named in %s'
          % (len(on_disk) - len(stale), len(on_disk), len(known), os.path.basename(BASELINE)))
    for p, why in stale:
        if p in known:
            print('  known-stale  %-34s %s' % (os.path.basename(p), known[p]))
    for msg in defects:
        print('  RED ' + msg)
    if defects:
        print('control legs: %d defect(s) in the mutation patches' % len(defects))
        return 1
    return 0


def baseline_defects(on_disk, stale, known):
    """Defects in the known-stale baseline and in the patches it does not cover. Pure, so both directions can be tested.

    on_disk: every patch path; stale: [(path, why)] the ones that do not apply; known: {path: reason}.
    """
    out = []
    for p, why in stale:
        if p not in known:
            out.append('%s no longer applies to this tree and is on no known-stale line: %s' % (p, why))
    for p in sorted(known):
        if p not in on_disk:
            out.append('%s is on a known-stale line and is not in tools/qa/mutations' % p)
        elif all(p != q for q, _w in stale):
            out.append('%s is on a known-stale line and applies now: delete the line' % p)
    return out


def known_stale():
    """{path: reason} from the known-stale baseline: a patch that does not apply, with the reason it is tolerated."""
    out = {}
    if not os.path.exists(BASELINE):
        return out
    for line in open(BASELINE, encoding='utf-8'):
        line = line.rstrip('\n')
        if not line.strip() or line.lstrip().startswith('#'):
            continue
        path, _, reason = line.partition('\t')
        if path.strip():
            out[path.strip()] = reason.strip() or '(no reason given)'
    return out


if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    sys.exit(main())
