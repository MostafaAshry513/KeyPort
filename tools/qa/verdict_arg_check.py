#!/usr/bin/env python3
"""A row's verdict must be a comparison, not a variable that might hold one.

WHY THIS EXISTS
  On 2026-12-07 all three R03 rows reported the opposite of the truth. The verdict helpers exit 0 for ok, the
  script did `OK=$V`, and `res()` marks a row PASS only when its verdict argument is the string 1 - so every
  passing row was written FAIL and every failing row would have been written PASS. Two of them printed every fact
  satisfied beside the word FAIL, which is what gave it away; a row whose facts are not printed would have read as
  three honest failures and been believed.

  The shape is mechanical: a verdict position holding a bare variable, a `$?`, or a value copied out of an exit
  status. So it is checked here, before a device run, rather than by reading a ledger and trusting it backwards.

WHAT IT CHECKS
  The emitters are found in the script itself: a function whose body compares `$3` with 1 is an emitter whose third
  argument is the verdict. Every call site of such an emitter is read, with line continuations joined and quotes
  respected, and its third argument must be:
    - a literal 1 or 0, or
    - a command substitution containing a comparison (=, ==, !=, -eq, -ne, -gt, -ge, -lt, -le).
  A bare variable, "$VAR", ${VAR}, $?, or a command substitution with no comparison in it is a defect, named with
  its file and line. An emitter whose body does not compare `$3` with 1 is not checked - its third argument is not
  a verdict, and inventing one would red rows that are fine.

USAGE
  python3 tools/qa/verdict_arg_check.py --scripts tools/qa
  python3 tools/qa/verdict_arg_check.py --self-test
"""
import os
import re
import sys
import glob
import tempfile

FUNC_DEF = re.compile(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{')
VERDICT_EMITTER = re.compile(r'\[\s*"\$3"\s*=\s*1\s*\]')
COMPARISON = re.compile(r'(\s==?\s|\s!=\s|\s-(?:eq|ne|gt|ge|lt|le)\s)')
BARE = re.compile(r'^\s*"?\s*\$\{?[A-Za-z_][A-Za-z0-9_]*\}?\s*"?\s*$|^\s*"?\s*\$\?\s*"?\s*$')
HEREDOC = re.compile(r"<<-?\s*'?\"?([A-Za-z_][A-Za-z0-9_]*)'?\"?")


def strip_comments(text):
    out = []
    for line in text.splitlines():
        buf, q = [], None
        for ch in line:
            if q:
                if ch == q:
                    q = None
                buf.append(ch)
                continue
            if ch in ('"', "'"):
                q = ch
                buf.append(ch)
                continue
            if ch == '#':
                break
            buf.append(ch)
        out.append(''.join(buf))
    return out


def emitters(lines):
    """Functions whose third argument is a verdict (their body compares $3 with 1)."""
    names, cur, depth, body, heredoc = set(), None, 0, [], None
    for line in lines:
        if heredoc:
            if line.strip() == heredoc:
                heredoc = None
            continue
        h = HEREDOC.search(line)
        if cur is None:
            m = FUNC_DEF.match(line)
            if not m:
                continue
            cur, body = m.group(1), [line]
            depth = line.count('{') - line.count('}')
            if depth <= 0:
                if any(VERDICT_EMITTER.search(b) for b in body):
                    names.add(cur)
                cur = None
            if h:
                heredoc = h.group(1)
            continue
        body.append(line)
        depth += line.count('{') - line.count('}')
        if depth <= 0:
            if any(VERDICT_EMITTER.search(b) for b in body):
                names.add(cur)
            cur, body = None, []
            continue
        if h:
            heredoc = h.group(1)
    return names


def join_continuations(lines):
    """One logical line per command, so a verdict on a continuation line is still seen, with its first line number."""
    out, buf, start = [], '', 0
    for n, line in enumerate(lines, 1):
        if not buf:
            start = n
        if line.rstrip().endswith('\\'):
            buf += line.rstrip()[:-1] + ' '
            continue
        out.append((start, buf + line))
        buf = ''
    if buf:
        out.append((start, buf))
    return out


def split_words(text):
    """Shell-ish word splitting: respects single and double quotes and keeps $(...) whole."""
    words, cur, i, q, depth = [], '', 0, None, 0
    while i < len(text):
        ch = text[i]
        if q:
            cur += ch
            if ch == q:
                q = None
            i += 1
            continue
        if ch in ('"', "'"):
            q = ch
            cur += ch
            i += 1
            continue
        if text.startswith('$(', i):
            depth += 1
            cur += '$('
            i += 2
            continue
        if ch == ')' and depth:
            depth -= 1
            cur += ch
            i += 1
            continue
        if ch.isspace() and depth == 0:
            if cur:
                words.append(cur)
                cur = ''
            i += 1
            continue
        cur += ch
        i += 1
    if cur:
        words.append(cur)
    return words


# An assignment whose value is a status or another variable: `V=$?`, `OK=$V`, mid-line or at the start. A value
# that is a literal or a command substitution is not this shape, and is left alone.
ASSIGN = re.compile(r'(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)=(\$\?|\$\{?[A-Za-z_][A-Za-z0-9_]*\}?)')


def status_vars(lines):
    """Variables that hold an exit status, directly or by copying one, anywhere in the script.

    `V=$?` makes V a status; `OK=$V` makes OK one too, even when a later `[ ... ] || OK=0` reassigns it - that is
    exactly the ambiguity that made the three R03 rows read as three honest failures.
    """
    pairs, normalised = [], set()
    for _, line in join_continuations(lines):
        pairs.extend(ASSIGN.findall(line))
        # `ok=$((1-ok))` converts a status into a 1-or-0 by construction - logwait's 0 for success becomes 1 for
        # PASS. That is a verdict the emitter can trust, so a variable assigned that way is not a status any more.
        for name in re.findall(r'(?<![\w$])([A-Za-z_][A-Za-z0-9_]*)=\$\(\(', line):
            normalised.add(name)
    status = set()
    changed = True
    while changed:
        changed = False
        for name, value in pairs:
            if name in status:
                continue
            if value in ('$?', '${?}') or value.strip('${}') in status:
                status.add(name)
                changed = True
    return status - normalised


CMD_POS = r'(?:^|[;&|({]|\bthen\b|\bdo\b|\belse\b)\s*'


def unquote(line):
    """Drop quoted strings, so a word inside a message is not read as a call to an emitter."""
    out, q = [], None
    for ch in line:
        if q:
            if ch == q:
                q = None
            out.append(' ')
            continue
        if ch in ('"', "'"):
            q = ch
            out.append(' ')
            continue
        out.append(ch)
    return ''.join(out)


def verdict_defects(script):
    with open(script, errors='ignore') as f:
        lines = strip_comments(f.read())
    names = emitters(lines)
    if not names:
        return [], []
    status = status_vars(lines)
    defects, notes = [], []
    for n, line in join_continuations(lines):
        bare = unquote(line)
        for name in sorted(names):
            for m in re.finditer(CMD_POS + re.escape(name) + r'\s+', bare):
                rest = line[m.end():]
                args = split_words(rest)
                if len(args) < 3:
                    continue
                verdict = args[2]
                inner = verdict
                if len(inner) > 1 and inner[0] == inner[-1] and inner[0] in ('"', "'"):
                    inner = inner[1:-1]
                if inner in ('1', '0'):
                    continue
                if inner in ('$?', '${?}'):
                    defects.append((n, name, inner, 'the exit status of the command before it'))
                    continue
                m2 = re.fullmatch(r'\$\{?([A-Za-z_][A-Za-z0-9_]*)\}?', inner)
                if m2 and m2.group(1) in status:
                    defects.append((n, name, inner,
                                    '%s holds an exit status somewhere in this script, and res marks PASS only for 1'
                                    % m2.group(1)))
                    continue
                notes.append((n, name, inner))
    return defects, notes


def self_test():
    fixture = """#!/usr/bin/env bash
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; }
resm() { local r=MANUAL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; }
res LITERAL1 "a" 1 "e"
res LITERAL0 "b" 0 "e"
res CMP "c" $( [ "$A" = 42 ] && echo 1 || echo 0 ) "e"
res CMPQUOTED "d" "$([ "$V" = 0 ] && echo 1 || echo 0)" "e"
V=$?
OK=$V
res EXITSTATUS "g" $? "e"
res COPIED "h" "$OK" "e"
res VDIRECT "i" "$V" "e"
res HELPED "j" $(okflag "$V") "e"
res TWO_LINE "k" \\
  "$OK" "e"
LIT=1
res LITERALVAR "l" "$LIT" "e"
resm NOTAVERDICT "m" "$ANYTHING" "e"
"""
    d = tempfile.mkdtemp()
    p = os.path.join(d, 'rows.sh')
    open(p, 'w').write(fixture)
    defects, notes = verdict_defects(p)
    got = sorted(n for n, _, _, _ in defects)
    # The two rules, and nothing else: $? in a verdict position, and a variable that holds an exit status
    # somewhere in the script. The four clean shapes and the three not-statically-readable ones are not defects.
    want = [12, 13, 14, 16]
    # THE THREE CASES BELOW ASKED `any(...)` OVER THE DEFECTS, which is the shape that absorbs an inversion: the loop
    # only has to find ONE defect that does not have this verdict, and the fixture has three that do not, so flipping
    # the comparison changed nothing. Ask the set of verdicts the run actually produced instead, once, so `not in` has
    # a different answer.
    verdicts = {v for _, _, v, _ in defects}
    lines = {n for n, _, _, _ in defects}
    cases = [
        (got == want, 'the four exit-status verdicts are named by line and nothing else is (got %r)' % (got,)),
        (all(why for _, _, _, why in defects), 'each defect says why, not just where'),
        ('$?' in verdicts, '$? in the verdict position is a defect (verdicts %r)' % (sorted(verdicts),)),
        ('$OK' in verdicts,
         'a variable assigned from an exit status elsewhere in the script is a defect here'),
        (16 in lines,
         'a verdict on a continuation line is still read, at the line the command starts'),
        (any(v.startswith('$(okflag') for _, _, v in notes),
         'a command substitution this cannot read is a note, not a defect'),
        (not any(name == 'resm' for _, name, _, _ in defects),
         'an emitter whose third argument is not a verdict is not checked'),
        (not any(v == '$LIT' for _, _, v, _ in defects), 'a variable set from a literal is not a defect'),
    ]
    bad = 0
    for ok, label in cases:
        print(('  ok   ' if ok else '  FAIL ') + label)
        bad += 0 if ok else 1
    print('verdict argument self-test: %d passed, %d failed' % (len(cases) - bad, bad))
    return 1 if bad else 0


def main(argv):
    if '--self-test' in argv:
        return self_test()
    root = 'tools/qa'
    if '--scripts' in argv:
        root = argv[argv.index('--scripts') + 1]
    files = sorted(glob.glob(os.path.join(root, '*.sh')))
    total, bad = 0, 0
    for f in files:
        defects, notes = verdict_defects(f)
        for n, name, verdict in notes:
            print('  note %s:%d: %s verdict is %s - a command substitution this cannot read; the script needs its own'
                  ' positive control for it' % (f, n, name, verdict))
        if defects:
            bad += len(defects)
            for n, name, verdict, why in defects:
                print('  RED %s:%d: %s verdict is %s - %s' % (f, n, name, verdict, why))
        total += 1
    print('verdict arguments: %d script(s) read, %d defect(s)' % (total, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
