#!/usr/bin/env python3
"""A keycode written as a number is checked against the key the line says it is.

WHY THIS EXISTS. lsp_rename_cross_rows.sh sent `input keycombination $CTRL 46` for Ctrl+G. KEYCODE_G is 35, so the chord
opened nothing, the "3" meant for a go-to-line field went into the buffer at line 1, and the row reported a verdict about
a rename nobody had asked for - four runs and two hours. A wrong keycode does not fail: it silently presses a different
key, and every row that presses one has been measuring something else. The script's own K map said [g]=35 three lines
above the call site.

WHAT IT CHECKS.
  1. A `keycombination` call whose same-line comment names Ctrl/Shift/Alt+<key>: the last numeric argument must be that
     key's Android code. Only numbers that are arguments to the call are compared - a `sleep 1.5` on the same line is not
     a keycode, and reading the last number on the line (the first thing this check did) found 80 mismatches, 78 of them
     the "5" of "1.5".
  2. A `case` block whose `*)` arm is not its last arm. Bash takes the first matching arm, so a `*)` before another arm
     makes that arm dead - which is how a caret assertion I wrote one commit earlier could never fire.

WHAT IT CANNOT SEE, stated because a silent limit is how these survive. A chord whose comment does not name its key is
not checked; a comment that is itself wrong agrees with a wrong number; and a `case` arm written as `*` with a pattern
list rather than a bare `*)` is not read. The check finds the sites where the comment is honest, which is one more site
than nothing.

  3. A bare numeric keycode that is neither a modifier nor in the script's own K map. A number a human typed is a key
     nobody can name, and the check cannot tell Ctrl+V from Ctrl+X by looking at it. Those sites are counted against a
     baseline file (keycode_baseline.txt, one path:line:code per line) rather than refused outright: 176 of them exist
     on the tree, and turning that into 176 reds would teach everyone to ignore this check. A NEW one reds, and so does
     a baseline entry that no longer exists - so the debt can only shrink.

USAGE
  python3 tools/qa/keycode_check.py                 every script under tools/qa, against the baseline
  python3 tools/qa/keycode_check.py --rebaseline    rewrite the baseline from this tree (a decision, not a fix)
  python3 tools/qa/keycode_check.py --self-test
"""
import glob
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

CODE = {}
for _i, _c in enumerate('abcdefghijklmnopqrstuvwxyz'):
    CODE[_c] = 29 + _i
for _i in range(10):
    CODE[str(_i)] = 7 + _i
CODE.update({'right': 22, 'left': 21, 'up': 19, 'down': 20, 'enter': 66, 'tab': 61, 'del': 67, 'esc': 111,
             'home': 122, 'end': 123, 'space': 62, '[': 71, ']': 72, '/': 76, '.': 56, ',': 55, '-': 69, '=': 70,
             ';': 74, '`': 68})

MODIFIER_CODES = {59, 113, 57, 62, 114, 58}   # shift/ctrl/alt, left and right
# The named keys a chord map is expected to carry beside the letters.
NAMED_KEYS = {'enter': 66, 'esc': 111, 'home': 122, 'end': 123, 'tab': 61, 'del': 67, 'space': 62, 'back': 4,
              'left': 21, 'right': 22, 'up': 19, 'down': 20}
BASELINE = os.path.join(HERE, 'keycode_baseline.txt')
CHORD_RE = re.compile(r'(?:Ctrl|Shift|Alt)\s*\+\s*([A-Za-z0-9])\b')
# F-KEYS ARE A NUMBER TOO, AND OFF BY ONE. The rename rows sent 131 for F2 - 131 is F1, F2 is 132 - so F2 pressed F1 and
# the rename prompt never opened, twice, with the caret assertion passing and the screen showing nothing wrong. A comment
# that names F<n> is a claim about the number beside it, and this is the same check one table over.
FKEY_RE = re.compile(r'\bF([1-9]|1[0-2])\b')
KEYEVENT_RE = re.compile(r'keyevent\s+(\d{1,3})')
# A MAP THAT MOVED OUT OF THE SCRIPT IS STILL THAT SCRIPT'S MAP. The 34 drivers that carried the same 41-entry array now
# source lib/keycodes.inc.sh instead, so a driver's own text contains no entry at all - and a check that reads only the
# file goes blind on exactly the drivers that gained a shared map. That is what happened when the copies came out: 290
# unnamed keys and 47 bare literals, not one of them real, all of them the map living somewhere the check did not look.
# The source line is followed one level, to the lib it names, and the map is read from there.
SRC_RE = re.compile(r'^\s*\.\s+.*?lib/([A-Za-z0-9_.]+\.sh)', re.M)


def sourced_text(text):
    """The text of every tools/qa/lib file this script sources, so its keycode map is read where it lives."""
    out = []
    for m in SRC_RE.finditer(text):
        p = os.path.join(HERE, 'lib', m.group(1))
        if os.path.exists(p):
            out.append(open(p, encoding='utf-8', errors='ignore').read())
    return '\n'.join(out)
CALL_RE = re.compile(r'keycombination((?:\s+(?:\$\w+|\d+))+)')
COMMENT_RE = re.compile(r'#\s*(.*)$')


def keycode_problems(text, where=''):
    """Every keycombination whose numeric argument is not the key its comment names."""
    out = []
    for ln, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith('#'):
            continue
        cm = COMMENT_RE.search(line)
        if not cm:
            continue
        k = CHORD_RE.search(cm.group(1))
        if not k or k.group(1).lower() not in CODE:
            continue
        want = CODE[k.group(1).lower()]
        calls = list(CALL_RE.finditer(line))
        if not calls:
            continue
        nums = [int(a) for a in calls[-1].group(1).split() if a.isdigit()]
        if nums:
            if nums[-1] != want:
                out.append('%s:%d sends %d for %s (Android code %d): a wrong keycode does not fail, it presses a '
                           'different key' % (where, ln, nums[-1], k.group(0), want))
    return out


def dead_arm_problems(text, where=''):
    """Every `*)` arm that is not the last arm of its case block."""
    out = []
    depth = []
    for ln, line in enumerate(text.splitlines(), 1):
        stripped = line.strip()
        if stripped.startswith('#'):
            continue
        if re.match(r'^\s*case\b', line):
            depth.append({'open': ln, 'arms': []})
        elif depth:
            m = re.match(r'^\s*(\*\)|\*[^)]*\)|[A-Za-z0-9_\"\'\[\]$|. -]+\))', line)
            if m:
                depth[-1]['arms'].append((ln, m.group(1)))
            elif re.match(r'^\s*esac\b', line):
                blk = depth.pop()
                for i, (aln, arm) in enumerate(blk['arms'][:-1]):
                    if arm == '*)':
                        out.append('%s:%d a bare *) arm before another arm (%s:%d): bash takes the first match, so '
                                   'every arm after it is dead' % (where, aln, blk['arms'][i + 1][1],
                                                                   blk['arms'][i + 1][0]))
    return out


def fkey_problems(text, where=''):
    """Every `keyevent <n>` whose comment names F<n> where n is not 131 + (n-1)."""
    out = []
    for ln, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith('#'):
            continue
        cm = COMMENT_RE.search(line)
        if not cm:
            continue
        f = FKEY_RE.search(cm.group(1))
        if not f:
            continue
        want = 131 + int(f.group(1)) - 1
        m = KEYEVENT_RE.search(line.split('#')[0])
        if not m:
            continue
        if int(m.group(1)) != want:
            out.append('%s:%d sends keyevent %s for F%s (Android code %d): the F keys are one apart and 131 is F1'
                       % (where, ln, m.group(1), f.group(1), want))
    return out


def bare_literals(text, where=''):
    """Every numeric keycode argument that is neither a modifier nor named by the script's own K map."""
    kmap = {int(v) for v in re.findall(r'\[[a-z]\]\s*=\s*(\d+)', text + '\n' + sourced_text(text))}
    out = []
    for ln, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith('#'):
            continue
        for m in CALL_RE.finditer(line):
            for a in m.group(1).split():
                if not a.isdigit():
                    continue
                v = int(a)
                if v in MODIFIER_CODES or v in kmap:
                    continue
                out.append('%s:%d:%d' % (where, ln, v))
    return out


KEY_CALL = re.compile(r'(?:^|[;|&({]\s*)key ([a-z]+)(?:\s|;|$)')
KEY_METHOD = re.compile(r'key\(\)\s*\{[^}]*K\[\$1\]')


def copied_map(text, libline):
    """Whether this script carries its own copy of the library's whole keycode map.

    THE SWEEP IS ONLY FINISHED IF IT STAYS DONE. lib/keycodes.inc.sh is the one home for the map, and the 34 drivers that
    carried the same 41-entry array by hand now source it. Nothing stopped the next one from pasting it back, and a copy
    is how the last divergence started: the map in one script gains a code the others do not, and a keycode that is right
    in one row is silent in another. The line is read out of the library rather than written down here, so adding a key
    to the map cannot make this check red for no reason.
    """
    return bool(libline) and libline in text


def missing_named_keys(text, where=''):
    """A `key <name>` in a script whose key() reads K[$1], where the map has no entry for <name>.

    THE EXPANSION IS EMPTY AND THE KEYPRESS IS NOTHING. `key enter` with no [enter] in the map sends
    `input keyevent ""`, which presses no key at all and does not fail. lsp_rename_cross_rows.sh had four runs that never
    left line 1 for exactly this: Ctrl+G opened the go-to-line field, "3" went into it, and the Enter that would have
    committed it pressed nothing. A wrong keycode presses the wrong key; a missing one presses none, and the second is
    quieter.
    """
    if not KEY_METHOD.search(text):
        return []
    kmap = set(re.findall(r'\[([a-z]+)\]\s*=', text + '\n' + sourced_text(text)))
    # ONLY A KEY NAME IS A KEY. 'key code', 'key shows' and 'key dispatched' are the English word in prose, and flagging
    # them would teach a reader that this check is noise - the first cut found 188 of those.
    names = set(CODE) | set(NAMED_KEYS)
    out = []
    for ln, line in enumerate(text.splitlines(), 1):
        if line.lstrip().startswith('#'):
            continue
        for m in KEY_CALL.finditer(line.split('#')[0]):
            if m.group(1) not in names:
                continue
            if m.group(1) not in kmap:
                out.append('%s:%d:key-%s' % (where, ln, m.group(1)))
    return out


def enclosing_functions(text):
    """{line number: name} for the top-level function each line sits in, or 'top' at file scope.

    THE KEY USED TO BE path:line:code, AND A LINE IS NOT AN IDENTITY. Any edit that moves a line - a comment, a blank
    line, a new row above - made the same literal look new and its baseline entry look deleted at the same time, so the
    check reded on a tree where nothing about the keycodes had changed. It cost three cycles in one day, and dev B moved
    an entry by hand each time (53 to 60, then 201 to 202), correctly and at the price of a pass. The function a literal
    sits in is the stable thing: it survives an edit that shifts lines and it changes when a literal moves to a different
    piece of the script, which is a change worth a red.

    A brace count from the function's own line to the line it closes. These scripts do not nest functions, and a literal
    outside any function is keyed 'top' rather than attributed to whichever function happens to precede it, and
    the key is spelled 'top' rather than '-' because a dash in a key that gets printed reads as a negative index.
    """
    out = {}
    name, depth = None, 0
    for ln, line in enumerate(text.splitlines(), 1):
        if name is None:
            m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{', line)
            if m:
                name, depth = m.group(1), 0
        if name is not None:
            depth += line.count('{') - line.count('}')
            out[ln] = name
            if depth <= 0:
                name = None
        else:
            out[ln] = 'top'
    return out


def scan(paths):
    problems = []
    literals = []
    keys = []
    libp = os.path.join(HERE, 'lib', 'keycodes.inc.sh')
    libline = None
    if os.path.exists(libp):
        with open(libp, encoding='utf-8', errors='ignore') as f:
            m = re.search(r'^declare -A K=\(.*\)$', f.read(), re.M)
        libline = m.group(0) if m else None
    for p in paths:
        try:
            text = open(p, encoding='utf-8', errors='ignore').read()
        except OSError:
            continue
        where = os.path.relpath(p)
        if os.path.abspath(p) != os.path.abspath(libp) and copied_map(text, libline):
            problems.append('%s carries its own copy of the keycode map: source lib/keycodes.inc.sh instead, so a key '
                            'is right in every row or in none' % where)
        problems += keycode_problems(text, where)
        problems += fkey_problems(text, where)
        problems += dead_arm_problems(text, where)
        # THE KEY IS path:function#n:code - stable under an edit that moves lines, and different when the literal moves
        # to another function or another identical literal is added to the same one.
        fns = enclosing_functions(text)
        seen = {}
        for x in bare_literals(text, where):
            where_, ln, v = tuple(x.split(':'))
            fn = fns.get(int(ln), 'top')
            n = seen.get((fn, v), 0) + 1
            seen[(fn, v)] = n
            literals.append((where_, int(ln), '%s#%d' % (fn, n), v))
        keys += missing_named_keys(text, where)
    return problems, literals, keys


def finding_lines(literals, new):
    """The lines main() prints for the findings the baseline does not carry.

    A FINDING PRINTS A LOCATION, NOT AN IDENTITY. The baseline key is path:function#n:code, which is stable under an
    edit that moves lines and unreadable as a place: on 2026-12-26 this printed
    `tools/qa/arabic_ime_rows.sh:-#1:122`, and line 122 of that file holds Python, so a reader who followed it found
    clean code and concluded the checker was wrong. That is how a working guard gets baselined away. So the line names
    the file and the line that carries the literal, once per line even when the line carries two codes, and the
    baseline key follows in brackets for the reader who is about to re-baseline.
    """
    by_line = {}
    for w, ln, ident, v in literals:
        if '%s:%s:%s' % (w, ident, v) in new:
            by_line.setdefault((w, ln), []).append((v, ident))
    out = []
    for (w, ln), got in sorted(by_line.items()):
        codes = ', '.join(str(v) for v, _i in got)
        # NOT `keys`: that name already holds the unnamed-key findings, and assigning it here made the summary print a
        # character count as a finding count.
        keylist = ', '.join('%s:%s:%s' % (w, i, v) for v, i in got)
        out.append('  RED bare keycode literal %s:%d sends %s: write the key\'s name, not its number  '
                   '[baseline key %s]' % (w, ln, codes, keylist))
    return out


def self_test():
    ok = 0
    bad = 0

    def case(name, got, want):
        nonlocal ok, bad
        if got == want:
            ok += 1
            print('  ok   %s' % name)
        else:
            bad += 1
            print('  FAIL %s (got %r, want %r)' % (name, got, want))

    # THE DEFECT THAT COST FOUR RUNS, in its own words.
    case('Ctrl+G sent as 46 is caught and names the code it wanted',
         len(keycode_problems('adb shell input keycombination $CTRL 46; sleep 1   # Ctrl+G: go to line\n')),
         1)
    case('and the message says which code the key has',
         'Android code 35' in (keycode_problems('adb shell input keycombination $CTRL 46  # Ctrl+G\n') or [''])[0],
         True)
    case('Ctrl+G sent as 35 is quiet',
         keycode_problems('adb shell input keycombination $CTRL 35; sleep 1   # Ctrl+G: go to line\n'), [])
    # A SLEEP IS NOT A KEYCODE: the last number on the line is the duration, not the key.
    case('a trailing sleep is not read as a keycode',
         keycode_problems('adb shell input keycombination $CTRL 35; sleep 1.5   # Ctrl+G\n'), [])
    case('a comment that names no key is not checked',
         keycode_problems('adb shell input keycombination $CTRL 46; sleep 1   # the palette\n'), [])
    case('a commented-out call is not a call',
         keycode_problems('# adb shell input keycombination $CTRL 46   # Ctrl+G\n'), [])
    # THE DEAD ARM: a bare *) before another arm.
    case('a *) arm before another arm is caught',
         len(dead_arm_problems('case "$x" in\n  a) : ;;\n  *) : ;;\n  b) : ;;\nesac\n')), 1)
    case('a *) arm last is quiet',
         dead_arm_problems('case "$x" in\n  a) : ;;\n  *) : ;;\nesac\n'), [])
    case('nested cases are read as separate blocks',
         dead_arm_problems('case "$x" in\n  a) case "$y" in\n       b) : ;;\n       *) : ;;\n     esac ;;\n  *) : ;;\nesac\n'), [])
    case('keyevent 131 for F2 is caught, naming 132',
         len(fkey_problems('adb shell input keyevent 131; sleep 6   # F2: rename\n')), 1)
    case('keyevent 132 for F2 is quiet',
         fkey_problems('adb shell input keyevent 132; sleep 6   # F2: rename\n'), [])
    # THE BARE LITERAL RULE: a number nobody can name is the class this file exists for, and a script's own K map is the
    # one way a number in a chord can be checked at all.
    case('a bare letter code is a literal the check cannot name',
         bare_literals('adb shell input keycombination $CTRL 52; sleep 1\n'), [':1:52'])
    case('a code the script names in its own K map is not a literal',
         bare_literals('declare -A K=([v]=50)\nadb shell input keycombination $CTRL ${K[v]}\n'), [])
    case('a modifier is not a literal',
         bare_literals('adb shell input keycombination 113 50; sleep 1\n'), [':1:50'])
    # THE MAP CAN LIVE IN A LIBRARY, AND A CHECK THAT READS ONLY THE FILE IS BLIND THERE. Both scanners are shown the
    # sourced lib, because the 34 drivers that dropped their own copy of the array kept every `key <name>` call site.
    # The last case is what keeps this from being a blanket exemption: a name the lib does not carry still reds.
    case('a key name the sourced library carries is not unnamed',
         missing_named_keys('key() { local _k="${K[$1]}"; }\n. "$(dirname "$0")/lib/keycodes.inc.sh"\nkey enter\n'), [])
    # THE LIBRARY IS READ, AND READING IT IS NOT AN EXEMPTION. This pair replaces a case that named `back` as a key the
    # library does not carry: `back` has since joined the map ([back]=4), so the case asserted a fact that had stopped
    # being true and reded every run of this self-test. The host saw it; prepush could not, because prepush does not walk
    # the self-tests. The property is two-part, so it is two cases: the sourced file is really read (a scanner that
    # returned nothing for a sourcing script fails the first), and a recognised key name the map does not carry still
    # reds (a scanner that returned nothing for any script fails the second).
    case('the sourced library is really read, so a sourcing script is not exempt',
         '[back]=' in sourced_text('. "$(dirname "$0")/lib/keycodes.inc.sh"\n'), True)
    case('a recognised key name the map does not carry still reds',
         len(missing_named_keys('key() { local _k="${K[$1]}"; }\nkey enter\n')), 1)
    # THE COPY SCANNER: an identical map is caught, a deliberate partial map is not.
    case('a script carrying the library map verbatim is caught',
         copied_map('declare -A K=([a]=29 [b]=30)\n', 'declare -A K=([a]=29 [b]=30)'), True)
    case('a partial map for one row is not a copy',
         copied_map('declare -A K=([a]=29)\n', 'declare -A K=([a]=29 [b]=30)'), False)
    case('a code the sourced library names is not a bare literal',
         bare_literals('adb shell input keycombination $CTRL 35; sleep 1\n. "$(dirname "$0")/lib/keycodes.inc.sh"\n'), [])
    # THE VERDICT PREDICATE ITSELF, BOTH WAYS. Every case above tests a scanner; none of them ran the decision main()
    # makes, so breaking debt_moved() left this self-test green and the mutation walk reported the subject as a checker
    # that cannot be shown to fail. A baseline that agrees with the tree is green, and debt that appeared or shrank is a
    # red - asserted here so inverting the predicate reds the self-test rather than nothing.
    case('the verdict moves when the tree and the baseline disagree',
         (debt_moved({'a:1:4'}, {'a:1:4'}), debt_moved({'a:1:4'}, set()), debt_moved(set(), {'a:1:4'})),
         (False, True, True))
    # THE LOCATION THE REPORT PRINTS, ON A LINE WHOSE NUMBER IS KNOWN. A checker that reports an identity where a
    # location belongs sends the reader to clean code, and the reader then concludes the checker is wrong - the defect
    # this case exists for. The planted file carries a bare keycode on line 4 and Python on line 3, so a report that
    # names anything but 4 is a report that cannot be followed.
    import tempfile
    body = ('#!/usr/bin/env bash\n'
            'echo start\n'
            'python3 - <<PYX\n'
            "print('a bare 122 here is inside a heredoc, not a keycode')\n"
            'adb shell input keycombination $CTRL 122\n')
    with tempfile.NamedTemporaryFile('w', suffix='.sh', delete=False) as fh:
        fh.write(body)
        planted = fh.name
    try:
        _problems, lits, _keys = scan([planted])
        rel = os.path.relpath(planted)
        lines = finding_lines(lits, {'%s:%s:%s' % (w, i, v) for w, _l, i, v in lits})
        case('a finding prints the line that carries the literal', True,
             any('%s:5' % rel in l for l in lines))
        # THE WHOLE LINE, not just the part before the bracket: the dash lived in the key for weeks and the key is
        # what got printed, so a case that only reads the place would stay green while the suffix came back.
        case('and no negative-index suffix anywhere in the line it prints', False,
             any('-#' in l for l in lines))
        case('the baseline key is still printed, labelled, for the reader who re-baselines', True,
             any('[baseline key %s:' % rel in l for l in lines))
    finally:
        os.unlink(planted)
    print('keycode check self-test: %d of %d cases as expected' % (ok, ok + bad))
    return 0 if bad == 0 else 1


def debt_moved(now, known):
    """Whether the tree's findings disagree with the baseline at all - the decision main()'s verdict turns on.

    New debt and shrunk debt are both a red, so the answer is one comparison against the empty pair. Named so the
    mutation harness can invert it: inverted, it says the debt moved on a tree where it did not, and every run reds.
    """
    return (now - known, known - now) != (set(), set())


def main(argv):
    if '--self-test' in argv:
        return self_test()
    paths = sorted(glob.glob(os.path.join(HERE, '**', '*.sh'), recursive=True))
    problems, literals, keys = scan(paths)
    known = set()
    if os.path.exists(BASELINE):
        with open(BASELINE, encoding='utf-8') as f:
            known = {l.strip() for l in f if l.strip() and not l.startswith('#')}
    now = {'%s:%s:%s' % (w, ident, v) for w, _ln, ident, v in literals} | set(keys)
    new = sorted(now - known)
    gone = sorted(known - now)
    if '--rebaseline' in argv:
        with open(BASELINE, 'w', encoding='utf-8') as f:
            f.write('# A BARE NUMERIC KEYCODE IS A KEY NOBODY CAN NAME. One path:line:code per line, and the list may\n')
            f.write('# only shrink: a new literal reds, and an entry that no longer exists reds too. Rewritten by\n')
            f.write('# python3 tools/qa/keycode_check.py --rebaseline, which is a decision to keep the debt, not a fix.\n')
            for line in sorted(now):
                f.write(line + '\n')
        print('keycode check: baseline rewritten with %d literal(s)' % len(now))
        return 0
    for p in problems:
        print('  RED %s' % p)
    # A FINDING PRINTS A LOCATION, NOT AN IDENTITY. The baseline key is path:function#n:code, which is stable under an
    # edit that moves lines - and unreadable as a place: on 2026-12-26 this printed
    # `tools/qa/arabic_ime_rows.sh:-#1:122`, and line 122 of that file is Python, so a reader who followed it found
    # clean code and concluded the checker was wrong. That is how a working guard gets baselined away. So the line
    # prints the file and the line that carries the literal, once per line even when the line carries two codes, and
    # the baseline key follows it in brackets for the reader who is about to re-baseline.
    for line in finding_lines(literals, new):
        print(line)
    for p in gone:
        print('  RED baseline entry %s no longer exists: the debt shrank, so drop the line' % p)
    print('keycode check: %d script(s), %d finding(s), %d bare literal(s) and %d unnamed key(s) against a baseline of %d'
          % (len(paths), len(problems) + len(new) + len(gone), len(literals), len(keys), len(known)))
    return 0 if not (problems or new or gone or debt_moved(now, known)) else 1


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
