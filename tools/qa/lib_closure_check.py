#!/usr/bin/env python3
"""Every helper a sourced lib calls must be defined somewhere in the driver's closure.

WHY THIS EXISTS. On 2026-12-14 r07_rows.sh sourced lib/row_cells.inc.sh and did not define alive(), which row_cells'
row_guard_fail() calls. Bash answered "alive: command not found" at run time, inside a 20-minute device job, and the guard
read the failure as a dead app: six rows that had typed into a live editor were written FAIL "app not running".
helper_defs_check could not see it and was right not to - its rule is per script, and the call lives in the lib.

WHAT IT COMPUTES. The universe of helper names is every function defined anywhere under tools/qa. A call in a lib only
counts as a finding when the name IS a function somewhere in the tree (so `adb`, `grep` and `python3` never appear) and is
NOT defined in the closure of the driver that sources that lib - the driver itself plus every lib it sources, followed
transitively through the libs' own source lines.

WHAT IT DOES NOT DO. It does not judge whether the driver's definition is the RIGHT one, only that the name resolves. It also
does not model functions defined inside conditionals: a definition is `name() {` at the start of a line, which is the shape
this tree uses.
"""
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = HERE
DEF_RE = re.compile(r'^([A-Za-z_][A-Za-z0-9_]*)\(\)', re.M)
# A call is a name in COMMAND POSITION after comments and quoted strings are gone: start of line, after a separator, after a
# shell keyword that opens a command, or inside a substitution. Prose in comments and text in strings are the noise this
# avoids - without that, "one", "row" and "written" appear thousands of times and the check is worthless.
# A CALL IS A NAME IN COMMAND POSITION, AND FOUR THINGS THAT LOOK LIKE ONE ARE NOT. The regex states the position; the
# filters state what is not a call: an assignment (name=), a case label (a line that starts "name)"), an optional hook the
# file tests for with declare -F / type -t / command -v, and an external command (on PATH, or adb, which is the device tool
# and is never on the checker's PATH by design). Without them a library's `bad=0` read as a call to bad(), `v=$($AD ...)`
# as a call to v(), `ok)` as a call to ok(), and every `sleep 1` as a helper no closure could ever define - 151 of the 448
# accepted baseline findings were sleep and 97 were adb.
CALL_RE = re.compile(r'(?:^|[;&|({]|\b(?:then|do|else|elif|if|while|until|!))\s*\$?\(?\s*([a-z][a-z0-9_]*)\b(?!\s*[-+*/]?=)')
HOOK_RE = re.compile(r'\b(?:declare\s+-F|type\s+-t|command\s+-v)\s+([a-z][a-z0-9_]*)')
EXTERNAL = {'adb'}
STRING_RE = re.compile(r"'[^']*'|\"[^\"]*\"")
SRC_RE = re.compile(r'^\s*\.\s+"?\$\(dirname "\$0"\)/(lib/[^"]+)"?', re.M)
SRC_ANY = re.compile(r'^\s*\.\s+"?\$\(dirname "\$\{?BASH_SOURCE\[0\]\}?"\)/(lib/[^"]+)"?', re.M)
# A LIB SOURCES ITS SIBLING WITHOUT THE lib/ PREFIX - ". "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh" - and neither
# pattern above matches that shape, so sources_of() returned nothing for a lib and the "followed transitively" in the header
# was not true of any lib-to-lib edge. That is what made the closure of a driver that sources rows.inc.sh look as if
# mark_written() were defined nowhere, and it is why one no-op hook ended up defined in three includes: the only way to keep
# this check green was to define it again in each lib that called it. A sibling .inc.sh source line inside lib/ IS a lib edge.
SRC_SIBLING = re.compile(r'^\s*\.\s+"?\$\(dirname "\$\{?BASH_SOURCE\[0\]\}?"\)/([A-Za-z0-9_.-]+\.inc\.sh)"?', re.M)


def read(p):
    return open(p, encoding='utf-8', errors='replace').read()


def definitions(path):
    return set(DEF_RE.findall(read(path)))


HEREDOC = re.compile(r"<<-?\s*'?([A-Za-z_][A-Za-z0-9_]*)'?")


def unquoted(line, stack):
    """(the line with string contents and any comment blanked, the parse stack still open at its end).

    A QUOTED STRING CAN SPAN LINES, AND THIS READER COULD NOT SEE ONE. lib/env_precondition.inc.sh hands env_probe_file a
    double-quoted payload that runs across four lines and carries command substitutions of its own:

        why="$why$(env_probe_file env-kvm "device $dev
        exists $([ -e "$dev" ] && echo yes || echo no)
        ...
        writable ..." "$ok")"

    STRING_RE paired quotes inside one line, so `exists` on the second line had no quote left to strip and read as a name
    in command position - eight findings over eight drivers for a word that is literal text in a probe file a row writes,
    not a function anything calls.

    A COUNTER IS NOT ENOUGH, AND THAT IS THE WHOLE POINT OF THIS FUNCTION. Inside `"..."` a `$(` opens a command
    substitution, and inside that substitution quoting starts fresh: the `"` before `device` above OPENS an inner string
    rather than closing the outer one, so a line that toggles a boolean sees those four lines as balanced and reads the
    payload as shell. The stack keeps the nesting: 'dq' and 'sq' are string contents, which are blanked, and 'sub' is a
    command substitution, which is shell code and is read - a real call inside `$( )` is still a call.

    `$(( ))` IS ARITHMETIC, NOT A COMMAND SUBSTITUTION, AND IT HAS TO BE A FRAME OF ITS OWN. Read as `$(` it made
    logcount.inc.sh's `n=$(tail -n "+$(( mark + 1 ))" ...)` a call to mark() on qa_touch.sh - a variable inside
    arithmetic read as a command, which is the same false positive the strings had, one layer down. The arithmetic frame
    is blanked like a string, because nothing inside it is a command.

    THE COMMENT RULE LIVES HERE BECAUSE THE TWO ARE ONE QUESTION. A '#' inside a string is text, and stripping the
    comment first would leave a quote unpaired for every line after it; the other order reads an apostrophe in a comment
    as an opening quote. A '#' starts a comment only at the start of a word, so `foo#bar` stays a word.

    LIKE THE HEREDOC SKIP, THIS CAN ONLY REMOVE FINDINGS, so the baseline over-states and a removed line goes stale
    rather than red. A rule that swallowed a real closure gap would turn the check off without saying so, which is why
    the self-test keeps a real call inside and beside the multi-line string and asserts both are still findings.
    """
    out = []
    i = 0
    n = len(line)
    while i < n:
        c = line[i]
        top = stack[-1] if stack else None
        if top == 'arith':
            if c == ')' and line[i + 1:i + 2] == ')':
                stack.pop()
                out.append('  ')
                i += 2
                continue
            out.append(' ')
        elif top == 'sq':
            if c == "'":
                stack.pop()
            out.append(' ')
        elif top == 'dq':
            if c == '\\' and i + 1 < n:
                out.append('  ')
                i += 2
                continue
            if c == '"':
                stack.pop()
            elif c == '$' and line[i + 1:i + 3] == '((':
                stack.append('arith')
                out.append('   ')
                i += 3
                continue
            elif c == '$' and i + 1 < n and line[i + 1] == '(':
                stack.append('sub')
                out.append('  ')
                i += 2
                continue
            out.append(' ')
        elif c in ('"', "'"):
            stack.append('dq' if c == '"' else 'sq')
            out.append(' ')
        elif c == '#' and (i == 0 or line[i - 1] in ' \t;&|('):
            break
        elif c == '$' and line[i + 1:i + 3] == '((':
            stack.append('arith')
            out.append('   ')
            i += 3
            continue
        elif c == '$' and i + 1 < n and line[i + 1] == '(':
            stack.append('sub')
            out.append('  ')
            i += 2
            continue
        elif c == ')' and top == 'sub':
            stack.pop()
            out.append(c)
        else:
            out.append(c)
        i += 1
    return ''.join(out), stack


def case_pattern_end(line):
    """The index of the ')' closing a case pattern at the start of this line, or None when the line starts with a command.

    `ok)`, `*)` and `grave|backtick)` open an arm; `printf 'x) '` is a command whose first ')' is inside a string, and
    quotes are already gone by the time this is asked. So the test is the shape of what is left: a run of pattern
    characters with no whitespace, no '(' and no '$' before the ')'.
    """
    s = line.strip()
    j = s.find(')')
    if j <= 0:
        return None
    head = s[:j]
    if '(' in head or '$' in head or any(c.isspace() for c in head):
        return None
    return line.index(head) + j


def commands(path):
    """The names this file invokes in SHELL command position, comments, quoted strings and heredoc BODIES removed.

    A HEREDOC BODY IS NOT SHELL, AND THIS READER COULD NOT TELL. The library embeds python through `<<'PYX'` blocks, and
    scanning their bodies as shell turned python tokens into phantom dependencies: map(int, ...), a list called nodes, the
    r'...' string prefix and a local called val all read as helper calls a driver had to define, so a library that grew a
    python block looked like a library that called four new shell helpers. Six findings came from that in one commit and
    none of them was a real dependency.

    WHAT THIS READER NEVER DISTINGUISHED, SAID PLAINLY, BECAUSE THE BASELINE WAS WRITTEN AROUND IT: the 583 accepted
    findings were collected by the blind scanner, so the baseline encodes the blind spot as well as the debt. Skipping
    heredocs can only remove findings, never add them, and a removed finding leaves its baseline line stale rather than
    red - the baseline over-states and never quietly passes a real gap.
    """
    text = read(path)
    hooks = set(HOOK_RE.findall(text))
    out = set()
    delim = None
    stack = []
    for line in text.splitlines():
        if delim is not None:
            if line.strip() == delim:
                delim = None
            continue
        m = HEREDOC.search(line)
        if m:
            delim = m.group(1)
        line, stack = unquoted(line, stack)
        # A CASE PATTERN IS NOT A CALL, AND AN ARM MAY HAVE SEVERAL OF THEM. This was decided by the character after the
        # name, which is right for `ok)` and wrong for the first alternation: `grave|backtick) printf '68' ;;` put grave in
        # command position after the '|' of its own pattern, and lib/keycodes.inc.sh's grave arm became a dependency that
        # 34 drivers sourcing the library were told they had not defined. The pattern is blanked up to its ')' and the
        # arm's body is scanned as the shell it is, so a one-line arm's real call is still a call.
        end = case_pattern_end(line)
        if end is not None:
            line = ' ' * (end + 1) + line[end + 1:]
        for m in CALL_RE.finditer(line):
            name = m.group(1)
            if not line[:m.start(1)].strip() and line[m.end(1):m.end(1) + 1] == ')':
                continue
            if name in hooks or name in EXTERNAL or shutil.which(name):
                continue
            out.add(name)
    return out


def sources_of(path):
    t = read(path)
    out = set(SRC_RE.findall(t)) | set(SRC_ANY.findall(t))
    if os.path.dirname(os.path.abspath(path)) == os.path.join(ROOT, 'lib'):
        out |= set(SRC_SIBLING.findall(t))
    return {os.path.basename(p) for p in out}


def lib_path(name):
    return os.path.join(ROOT, 'lib', name)


def closure_of(driver):
    """Every name the driver can call: its own definitions plus those of every lib it reaches."""
    names = definitions(driver)
    seen = set()
    todo = [lib_path(n) for n in sources_of(driver)]
    while todo:
        p = todo.pop()
        if p in seen or not os.path.exists(p):
            continue
        seen.add(p)
        names |= definitions(p)
        todo.extend(lib_path(n) for n in sources_of(p))
    return names, seen


def findings():
    # THE UNIVERSE IS DRIVER-DEFINED HELPERS, not every function in the tree. A helper a lib expects the driver to supply is
    # one some driver defines; names that only a lib defines are already in every closure that sources it, and names that
    # shadow real commands (a driver-local adb() or sleep() wrapper) are the tree's business, not a missing dependency.
    universe = set()
    for f in os.listdir(ROOT):
        if f.endswith('.sh'):
            universe |= definitions(os.path.join(ROOT, f))
    out = []
    for f in sorted(os.listdir(ROOT)):
        if not f.endswith('.sh'):
            continue
        driver = os.path.join(ROOT, f)
        names, libs = closure_of(driver)
        own = definitions(driver)
        for lp in sorted(libs):
            # The rule: a lib's call must be satisfied by the lib's own closure or by the driver. What neither defines is a
            # name bash resolves at run time - the "command not found" that started this.
            for call in sorted(commands(lp)):
                if call in universe and call not in names and call not in own:
                    out.append((f, os.path.basename(lp), call))
    return out


def self_test():
    import tempfile
    fails = 0

    def case(name, ok):
        nonlocal fails
        print(('  PASS  ' if ok else '  FAIL  ') + name)
        if not ok:
            fails += 1

    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, 'lib'))
    open(os.path.join(d, 'lib', 'x.inc.sh'), 'w').write('use() { helper_a; }\n')
    open(os.path.join(d, 'a.sh'), 'w').write('. "$(dirname "$0")/lib/x.inc.sh"\nhelper_a() { :; }\n')
    open(os.path.join(d, 'b.sh'), 'w').write('. "$(dirname "$0")/lib/x.inc.sh"\n')
    global ROOT
    was, ROOT = ROOT, d
    try:
        got = findings()
    finally:
        ROOT = was
    case('a driver that defines the helper the lib calls is quiet', not [g for g in got if g[0] == 'a.sh'])
    case('a driver that does not is named, with the lib and the helper',
         [g for g in got if g[0] == 'b.sh'] == [('b.sh', 'x.inc.sh', 'helper_a')])
    case('an external command is never a finding', not [g for g in got if g[2] in ('grep', 'adb', 'python3')])
    # A HEREDOC BODY IS NOT SHELL, IN BOTH DIRECTIONS, AND THE THIRD CASE IS THE ONE THAT KEEPS THIS FROM BECOMING
    # DECORATION: a real missing dependency must still red on the same driver whose python block now looks clean. A skip
    # rule that also swallowed a genuine closure gap would turn this check off without saying so.
    open(os.path.join(d, 'lib', 'y.inc.sh'), 'w').write(
        'py() {\n  python3 - <<\'PYX\'\nimport re\nmap(int, [])\nnodes = []\nr = re.compile(r"x")\nPYX\n}\n'
        'py_real() { helper_a; }\n')
    open(os.path.join(d, 'c.sh'), 'w').write('. "$(dirname "$0")/lib/y.inc.sh"\nhelper_a() { :; }\n')
    open(os.path.join(d, 'e.sh'), 'w').write('. "$(dirname "$0")/lib/y.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got2 = findings()
    finally:
        ROOT = was
    case('a call-shaped token inside a heredoc body is not a call',
         not [g for g in got2 if g[0] == 'c.sh'])
    case('a real call beside the heredoc is still a finding on the driver that lacks it',
         [g for g in got2 if g[0] == 'e.sh'] == [('e.sh', 'y.inc.sh', 'helper_a')])
    case('the heredoc body does not hide the call that follows it', any(g[0] == 'e.sh' for g in got2))
    # FIVE SHAPES THAT LOOK LIKE A CALL AND ARE NOT, AND THE ONE THAT IS. Each was a real false positive on a real library
    # (anr.inc.sh's `v=$($AD ...)`, dump.inc.sh's `ok)` and `local ... why` and `declare -F hidekb && hidekb` and `sleep`,
    # exit_tail.inc.sh's `bad=0`), and the positive case sits in the same fixture, so a rule that quietly swallowed real
    # calls could not pass by being quiet.
    open(os.path.join(d, 'lib', 'z.inc.sh'), 'w').write(
        'shapes() {\n'
        '  v=$($AD shell settings get global hide_error_dialogs)\n'
        '  bad=0\n'
        '  local f=${DUMP_STATS:-x} why\n'
        '  _dump_log "$name" ok "$attempt"\n'
        '  case "$1" in ok) return 0;; esac\n'
        '  declare -F hidekb >/dev/null && hidekb\n'
        '  sleep 1\n'
        '  helper_b\n'
        '}\n')
    open(os.path.join(d, 'f.sh'), 'w').write('. "$(dirname "$0")/lib/z.inc.sh"\nhelper_b() { :; }\n')
    open(os.path.join(d, 'g.sh'), 'w').write('. "$(dirname "$0")/lib/z.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got3 = findings()
    finally:
        ROOT = was
    case('a driver that defines the one real call is quiet, and none of the five shapes is a finding',
         not [g for g in got3 if g[0] == 'f.sh'])
    case('the real call beside the five shapes is still a finding on the driver that lacks it',
         [g for g in got3 if g[0] == 'g.sh'] == [('g.sh', 'z.inc.sh', 'helper_b')])
    # AN ARM CAN CARRY SEVERAL PATTERNS AND ITS '|' IS NOT A PIPELINE. keycodes.inc.sh's `grave|backtick) printf 68 ;;`
    # read as a call to grave() on every driver that sources that library. The body of a one-line arm is still shell, so
    # the fixture keeps a real call there: a rule that swallowed it would turn this check off without saying so.
    open(os.path.join(d, 'lib', 'w.inc.sh'), 'w').write(
        'arms() {\n  case "$1" in\n    grave|backtick) printf 68 ;;\n    ok) helper_d ;;\n    *) : ;;\n  esac\n}\n')
    open(os.path.join(d, 'h.sh'), 'w').write('. "$(dirname "$0")/lib/w.inc.sh"\nhelper_d() { :; }\n')
    open(os.path.join(d, 'i.sh'), 'w').write('. "$(dirname "$0")/lib/w.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got4 = findings()
    finally:
        ROOT = was
    case('a multi-pattern case arm is not a call to its first name',
         not [g for g in got4 if g[2] in ('grave', 'backtick')])
    case("a one-line arm's body is still scanned",
         [g for g in got4 if g[0] == 'i.sh'] == [('i.sh', 'w.inc.sh', 'helper_d')])
    # A STRING THAT SPANS LINES, WITH COMMAND SUBSTITUTIONS INSIDE IT, AND AN ARITHMETIC EXPRESSION INSIDE THAT. Every
    # word below was a real false positive on lib/env_precondition.inc.sh or lib/logcount.inc.sh, and the two real calls
    # sit in the same fixture - one after the string and one inside a `$( )` that is shell - so a rule that swallowed
    # real closure gaps could not pass by being quiet.
    open(os.path.join(d, 'lib', 'w.inc.sh'), 'w').write(
        'probe() {\n'
        '  why="$why$(emit kvm "device $dev\n'
        'exists $([ -e "$dev" ] && echo yes || echo no)\n'
        'count=$(tail -n "+$(( mark + 1 ))" "$OUT/log")\n'
        'writable yes" "$ok")"\n'
        '  helper_c\n'
        '  inner=$([ -n "$x" ] && helper_d)\n'
        '}\n')
    open(os.path.join(d, 'h.sh'), 'w').write('. "$(dirname "$0")/lib/w.inc.sh"\nhelper_c() { :; }\nhelper_d() { :; }\n')
    open(os.path.join(d, 'i.sh'), 'w').write('. "$(dirname "$0")/lib/w.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got4 = findings()
    finally:
        ROOT = was
    case('a call-shaped word inside a multi-line quoted payload is not a call',
         not [g for g in got4 if g[2] in ('exists', 'mark')])
    case('a real call after the payload is still a finding on the driver that lacks it',
         [g for g in got4 if g[0] == 'i.sh'] == [('i.sh', 'w.inc.sh', 'helper_c'), ('i.sh', 'w.inc.sh', 'helper_d')])
    case('a call inside a command substitution is read as shell, and the driver that defines both is quiet',
         not [g for g in got4 if g[0] == 'h.sh'])
    # THE BASELINE'S OWN GUARD: a file that declares a size it does not hold, or declares none, must red rather than pass.
    case('a baseline with no declared count reds', baseline_problem({('a', 'b', 'c')}, None) is not None)
    case('a baseline holding more than it declares reds', baseline_problem({('a', 'b', 'c')}, 0) is not None)
    case('a baseline holding exactly what it declares is quiet', baseline_problem({('a', 'b', 'c')}, 1) is None)
    print('lib_closure_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


BASELINE = os.path.join(ROOT, 'lib_closure_baseline.txt')


def load_baseline():
    """The accepted findings, and the count the file declares for itself.

    A BASELINE THAT IS REGENERATED IS A CHECK THAT HAS STOPPED CHECKING. The file states its own size, and a size that does not
    match the lines reds: adding a finding means editing that number in the same commit, where a reader sees it and the commit
    message can say which finding it accepts and why. Without this, `--write-baseline` quietly absorbs the next defect.
    """
    if not os.path.exists(BASELINE):
        return set(), None
    out = set()
    declared = None
    for line in open(BASELINE, encoding='utf-8'):
        if line.startswith('# count:'):
            declared = int(line.split(':', 1)[1].strip())
            continue
        line = line.split('#', 1)[0].strip()
        if line:
            out.add(tuple(line.split('\t')))
    return out, declared


def baseline_problem(base, declared):
    """None when the baseline states its own size and holds exactly that many findings."""
    if declared is None:
        return 'the baseline states no "# count:" line, so nothing stops it growing silently'
    if declared != len(base):
        return ('the baseline declares %d finding(s) and holds %d; a baseline whose size is not asserted is a check that '
                'has stopped checking' % (declared, len(base)))
    return None


def main(argv):
    if '--self-test' in argv:
        return self_test()
    got = findings()
    if '--write-baseline' in argv:
        with open(BASELINE, 'w', encoding='utf-8') as fh:
            fh.write('# Accepted lib-closure findings, one "driver\tlib\thelper" per line. A LINE HERE IS DEBT, NOT A PASS:\n')
            fh.write('# the helper really is called by a lib that driver sources and really is defined nowhere in its closure.\n')
            fh.write('# Remove lines as the tree is cleaned up. Never add a line to make a new failure quiet - fix the driver.\n')
            fh.write('# count: %d\n' % len(set(got)))
            for d, l, h in sorted(set(got)):
                fh.write('%s\t%s\t%s\n' % (d, l, h))
        print('lib closure: baseline written with %d finding(s)' % len(set(got)))
        return 0
    base, declared = load_baseline()
    problem = baseline_problem(base, declared)
    if problem:
        print('lib closure: RED - ' + problem)
        return 1
    new = [g for g in got if g not in base]
    for driver, lib, helper in new:
        print("lib closure: NEW - %s sources lib/%s, which calls %s(), and %s() is defined nowhere in that driver's closure"
              % (driver, lib, helper, helper))
    print('lib closure: %d finding(s), %d new, baseline accepts %d' % (len(got), len(new), len(base)))
    return 1 if new else 0
    for driver, lib, helper in got:
        print("lib closure: %s sources lib/%s, which calls %s(), and %s() is defined nowhere in that driver's closure"
              % (driver, lib, helper, helper))
    print('lib closure: %d finding(s) over %d driver(s)'
          % (len(got), len([f for f in os.listdir(ROOT) if f.endswith('.sh')])))
    return 1 if got else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
