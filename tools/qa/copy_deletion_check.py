#!/usr/bin/env python3
"""A COPY THAT DIFFERS FROM THE LIBRARY BY MORE THAN ITS NAME IS NOT A COPY.

WHY THIS EXISTS
  The plain-copies migration deletes a local res()/resn()/resm() and lets the library's take over. That is safe only
  when the local body is the same body. Three times on 2026-12-25 it was not: persist_rows.sh and fold_mc_rows.sh hand
  the row to their own precondition_row(), and term_text_rows.sh checks dump_last_ok first and writes a NO-SIGNAL row
  through resn when the capture failed - a guard the library's res() did not have at the time. Every one of those was
  caught by a human reading the body or by a self-test failing afterwards, which is the wrong instrument: a conversion
  that deletes a body differing from its replacement is decidable from the two texts.

THE RULE
  Every command the deleted body calls must also be called by the library body it is being replaced with. A name only
  the copy calls is the copy doing something the library does not do, and that is the flag. Names are compared, not
  order or shape: a copy that merely writes the same calls differently is the same body for this purpose, and a copy
  that calls one thing more is not.

  Shell builtins, keywords and this tree's own variable names are not calls and are not compared. A body that calls
  nothing at all (an assignment-only stub) passes - there is nothing it does that the library could be missing.

Usage:
  copy_deletion_check.py --range origin/main..HEAD     every deleted emitter body in the range
  copy_deletion_check.py --diff FILE                   a patch file, e.g. from git format-patch
  copy_deletion_check.py --self-test                   fixtures with known answers
"""
import argparse
import os
import re
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
LIBRARIES = {
    'res': os.path.join(HERE, 'lib', 'row_cells.inc.sh'),
    'resm': os.path.join(HERE, 'lib', 'row_cells.inc.sh'),
    'resn': os.path.join(HERE, 'lib', 'rows.inc.sh'),
}
# WHAT THE LIBRARY CAN REACH, not only what its own body spells. The library's res() calls row_guard_fail and
# row_post_write, which call alive and row_window_close - so a plain copy that calls alive directly is the same body for
# this purpose. The comparison is against everything the replacement can reach, which is what "the copy does nothing the
# library does not" actually means.
LIB_DIR = os.path.join(HERE, 'lib')
REACHABLE = ['row_cells.inc.sh', 'rows.inc.sh', 'row_cell_text.inc.sh', 'row_window.inc.sh', 'anr.inc.sh']

# Shell words that are not calls: keywords, builtins, and the operators that read like words in a body.
NOT_A_CALL = set('''
if then else elif fi for while until do done case esac in return local declare set echo printf test exit shift
true false break continue function select time coproc eval exec read unset export readonly cd pwd : [ [[ ]] { }
'''.split())

CALL = re.compile(r'(?<![\w$])([a-z_][a-z0-9_]*)(?=\s|$|\)|;)(?!\s*=)')


def body_of(text, name):
    """The brace-matched body of `name()` in text, or None."""
    m = re.search(r'(?m)^%s\s*\(\)\s*\{' % re.escape(name), text)
    if not m:
        return None
    i = text.find('{', m.start())
    depth = 0
    j = i
    while j < len(text):
        if text[j] == '{':
            depth += 1
        elif text[j] == '}':
            depth -= 1
            if depth == 0:
                return text[i:j + 1]
        j += 1
    return None


def calls_in(body):
    """The command names a body calls: comments and quoted prose removed, so a sentence is not a call."""
    out = set()
    for line in body.split('\n'):
        line = re.sub(r'(?<!\S)#.*$', '', line)
        # A COMMAND INSIDE QUOTES IS STILL A CALL: "$(dump_last_name)" in an evidence string is a call to
        # dump_last_name, and stripping the quotes first threw it away - which is why the library's own guard looked as
        # if it never called the recorder.
        subs = []
        def keep(m):
            subs.append(m.group(1))
            return ' SUB%d ' % (len(subs) - 1)
        line = re.sub(r'\$\(([^()]*)\)', keep, line)
        line = re.sub(r'"[^"]*"', ' ', line)
        line = re.sub(r"'[^']*'", ' ', line)
        # THE SUBSTITUTIONS ARE PUT BACK AFTER THE QUOTES GO, not in place: a "$(cmd)" sits inside the quoted string, so
        # a token left in place was removed with the string it lived in. Appending the contents is enough - what matters
        # is that the command is seen at all.
        line = line + ' ' + ' '.join(subs)
        # A DECLARATION IS NOT A CALL: `local dn why` and `dn=$(...)` name variables, and the first cut read them as
        # commands - which is how term_text_rows' res came back flagged for 'dn' and 'why' before this line existed.
        # The DECLARED NAMES go, the rest of the line stays: `declare -F dump_last_consume >/dev/null && dump_last_consume`
        # is a call to dump_last_consume, and skipping the whole line for its first word hid that call - which is how
        # term_text_rows' res came back flagged for a name the library does call.
        line = re.sub(r'^\s*(?:local|declare|readonly|typeset)\s+'
                      r'([A-Za-z_][A-Za-z0-9_]*(?:\s+[A-Za-z_][A-Za-z0-9_]*)*)', ' ', line)
        line = re.sub(r'\b[A-Za-z_][A-Za-z0-9_]*=', ' ', line)
        for m in CALL.finditer(line):
            name = m.group(1)
            if name in NOT_A_CALL:
                continue
            out.add(name)
    return out


def library_reach():
    """Every command the library files can reach, and every function they define.

    A DEFINITION IS REACHABLE: the library provides resn() as well as res(), so a copy that calls resn is calling
    something the replacement offers. Only a name the library neither defines nor calls is a difference.
    """
    names = set()
    for f in REACHABLE:
        p = os.path.join(LIB_DIR, f)
        if os.path.exists(p):
            text = open(p, encoding='utf-8', errors='replace').read()
            names |= calls_in(text)
            names |= set(re.findall(r'(?m)^([a-z_][a-z0-9_]*)\s*\(\)', text))
    return names


def extras(deleted, library=None):
    """The calls the deleted body makes that nothing in the library reaches."""
    return sorted(calls_in(deleted) - library_reach())


def deleted_bodies(patch_text):
    """(file, name, body) for every res/resn/resm definition the patch deletes."""
    out = []
    cur = None
    cur_name = None
    body = []
    for line in patch_text.split('\n'):
        if line.startswith('+++ b/'):
            cur = line[6:].strip()
            continue
        if not line.startswith('-'):
            if cur_name and body:
                out.append((cur, cur_name, '\n'.join(body)))
                cur_name, body = None, []
            continue
        text = line[1:]
        m = re.match(r'^(res|resn|resm)\s*\(\)\s*\{', text)
        if m:
            if cur_name and body:
                out.append((cur, cur_name, '\n'.join(body)))
            cur_name = m.group(1)
            body = [text]
            continue
        if cur_name:
            body.append(text)
    if cur_name and body:
        out.append((cur, cur_name, '\n'.join(body)))
    return out


def library_body(name):
    path = LIBRARIES.get(name)
    if not path or not os.path.exists(path):
        return None
    return body_of(open(path, encoding='utf-8').read(), name)


def defects(patch_text):
    out = []
    for path, name, body in deleted_bodies(patch_text):
        lib = library_body(name)
        if lib is None:
            out.append('%s deletes %s() and there is no library body of that name to compare it with' % (path, name))
            continue
        extra = extras(body, lib)
        if extra:
            out.append('%s deletes %s() which calls %s - the library body does not, so this copy does something the '
                       'replacement does not do' % (path, name, ', '.join(extra)))
    return out


def self_test():
    cases = []
    plain = '''res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }'''
    wrapper = '''res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  precondition_row "$1" "$2" "$4" "$r"; }'''
    def patch(body):
        return '+++ b/tools/qa/x.sh\n' + '\n'.join('-' + l for l in body.split('\n')) + '\n'
    lib = library_body('res')
    cases.append(('a body that calls only what the library reaches is a copy', extras(plain), []))
    cases.append(('a body that hands the row to its own writer is flagged', extras(wrapper), ['precondition_row']))
    cases.append(('the patch reader finds a deleted res()', [n for _p, n, _b in deleted_bodies(patch(plain))], ['res']))
    cases.append(('and its verdict is clean', defects(patch(plain)), []))
    cases.append(('and a wrapper is named with the calls it makes alone', len(defects(patch(wrapper))), 1))
    # THE REAL CASE THIS WAS BUILT FOR: term_text_rows.sh's res() checked dump_last_ok and wrote a NO-SIGNAL row through
    # resn before deciding anything. The library now carries that guard itself, so the name is reachable - which is why
    # the fixture above uses precondition_row instead: the rule compares against what the library reaches TODAY.
    ok = fail = 0
    for name, got, want in cases:
        good = got == want
        print('%-58s %s' % (name, 'ok' if good else 'FAIL (got %r want %r)' % (got, want)))
        ok, fail = (ok + 1, fail) if good else (ok, fail + 1)
    print('self-test: %d passed, %d failed' % (ok, fail))
    return 0 if fail == 0 else 1


def default_range(root='.'):
    """The range a bare run judges: origin/main..HEAD when that resolves, else the last commit, else nothing.

    A CHECKER THAT NOTHING CAN RUN IS THE DEFECT IT EXISTS TO CATCH. It was written to be given --range or --diff by
    whoever pushed, and wf_lint said so in its own words: no push-triggered job names it, so a push cannot stop on it.
    A bare run now judges the range a push would add, which is the only range that means anything to the person
    pushing, and it says which range it read so a green over nothing is visible rather than silent.
    """
    def git(*a):
        return subprocess.run(['git', '-C', root] + list(a), capture_output=True, text=True)
    if git('rev-parse', '--verify', '--quiet', 'origin/main').returncode == 0:
        if git('merge-base', '--is-ancestor', 'origin/main', 'HEAD').returncode == 0:
            return 'origin/main..HEAD'
    if git('rev-parse', '--verify', '--quiet', 'HEAD~1').returncode == 0:
        return 'HEAD~1..HEAD'
    return None


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument('--range')
    ap.add_argument('--diff')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args(argv[1:])
    if a.self_test:
        return self_test()
    if a.diff:
        text = open(a.diff, encoding='utf-8', errors='replace').read()
    else:
        rng = a.range or default_range()
        if not rng:
            print('copy deletion: nothing to judge - this tree has no origin/main and no parent commit, so the range a '
                  'push would add does not exist here and this is not a clean result')
            return 0
        text = subprocess.run(['git', 'diff', rng], capture_output=True, text=True).stdout
        print('copy deletion: judging %s' % rng)
    bad = defects(text)
    for b in bad:
        print('  ' + b)
    print('copy deletion: %d flagged' % len(bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv))
