#!/usr/bin/env python3
"""emitter_args_check.py - every res/resn/resm call site passes as many arguments as its emitter reads.

WHY THIS EXISTS
  A shell function called with too few arguments does not fail: the missing ones expand to the empty string and the call
  writes a blank slot. Run 48203995910 is the case - resm() reads four arguments (id, feature, ok, evidence) and
  R01-SAF-12MB-TEXT was called with three, so its evidence sentence went into the ignored $3 and the ledger carried an
  empty cell for the row that stands behind the 12 MB claim. Patch 20 fixed that instance; this check is the class.
  The arity is not assumed: it is read from each script's own definition of the emitter (the highest $N the body uses),
  so a script that changes its emitter's shape moves the check with it, and a call site that drops an argument is
  reported at the line that dropped it. Two scripts define resn differently - pty_resize_rows.sh reads three arguments,
  qa_touch.sh reads four - and that is not a special case here, because nothing in this file holds a number for it.

  Every emitter the tree writes rows with is checked: res, resn, resm, and the two NO-SIGNAL and guarded emitters resnc
  and resq. And every command position in a line is a call site, not only the first word: a row written after a `&&`, a
  `;` chain, an `if ...; then`, a `for ...; do` or an env assignment is checked the same way. Before that, about a
  hundred sites in this tree were invisible to the checker, including all five resnc/resq calls.

  THE COUNT IS CHECKED BOTH WAYS. A call that drops an argument writes a blank or shifted slot; a call that passes one
  the emitter does not read has it silently discarded by the shell, so whatever it carried never reaches the row. Five
  sites in this tree were over their emitter's arity, and two of them were the NO-SIGNAL calls for F09-GREP-ROW and
  F09-FROM-TREE, which passed "0" in an ok slot their resn does not have: a NO-SIGNAL there would have printed
  "NO-SIGNAL: 0" with the reason gone. They are fixed in the patch that added the check, so the rule starts green on
  the tree it lands on, and the self-test drives an over-long call red.

WHAT IT CATCHES BESIDES THE COUNT
  A call that passes the right COUNT with the ok flag in the feature slot. Patch 23 made exactly that call -
  `resm BRACKET-JUMP-CHANNEL 1 "<feature>" "<evidence>"` - and would have shipped "| BRACKET-JUMP-CHANNEL | 1 | MANUAL |"
  with the feature text dropped, green under a count. The feature slot is not assumed either: it is the field of the
  emitter's own emitted row that sits under the header's "Feature" column, so a bare 0 or 1 there reds.

WHAT IT DOES NOT CATCH
  A call whose last argument is an empty string on purpose, and a feature slot holding a wrong-but-non-flag word. Both
  are visible in the ledger; guessing at them from source would red correct rows.

USAGE
  python3 tools/qa/emitter_args_check.py               exit 0 when every call site passes its emitter's argument count
  python3 tools/qa/emitter_args_check.py --list        one line per call site: file:line emitter argc arity
  python3 tools/qa/emitter_args_check.py --self-test   prove the checker reds a short call and passes a full one
"""
import os
import re
import sys

EMITTERS = ("res", "resn", "resm", "resnc", "resq")
HERE = os.path.dirname(os.path.abspath(__file__))


def scripts(root):
    for base, _dirs, files in os.walk(root):
        for f in sorted(files):
            if f.endswith(".sh") or f.endswith(".inc.sh"):
                yield os.path.join(base, f)


def _body(src, name):
    """The emitter's own definition body; None when this file does not define it."""
    m = re.search(r"^%s\(\)\s*\{" % re.escape(name), src, re.M)
    if not m:
        return None
    depth, i = 0, m.start()
    while i < len(src):
        if src[i] == "{":
            depth += 1
        elif src[i] == "}":
            depth -= 1
            if depth == 0:
                break
        i += 1
    return src[m.start():i + 1]


def arity_of(src, name):
    """The highest $N the emitter's own body reads; None when this file does not define it."""
    body = _body(src, name)
    if body is None:
        return None
    # $4 and ${4} are the same argument; $((...)) and ${x#...} are not argument references at all.
    refs = [int(n) for n in re.findall(r"\$\{?([1-9])\}?(?![0-9(])", body)]
    return max(refs) if refs else None


# THE EMITTER'S OWN ARITY DISPATCH IS PART OF ITS CONTRACT. lib/rows.inc.sh's resn takes ID FEATURE OK EVIDENCE and
# opens with `[ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"`, because 35 of the copies it replaces are called as
# `resn ID FEATURE REASON` - their own third argument is the reason, and the fourth is not passed at all. Deleting those
# copies onto the shared emitter is the point of the migration, so 151 call sites in this tree are three arguments to a
# definition that reads four, and every one of them is correct. A check that reads only the highest $N calls all 151
# wrong: its rule is narrower than the emitter's documented contract, which is the same shape as the readers that went
# blind tonight. So the dispatch is read from the body, and the lowest count it accepts is what a short call is judged by.
DISPATCH = re.compile(r"\[\s*\$#\s+-ge\s+([1-9])\s*\]\s*\|\|\s*set\s+--")


def dispatch_of(src, name):
    """The lowest argument count this emitter's own body accepts, or None when it accepts only its full arity.

    The pattern is not enough on its own: `[ $# -ge 4 ] || set -- ...` could shift anything anywhere. The set line must
    name exactly the full arity of words and put the (N-1)th positional in the LAST one, which is the shift this
    contract describes - a missing fourth argument means the third one is the reason. A body that shifts something else
    is not a dispatch this check understands, and it is left judged by its full arity rather than guessed at.
    """
    body = _body(src, name)
    if body is None:
        return None
    m = DISPATCH.search(body)
    if not m:
        return None
    n = int(m.group(1))
    if n < 2:
        return None
    line = body[m.end():].split("\n", 1)[0]
    words = line.split()
    if len(words) != n:
        return None
    if not re.search(r"\$[{(]?%d(?![0-9])" % (n - 1), words[-1]):
        return None
    return n - 1


def feature_slot(src, name):
    """Which argument the emitter prints in the ledger's Feature column, read from its own emitted row.

    The table header is `| Step | Feature | Result | Evidence |`, so the third `|`-separated field of the emitted row is
    the feature column and the `$N` in it is the slot that must carry a feature name. Both emitters in this tree print
    `| $1 | $2 | $r | $4 |`: the ok flag lives in $3, and a call that puts a bare 0 or 1 in $2 has handed the feature
    column the flag and dropped the feature text from the ledger. The count cannot see that; this does.
    """
    body = _body(src, name)
    if body is None:
        return None
    m = re.search(r'(?:echo|printf)\s+"(\|[^"]*)"', body)
    if not m:
        return None
    fields = m.group(1).split("|")
    if len(fields) < 4:
        return None
    ref = re.search(r"\$\{?([1-9])\}?(?![0-9(])", fields[2])
    return int(ref.group(1)) if ref else None


def is_bare_flag(arg):
    """A bare 0 or 1 (quoted or not) - the shape of an ok flag, never the shape of a feature name."""
    return arg.strip("\"'") in ("0", "1") and arg.strip("\"'") == arg.strip("\"'")


def is_sentence(arg):
    """A quoted string with a space in it and no substitution - a reason written into the status slot.

    THE SLOT RULE, NOT THE ARITY RULE. lib/rows.inc.sh's resn takes (ID FEATURE OK EVIDENCE) and never reads $3, so a
    four-argument call that puts a sentence there is arity-perfect and writes a row that says NO-SIGNAL and cannot say
    why: the ledger carries the evidence cell and the reason is gone. Measured on 2026-12-25, breadcrumb_rows.sh BC0
    abstained as "NO-SIGNAL: bc0.xml" after the fixture was pushed and never opened, and the sentence that named the
    cause was in that slot. A bare 0 or 1 is the flag; `$X`, `${X:-0}` and `$(...)` carry a computed status; anything
    else with a space in it is prose in a status column.
    """
    a = arg.strip()
    if not a or a[0] not in '"\'':
        return False
    inner = (a[1:-1] if len(a) > 1 and a[-1] == a[0] else a[1:]).strip()
    # A SUBSTITUTION IS A STATUS, HOWEVER MANY SPACES IT HOLDS; A SENTENCE THAT INTERPOLATES A VARIABLE IS STILL A
    # SENTENCE. The first cut excluded any argument carrying a `$`, which made it blind to the very rows this rule was
    # written for - every one of them interpolates the reason it could not read ("... had no subject: $CTL_WHY").
    if re.fullmatch(r"\$\{?[A-Za-z_][A-Za-z0-9_]*\}?(?::[-+][^}]*)?", inner):
        return False
    if re.fullmatch(r"\$\(.*\)|`.*`", inner, re.S):
        return False
    return " " in inner


def status_slot(src, name):
    """Which argument this emitter prints in the ledger's Result column, or None when the column is a literal.

    THE OTHER HALF OF THE SLOT QUESTION. An emitter that reads $3 into the EVIDENCE cell is one whose three-argument
    form carries the reason there, and that is correct. An emitter that prints $3 in the RESULT column is a different
    thing: a sentence there is prose in a status column, which the gate reads as a verdict. Both are defects of the same
    sentence, and telling them apart is what keeps this rule from calling 151 correct call sites wrong.
    """
    body = _body(src, name)
    if body is None:
        return None
    m = re.search(r'(?:echo|printf)\s+"(\|[^"]*)"', body)
    if not m:
        return None
    fields = m.group(1).split("|")
    if len(fields) < 4:
        return None
    ref = re.search(r"\$\{?([1-9])\}?(?![0-9(])", fields[3])
    return int(ref.group(1)) if ref else None


def reads_slot(src, name, n):
    """Whether this emitter's body reads positional $n into a cell at all.

    THE DIFFERENCE BETWEEN A LOST REASON AND A REASON IN ITS PLACE. lib/rows.inc.sh's resn reads $1, $2 and $4 and never
    $3, so a sentence in $3 is written nowhere. An emitter whose body prints `NO-SIGNAL: $3` is the opposite: three
    arguments ARE its contract and the sentence is exactly where it belongs. The dispatch shim
    (`[ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"`) mentions $3 without reading it, so its line is removed before the
    question is asked - otherwise every shifting emitter would look like it read the slot it fills.
    """
    body = _body(src, name)
    if body is None:
        return True                      # unknown body: do not red on a guess
    body = re.sub(r"\[\s*\$#\s+-ge\s+[0-9]+\s*\]\s*\|\|\s*set\s+--[^\n]*", "", body)
    return re.search(r"\$[{(]?%d(?![0-9])" % n, body) is not None


def _brace(text, i):
    """End index of the ${...} that starts at i, honouring nesting; len(text) when it never closes."""
    depth, j, n = 0, i + 1, len(text)
    while j < n:
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                return j + 1
        j += 1
    return n


def split_args(text):
    """Split a shell command line into words.

    Quotes and substitutions nest: "$([ "$x" = 1 ] || echo "$Y; ")nodes: $BG" is ONE argument, and a splitter that
    closes the double-quoted string at the first inner quote counts it as three. That shape is everywhere in this tree,
    and it is what made the first version of this checker red five correct rows out of six sampled.
    """
    args, cur, i, n = [], [], 0, len(text)
    stack = []          # 'sq' | 'dq' | 'bt' | ('paren', depth)
    started = False

    def push(chunk):
        nonlocal started
        started = True
        cur.append(chunk)

    while i < n:
        c = text[i]
        top = stack[-1] if stack else None
        if isinstance(top, tuple) and top[0] == "paren":
            if c == "(":
                stack[-1] = ("paren", top[1] + 1); push(c); i += 1; continue
            if c == ")":
                # A case pattern's `)` is not the end of the substitution: $(case "$FS" in "Ln 2,"*) echo 1;; esac)
                # closes at esac, and reading the `*)` as the close cut the call in two and counted `echo 1` as two
                # more arguments - which the over-long rule then reported against two rows that pass their arity.
                if i and text[i - 1] in "*?":
                    push(c); i += 1; continue
                if top[1] == 1:
                    stack.pop()
                else:
                    stack[-1] = ("paren", top[1] - 1)
                push(c); i += 1; continue
        if isinstance(top, tuple):
            # inside $( ): quotes still nest (handled above), but whitespace and separators are part of the word
            push(c); i += 1; continue
        if top == "sq":
            push(c)
            if c == "'":
                stack.pop()
            i += 1; continue
        if top == "dq":
            if c == "\\":
                push(text[i:i + 2]); i += 2; continue
            if c == '"':
                stack.pop(); push(c); i += 1; continue
            if c == "$" and i + 1 < n and text[i + 1] == "(":
                stack.append(("paren", 1)); push("$("); i += 2; continue
            if c == "`":
                stack.append("bt"); push(c); i += 1; continue
            push(c); i += 1; continue
        if top == "bt":
            if c == "`":
                stack.pop(); push(c); i += 1; continue
            if c == "'":
                stack.append("sq"); push(c); i += 1; continue
            if c == '"':
                stack.append("dq"); push(c); i += 1; continue
            push(c); i += 1; continue
        # normal mode: only here does whitespace end a word
        if c in " \t\n":
            if started:
                args.append("".join(cur)); cur = []; started = False
            i += 1; continue
        if c == "'":
            stack.append("sq"); push(c); i += 1; continue
        if c == '"':
            stack.append("dq"); push(c); i += 1; continue
        if c == "$" and i + 1 < n and text[i + 1] == "{":
            j = _brace(text, i); push(text[i:j]); i = j; continue
        if c == "$" and i + 1 < n and text[i + 1] == "(":
            stack.append(("paren", 1)); push("$("); i += 2; continue
        if c == "`":
            stack.append("bt"); push(c); i += 1; continue
        if c == "\\":
            push(text[i:i + 2]); i += 2; continue
        if c in ";|&<>":
            # a shell separator, not part of the word: `res X "f" 1 "ev"; key esc` ends the call at the semicolon
            if started:
                args.append("".join(cur)); cur = []; started = False
            args.append(c); i += 1; continue
        push(c); i += 1
    if started:
        args.append("".join(cur))
    return args


SEPARATORS = (";", "&&", "||", "|", "&", "(", ")", "{", "}", ";;")
LEAD_WORDS = ("if", "then", "else", "elif", "do", "while", "until", "!", "time")
ENV_PREFIX = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*=")


# A REDIRECTION IS NOT AN ARGUMENT. `resn R-WIN-4A "the row before the ANR" 0 "two lines of log" >/dev/null` passes four
# arguments and two tokens that the shell consumes as a redirection; counting them made five correct call sites in
# row_window_selftest.sh read as "more arguments than its emitter reads". They were invisible until the shared source-line
# resolver reached that file's `. "$HERE/lib/rows.inc.sh"`, which is the one good thing about a false red: it was there all
# along and nothing was looking.
_REDIRECT = re.compile(r'^\d*(?:>>?|<<?|>&|&>|\|)|^&>')


def _is_redirect(word):
    return bool(_REDIRECT.match(word))


def call_sites(src):
    """(line number, emitter, argument count) for every call site, with continuations joined and comments skipped.

    EVERY COMMAND POSITION IN THE LINE, NOT ONLY THE FIRST. A call is a call whether it opens the line, follows an
    `if ...; then`, a `&&`, a `;` chain, a `for ...; do` or an env assignment: the shell does not care where it sits, and
    a checker that only reads the first word of a line silently skips most of this tree's rows. Before this, the scan
    matched `res|resn|resm` at the start of a line or after a bare `if|then|else|elif` word, which missed every
    `want X && res ...`, every `elif [ ... ]; then res ...` and every `ok=0; ...; res ...` - about a hundred sites,
    including all five resnc/resq calls in qa_touch.sh. The line is split into top-level command segments with the same
    quote-aware tokenizer the arguments use, so a `;` inside a quoted string is still not a separator.
    """
    lines = src.split("\n")
    out = []
    i = 0
    while i < len(lines):
        raw = lines[i]
        start = i + 1
        if re.match(r"\s*#", raw):
            i += 1
            continue
        text = raw
        while text.rstrip().endswith("\\") and i + 1 < len(lines):
            text = text.rstrip()[:-1] + " " + lines[i + 1]
            i += 1
        for seg in _segments(text):
            words = split_args(seg)
            # drop the leading keywords and env assignments a command may carry: `if x; then FOO=1 res ...`
            k = 0
            while k < len(words) and (words[k] in LEAD_WORDS or ENV_PREFIX.match(words[k])):
                k += 1
            if k >= len(words) or words[k] not in EMITTERS:
                continue
            # A REDIRECTION IS SKIPPED WITH ITS TARGET, NOT TREATED AS THE END OF THE COMMAND. Stopping at the first
            # redirection token was right for `resn ... 4 args >/dev/null` and wrong for two other shapes the shell
            # accepts: `2>/dev/null` splits into a digit plus the operator, so the digit counted as an argument, and
            # `resn >/dev/null R ...` counted zero because the stop came before any argument. Skipping the redirection
            # and the word after it is what the shell does with both.
            rest = words[k + 1:]
            args, j = [], 0
            while j < len(rest):
                a = rest[j]
                if a in SEPARATORS:
                    break
                if re.fullmatch(r"\d+", a) and j + 1 < len(rest) and _is_redirect(rest[j + 1]):
                    j += 2
                    if j < len(rest) and not _is_redirect(rest[j]) and rest[j] not in SEPARATORS:
                        j += 1
                    continue
                if _is_redirect(a):
                    j += 1
                    if j < len(rest) and not _is_redirect(rest[j]) and rest[j] not in SEPARATORS:
                        j += 1
                    continue
                args.append(a)
                j += 1
            out.append((start, words[k], len(args), args[0] if args else "", args))
        i += 1
    return out


def _segments(text):
    """The line split at top-level command separators, quote-aware, one string per segment."""
    segs, cur = [], []
    for tok in split_args(text):
        if tok in SEPARATORS:
            segs.append(" ".join(cur)); cur = []
        else:
            cur.append(tok)
    segs.append(" ".join(cur))
    return [s for s in segs if s.strip()]


def sourced_files(path, src):
    """The files this script sources, in source order, resolved the way the shell resolves them.

    THE SHELL RUNS THE INCLUDE, SO THE INCLUDE IS THE DEFINITION. arity_of() reads a script's own text, so a call site
    in a script that inherits its emitter - arabic_ime_rows.sh and eight others take res() from lib/row_cells.inc.sh,
    run_f01_f22.sh takes buf()/r06_typed_ok() from lib/split.inc.sh - was never checked at all: the arity came back
    None and the loop skipped it. 181 sites in this tree were in that hole. The path is resolved from the sourcing
    file's own directory, because that is what `dirname "$0"` is at the moment the line runs.
    """
    out = []
    # THE QUOTED PATH CAN CONTAIN QUOTES: `. "$(dirname "$0")/lib/x.inc.sh"` is how this tree writes it, and a
    # [^"]+ group stops at the inner quote and matches a path that does not exist. Read to the end of the line and
    # strip one surrounding pair of quotes instead.
    # ONE RESOLVER, NOT A PRIVATE REGEX. This held its own idea of a source line - the dot form only, with its own
    # command-substitution handling - while anr_setup_check held a different one, and in one evening the two produced false
    # reds on the same construct. lib_src_lines.py knows the dot form and the `source` keyword and the four prefixes the
    # tree writes; the resolution below is unchanged: every prefix means the sourcing file's own directory.
    import lib_src_lines
    for _line, _prefix, rest in lib_src_lines.iter_sources(src):
        cand = os.path.normpath(os.path.join(os.path.dirname(path), rest))
        if os.path.isfile(cand) and cand not in out:
            out.append(cand)
    return out


def load(path, cache=None):
    if cache is not None and path in cache:
        return cache[path]
    try:
        src = open(path, errors="ignore").read()
    except OSError:
        src = ""
    if cache is not None:
        cache[path] = src
    return src


def includers(root, cache=None):
    """Which files source each file: the reverse of sourced_files, over every script in the tree.

    A SITE INHERITS FROM ITS INCLUDER TOO. f19_pair.inc.sh defines neither res() nor resn(); both come from the files
    that source it (f19_pair_rows.sh, run_f01_f22.sh), and r12_kotlin_rows.sh takes res() the same way. Reading only
    a file's own sources leaves those sites unchecked, which is the hole this closes - 181 sites in this tree were
    unjudged when the check only looked down the include chain and never up it.
    """
    inc = {}
    for path in scripts(root):
        for dep in sourced_files(path, load(path, cache)):
            inc.setdefault(os.path.abspath(dep), [])
            if os.path.abspath(path) not in inc[os.path.abspath(dep)]:
                inc[os.path.abspath(dep)].append(os.path.abspath(path))
    return inc


def arity_resolved(path, src, name, inc=None, cache=None, seen=None):
    """(full arity, lowest accepted) for the calls this script makes: its own definition, else an include's, else an
    includer's.

    The two travel together because they are one fact about one body: a definition that reads four arguments and shifts
    a missing last one accepts three, and a caller judged by the first number alone is judged by a rule the emitter does
    not have. Two includes that disagree leave the site unjudged rather than picking one, because picking one would
    judge the call by a definition the shell may never have sourced.
    """
    a = arity_of(src, name)
    if a is not None:
        return (a, dispatch_of(src, name) or a)
    seen = seen if seen is not None else set()
    seen.add(os.path.abspath(path))
    found = None
    for dep in sourced_files(path, src):
        if os.path.abspath(dep) in seen:
            continue
        # THE INCLUDER MAP IS NOT FOR THE CLOSURE. A sourced lib can call functions from itself, from its own sources,
        # or from the script that included it - never from a SIBLING of that script. Passing inc down meant that for a
        # dependency with no definition of its own the recursion fell to the includers leg, which for a lib is every
        # script that sources it, and a three-argument resn in an unrelated sibling won by last-definition-wins over the
        # lib's four-argument one. That is what made this check red rotate_rows.sh:97 while arity_resolved(..., inc=None)
        # read the correct 4. The includer leg stays available where it is meaningful, at the top level.
        got = arity_resolved(dep, load(dep, cache), name, None, cache, seen)
        if got is not None:
            found = got      # last definition wins, as it does when the shell sources them in order
    if found is not None:
        return found
    answers = set()
    for parent in (inc or {}).get(os.path.abspath(path), []):
        if os.path.abspath(parent) in seen:
            continue
        got = arity_resolved(parent, load(parent, cache), name, None, cache, seen)
        if got is not None:
            answers.add(got)
    return answers.pop() if len(answers) == 1 else None


def emitter_src(path, src, name, cache=None, seen=None):
    """The source text that DEFINES this emitter for this script: its own, else the last sourced file that defines it.

    THE SLOT QUESTION IS ABOUT THE EMITTER'S BODY, NOT THE CALLER'S. Asking reads_slot() with the caller's text answers
    "this script does not define resn", which is true and useless: every script that sources the shared resn looked like
    an emitter whose body could not be read, so the rule was silent on exactly the sites it exists for - measured on
    2026-12-25, where the first cut of this rule redded nothing in the tree and its own self-test case passed only
    because that fixture defined the emitter inline.
    """
    if _body(src, name) is not None:
        return src
    seen = seen if seen is not None else set()
    seen.add(os.path.abspath(path))
    found = None
    for dep in sourced_files(path, src):
        if os.path.abspath(dep) in seen:
            continue
        dsrc = load(dep, cache)
        if _body(dsrc, name) is not None:
            found = dsrc          # last definition wins, as it does when the shell sources them in order
    return found


def scan(root):
    defects, flags, rows, extra, slots = [], [], [], [], []
    cache = {}
    inc = includers(root, cache)
    for path in scripts(root):
        try:
            src = open(path, errors="ignore").read()
        except OSError:
            continue
        arity = {name: arity_resolved(path, src, name, inc, cache) for name in EMITTERS}
        want_of = {name: (pair[0] if pair else None) for name, pair in arity.items()}
        low_of = {name: (pair[1] if pair else None) for name, pair in arity.items()}
        esrc = {name: emitter_src(path, src, name, cache) for name in EMITTERS}
        # THE SLOT IS READ FROM THE BODY THAT DEFINES THE EMITTER, not from the caller that does not. For a script that
        # sources the shared resn, feature_slot(caller) is None - which is why the flag rule above has been silent on
        # every included emitter, and why the slot rule's first cut redded nothing at all.
        slot = {}
        for name in EMITTERS:
            es = esrc.get(name) if esrc.get(name) is not None else src
            fs = feature_slot(es, name)
            # THE SHARED EMITTERS PRINT LOCALS, NOT POSITIONALS: lib/rows.inc.sh's row is `echo "| $i | $f | $r | $e |"`,
            # so feature_slot cannot name a slot from it and the flag rule has been silent on every included emitter.
            # Every four-argument emitter in this tree is (id, feature, status, evidence), which is the shape its own
            # header states, so the slots are 2 and 3 when the body cannot say. reads_slot still decides whether the
            # status slot is read at all, so this fallback cannot call a correct three-argument form wrong.
            if fs is None and arity_of(es, name) == 4:
                fs = 2
            slot[name] = fs
        for line, name, argc, row_id, args in call_sites(src):
            want = want_of.get(name)
            # A FORWARDER HAS NO ARITY OF ITS OWN, SO JUDGING IT JUDGES THE WRAPPER AND NOT THE CALL. lsp_rename_cross_rows.sh
            # writes `res_sel() { want "$1" && res "$@"; }` so that a cell the selector did not pick is not emitted by a guard
            # either, and `res "$@"` reads as one argument to this reader - a short call, reported against a line that is
            # correct. Skipping the forwarder does not make the row unjudged in the way that matters here: the emitters it
            # forwards to are judged at every DIRECT call site in the tree, which is where a short call is a defect rather
            # than a pass-through. The limit is worth naming: a caller that passes two arguments to a wrapper is not caught
            # by this reader, because following the wrapper to its callers is a different check and this one does not pretend
            # to be it.
            if len(args) == 1 and args[0].strip() in ('"$@"', '$@'):
                continue
            rows.append((os.path.relpath(path, root), line, name, argc, want, row_id))
            if want is not None and argc < low_of[name]:
                defects.append((os.path.relpath(path, root), line, name, argc, want, row_id))
                continue      # a short call is already red; its slots are not where they look
            if want is not None and argc > want:
                extra.append((os.path.relpath(path, root), line, name, argc, want, row_id))
                continue      # an over-long call is red too, and its slots are not where they look
            fs = slot.get(name)
            if fs and fs <= len(args) and is_bare_flag(args[fs - 1]):
                flags.append((os.path.relpath(path, root), line, name, fs, args[fs - 1], row_id))
            # THE STATUS SLOT, JUDGED ONLY ON A FULL-ARITY CALL. A short call's third argument is the reason by the
            # emitter's own dispatch, so the sentence there is correct and this rule would call 151 correct sites wrong.
            if (want is not None and argc == want and fs and (fs + 1) <= len(args)
                    and esrc.get(name) is not None
                    and (not reads_slot(esrc[name], name, fs + 1) or status_slot(esrc[name], name) == fs + 1)
                    and is_sentence(args[fs])):
                slots.append((os.path.relpath(path, root), line, name, fs + 1, args[fs][:70], row_id))
    return rows, defects, flags, extra, slots


def main(argv):
    if "--self-test" in argv:
        return self_test()
    root = os.path.dirname(HERE)
    rows, defects, flags, extra, slots = scan(root)
    if "--list" in argv:
        for path, line, name, argc, want, row_id in rows:
            print("%s:%d %s %s argc=%s arity=%s" % (path, line, name, row_id, argc, want))
        return 0
    bad = 0
    for path, line, name, argc, want, row_id in defects:
        print("::error file=%s,line=%d::%s is called for row %s with %d argument(s) and reads %d - the missing one "
              "expands to the empty string and the row writes a blank slot" % (path, line, name, row_id, argc, want))
        bad += 1
    for path, line, name, argc, want, row_id in extra:
        print("::error file=%s,line=%d::%s is called for row %s with %d argument(s) and its own definition reads %d - "
              "the shell drops the extra one, so whatever it carried never reaches the row"
              % (path, line, name, row_id, argc, want))
        bad += 1
    for path, line, name, fs, val, row_id in flags:
        print("::error file=%s,line=%d::%s is called for row %s with %s in argument %d, which its own row prints in the "
              "Feature column - the feature text is in another slot and the ledger would carry the ok flag as the "
              "feature" % (path, line, name, row_id, val, fs))
        bad += 1
    for path, line, name, ok_slot, val, row_id in slots:
        print("::error file=%s,line=%d::%s is called for row %s with a sentence in argument %d, which its emitter never "
              "reads - the reason never reaches the row, and the ledger carries a NO-SIGNAL that cannot say why: %r"
              % (path, line, name, row_id, ok_slot, val))
        bad += 1
    if bad:
        print("emitter args: %d call site(s) wrong - %d short of their emitter's arity, %d with more arguments than "
              "their emitter reads, %d with the ok flag in the feature slot, %d with a sentence in the status slot"
              % (bad, len(defects), len(extra), len(flags), len(slots)))
        return 1
    print("emitter args: %d call site(s) over %d script(s), every one passing exactly its emitter's argument count, "
          "a feature in the feature slot and a status in the status slot"
          % (len(rows), len({r[0] for r in rows})))
    # AN UNJUDGED SITE IS SAID OUT LOUD. A checker that prints only its passes reads as full coverage; these are the
    # sites whose emitter is handed to the file at run time and cannot be resolved from the tree, and they are named
    # so the number is a fact rather than a silence.
    unknown = sorted({r[0] for r in rows if r[4] is None})
    n_unknown = len([r for r in rows if r[4] is None])
    if n_unknown:
        print("emitter args: %d call site(s) in %d file(s) unjudged - their emitter is supplied at run time, not "
              "resolvable from the tree: %s" % (n_unknown, len(unknown), ", ".join(unknown)))
    return 0


def self_test():
    sample = """#!/usr/bin/env bash
res() { # id feature ok evidence
  echo "| $1 | $2 | $3 | $4 |"
}
resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |"; }
resm() { local r=MANUAL; echo "| $1 | $2 | $r | $4 |"; }
res A-OK "a full call" 1 "evidence here"
res B-SHORT "a call with the evidence in the ok slot" "this went to \\$3"
resn C-OK "a full precondition" "it measured nothing"
resm D-OK "a manual row" 1 "see 58-big12.png"
resm E-SHORT "a manual row with three arguments" "this went to \\$3"
res F-MULTI "a call whose last argument is a command substitution" $([ 1 = 1 ] && echo 1 || echo 0) "evidence"
resn H-REDIR "a call whose output is redirected" 0 "evidence" >/dev/null
resn I-REDIR-SPACED "a redirect with a space before its target" 0 "evidence" > /dev/null
resn J-REDIR-FD "a numbered redirect" 0 "evidence" 2>/dev/null
resn >/dev/null K-REDIR-LEAD "a redirect before the arguments" 0 "evidence"
if res G-CONT "a call continued onto the next line" \\
   1 "evidence"; then :; fi
"""
    want = {"B-SHORT", "E-SHORT"}
    rows = call_sites(sample)
    arity = {name: arity_of(sample, name) for name in EMITTERS}
    got = set()
    for line, name, argc, row_id, _args in rows:
        if argc < arity[name]:
            got.add(row_id)
    ok = True
    if got != want:
        print("FAIL the self-test's own sample: expected %s short, got %s" % (sorted(want), sorted(got)))
        ok = False
    else:
        print("PASS a short res/resm call is red and the full, multi-argument and continued calls are not")
    # the arity comes from the definition, so a script that changes its emitter moves the check with it
    defined = {k: v for k, v in arity.items() if v is not None}
    if defined != {"res": 4, "resn": 3, "resm": 4}:
        print("FAIL arity read from the definitions: %s" % arity)
        ok = False
    else:
        print("PASS arity is read from each script's own definition, not assumed")
    # THE DISPATCH IS THE EMITTER'S CONTRACT, AND A LINT THAT IGNORES IT CALLS CORRECT CALLS WRONG. lib/rows.inc.sh's
    # resn reads four arguments and opens with `[ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"`, so three arguments are a
    # documented call - the third is the reason and the shift puts it in the evidence slot. 151 call sites in this tree
    # are that shape, and they were correct before the migration and after it. The control matters as much as the case: a
    # dispatch-aware lint that accepts anything shorter would be worse than the one that reds wrongly.
    import tempfile
    import shutil
    tdir3 = tempfile.mkdtemp(prefix="emitter-dispatch-")
    try:
        with open(os.path.join(tdir3, "rows.inc.sh"), "w") as f:
            f.write('resn() { local r=MANUAL\n'
                    '  [ $# -ge 4 ] || set -- "$1" "$2" 0 "$3"\n'
                    '  echo "| $1 | $2 | $r | NO-SIGNAL: $4 |" >> "$OUT/results.md"; }\n'
                    'res() { echo "| $1 | $2 | $3 | $4 |" >> "$OUT/results.md"; }\n')
        with open(os.path.join(tdir3, "caller.sh"), "w") as f:
            f.write('. "$(dirname "$0")/rows.inc.sh"\n'
                    'resn D-3ARGS "the reason is in the third slot" "the picker never opened"\n'
                    'resn D-4ARGS "a full call" 0 "the picker never opened"\n'
                    'resn D-EMPTY4 "a full call with an empty evidence cell" 0 ""\n'
                    'resn D-2ARGS "one argument short of the dispatch"\n'
                    'res D-NODISPATCH "res does not shift, so three is short" "the evidence went into the ok slot"\n'
                    'resn D-SLOT "a full call" "the picker never opened" "evidence"\n')
        drows, ddef, _dflags, dextra, dslots = scan(tdir3)
        dgot = {r[5] for r in ddef} | {r[5] for r in dextra}
        if dgot == {"D-2ARGS", "D-NODISPATCH"}:
            print("PASS a three-argument call to an emitter that shifts a missing last argument is not short, one "
                  "argument below the dispatch is red, and an emitter without the dispatch still needs its full arity")
        else:
            print("FAIL the dispatch case: expected D-2ARGS and D-NODISPATCH red, got %s" % sorted(dgot))
            ok = False
        dslot = {r[5] for r in dslots}
        if dslot == {"D-SLOT"}:
            print("PASS a sentence in the status slot reds, and the three-argument call whose third slot IS the reason "
                  "does not")
        else:
            print("FAIL the status-slot case: expected only D-SLOT, got %s" % sorted(dslot))
            ok = False
        argc_of = {}
        for _p, _l, _n, argc, _w, rid in drows:
            argc_of[rid] = argc
        if argc_of.get("D-EMPTY4") != 4:
            print("FAIL the empty fourth argument was counted as %r argument(s) - $# decides the form, not the content "
                  "of a cell" % argc_of.get("D-EMPTY4"))
            ok = False
        else:
            print("PASS an empty fourth argument counts as four arguments: the form is decided by $#, not by the "
                  "content of a cell")
        body_disp = dispatch_of(open(os.path.join(tdir3, "rows.inc.sh")).read(), "resn")
        body_plain = dispatch_of(open(os.path.join(tdir3, "rows.inc.sh")).read(), "res")
        if (body_disp, body_plain) != (3, None):
            print("FAIL dispatch_of read %r for the shifting emitter and %r for the plain one, want (3, None)"
                  % (body_disp, body_plain))
            ok = False
        else:
            print("PASS the dispatch's floor is read from the body that shifts, and a body that does not shift has none")
    finally:
        shutil.rmtree(tdir3, ignore_errors=True)
    # a call site inside a comment is not a call site
    if any(l == 2 for l, _n, _a, _i, _x in rows):
        print("FAIL a commented-out emitter line was counted as a call site")
        ok = False
    else:
        print("PASS a commented-out emitter line is not a call site")
    # A SIBLING'S DEFINITION MUST NOT JUDGE ANOTHER SIBLING'S CALL. Two scripts source the same lib; one defines its own
    # three-argument resn, the other calls the lib's four-argument one. The includers map for a lib is every script that
    # sources it, so passing that map into the closure recursion let the sibling's 3 win by last-definition-wins - which is
    # exactly how this check came to red rotate_rows.sh:97 while the same call read 4 without the map. The existing cases
    # never modelled a name defined in several siblings with different arities, which is why the check passed while the
    # tree red.
    import tempfile
    import shutil
    td = tempfile.mkdtemp()
    try:
        os.makedirs(os.path.join(td, 'lib'))
        open(os.path.join(td, 'lib', 'rows.inc.sh'), 'w').write(
            'resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $4 |"; }\n')
        open(os.path.join(td, 'a_rows.sh'), 'w').write(
            '. lib/rows.inc.sh\nresn() { echo "| $1 | $2 | MANUAL | $3 |"; }\nresn A1 f ok\n')
        open(os.path.join(td, 'b_rows.sh'), 'w').write(
            '. lib/rows.inc.sh\nresn B1 f ok "why it measured nothing"\n')
        cache = {}
        inc = includers(td, cache)
        got_a = arity_resolved(os.path.join(td, 'a_rows.sh'), load(os.path.join(td, 'a_rows.sh'), cache), 'resn',
                               inc, cache)
        got_b = arity_resolved(os.path.join(td, 'b_rows.sh'), load(os.path.join(td, 'b_rows.sh'), cache), 'resn',
                               inc, cache)
        if (got_a, got_b) != ((3, 3), (4, 4)):
            print("FAIL a sibling judged another sibling's call: own=%r from-the-shared-lib=%r, want (3, 4)"
                  % (got_a, got_b))
            ok = False
        else:
            print("PASS a script's own definition wins for itself and a sibling's definition does not judge a call that "
                  "reaches the shared lib's four-argument version")
    finally:
        shutil.rmtree(td, ignore_errors=True)
    # THE COUNT IS NOT THE SLOT. Patch 23 inserted the missing flag right after the id, so the call had four arguments
    # and the row would have read "| BRACKET-JUMP-CHANNEL | 1 | MANUAL | <evidence> |" with the feature text gone.
    sample2 = """resm() { # id feature ok evidence
  local r=MANUAL; echo "| $1 | $2 | $r | $4 |"
}
resn() { # id feature ok evidence
  local r=MANUAL; echo "| $1 | $2 | $r | NO-SIGNAL: $4 |"
}
resm BRACKET-JUMP-CHANNEL 1 "the channel precondition held" "channel=ready count 1"
resn BRACKET-JUMP-CHANNEL 1 "the channel precondition held" "channel=ready count 0"
resm BRACKET-JUMP-CHANNEL "the channel precondition held" 1 "channel=ready count 1"
resn BRACKET-JUMP-CHANNEL "the channel precondition held" "channel=ready count 0"
resm BRACKET-VAR "$FEATURE_NAME" 1 "evidence"
resm BRACKET-EXPR "a feature named by a substitution" $([ 1 = 1 ] && echo 1 || echo 0) "evidence"
"""
    rows2 = call_sites(sample2)
    slot2 = {name: feature_slot(sample2, name) for name in EMITTERS}
    flagged = set()
    for line, name, argc, row_id, args in rows2:
        fs = slot2.get(name)
        if fs and fs <= len(args) and is_bare_flag(args[fs - 1]):
            flagged.add((row_id, line))
    want2 = {("BRACKET-JUMP-CHANNEL", 7), ("BRACKET-JUMP-CHANNEL", 8)}
    if flagged != want2:
        print("FAIL the positional sample: expected the two flag-in-feature calls red, got %s" % sorted(flagged))
        ok = False
    else:
        print("PASS a bare 0/1 in the feature slot is red even when the argument count is right (patch 23 as written)")
    # AN INHERITED EMITTER IS JUDGED BY THE FILE THAT RUNS IT. The hole was structural: arity_of() reads one file, so a
    # script that sources its emitter had arity None and every one of its call sites was skipped. Two fixtures: the same
    # include, one caller short and one exactly right.
    import tempfile
    tdir = tempfile.mkdtemp(prefix="emitter-inherit-")
    with open(os.path.join(tdir, "cells.inc.sh"), "w") as f:
        f.write('res() { echo "| $1 | $2 | $3 | $4 |" >> "$OUT/results.md"; }\n')
    with open(os.path.join(tdir, "caller.sh"), "w") as f:
        f.write('. "$(dirname "$0")/cells.inc.sh"\n'
                'res INHERIT-SHORT "the evidence went into the ok slot" "and nothing here"\n'
                'res INHERIT-OK "a full call" 1 "evidence"\n')
    irows, idef, _iflags, iextra, _islots = scan(tdir)
    bad_inherit = {r[5] for r in idef} | {r[5] for r in iextra}
    if bad_inherit == {"INHERIT-SHORT"}:
        print("PASS an inherited emitter is judged by the include that defines it, and only the short call is red")
    else:
        print("FAIL the inherited case: expected INHERIT-SHORT red, got %s" % sorted(bad_inherit))
        ok = False
    # THE OTHER DIRECTION: THE FILE THAT IS SOURCED INHERITS FROM THE FILE THAT SOURCES IT. f19_pair.inc.sh defines
    # neither res() nor resn(); both arrive from the runner. A checker that only walks down the include chain reports
    # those sites as unjudged, and unjudged is how 173 sites in this tree sat with no verdict at all. Here the include
    # defines nothing, the runner sources the definitions and then the include, and the include's short call must red.
    tdir2 = tempfile.mkdtemp(prefix="emitter-includer-")
    with open(os.path.join(tdir2, "row_cells.inc.sh"), "w") as f:
        f.write('res() { echo "| $1 | $2 | $3 | $4 |" >> "$OUT/results.md"; }\n'
                'resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |" >> "$OUT/results.md"; }\n')
    with open(os.path.join(tdir2, "pair.inc.sh"), "w") as f:
        f.write('pair() {\n'
                '  resn PAIR-SHORT "the precondition text went into the ok slot"\n'
                '  resn PAIR-OK "a full precondition" "it measured nothing"\n'
                '}\n')
    with open(os.path.join(tdir2, "runner.sh"), "w") as f:
        f.write('. "$(dirname "$0")/row_cells.inc.sh"\n'
                '. "$(dirname "$0")/pair.inc.sh"\n'
                'pair\n')
    _urows, _udef, _uflags, _uextra, _uslots = scan(tdir2)
    bad_up = {r[5] for r in _udef} | {r[5] for r in _uextra}
    if bad_up == {"PAIR-SHORT"}:
        print("PASS a file that inherits its emitter from the runner that sources it is judged, and only the short "
              "call is red")
    else:
        print("FAIL the includer case: expected PAIR-SHORT red and PAIR-OK green, got %s" % sorted(bad_up))
        ok = False
    if {k: v for k, v in slot2.items() if v is not None} != {"resm": 2, "resn": 2}:
        print("FAIL feature slot read from the definitions: %s" % slot2)
        ok = False
    else:
        print("PASS the feature slot is read from each emitter's own emitted row, not assumed")
    if any(f == "BRACKET-VAR" or f == "BRACKET-EXPR" for f, _l in flagged):
        print("FAIL a variable or a substitution in the feature slot was red")
        ok = False
    else:
        print("PASS a variable or a substitution in the feature slot is not red")
    # EVERY COMMAND POSITION IS A CALL SITE. A row written after a &&, in a ; chain, inside a then, inside a for and
    # behind an env assignment is a row like any other, and the scan that only read the first word of a line skipped it.
    sample3 = """res() { # id feature ok evidence
  echo "| $1 | $2 | $3 | $4 |"
}
resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |"; }
want X && res AMP-OK "after a &&" 1 "evidence"
ok=0; echo x | grep -q y && ok=1; res SEMI-OK "after a ; chain" $ok "evidence"
if [ 1 = 1 ]; then resn THEN-OK "inside a then" "why"; fi
for t in A B; do res LOOP-OK "inside a for" 1 "evidence"; done
FOO=1 res ENV-OK "behind an env assignment" 1 "evidence"
want Y && res AMP-SHORT "a short call after a &&" "this went to \$3"
printf 'note: ; res FAKE "not a call" 1 "no"\n'
"""
    rows3 = call_sites(sample3)
    ids3 = {r[3] for r in rows3}
    want3 = {"AMP-OK", "SEMI-OK", "THEN-OK", "LOOP-OK", "ENV-OK", "AMP-SHORT"}
    if ids3 != want3:
        print("FAIL every command position: expected %s, got %s" % (sorted(want3), sorted(ids3)))
        ok = False
    else:
        print("PASS a call is found after &&, in a ; chain, in a then, in a for and behind an env assignment")
    if "FAKE" in ids3:
        print("FAIL a `; res ...` inside a quoted string was read as a call site")
        ok = False
    else:
        print("PASS a `; res ...` inside a quoted string is not a call site")
    arity3 = arity_of(sample3, "res")
    short3 = {r[3] for r in rows3 if r[1] == "res" and arity3 is not None and r[2] < arity3}
    if short3 != {"AMP-SHORT"}:
        print("FAIL a short call after a && : expected AMP-SHORT red, got %s" % sorted(short3))
        ok = False
    else:
        print("PASS a short call after a && is red, so the wider scan finds defects and not only sites")
    # TOO MANY IS A DEFECT THE COUNT COULD NOT SEE. A three-argument resn called with four drops its reason and writes
    # the literal it was handed instead: run_f01_f22.sh's F09-GREP-ROW and F09-FROM-TREE pass "0" in an ok slot their
    # resn does not have, so a NO-SIGNAL there would read "NO-SIGNAL: 0" with the reason gone. Nothing in the tree was
    # over its arity when this case was added, so the two sites are fixed in the same patch and this sample is what
    # keeps the case red if one comes back.
    sample4 = """res() { # id feature ok evidence
  echo "| $1 | $2 | $3 | $4 |"
}
resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |"; }
res OVER-OK "exactly four arguments" 1 "evidence"
resn OVER-OK-N "exactly three arguments" "why it measured nothing"
res OVER-LONG "five arguments" 1 "evidence" "a fifth"
resn OVER-LONG-N "four arguments to a three-argument resn" 0 "why it measured nothing"
"""
    rows4 = call_sites(sample4)
    arity4 = {name: arity_of(sample4, name) for name in EMITTERS}
    over4 = {r[3] for r in rows4 if arity4[r[1]] is not None and r[2] > arity4[r[1]]}
    want4 = {"OVER-LONG", "OVER-LONG-N"}
    if over4 != want4:
        print("FAIL over-long calls: expected %s red, got %s" % (sorted(want4), sorted(over4)))
        ok = False
    else:
        print("PASS a call with more arguments than its emitter reads is red, and one with exactly its arity is not")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
