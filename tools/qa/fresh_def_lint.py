#!/usr/bin/env python3
"""One fresh(), one cold start, and a member comment that describes the member.

WHY THIS EXISTS
  kp-178 moved the cold start into lib/ready.inc.sh and converted twelve members. Forty files still carry their own copy,
  and a member that keeps its own copy silently overrides the include - the include's fresh() is never called, the row
  keeps returning 0 on a cold start that never arrived, and the change looks landed. The count in kp-178's message is a
  reading on the day it was cut; this is the check that keeps it true.

  The second half is the same defect one level up. kp-161's include line said "row_flatten(), res(), resm()" in files
  that define their own res() and resm() after the source line, so the comment described a file that does not exist -
  and the next person to add a member copies the comment, not the behaviour. The kp-165 batch was supposed to correct
  two of those and landed without either, which is why a comment is now checked rather than trusted.

WHAT IT REFUSES
  1. A fresh() definition outside lib/ready.inc.sh, unless the file is a named entry in fresh_def_baseline.txt. The
     baseline is debt with a name and a line, and the list may only shrink: an entry whose file no longer defines
     fresh() reds until the entry is deleted, so "converted" cannot be claimed without removing the debt.
  2. A source line for a lib whose comment - trailing, or the comment line immediately after it - names a helper that
     the file defines itself LATER in the file. That is a comment claiming something the file does not do.
  3. A script that CALLS fresh() with no definition reachable from it - not its own, not one from a lib it sources, and
     not one from a lib that lib sources. Rules 1 and 2 cannot see this one: a file with neither a definition nor an
     include is green on both, and its fresh() calls are "fresh: command not found" the moment it runs. Eight members
     of the kp-184..kp-197 conversion series were cut exactly that way, and the shrink looked landed for all eight.

  It does not judge whether a member's own res() is right. It judges whether the file says what it does.

USAGE
  python3 tools/qa/fresh_def_lint.py              check the tree
  python3 tools/qa/fresh_def_lint.py --self-test  prove each rule reds on a fixture and greens when it should
"""
import datetime
import os
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from control_assert import allowance_until  # noqa: E402  - the row allowances' own date rule, not a second copy of it

HERE = os.path.dirname(os.path.abspath(__file__))
LIB = 'lib/ready.inc.sh'
BASELINE = os.path.join(HERE, 'fresh_def_baseline.txt')
DEF = re.compile(r'^\s*fresh\s*\(\)\s*\{')
# A STUB IS NOT A COLD START. A host fixture that sources a rows script with no device stubs fresh() out - 
# f19_dumpfail_selftest.sh writes `fresh() { :; }` into a generated harness - and that line is the opposite of the defect
# this lint exists for: it cannot return a wrong 0 because it runs nothing. Counting it as debt would put a line in the
# baseline that can never be deleted, and a list that cannot shrink is a list that becomes permanent.
STUB = re.compile(r'^\s*fresh\s*\(\)\s*\{\s*:?\s*;?\s*\}\s*$')
SRC = re.compile(r'^\.\s+.*?(lib/[\w.]+\.inc\.sh)"?(.*)$')
# Any include, not only a lib/ one: a script can reach the cold start through another script's include (f19_pair_rows.sh
# sources f19_pair.inc.sh), and a reachability check that follows only lib/ would call that unresolved.
INC = re.compile(r'^\s*\.\s+.*?([\w./${}-]+\.(?:inc\.)?sh)')
# The assignment that makes a variable this file's own directory: `HERE=$(cd "$(dirname "$0")" && pwd)` or `D=$(dirname $0)`.
VAR = re.compile(r'^\s*(\w+)\s*=')
# A CALL IS A COMMAND, IN COMMAND POSITION: the start of a line, after a separator, after then/do/else/{ or at the start of
# a command substitution. `grep -q fresh "$F"` is an argument, not a call, and a rule that cannot tell the difference
# reds on prose and on a fixture's own assertions.
# `!` IS A SEPARATOR TOO. paste_rows.sh writes `elif ! fresh clear; then`, and a rule that does not know about `!` reads
# that as no call at all - a false green in the one direction this rule exists to catch.
CALL = re.compile(r'(?:^|;|&&|\|\||!|\bthen\b|\bdo\b|\belse\b|\{|\()\s*fresh(?:\s|$|;|\)|&&|\|\|)')
QUOTED = re.compile(r"'[^']*'|\"[^\"]*\"")
HELPER = re.compile(r'\b([a-z_][a-z0-9_]*)\(\)')
NAMEDEF = re.compile(r'^\s*([a-z_][a-z0-9_]*)\s*\(\)\s*\{')

# THE NARROWING IS A SWITCH SO THE SELF-TEST CAN TURN IT OFF. A case that only passes with the rule in place proves
# nothing about the rule; the control below flips this and requires the same fixture to red again.
NARROW_CLAIMS = True


def claim_names(clause):
    """The names in a clause that is a CLAIM, or [] when the clause is prose.

    A claim is names and commas: "row_flatten(), res(), resm()". A sentence is not a claim even when it has name()s in it -
    "row_cells.inc.sh's tapt_effect() calls dump_to(), and its text_attrs.inc.sh calls res()" says what the lib calls, not
    what the include provides - and reading it as a claim reds a file that describes itself correctly, which is the failure
    this file's docstring names: a check that reds on an explanation teaches people to delete the explanation.
    """
    found = HELPER.findall(clause)
    if not found or not NARROW_CLAIMS:
        return found
    rest = re.sub(r'[\s,]', '', HELPER.sub('', clause))
    return found if rest == '' else []


def read(p):
    try:
        return open(p, encoding='utf-8', errors='replace').read().splitlines()
    except OSError:
        return []


def baseline(path=BASELINE):
    out = {}
    for n, line in enumerate(read(path), 1):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        parts = line.split()
        if len(parts) < 2:
            raise SystemExit('%s:%d: an entry is "<file> <line> [fresh|decision]"' % (path, n))
        # A DECISION IS NOT DEBT. A file whose own cold start does something the library must not do - r12_rows.sh writes
        # the two precondition rows after its wait, and a library that writes rows cannot be sourced by a script with a
        # different table - is not a conversion waiting to happen. Marking it `decision` keeps it in this file, where the
        # check reads it, and keeps the debt count honest: the list is short by decision rather than by omission.
        # A DECISION CARRIES A REVIEW-BY DATE, read with the same rule a row allowance uses ("Allowance until
        # YYYY-MM-DD", control_assert.allowance_until). Without one, "by decision" and "by drift" are the same file: a
        # decision nobody has to revisit becomes permanent by silence, which is the thing this list exists to prevent.
        kind = 'decision' if len(parts) > 2 and parts[2] == 'decision' else 'fresh'
        out[parts[0]] = (int(parts[1]) if parts[1].isdigit() else 0, kind,
                         allowance_until(line) if kind == 'decision' else None)
    return out


def decision_problems(entries, today=None):
    """One printable line per decision entry that is not being kept honestly: no review-by date, or a date already past.

    THE DATE IS THE WHOLE DIFFERENCE between a list that is short by decision and one that is short by drift. A decision
    is a judgement someone made and could change their mind about; without a date to look at it again, the entry outlives
    the judgement and starts reading like a rule. The date is read with control_assert.allowance_until, the same rule the
    row allowances use, so "Allowance until YYYY-MM-DD" means one thing in this tree.
    """
    today = today or datetime.date.today()
    out = []
    for f, (_ln, kind, until) in sorted(entries.items()):
        if kind != 'decision':
            continue
        if until is None:
            out.append('%s: a decision entry carries no review-by date - write "Allowance until YYYY-MM-DD" on its line, so '
                       'the decision is revisited instead of becoming permanent by silence' % f)
        elif datetime.date.fromisoformat(until) < today:
            out.append('%s: its decision review-by date %s has passed - re-affirm it with a new date or convert the file; a '
                       'date nobody re-reads is how a decision turns into drift' % (f, until))
    return out


def defs(lines):
    """name -> first line number defining it as a function."""
    out = {}
    for n, line in enumerate(lines, 1):
        m = NAMEDEF.match(line)
        if m and m.group(1) not in out:
            out[m.group(1)] = n
    return out


def code_only(line):
    """The line with quoted strings and a trailing comment removed.

    A word is not a call. r03_tab_rows.sh says "opening a folder on a fresh install" inside a row's evidence string and
    dump_selftest.sh greps for the word in a fixture's output; both were reported as call sites before this existed, and
    a rule that reds on prose teaches people to rename the prose.
    """
    return QUOTED.sub('""', line).split(' #', 1)[0]


def dir_vars(lines):
    """Variable names this file sets from its own directory, so `$HERE/lib/x.sh` can be read as `lib/x.sh`.

    WHY. The include can be written `"$HERE/../lib/ready.inc.sh"` with `HERE=$(cd "$(dirname "$0")" && pwd)` above it,
    which is a correct include that the resolver read as a literal directory called HERE - so a correct line reded as an
    unreachable caller, and the fix at 11:14 was to rewrite the source to suit the lint. A lint that reds on correct
    code teaches the next person to write code for the lint.

    THE PREFIX IS ONLY DROPPED WHEN THE VARIABLE IS THIS FILE'S OWN DIRECTORY. Any other value would make the resolver
    guess a path that does not exist and call it reachable - a false pass, which is the direction that hides a defect.
    A variable set from something else keeps the old behaviour and still reds.
    """
    names = set()
    for line in lines:
        m = VAR.match(line)
        if m and 'dirname' in line:
            names.add(m.group(1))
    return names


def includes(lines):
    """Paths this file sources, resolved relative to it. A path with an unresolved $ in it is not followed."""
    out = []
    dirs = dir_vars(lines)
    for line in lines:
        m = INC.match(line)
        if not m:
            continue
        got = m.group(1).lstrip('/')
        for name in dirs:
            for pre in ('$%s/' % name, '${%s}/' % name, '%s/' % name):
                if got.startswith(pre):
                    got = got[len(pre):]
                    break
        out.append(got)
    return out


def reachable_fresh(p, cache, stack=()):
    """True when fresh() is defined in p or in anything p sources, however deep."""
    if p in cache:
        return cache[p]
    if p in stack or len(stack) > 6 or not os.path.exists(p):
        return False
    lines = read(p)
    if any(DEF.match(l) or STUB.match(l) for l in lines):
        cache[p] = True
        return True
    here = os.path.dirname(p)
    got = any(reachable_fresh(os.path.normpath(os.path.join(here, inc)), cache, stack + (p,))
              for inc in includes(lines))
    cache[p] = got
    return got


def scan(root):
    """Return (violations, stale_baseline). A violation is a printable line."""
    bad, seen, cache = [], set(), {}
    qa = os.path.join(root, 'tools/qa')
    fragments = set()
    for dirpath, dirnames, files in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ('.git', 'build', '.gradle')]
        for f in files:
            if f.endswith('.sh'):
                p = os.path.join(dirpath, f)
                for inc in includes(read(p)):
                    q = os.path.normpath(os.path.join(os.path.dirname(p), inc))
                    fragments.add(os.path.relpath(q, qa))
    bl = os.path.join(root, 'tools/qa/fresh_def_baseline.txt')
    listed = baseline(bl) if os.path.exists(bl) else {}
    bad += decision_problems(listed)
    for dirpath, dirnames, files in os.walk(root):
        dirnames[:] = [d for d in dirnames if d not in ('.git', 'build', '.gradle')]
        for f in sorted(files):
            if not f.endswith('.sh'):
                continue
            p = os.path.join(dirpath, f)
            rel = os.path.relpath(p, os.path.join(root, 'tools/qa'))
            lines = read(p)
            if not lines:
                continue
            d = defs(lines)
            stub = any(STUB.match(l) for l in lines)
            if 'fresh' in d and not rel.endswith(LIB) and not stub:
                if rel in listed:
                    seen.add(rel)
                else:
                    bad.append('%s:%d: defines its own fresh() - lib/ready.inc.sh owns the cold start (kp-178); '
                               'either source it or add a named entry to fresh_def_baseline.txt' % (rel, d['fresh']))
            # Rule 3: a call with nothing behind it. Its own definition or a stub counts, and so does anything the
            # file reaches through an include - the question is only whether the name exists when the line runs.
            if rel not in fragments and not reachable_fresh(p, cache):
                for n, line in enumerate(lines, 1):
                    if line.lstrip().startswith('#'):
                        continue
                    if CALL.search(code_only(line)):
                        bad.append('%s:%d: calls fresh() but nothing in this file or in what it sources defines it - '
                                   'that call is "fresh: command not found" at runtime; source %s'
                                   % (rel, n, LIB))
                        break
            for n, line in enumerate(lines, 1):
                m = SRC.match(line)
                if not m:
                    continue
                lib, tail = m.group(1), m.group(2)
                # Only the names in the LIST the comment opens with - before the first colon - are a claim about what
                # the include provides. A comment that goes on to say the file keeps its own res() is describing the
                # file correctly, and a check that reds on it would teach people to delete the explanation.
                # THE CLAIM IS THE FIRST CLAUSE, and a clause ends at a ':' OR a ';'. The ':' was there from the start,
                # because a comment names its list and then explains it. The ';' was missing, and a comment with no colon
                # at all - "# row_flatten(), resm(); the asserting rows here call res_guarded(), which is this file's own
                # reader" - had its disclaimer read as part of the claim, so the lint redded a file that describes itself
                # correctly. That is the failure its own docstring warns about: a check that reds on an explanation teaches
                # people to delete the explanation, or to phrase the comment for the parser. A ';' cannot hide a real claim
                # here because a real claim is a list of names and names are separated by commas.
                def first_clause(t):
                    return re.split(r'[:;]', t, 1)[0]

                # A CLAIM IS NAMES AND COMMAS, AND NOTHING ELSE. "row_flatten(), res(), resm()" is a claim about what
                # the include provides. "screen.inc.sh's tapt_effect() calls dump_to()" is a sentence about what the lib
                # calls, and reading it as a claim reds a file that describes itself correctly - the failure this file's
                # docstring names: a check that reds on an explanation teaches people to delete the explanation. So the
                # clause counts only when removing every name() leaves nothing but commas and spaces; a clause carrying a
                # verb, a connective or a possessive is prose, and this rule stays quiet about prose rather than guessing.
                def names(t):
                    if '#' not in t:
                        return []
                    return claim_names(first_clause(t.split('#', 1)[1]))
                claimed = names(tail)
                if not claimed and n < len(lines) and lines[n].lstrip().startswith('#'):
                    claimed = names(lines[n])
                for name in claimed:
                    if name in d and d[name] > n:
                        bad.append('%s:%d: the comment says %s comes from %s, but the file defines %s() itself at %d, '
                                   'so that definition wins - the comment describes a file that does not exist'
                                   % (rel, n, name, lib, name, d[name]))
    stale = sorted(set(listed) - seen)
    return bad, stale


def main():
    if '--self-test' in sys.argv:
        return self_test()
    bad, stale = scan(os.path.dirname(os.path.dirname(HERE)))
    for b in bad:
        print(b)
    for s in stale:
        print('%s: fresh_def_baseline.txt lists this file but it no longer defines fresh() - delete the entry, '
              'the list may only shrink' % s)
    if bad or stale:
        print('fresh defs: %d violation(s), %d stale baseline entr(ies)' % (len(bad), len(stale)))
        return 1
    entries = baseline()
    decided = sorted(f for f, (_ln, kind, _u) in entries.items() if kind == 'decision')
    debt = sorted(f for f, (_ln, kind, _u) in entries.items() if kind != 'decision')
    print('fresh defs: one definition, in %s; %d named file(s) still carry their own copy - %d debt, %d decided '
          '(decided: %s)' % (LIB, len(entries), len(debt), len(decided),
                             ', '.join('%s until %s' % (f, entries[f][2]) for f in decided) if decided else 'none'))
    return 0


def self_test():
    cases = []

    def fixture(files):
        d = tempfile.mkdtemp(prefix='freshdef-')
        os.makedirs(os.path.join(d, 'tools/qa/lib'), exist_ok=True)
        for name, body in files.items():
            p = os.path.join(d, 'tools/qa', name)
            os.makedirs(os.path.dirname(p), exist_ok=True)
            open(p, 'w').write(body)
        return d

    lib = 'fresh() { return 0; }\n'
    # 1. a second definition, unlisted -> red
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'fresh() { adb shell am force-stop x; }\n'})
    bad, _ = scan(d)
    cases.append(('a second fresh() reds', bool(bad) and 'defines its own fresh()' in bad[0]))
    # 2. the same, listed -> green, and the entry is kept (not stale)
    open(os.path.join(d, 'tools/qa/fresh_def_baseline.txt'), 'w').write('m_rows.sh 1 fresh\n')
    bad, stale = scan(d)
    cases.append(('a listed copy is named debt, not a red', not bad and not stale))
    # 3. a listed file that no longer defines fresh() -> red until the entry goes
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write('. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\n')
    bad, stale = scan(d)
    cases.append(('a stale entry reds', not bad and stale == ['m_rows.sh']))
    # 4. a comment claiming an include the file overrides -> red
    d = fixture({'lib/row_cells.inc.sh': 'row_flatten() { :; }\nres() { :; }\n',
                 'm_rows.sh': '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()\n'
                              'res() { :; }\n'})
    bad, _ = scan(d)
    cases.append(('a comment naming an overridden include reds', any('describes a file that does not exist' in b for b in bad)))
    # 5. the same claim on the line after the source line -> also red (the shape qa_touch had)
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"\n# row_flatten(), res(), resm(): the cells\nres() { :; }\n')
    bad, _ = scan(d)
    cases.append(('the claim on the next comment line reds too', any('describes a file' in b for b in bad)))
    # 6. a member that takes the include and does not override -> green
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm()\n')
    bad, _ = scan(d)
    cases.append(('a true comment is green', not bad))
    # 6b. THE COLONLESS DISCLAIMER, the shape caret_rows.sh:42 had on 2026-12-14: the comment names a helper the file
    # defines itself, inside a second clause that says it is the file's own reader. The claim list ends at the first clause
    # boundary, ':' or ';', so this is green - a lint that reds on an explanation teaches people to delete the explanation.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), resm(); the asserting rows here call '
        'res_guarded(), which is this file\'s own reader and not a copy of res()\n'
        'res_guarded() { :; }\n')
    bad, _ = scan(d)
    cases.append(('a colonless disclaimer after a ; does not red', not bad))

    # 7. A DECISION IS NOT DEBT. The same file that reds as an unlisted copy is green when its entry says `decision`, and
    # the count the tree prints separates the two - so the list can be short by decision rather than by omission, and a
    # file that stops defining fresh() still makes its decision entry stale.
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'fresh() { adb shell am force-stop x; }\n'})
    open(os.path.join(d, 'tools/qa/fresh_def_baseline.txt'), 'w').write('m_rows.sh 1 decision Allowance until 2099-01-01\n')
    bad, stale = scan(d)
    cases.append(('a copy marked decision is green, not debt', not bad and not stale))
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write('. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\n')
    bad, stale = scan(d)
    cases.append(('a decision entry whose file no longer defines fresh() is stale too', not bad and stale == ['m_rows.sh']))

    # 8. A DECISION MUST CARRY A REVIEW-BY DATE, and the date must still be ahead. Both directions: a decision with no date
    # reds (silence would make it permanent), a future date is green, and a past date reds again until someone re-affirms it.
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'fresh() { adb shell am force-stop x; }\n'})
    bl = os.path.join(d, 'tools/qa/fresh_def_baseline.txt')
    open(bl, 'w').write('m_rows.sh 1 decision\n')
    bad, _ = scan(d)
    cases.append(('a decision with no review-by date reds', any('no review-by date' in b for b in bad)))
    open(bl, 'w').write('m_rows.sh 1 decision Allowance until 2099-01-01\n')
    bad, _ = scan(d)
    cases.append(('a decision dated ahead is green', not bad))
    open(bl, 'w').write('m_rows.sh 1 decision Allowance until 2020-01-01\n')
    bad, _ = scan(d)
    cases.append(('a decision whose review-by date passed reds', any('has passed' in b for b in bad)))
    # 6c. CONTROL: the same names without the disclaimer clause must still red, or the ';' rule would let a real claim escape.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res()\n'
        'res() { :; }\n')
    bad, _ = scan(d)
    cases.append(('CONTROL: the same claim with no disclaimer clause still reds',
                  'describes a file that does not exist' in '\n'.join(bad)))
    # 6d. A SENTENCE IS NOT A CLAIM. The line after the include names two members, but as prose about what the lib calls,
    #     not as a list of what the include provides - and the file then defines both. Reading that as a claim reds a file
    #     that is correct, which is how people learn to delete the explanation instead of the defect.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"\n'
        "# WHAT THE SOURCED LIB CALLS, DEFINED HERE IN ONE LINE EACH. row_cells.inc.sh's tapt_effect() calls dump_to(),"
        ' and its text_attrs.inc.sh calls res() and resm()\n'
        'dump_to() { :; }\n')
    bad, _ = scan(d)
    cases.append(('a prose sentence naming members is not read as a claim',
                  not any('describes a file that does not exist' in b for b in bad)))
    # 6e. CONTROL: with the narrowing off, the same fixture reds. Without this the case above is a sentence about a rule
    #     nobody has seen it apply.
    globals()['NARROW_CLAIMS'] = False
    bad, _ = scan(d)
    # JOINED, LIKE THE CASE ABOVE IT. `any(... in b for b in bad)` is a form whose inversion the case cannot see, so the
    # harness counted it as a flip that changed nothing; reading the joined text makes the membership the value.
    cases.append(('CONTROL: without the narrowing the same sentence reds',
                  'describes a file that does not exist' in '\n'.join(bad)))
    globals()['NARROW_CLAIMS'] = True
    # 6f. AND A CLAIM IS STILL A CLAIM: a comma-separated list whose names the file defines reds with the narrowing on.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), resm()\n'
        'resm() { :; }\n')
    bad, _ = scan(d)
    cases.append(('a names-only list the file defines still reds with the narrowing on',
                  'describes a file that does not exist' in '\n'.join(bad)))
    # 7. a stub is not a cold start: a fixture's `fresh() { :; }` runs nothing, so it cannot return a wrong 0.
    d = fixture({'lib/ready.inc.sh': lib, 'stub_rows.sh': 'fresh()       { :; }\n'})
    bad, stale = scan(d)
    cases.append(('a stub fresh() is not debt', not bad and not stale))
    # 8. and a real definition beside it still reds, so the exemption cannot hide a copy.
    d = fixture({'lib/ready.inc.sh': lib, 'stub_rows.sh': 'fresh() { :; }\n', 'real_rows.sh': 'fresh() { adb shell true; }\n'})
    bad, _ = scan(d)
    cases.append(('a stub does not hide a real copy beside it', len(bad) == 1 and 'real_rows.sh' in bad[0]))
    # 9. a file that calls fresh() with neither a definition nor an include -> red. This is the shape eight converted
    #    members were cut in, and rules 1 and 2 are both green on it.
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'adb wait-for-device\nfresh clear; fresh\n'})
    bad, _ = scan(d)
    cases.append(('a call with no definition behind it reds', any('command not found' in b for b in bad)))
    # 10. the same file with the include -> green.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\nfresh clear; fresh\n')
    bad, _ = scan(d)
    cases.append(('the include behind the call is green', not bad))
    # 11. THE INCLUDE WRITTEN THROUGH THE FILE'S OWN DIRECTORY VARIABLE IS CORRECT AND MUST BE GREEN. kp-233 had to write
    #     the include as "$(cd "$(dirname "$0")" && pwd)/../lib/ready.inc.sh" because this resolver read `$HERE/...` as a
    #     literal directory called HERE. A lint that reds on a correct include teaches the next person to write code for
    #     the lint, so the prefix is resolved when - and only when - the variable is this file's own directory.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        'HERE=$(cd "$(dirname "$0")" && pwd)\n. "$HERE/lib/ready.inc.sh"\nfresh clear\n')
    bad, _ = scan(d)
    cases.append(('an include through the file own dirname variable is green', not bad))
    # 12. AND THE OTHER DIRECTION, which is the one that would hide a defect: a variable set from somewhere else is NOT
    #     this file's directory, so the path it builds cannot be resolved relative to the file and the call still reds.
    open(os.path.join(d, 'tools/qa/m_rows.sh'), 'w').write(
        'HERE=/opt/elsewhere\n. "$HERE/lib/ready.inc.sh"\nfresh clear\n')
    bad, _ = scan(d)
    cases.append(('a variable that is not the file directory does not make a call reachable',
                  any('command not found' in b for b in bad)))
    # 11. reaching it through another include still counts, and a comment that mentions fresh() is not a call.
    d = fixture({'lib/ready.inc.sh': lib, 'mid.inc.sh': '. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\n',
                 'm_rows.sh': '. "$(cd "$(dirname "$0")" && pwd)/mid.inc.sh"\n# fresh is defined in the lib\nfresh\n'})
    bad, _ = scan(d)
    cases.append(('a transitive include is reachable, and a comment is not a call', not bad))
    # 12. the same failure one level down: the include is there, but the include does not resolve, so the lib is never
    #     reached. A resolver that only looked at the parent's own source lines would call this green.
    d = fixture({'lib/ready.inc.sh': lib,
                 'm_rows.sh': '. "$(cd "$(dirname "$0")" && pwd)/mid.inc.sh"\nfresh\n'})
    bad, _ = scan(d)
    cases.append(('an include that does not resolve is still a red', any('command not found' in b for b in bad)))
    # 13. a word is not a call: prose and a grep pattern are not call sites.
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'echo "a folder on a fresh install"\ngrep -q fresh "$F"\n'})
    bad, _ = scan(d)
    cases.append(('prose and a grep pattern are not calls', not bad))
    # 15. a call behind `!` is a call: `elif ! fresh clear; then` is how two rows in paste_rows.sh take their branch.
    d = fixture({'lib/ready.inc.sh': lib, 'm_rows.sh': 'if ! fresh clear; then echo no; fi\n'})
    bad, _ = scan(d)
    cases.append(('a call behind ! is a call', any('command not found' in b for b in bad)))
    # 14. a fragment sourced by a parent is judged with its parent, not on its own.
    d = fixture({'lib/ready.inc.sh': lib, 'frag.inc.sh': 'fresh\n',
                 'm_rows.sh': '. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"\n. "$(cd "$(dirname "$0")" && pwd)/frag.inc.sh"\n'})
    bad, _ = scan(d)
    cases.append(('a sourced fragment is not judged alone', not bad))

    failed = 0
    for name, ok in cases:
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        failed += 0 if ok else 1
    print('fresh def lint self-test: %d passed, %d failed' % (len(cases) - failed, failed))
    return 1 if failed else 0


if __name__ == '__main__':
    sys.exit(main())
