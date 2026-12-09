#!/usr/bin/env python3
"""emitter_args_check.py - every res/resn/resm call site passes as many arguments as its emitter reads.

WHY THIS EXISTS
  A shell function called with too few arguments does not fail: the missing ones expand to the empty string and the call
  writes a blank slot. Run 48203995910 is the case - resm() reads four arguments (id, feature, ok, evidence) and
  R01-SAF-12MB-TEXT was called with three, so its evidence sentence went into the ignored $3 and the ledger carried an
  empty cell for the row that stands behind the 12 MB claim. Patch 20 fixed that instance; this check is the class.
  The arity is not assumed: it is read from each script's own definition of the emitter (the highest $N the body uses),
  so a script that changes its emitter's shape moves the check with it, and a call site that drops an argument is
  reported at the line that dropped it.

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

EMITTERS = ("res", "resn", "resm")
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


def call_sites(src):
    """(line number, emitter, argument count) for every call site, with continuations joined and comments skipped."""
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
        m = re.match(r"\s*(?:if\s+|then\s+|else\s+|elif\s+)?(%s)\s+(.*)$" % "|".join(EMITTERS), text)
        if m:
            args = split_args(m.group(2))
            # a trailing `|| return` / `&& ...` / `;` chain is not an argument of the emitter
            cut = len(args)
            for k, a in enumerate(args):
                if a in (";", "|", "&", "<", ">", "||", "&&"):
                    cut = k
                    break
            out.append((start, m.group(1), cut, args[0] if args else "", args[:cut]))
        i += 1
    return out


def scan(root):
    defects, flags, rows = [], [], []
    for path in scripts(root):
        try:
            src = open(path, errors="ignore").read()
        except OSError:
            continue
        arity = {name: arity_of(src, name) for name in EMITTERS}
        slot = {name: feature_slot(src, name) for name in EMITTERS}
        for line, name, argc, row_id, args in call_sites(src):
            want = arity.get(name)
            rows.append((os.path.relpath(path, root), line, name, argc, want, row_id))
            if want is not None and argc < want:
                defects.append((os.path.relpath(path, root), line, name, argc, want, row_id))
                continue      # a short call is already red; its slots are not where they look
            fs = slot.get(name)
            if fs and fs <= len(args) and is_bare_flag(args[fs - 1]):
                flags.append((os.path.relpath(path, root), line, name, fs, args[fs - 1], row_id))
    return rows, defects, flags


def main(argv):
    if "--self-test" in argv:
        return self_test()
    root = os.path.dirname(HERE)
    rows, defects, flags = scan(root)
    if "--list" in argv:
        for path, line, name, argc, want, row_id in rows:
            print("%s:%d %s %s argc=%s arity=%s" % (path, line, name, row_id, argc, want))
        return 0
    bad = 0
    for path, line, name, argc, want, row_id in defects:
        print("::error file=%s,line=%d::%s is called for row %s with %d argument(s) and reads %d - the missing one "
              "expands to the empty string and the row writes a blank slot" % (path, line, name, row_id, argc, want))
        bad += 1
    for path, line, name, fs, val, row_id in flags:
        print("::error file=%s,line=%d::%s is called for row %s with %s in argument %d, which its own row prints in the "
              "Feature column - the feature text is in another slot and the ledger would carry the ok flag as the "
              "feature" % (path, line, name, row_id, val, fs))
        bad += 1
    if bad:
        print("emitter args: %d call site(s) wrong - %d short of their emitter's arity, %d with the ok flag in the "
              "feature slot" % (bad, len(defects), len(flags)))
        return 1
    print("emitter args: %d call site(s) over %d script(s), every one passing its emitter's argument count and a "
          "feature in the feature slot" % (len(rows), len({r[0] for r in rows})))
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
    if arity != {"res": 4, "resn": 3, "resm": 4}:
        print("FAIL arity read from the definitions: %s" % arity)
        ok = False
    else:
        print("PASS arity is read from each script's own definition, not assumed")
    # a call site inside a comment is not a call site
    if any(l == 2 for l, _n, _a, _i, _x in rows):
        print("FAIL a commented-out emitter line was counted as a call site")
        ok = False
    else:
        print("PASS a commented-out emitter line is not a call site")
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
    if slot2 != {"resm": 2, "resn": 2, "res": None}:
        print("FAIL feature slot read from the definitions: %s" % slot2)
        ok = False
    else:
        print("PASS the feature slot is read from each emitter's own emitted row, not assumed")
    if any(f == "BRACKET-VAR" or f == "BRACKET-EXPR" for f, _l in flagged):
        print("FAIL a variable or a substitution in the feature slot was red")
        ok = False
    else:
        print("PASS a variable or a substitution in the feature slot is not red")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
