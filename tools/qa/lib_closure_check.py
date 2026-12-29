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
# A DEFINITION CAN BE INDENTED. exit_chain_selftest.sh defines restorewm() inside a case arm four spaces in, and a pattern
# anchored at column 0 called that a missing dependency while the definition sat on the line above it. Indented text in a
# heredoc can add a name to the universe, which can only remove findings, never invent one.
DEF_RE = re.compile(r'^[ \t]*([A-Za-z_][A-Za-z0-9_]*)\(\)', re.M)
# A call is a name in COMMAND POSITION after comments and quoted strings are gone: start of line, after a separator, after a
# shell keyword that opens a command, or inside a substitution. Prose in comments and text in strings are the noise this
# avoids - without that, "one", "row" and "written" appear thousands of times and the check is worthless.
# A CALL IS A NAME IN COMMAND POSITION, AND FOUR THINGS THAT LOOK LIKE ONE ARE NOT. The regex states the position; the
# filters state what is not a call: an assignment (name=), a case label (a line that starts "name)"), an optional hook the
# file tests for with declare -F / type -t / command -v, and an external command (on PATH, or adb, which is the device tool
# and is never on the checker's PATH by design). Without them a library's `bad=0` read as a call to bad(), `v=$($AD ...)`
# as a call to v(), `ok)` as a call to ok(), and every `sleep 1` as a helper no closure could ever define - 151 of the 448
# accepted baseline findings were sleep and 97 were adb.
# A KEYWORD IS NOT THE COMMAND AFTER IT. The alternation let `^` match before the keyword arm, so the first word of a
# line was captured even when that word was `if`, `then` or `while`: CALL_RE.findall on
# `    if crashed "${ROWLOG:-}"; then` returned ['if', 'then'], the name in command position was never examined, and every
# call in an if/then/while/do/! position was invisible. commands('lib/row_cells.inc.sh') came back with 22 names and
# crashed was not one of them, though the lib calls it at :218 and :267. So the keywords are consumed as a prefix - a
# line can open with several of them, as `if ! helper` does - and a keyword can never be the captured name.
# Keywords that open a command: the word after one of these is in command position. `for`, `case` and `select` are NOT
# here - they open a NAME, not a command - and no keyword is ever the captured name itself.
KEYWORD_OPENS = ('then|do|else|elif|if|while|until|time')
KEYWORD_NAMES = ('then|do|else|elif|if|while|until|time|done|fi|esac|for|case|select|function|in')
CALL_RE = re.compile(
    r'(?:^|[;&|({])\s*(?:(?:' + KEYWORD_OPENS + r'|!)\s+)*\(?\s*'
    r'((?!(?:' + KEYWORD_NAMES + r')\b)[a-z][a-z0-9_]*)\b(?!\s*[-+*/]?=)')
# A WORD THAT STARTS WITH $ IS A VARIABLE, NOT A COMMAND NAME. The pattern used to allow a leading `\$?`, so
# lib/env_precondition.inc.sh:102's `if $probe boot` - a function name passed in a variable - was read as a call to
# probe(), and 19 drivers that source the precondition lib were told they had not defined a helper that no driver is
# supposed to define. What a variable holds cannot be resolved here, so it is not a dependency this check can name.
HOOK_RE = re.compile(r'\b(?:declare\s+-F|type\s+-t|command\s+-v)\s+([a-z][a-z0-9_]*)')
EXTERNAL = {'adb'}
STRING_RE = re.compile(r"'[^']*'|\"[^\"]*\"")
# A SOURCE LINE'S TARGET IS NOT A STRING THIS READER CAN PAIR QUOTES ON. The forms this tree uses are
#   . "$(dirname "$0")/lib/X.inc.sh"                  . "$(cd "$(dirname "$0")" && pwd)/lib/X.inc.sh"
#   . "$HERE/lib/X.inc.sh"                            . "$(dirname "${BASH_SOURCE[0]}")/lib/X.inc.sh"
#   . tools/qa/lib/X.inc.sh                           . "$(dirname "${BASH_SOURCE[0]}")/row_cell_text.inc.sh"
# and every quoted one carries a nested "$(...)" inside its own double quotes, so a pattern that paired quotes on the line
# stopped at the inner one. SRC_RE matched the first form only: md_task_rows.sh sources seven libs as the second form and
# one as the first, so closure_of(md_task_rows.sh) returned almost nothing and the check reasoned over a closure the driver
# never had. The $HERE/lib form (89 lines over 21 drivers) and the plain relative form were invisible the same way, and so
# was every lib-to-lib edge (a lib sources its sibling without the lib/ prefix), which is why one no-op hook ended up
# defined in three includes to keep this check green. The target is read as the .inc.sh name the line names, with the
# comment tail removed so a note about another lib is not read as a source edge.
# A SOURCE LINE CAN CARRY ITS OWN ENVIRONMENT IN FRONT OF IT. term_text_selftest.sh sources its row driver as
# `ADB=false TT_PREDICATES_ONLY=1 . "$HERE/term_text_rows.sh"`, and a pattern that wanted the '.' first saw no edge at all:
# ten tt*_ok predicates defined by the file it sources read as ten missing dependencies. Leading VAR=value words are part
# of the source line, not a different statement.
SRC_LINE = re.compile(r'^\s*(?:(?:[A-Za-z_][A-Za-z0-9_]*=(?:\S*|"[^"]*")|then|else|do|elif|if|\{)\s+)*(?:\.|source)\s')
# A SOURCE LINE WITH NO LITERAL NAME LEAVES THE CLOSURE UNKNOWABLE. verdict_selftest.sh sources `. "$ROWS"` and
# `. "$INC"`, and esctap_verdict_selftest.sh reads a function out of another file with sed and evals it. What such a driver
# can call is not a fact this reader can establish, so the driver is ABSTAINED, not reported: a finding there would be a
# claim about a closure the check never saw, which is the failure mode this whole file exists to prevent.

LIB_REF = re.compile(r'([A-Za-z0-9_.-]+\.sh)\b')
COMMENT_TAIL = re.compile(r'\s+#.*$')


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
        if top == 'param':
            # A PARAMETER EXPANSION IS NOT A COMMAND. `${row%%$'\t'*}` and `${line##*result=}` put a bare word at what
            # looks like the start of a command, so a variable named row or line read as a call to row() or line(). The
            # expansion is blanked to its closing brace; nested braces keep their own frame.
            if c == '}':
                stack.pop()
            elif c == '{':
                stack.append('param')
            out.append(' ')
        elif top == 'arith':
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
                out.append('( ')
                i += 2
                continue
            elif c == '$' and i + 1 < n and line[i + 1] == '{':
                stack.append('param')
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
            out.append('( ')
            i += 2
            continue
        elif c == '$' and i + 1 < n and line[i + 1] == '{':
            stack.append('param')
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


# A CASE ARM IS NOT A COMMAND, AND case_pattern_end() ONLY SEES ONE AT THE START OF A LINE. The tree writes arms inline as
# often as it writes them on their own line - `case "$pass" in down) k=$DOWN ;; right) k=$RIGHT ;; esac` and
# `case "$1" in enter) set -- 66 ;; back) set -- 4 ;; esac` - and every one of those labels read as a call to a helper
# named right() or back(). The arm is the pattern before a ')' that follows ` in ` or `;;`, and it is blanked here.
CASE_ARM_RE = re.compile(r'(?:(?<=;;)|(?<= in )|(?<=\tin)|(?<=\nin))\s*[^\s()\'"]*\)')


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
        line = CASE_ARM_RE.sub(lambda m: ' ' * len(m.group(0)), line)
        for m in CALL_RE.finditer(line):
            name = m.group(1)
            if not line[:m.start(1)].strip() and line[m.end(1):m.end(1) + 1] == ')':
                continue
            if name in hooks or name in EXTERNAL or shutil.which(name):
                continue
            out.add(name)
    return out


def lib_files():
    """The scripts a source line can resolve to, by basename: the includes, then the drivers beside them."""
    out = set()
    for d in (os.path.join(ROOT, 'lib'), ROOT):
        if os.path.isdir(d):
            out |= {f for f in os.listdir(d) if f.endswith('.sh')}
    return out


def dynamic_sources(path):
    """True when this file sources something whose name is not literal, so its closure cannot be computed."""
    for line in read(path).splitlines():
        if not SRC_LINE.match(line):
            continue
        if not LIB_REF.search(COMMENT_TAIL.sub('', line)):
            return True
    return False


def sources_of(path):
    """The lib basenames this file sources, in every shape the tree writes a source line in."""
    if os.environ.get('SABOTAGE'):
        return set()  # the switch: a closure that ignores its source edges must red the case that only they make quiet
    libs = lib_files()
    out = set()
    for line in read(path).splitlines():
        if not SRC_LINE.match(line):
            continue
        m = LIB_REF.search(COMMENT_TAIL.sub('', line))
        if m and m.group(1) in libs:
            out.add(m.group(1))
    return out


UNRESOLVED = []  # (driver, name, line) for a source line whose target this reader cannot resolve


def unresolved_sources(path):
    """The source lines whose target is not a file in the tree, so this driver's closure cannot be computed.

    A SELF-TEST THAT WRITES A DRIVER INTO A TEMP DIR AND SOURCES IT IS THE NORMAL SHAPE HERE, not a defect: `. "$TMP/nb.sh"`
    is how landscape_tabstrip_selftest.sh drives the very nb() the row drives, and row_window_selftest.sh does the same with
    a copy of its reader. The name in that line is not a file this check can read, so the honest answer is that the closure
    is unknown - not that the driver sources lib/<its own name>, which is what this check used to say: it resolved nothing,
    fell back to lib/<driver>, found nb() missing from that invented lib's closure, and printed a finding about a file that
    does not exist. A finding invented on a clean tree is worse than an abstention that says its name, because it turns the
    gate red for a tree that is fine and teaches the reader to ignore the gate.
    """
    libs = lib_files()
    out = []
    for line in read(path).splitlines():
        if not SRC_LINE.match(line):
            continue
        m = LIB_REF.search(COMMENT_TAIL.sub('', line))
        if m and m.group(1) not in libs:
            out.append((m.group(1), line.strip()))
    return out


def lib_path(name):
    # A SOURCE LINE CAN NAME A SCRIPT THAT IS NOT AN INCLUDE. gitcmd_selftest.sh sources gitcmd_rows.sh - a driver in the
    # same directory - to run that driver's own row bodies as its test subjects, and pty_vline_selftest.sh sources
    # pty_rows.sh the same way. LIB_REF only matched a name ending .inc.sh, so those edges did not exist for this reader and
    # every helper the self-test inherited from the driver it sources (thirteen in gitcmd_selftest.sh alone) read as a
    # missing dependency. A name resolves in lib/ first, where every include lives, and then beside the sourcing file.
    for cand in (os.path.join(ROOT, 'lib', name), os.path.join(ROOT, name)):
        if os.path.exists(cand):
            return cand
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


NEEDS_CALL = re.compile(r'^\s*[a-z_]*_needs\s+([^#\n]+)$', re.M)
EXIT_CODE = re.compile(r'\bexit\s+(\d+)\b')


def caller_supplied(text):
    """(names a lib declares AND enforces as the caller's, the contract line) - or (set(), None).

    A LIB THAT WRITES DOWN WHAT IT NEEDS AND CHECKS IT IS NOT THE `crashed` DEFECT. ready.inc.sh declares in its header that
    the calling script supplies txt, ctrl, status and adb, checks every one of them with `command -v` at the point of use,
    prints them all at once, and exits 97 - a code no row verdict uses - so the failure cannot be read as a device reading.
    A lib calling a name nothing supplies fails silently into a verdict; this one refuses to run. The check could not tell
    the two apart and reported six hits against that one file.

    THE EXEMPTION IS EARNED BY THREE FACTS READ FROM THE LIB, and all three are required: the name is passed to the lib's own
    `_..._needs` contract call, the lib tests names with `command -v` (or `declare -F`), and its failure exits with a code no
    row verdict uses (0, 1 and 2 are verdict codes; anything else is the script refusing). A lib that says it needs a name
    and does not check it keeps its hit, because a reader who trusts the header would be wrong.
    """
    names, line = set(), None
    for m in NEEDS_CALL.finditer(text):
        for n in re.split(r'[\s"]+', m.group(1).strip()):
            n = n.strip('"\'')
            if re.match(r'^[A-Za-z_][A-Za-z0-9_]*$', n):
                names.add(n)
        line = line or text[:m.start()].count('\n') + 1
    if not names:
        return set(), None
    if 'command -v' not in text and 'declare -F' not in text:
        return set(), None
    codes = [int(c) for c in EXIT_CODE.findall(text)]
    if not any(c not in (0, 1, 2) for c in codes):
        return set(), None
    return names, line


EXEMPT = []


def findings():
    # THE UNIVERSE IS DRIVER-DEFINED HELPERS, not every function in the tree. A helper a lib expects the driver to supply is
    # one some driver defines; names that only a lib defines are already in every closure that sources it, and names that
    # shadow real commands (a driver-local adb() or sleep() wrapper) are the tree's business, not a missing dependency.
    universe = set()
    for f in os.listdir(ROOT):
        if f.endswith('.sh'):
            universe |= definitions(os.path.join(ROOT, f))
    # AND A HELPER ONLY A LIB DEFINES IS A HELPER. The universe used to be driver-defined alone, on the reasoning that a name
    # only a lib defines is in every closure that sources it - true of the lib, false of the driver that calls it without
    # sourcing that lib, which is the whole 2026-12-27 shape: texts() lives in lib/screen.inc.sh, r11a_hunk_rows.sh calls it
    # from the driver body, and the name was outside this rule's world. Both halves of the night fell through that gap.
    libdir = os.path.join(ROOT, 'lib')
    if os.path.isdir(libdir):
        for f in os.listdir(libdir):
            if f.endswith('.inc.sh'):
                universe |= definitions(os.path.join(libdir, f))
    out = []
    for f in sorted(os.listdir(ROOT)):
        if not f.endswith('.sh') or f.endswith('.inc.sh'):
            continue  # a top-level include is judged in the closure of the drivers that source it, never on its own
        driver = os.path.join(ROOT, f)
        unres = unresolved_sources(driver)
        if unres:
            # NAMED, NOT SILENT, AND NOT INVENTED: the driver's closure is unknown because a source line names a file this
            # reader cannot resolve, so nothing is claimed about it. main() counts these against a ceiling.
            for name, line in unres:
                UNRESOLVED.append((f, name, line))
            continue
        names, libs = closure_of(driver)
        own = definitions(driver)
        if dynamic_sources(driver) or any(dynamic_sources(lp) for lp in libs):
            continue  # the closure is unknowable here: abstain rather than describe a closure this check never saw
        # THE DRIVER'S OWN CALLS ARE THE OTHER HALF OF THE QUESTION, AND THIS CHECK ONLY EVER ASKED ONE. Every finding above
        # is a call made BY A LIB; a driver that calls a helper defined only in a lib it never sources was invisible, because
        # the universe is driver-defined and a driver's own calls were never scanned at all. That is the shape of the
        # 2026-12-27 run: r11a_hunk_rows.sh called texts() from the driver body, texts() is defined in lib/screen.inc.sh,
        # the driver sourced twenty libs and not that one, and thirty `RTXT=$(texts ...)` reads were thirty status-127s
        # whose stderr a 2>/dev/null had already eaten.
        for call in sorted(commands(driver)):
            if call in universe and call not in names:
                out.append((f, f, call))
        for lp in sorted(libs):
            # The rule: a lib's call must be satisfied by the lib's own closure or by the driver. What neither defines is a
            # name bash resolves at run time - the "command not found" that started this. A name the lib itself declares and
            # enforces as the caller's is exempt, and the exemption is printed so the next reader sees why it passed.
            supplied, contract_line = caller_supplied(open(lp, errors='ignore').read())
            for call in sorted(commands(lp)):
                if call in names or call in own:
                    continue
                if call in supplied:
                    EXEMPT.append((f, os.path.basename(lp), call, contract_line))
                    continue
                if call in universe:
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
    # A SOURCE LINE BUILT AT RUNTIME IS NAMED AND CAPPED, NOT INVENTED INTO lib/<driver>. A driver that sources "$TMP/x.sh"
    # makes its closure unknowable; the check must say so once, and must not also report the helper that file defines.
    open(os.path.join(d, 'dyn.sh'), 'w').write('. "$TMP/generated.sh"\ncaller; helper_a\n')
    global ROOT
    was, ROOT = ROOT, d
    try:
        del UNRESOLVED[:]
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
    case('the heredoc body does not hide the call that follows it', 'e.sh' in [g[0] for g in got2])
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
    # THE SOURCE FORMS THIS TREE ACTUALLY USES, AND THE TWO THAT WERE INVISIBLE. md_task_rows.sh sources seven libs as
    # `. "$(cd "$(dirname "$0")" && pwd)/lib/X.inc.sh"` and one as `. "$(dirname "$0")/lib/X.inc.sh"`; the old
    # SRC_RE saw only the second shape, so the check reasoned over a closure the first seven were not in. $HERE/lib/ is
    # the form 21 drivers use and was invisible too. Each form is paired with a driver that defines the helper and one
    # that does not, so a source rule that matched nothing could not pass by being quiet.
    open(os.path.join(d, 'lib', 'v.inc.sh'), 'w').write('v_use() { helper_v; }\n')
    open(os.path.join(d, 'j.sh'), 'w').write(
        '. "$(cd "$(dirname "$0")" && pwd)/lib/v.inc.sh"\nhelper_v() { :; }\n')
    open(os.path.join(d, 'k.sh'), 'w').write('. "$(cd "$(dirname "$0")" && pwd)/lib/v.inc.sh"\n')
    open(os.path.join(d, 'l.sh'), 'w').write('HERE=$(dirname "$0")\n. "$HERE/lib/v.inc.sh"\nhelper_v() { :; }\n')
    open(os.path.join(d, 'm.sh'), 'w').write('HERE=$(dirname "$0")\n. "$HERE/lib/v.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got5 = findings()
    finally:
        ROOT = was
    case('the cd-and-pwd source form puts the lib in the driver\'s closure',
         not [g for g in got5 if g[0] == 'j.sh'])
    case('a driver that does not define the helper the cd-form lib calls is named',
         [g for g in got5 if g[0] == 'k.sh'] == [('k.sh', 'v.inc.sh', 'helper_v')])
    case('the $HERE/lib source form is followed too',
         [g for g in got5 if g[0] == 'm.sh'] == [('m.sh', 'v.inc.sh', 'helper_v')])
    # A CALL IN A KEYWORD'S POSITION IS THE COMMAND AFTER THE KEYWORD, NOT THE KEYWORD. CALL_RE.findall on
    # `    if crashed "${ROWLOG:-}"; then` returned ['if', 'then'], so no call in an if/then/while/do/! position was ever
    # examined: commands('lib/row_cells.inc.sh') came back without crashed(), which the lib calls at :218 and :267. The
    # driver that defines every one of them sits beside the driver that defines none, so a rule that swallowed a real call
    # could not pass here either.
    open(os.path.join(d, 'lib', 'u.inc.sh'), 'w').write(
        'u_use() {\n'
        '  if helper_u "${ROWLOG:-}"; then :; fi\n'
        '  while helper_w; do break; done\n'
        '  ! helper_x && :\n'
        '  helper_y\n'
        '}\n')
    open(os.path.join(d, 'n.sh'), 'w').write(
        '. "$(dirname "$0")/lib/u.inc.sh"\n'
        'helper_u() { :; }\nhelper_w() { :; }\nhelper_x() { :; }\nhelper_y() { :; }\n')
    open(os.path.join(d, 'o.sh'), 'w').write('. "$(dirname "$0")/lib/u.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got6 = findings()
    finally:
        ROOT = was
    case('a call in an if/while/! position is read as a call',
         [g for g in got6 if g[0] == 'o.sh'] == [('o.sh', 'u.inc.sh', 'helper_u'), ('o.sh', 'u.inc.sh', 'helper_w'),
                                                 ('o.sh', 'u.inc.sh', 'helper_x'), ('o.sh', 'u.inc.sh', 'helper_y')])
    case('a driver that defines every call the lib makes in a keyword position is quiet',
         not [g for g in got6 if g[0] == 'n.sh'])
    case('a keyword itself is never a finding',
         not [g for g in got6 if g[2] in ('if', 'then', 'while', 'do', 'done', 'fi')])
    # A VARIABLE IN COMMAND POSITION IS NOT A CALL TO A FUNCTION OF THAT NAME. lib/env_precondition.inc.sh:102 passes a
    # function name in a variable (`if $probe boot`); reading that word as probe() named a helper 19 drivers were told they
    # had not defined. The driver that defines probe() is in the same fixture, so the universe still holds the name and a
    # rule that read `$probe` as a call would have to red here.
    open(os.path.join(d, 'lib', 't.inc.sh'), 'w').write(
        't_use() { local p="$1"; if $p boot; then :; fi; $p stop; }\n')
    open(os.path.join(d, 'q.sh'), 'w').write('. "$(dirname "$0")/lib/t.inc.sh"\nprobe() { :; }\n')
    open(os.path.join(d, 'r.sh'), 'w').write('. "$(dirname "$0")/lib/t.inc.sh"\n')
    was, ROOT = ROOT, d
    try:
        got7 = findings()
    finally:
        ROOT = was
    case('a variable in command position is not a call to a function of that name',
         not [g for g in got7 if g[2] == 'probe'])
    # THE BASELINE'S OWN GUARD: a file that declares a size it does not hold, or declares none, must red rather than pass.
    case('a baseline with no declared count reds', baseline_problem({('a', 'b', 'c')}, None) is not None)
    case('a baseline holding more than it declares reds', baseline_problem({('a', 'b', 'c')}, 0) is not None)
    case('a baseline holding exactly what it declares is quiet', baseline_problem({('a', 'b', 'c')}, 1) is None)
    # THE TWO NIGHTS THIS CHECK WAS WIDENED FOR, IN THE SHAPE THEY REALLY HAD. Neither was a finding before: the universe
    # held only driver-defined names, and a driver's own calls were never scanned at all.
    #   fg_wait - a helper a LIB defines, called by ANOTHER LIB, in a driver that never sources the defining lib. Every cold
    #             start answered "fg_wait: command not found" and the row reported that the app had not drawn.
    #   texts   - a helper a LIB defines, called by the DRIVER in `RTXT=$(texts sftp-wait)`. Thirty iterations of that were
    #             thirty status-127s behind a discarded stderr, and the row wrote "none of the 30 dumps could be read".
    open(os.path.join(d, 'lib', 'fgsnap.inc.sh'), 'w').write('fg_wait() { :; }\n')
    open(os.path.join(d, 'lib', 'ready.inc.sh'), 'w').write('fresh() { fg_wait; }\n')
    open(os.path.join(d, 'lib', 'screen.inc.sh'), 'w').write('texts() { :; }\n')
    open(os.path.join(d, 'h.sh'), 'w').write(
        '. "$(dirname "$0")/lib/ready.inc.sh"\nRTXT=$(texts sftp-wait 2>/dev/null)\n')
    open(os.path.join(d, 'i.sh'), 'w').write(
        '. "$(dirname "$0")/lib/ready.inc.sh"\n. "$(dirname "$0")/lib/fgsnap.inc.sh"\n'
        '. "$(dirname "$0")/lib/screen.inc.sh"\nRTXT=$(texts sftp-wait 2>/dev/null)\n')
    was, ROOT = ROOT, d
    try:
        got3 = findings()
    finally:
        ROOT = was
    case('fg_wait: a lib calls a helper another lib defines and the driver never sources it',
         ('h.sh', 'ready.inc.sh', 'fg_wait') in got3)
    case('texts: the driver itself calls a helper a lib defines, inside $( )',
         ('h.sh', 'h.sh', 'texts') in got3)
    case('the same calls in a driver that sources both defining libs are quiet',
         not [g for g in got3 if g[0] == 'i.sh'])
    os.environ['SABOTAGE'] = '1'
    try:
        was, ROOT = ROOT, d
        try:
            got4 = findings()
        finally:
            ROOT = was
    finally:
        del os.environ['SABOTAGE']
    case('SABOTAGE=1 reds the quiet case, so the source edges are what make it quiet',
         'i.sh' in [g[0] for g in got4])
    # THE DEFAULTED-ANSWER SHAPE, WHICH IS WHAT MADE THE TWO NIGHTS DANGEROUS RATHER THAN MERELY BROKEN: a row that reads
    # `X=$(helper ...)` and then `${X:-0}` cannot tell "the helper never ran" from "the helper counted zero".
    open(os.path.join(d, 'j.sh'), 'w').write(
        'RTXT=$(texts sftp-wait)\necho "${RTXT:-0}"\n')
    open(os.path.join(d, 'k.sh'), 'w').write(
        'RTXT=$(texts sftp-wait)\necho "$RTXT"\n')
    was, ROOT = ROOT, d
    try:
        got5 = findings()
        marked = defaulted_reads(got5)
    finally:
        ROOT = was
    case('a source line built at runtime is named as unresolved, and its helper is not reported as missing',
         [u for u in UNRESOLVED if u[0] == 'dyn.sh'] != [] and not [g for g in got if g[0] == 'dyn.sh'])
    case('a call that does not resolve and whose answer is read with a default is marked',
         marked.get(('j.sh', 'j.sh', 'texts')) == 'RTXT')
    case('the same call read without a default is not marked',
         ('k.sh', 'k.sh', 'texts') not in marked)
    print('lib_closure_check self-test: %d case(s) wrong' % fails)
    return 1 if fails else 0


BASELINE = os.path.join(ROOT, 'lib_closure_baseline.txt')


def why(driver, lib, helper):
    """The reason a baseline line carries, generated from the tree so it cannot drift from what it describes."""
    definer = 'nowhere'
    libs = ['lib/' + f for f in sorted(os.listdir(os.path.join(ROOT, 'lib')))
            if f.endswith('.inc.sh')] if os.path.isdir(os.path.join(ROOT, 'lib')) else []
    for name in libs + [f for f in sorted(os.listdir(ROOT)) if f.endswith('.sh')]:
        path = os.path.join(ROOT, name)
        if os.path.exists(path) and helper in definitions(path):
            definer = os.path.basename(name)
            break
    if lib == driver:
        return 'the driver calls %s() itself and never sources %s, which defines it' % (helper, definer)
    return 'lib/%s calls %s() and the driver sources that lib but never sources %s, which defines it' % (lib, helper, definer)


# THE SAME FAMILY AS `2>/dev/null`, AND THE REASON THIS RULE IS WORTH WIDENING FOR. A row that writes `X=$(helper ...)` and then
# reads `$X` with a default - `${X:-0}`, `${X:-}`, `${X-}` - has turned "the helper did not run" into "the helper answered
# zero". dcnt's caller in pty_rows.sh compares `${CS:-0} -ge 1`, and texts' caller in r11a_hunk_rows.sh counted its answer;
# both were status-127s behind a silent failure, and both would have reached a verdict as a number. The finding is the same
# finding - the call does not resolve - but the default is what makes it dangerous, so it is said on the line rather than
# left to be rediscovered.
def defaulted_reads(got):
    """{(driver, script, helper): variable} for the unresolved calls whose answer the row reads with a default."""
    out = {}
    for driver, script, helper in got:
        path = driver if script == driver else script
        path = os.path.join(ROOT, path)
        if not os.path.exists(path):
            continue
        assign = re.compile(r'^[ \t]*(?:local[ \t]+)?([A-Za-z_][A-Za-z0-9_]*)=\$\(\s*' + re.escape(helper) + r'\b')
        for line in read(path).splitlines():
            m = assign.match(line)
            if not m:
                continue
            var = m.group(1)
            if re.search(r'\$\{' + re.escape(var) + r':?[-=]', read(os.path.join(ROOT, driver))):
                out[(driver, script, helper)] = var
                break
    return out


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
            # THE REASON COLUMN IS NOT PART OF THE IDENTITY. A line may carry a fourth column saying why it is accepted;
            # the finding it accepts is still (driver, lib, helper), so the same finding with a rewritten reason is not a
            # new entry and a line without a reason is not a different one.
            out.add(tuple(line.split('\t')[:3]))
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
    ceil = argv[argv.index('--unresolved-ceiling') + 1] if '--unresolved-ceiling' in argv else None
    got = findings()
    if '--write-baseline' in argv:
        with open(BASELINE, 'w', encoding='utf-8') as fh:
            fh.write('# Accepted lib-closure findings, one "driver\tlib\thelper" per line. A LINE HERE IS DEBT, NOT A PASS:\n')
            fh.write('# the helper really is called by a lib that driver sources and really is defined nowhere in its closure.\n')
            fh.write('# Remove lines as the tree is cleaned up. Never add a line to make a new failure quiet - fix the driver.\n')
            fh.write('# count: %d\n' % len(set(got)))
            for d, l, h in sorted(set(got)):
                fh.write('%s\t%s\t%s\t%s\n' % (d, l, h, why(d, l, h)))
        print('lib closure: baseline written with %d finding(s)' % len(set(got)))
        return 0
    base, declared = load_baseline()
    problem = baseline_problem(base, declared)
    if problem:
        print('lib closure: RED - ' + problem)
        return 1
    new = [g for g in got if g not in base]
    marked = defaulted_reads(got)
    # A LINE THE TREE HAS OUTGROWN IS SAID OUT LOUD, NOT LEFT TO ROT. The baseline was two entries ahead of the tree for two
    # days (53 declared, 51 found) and nothing reported it: a ratchet that only ratchets one way keeps accepting debt the
    # tree has already paid, and the count stops meaning anything. A stale line is red until it is removed, so the number in
    # the header is the number of real findings.
    stale = [g for g in base if g not in set(got)]
    for driver, lib, helper in new:
        # A DRIVER'S OWN CALL HAS NO LIB TO NAME. When the call is made in the driver body, `lib` is the driver itself, and
        # the old text said "sources lib/r03_tab_rows.sh" - a file that does not exist, which is the same invented path this
        # check was fixed for above. The two cases say what they are.
        if lib == driver:
            print("lib closure: NEW - %s calls %s() in its own body, and %s() is defined in no lib that driver sources"
                  % (driver, helper, helper))
        else:
            print("lib closure: NEW - %s sources lib/%s, which calls %s(), and %s() is defined nowhere in that driver's closure"
                  % (driver, lib, helper, helper))
    for driver, lib, helper in stale:
        print('lib closure: STALE - %s / %s / %s is in the baseline and is not a finding any more; remove the line'
              % (driver, lib, helper))
    for driver, lib, helper, line in sorted(set(EXEMPT)):
        print('lib closure: CALLER-SUPPLIED - %s sources lib/%s, which calls %s(): %s is declared in that lib\'s own contract '
              'call (line %s), tested with command -v, and its failure exits with a code no row verdict uses'
              % (driver, lib, helper, helper, line))
    for driver, lib, helper in new:
        if (driver, lib, helper) in marked:
            print("lib closure: NEW - %s reads its answer with a default (\${%s:-...}), so a call that never ran reaches the"
                  " row as a number it can pass on" % (helper, marked[(driver, lib, helper)]))
    print('lib closure: %d finding(s), %d new, %d stale, baseline accepts %d, %d of them read their answer with a default'
          % (len(got), len(new), len(stale), len(base), len(marked)))
    rc = 1 if new or stale else 0
    # A CLOSURE THIS CHECK CANNOT RESOLVE IS COUNTED, NAMED AND CAPPED. Silence would be a check that has stopped checking,
    # and an invented finding is worse; a number with a ceiling is neither. `--unresolved-ceiling` carries one line per
    # accepted case with its reason, and the same asymmetry as every other ratchet here: a case that is not listed reds, and
    # a listed case the tree has outgrown reds too, so the file only ever shrinks.
    resolved = len([f for f in sorted(os.listdir(ROOT)) if f.endswith('.sh') and not f.endswith('.inc.sh')]) - len({u[0] for u in UNRESOLVED})
    print('lib closure: %d closures resolved . %d unresolved (named)' % (resolved, len(UNRESOLVED)))
    for driver, name, line in UNRESOLVED:
        print('lib closure: UNRESOLVED - %s sources a path this reader cannot resolve (%s), so its closure is unknown: %s'
              % (driver, name, line[:120]))
    if ceil is not None:
        want = {}
        for line in open(ceil):
            line = line.strip()
            if not line or line.startswith('#'):
                continue
            if line.startswith('ceiling='):
                declared = int(line.split('=', 1)[1].split()[0])
                continue
            parts = line.split('|', 2)
            if len(parts) == 3:
                want[(parts[0].strip(), parts[1].strip())] = parts[2].strip()
        have = {(d, n): l for d, n, l in UNRESOLVED}
        for key, reason in sorted(want.items()):
            if key not in have:
                print('lib closure: STALE - %s / %s is listed as unresolved and is not any more; remove the line' % key)
                rc = 1
        for key in sorted(have):
            if key not in want:
                print('lib closure: RED - %s / %s is unresolved and carries no line in %s' % (key[0], key[1], ceil))
                rc = 1
        if len(have) != declared:
            print('lib closure: RED - %s declares ceiling=%d and the tree holds %d' % (ceil, declared, len(have)))
            rc = 1
    return rc
    for driver, lib, helper in got:
        print("lib closure: %s sources lib/%s, which calls %s(), and %s() is defined nowhere in that driver's closure"
              % (driver, lib, helper, helper))
    print('lib closure: %d finding(s) over %d driver(s)'
          % (len(got), len([f for f in os.listdir(ROOT) if f.endswith('.sh')])))
    return 1 if got else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
