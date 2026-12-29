#!/usr/bin/env python3
"""Every palette query a QA script types must land on the command it means.

A row that runs a command by typing a prefix into the palette and pressing Enter
takes whatever row ranks first. Nothing in the row says which command that is, so
a change to the ranking silently changes what the row tests: run 48684064791's
GAP-WELCOME-RELAUNCH-REENABLE typed "Show Welcome", the ranking put
"File: Show Welcome" above "Settings: Show Welcome on launch (toggle)" by 5
points, and the row toggled nothing while still reading as a welcome row.

This check parses the product's command table and its ranking out of
MainActivity.kt, parses every literal palette query out of tools/qa/*.sh, and
fails when a query's DECLARED target (tools/qa/palcmd_targets.tsv) is not the top
row or the top two rows are within NEAR_TIE points of each other. A margin
threshold alone would pass two commands nobody meant; a declared target alone
would miss a near-tie that the next ranking tweak flips. Both are checked, and a
query with no declared target is a failure rather than a pass.

The ranking below mirrors app/src/main/kotlin/app/keyport/ide/MainActivity.kt,
PalMode.COMMANDS (the three tiers) and FuzzySearch.kt (the scorer). It is a
re-implementation, so it is anchored to two real runs where the app's own
palette list was read out of a UI dump:

  "showwelcome" -> File: Show Welcome above the toggle
      run 48684064791, wr-c0.xml carries the Welcome tab the wrong command opened
  "wrap" -> View: Toggle Word Wrap on top
      run 48672663474 F08-RUN PASS, and 48659090959 F08-RUN FAIL before the fix

WHAT THIS DOES NOT PROVE, and the limit is worth reading before trusting a green. The tiers and the DP below are a COPY
of the app's ranking, anchored to two runs where the app's own palette list was read out of a UI dump - not a derivation
from it. The scorer's weights are read out of FuzzySearch.kt, so retuning a constant moves every margin printed here and
this file stays honest about it. A change to the ranking's SHAPE does not: a fourth tier, a different tiebreak, a
different floor for the list matcher, and this check goes on ranking queries the way the app used to while the app ranks
them another way. The anchors are the only thing standing between the two, so a red on an anchor means re-read them
before believing any other line here, and a green means every query lands where it landed on those two runs - not that
it lands there today.

Usage:
  python3 tools/qa/palcmd_check.py [--root DIR] [--quiet]
  python3 tools/qa/palcmd_check.py --self-test
Exit 0 when every declared query lands on its target with a margin of at least
NEAR_TIE points, 1 otherwise.
"""
import argparse
import os
import re
import sys

NEAR_TIE = 10  # points between the top row and the second one

# ---- FuzzySearch.kt, READ OUT OF THE FILE -----------------------------------
# A check that copies the constants it checks against is the duplicate it exists to prevent: tune CONSECUTIVE or
# FILENAME_BONUS in FuzzySearch.kt and every margin printed here becomes fiction while this file stays green. So the
# weights are parsed from the Kotlin source, and a weight this scorer needs but the file no longer carries is a
# failure that names it rather than a default that quietly stands in for it.
FUZZY_REL = "app/src/main/kotlin/app/keyport/ide/FuzzySearch.kt"
NEEDED = ("MATCH", "CONSECUTIVE", "WORD_START", "CAMEL", "SEGMENT_START", "FIRST_CHAR", "EXACT_CASE",
          "GAP_OPEN", "GAP_EXT", "LEAD_PEN", "LEAD_MAX", "FILENAME_BONUS")
MATCH = CONSEC = WORD_START = CAMEL = SEGMENT_START = 0
FIRST_CHAR = EXACT_CASE = GAP_OPEN = GAP_EXT = LEAD_PEN = LEAD_MAX = FILENAME_BONUS = 0
NEG = -(2 ** 31) // 2


def load_weights(root):
    """Read the scorer's weights from FuzzySearch.kt into this module. Returns the names it could not find."""
    global MATCH, CONSEC, WORD_START, CAMEL, SEGMENT_START
    global FIRST_CHAR, EXACT_CASE, GAP_OPEN, GAP_EXT, LEAD_PEN, LEAD_MAX, FILENAME_BONUS
    path = os.path.join(root, FUZZY_REL)
    found = {}
    try:
        with open(path, encoding="utf-8") as f:
            for line in f:
                m = re.search(r"private\s+const\s+val\s+(\w+)\s*=\s*(-?\d+)", line)
                if m:
                    found[m.group(1)] = int(m.group(2))
    except OSError as e:
        return ["%s (%s)" % (FUZZY_REL, e.strerror)]
    missing = [n for n in NEEDED if n not in found]
    if missing:
        return missing
    MATCH, CONSEC, WORD_START, CAMEL, SEGMENT_START = (found["MATCH"], found["CONSECUTIVE"], found["WORD_START"],
                                                       found["CAMEL"], found["SEGMENT_START"])
    FIRST_CHAR, EXACT_CASE, GAP_OPEN, GAP_EXT = (found["FIRST_CHAR"], found["EXACT_CASE"], found["GAP_OPEN"],
                                                 found["GAP_EXT"])
    LEAD_PEN, LEAD_MAX, FILENAME_BONUS = found["LEAD_PEN"], found["LEAD_MAX"], found["FILENAME_BONUS"]
    return []


def _is_sep(c):
    return c in "/\\_-.: "


def _bonus(cand, j):
    if j == 0:
        return WORD_START + FIRST_CHAR
    p, c = cand[j - 1], cand[j]
    if p in "/\\":
        return SEGMENT_START
    if _is_sep(p):
        return WORD_START
    if p.islower() and c.isupper():
        return CAMEL
    if p.isalpha() and c.isdigit():
        return CAMEL // 2
    return 0


def _match_core(query, cand):
    q = "".join(ch for ch in query if not ch.isspace())
    if not q:
        return 0
    n, m = len(cand), len(q)
    if m > n:
        return None
    lc, lq = cand.lower(), q.lower()
    qi = 0
    for ch in lc:
        if qi < m and ch == lq[qi]:
            qi += 1
    if qi < m:
        return None
    h = [[NEG] * n for _ in range(m)]
    for i in range(m):
        f = NEG
        for p in range(n):
            if i > 0:
                f = f - GAP_EXT if f > NEG else NEG
                if p >= 2 and h[i - 1][p - 2] > NEG and h[i - 1][p - 2] - GAP_OPEN > f:
                    f = h[i - 1][p - 2] - GAP_OPEN
            if lc[p] != lq[i]:
                continue
            b = MATCH + _bonus(cand, p)
            if i == 0:
                h[0][p] = b - min(p, LEAD_MAX) * LEAD_PEN
            else:
                best = NEG
                if p >= 1 and h[i - 1][p - 1] > NEG:
                    best = h[i - 1][p - 1] + CONSEC
                if f > best:
                    best = f
                if best > NEG:
                    h[i][p] = best + b
    bs = max(h[m - 1])
    return None if bs <= NEG else bs - n // 8


def fuzzy_score(query, cand):
    full = _match_core(query, cand)
    if full is None:
        return None
    if not query.strip():
        return full
    slash = max(cand.rfind("/"), cand.rfind("\\"))
    base = _match_core(query, cand[slash + 1:])
    if base is None:
        return full
    s = base + FILENAME_BONUS
    return s if s > full else full


def rank(query, names):
    """The palette's list for this query: [(tier, -score, index, name, score)]."""
    q = query.lower().replace(" ", "")
    out = []
    for i, name in enumerate(names):
        n = name.lower()
        sc = fuzzy_score(q, n)
        if sc is None:
            continue
        if q in [t for t in re.split(r"[ :/\-_]", n) if t]:
            tier = 0
        elif q in n.replace(" ", ""):
            tier = 1
        else:
            tier = 2
        out.append((tier, -sc, i, name, sc))
    out.sort()
    return out


# ---- inputs -----------------------------------------------------------------
CMD_RE = re.compile(r'\bCmd\("((?:[^"\\]|\\.)*)"')
# helpers that type a query into the command palette and press Enter
# THE NAME MUST BE THE WHOLE WORD, NOT THE END OF ONE. `\bpal` also matches the "pal" inside a hyphenated token, and
# remote_open_probe.sh:265 reads `if buffer_has remote-pal "Terminal 1/1"; then` - an assertion about a dump, not a query
# typed into the palette. The word boundary read that assertion as a pal call with the query "Terminal 1/1", which no
# palette query can be, and the check reded the gate-entry job with "types 'Terminal 1/1' with no declared target": a
# red about a reader, not about a script and not about the product. The lookbehind admits a call after a space, a
# semicolon, a pipe, && or the start of a line, and refuses one that ends a hyphenated or dotted name.
CALL_RE = re.compile(r'(?m)^(?!\s*#).*?(?<![\w.-])(palcmd|pal|palette_cmd|palrows)\s+"([^"]*)"')
# THE QUERIES A ROW ASKS THE PALETTE ABOUT BEFORE IT PRESSES ANYTHING. palrows() types the query and reads the palette's
# own row count instead of pressing Enter, so its argument is a palette query like any other - and a query this check
# does not read is a query nobody verified. Reading it is what lets a row that names a command the build does not carry
# be checked rather than excused: see the "-" target in palcmd_targets.tsv.
GUARD_RE = re.compile(r'(?m)^(?!\s*#).*?(?<![\w.-])palrows\s+"([^"]*)"')
DEF_RE = re.compile(r'^\s*(palcmd|pal|palette_cmd)\s*\(\s*\)')
SCRIPT_EXCLUDE = {"fold_open_probe.sh"}  # a probe build's script, not a gate row


def command_names(root):
    path = os.path.join(root, "app/src/main/kotlin/app/keyport/ide/MainActivity.kt")
    with open(path, encoding="utf-8") as f:
        src = f.read()
    return CMD_RE.findall(src)


def calls(root):
    """([(script, query, line)] literal queries, [(script, line, arg)] variable ones, {(script, query)} guard queries)."""
    qadir = os.path.join(root, "tools/qa")
    literal, variable, guards = [], [], set()
    for name in sorted(os.listdir(qadir)):
        if not name.endswith(".sh") or name in SCRIPT_EXCLUDE:
            continue
        with open(os.path.join(qadir, name), encoding="utf-8", errors="replace") as f:
            for lineno, line in enumerate(f, 1):
                if DEF_RE.match(line):
                    continue
                for m in GUARD_RE.finditer(line):
                    guards.add((name, m.group(1)))
                for m in CALL_RE.finditer(line):
                    q = m.group(2)
                    (variable if "$" in q else literal).append(
                        (name, lineno, q) if "$" in q else (name, q, lineno))
    return literal, variable, guards


def palette_helpers(root):
    """[(script, lineno, name)] for every function whose body types into the command palette.

    `palcmd` is the one helper whose calls this check reads, because it takes the query as its first argument. A second
    helper that types a literal of its own ("Unfold All") is a palette query too, and a query this check does not read
    is a query nobody verified - so it is a failure here until it either routes through palcmd or is added with the
    command it means. An unknown helper is never a pass.
    """
    qadir = os.path.join(root, "tools/qa")
    out = []
    for name in sorted(os.listdir(qadir)):
        if not name.endswith(".sh") or name in SCRIPT_EXCLUDE:
            continue
        with open(os.path.join(qadir, name), encoding="utf-8", errors="replace") as f:
            for lineno, line in enumerate(f, 1):
                m = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)\s*\(\)\s*\{(.*)$", line)
                if not m:
                    continue
                body = m.group(2)
                if "cshift p" in body and re.search(r"\btxt\s", body) and m.group(1) not in ("palcmd", "pal"):
                    out.append((name, lineno, m.group(1), body))
    return out


def targets(root):
    path = os.path.join(root, "tools/qa/palcmd_targets.tsv")
    rows, malformed = {}, []
    if not os.path.exists(path):
        return rows, malformed
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.rstrip("\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            parts = line.split("\t")
            if len(parts) != 3:
                malformed.append(line)
                continue
            rows[(parts[0], parts[1])] = parts[2]
    return rows, malformed


def validate(names, literal, tbl, guards=()):
    """-> (problems, rows checked). Pure: no filesystem, so the self-test can drive it.

    A target of "-" is a claim in the other direction: this build carries NO command for this query, and the row says
    so instead of pressing Enter on whatever the palette listed. It is checked, not believed: the query must match no
    command at all, and the same script must carry a palrows() guard for the same query, because an absent command
    with no guard is a row that still presses Enter on an empty list.
    """
    guards = set(guards)
    bad, lines, seen = [], [], set()
    for script, query, lineno in literal:
        key = (script, query)
        seen.add(key)
        where = "%s:%d" % (script, lineno)
        target = tbl.get(key)
        if not target:
            bad.append('%s types %r with no declared target (add "%s<TAB>%s<TAB><command name>" to tools/qa/palcmd_targets.tsv)'
                       % (where, query, script, query))
            continue
        r = rank(query, names)
        if target == "-":
            if r:
                bad.append("%s declares %r absent, but the palette carries %r for it: name that command as the target"
                           % (where, query, r[0][3]))
            elif (script, query) not in guards:
                bad.append("%s declares %r absent with no palrows() guard for the same query: the row would still press "
                           "Enter on an empty list" % (where, query))
            else:
                lines.append((where, query, "(absent, guarded)", -1))
            continue
        if target not in names:
            bad.append("%s declares %r, which is not a command in MainActivity.kt" % (where, target))
            continue
        if not r:
            bad.append("%s: query %r matches no command at all" % (where, query))
            continue
        top = r[0]
        margin = top[4] - r[1][4] if len(r) > 1 else 10 ** 6
        if top[3] != target:
            bad.append("%s types %r: the palette puts %r on top (score %d), not the declared %r (score %d)"
                       % (where, query, top[3], top[4], target,
                          next((x[4] for x in r if x[3] == target), 0)))
        elif margin < NEAR_TIE:
            bad.append("%s types %r and lands on %r by only %d points over %r: one ranking tweak moves it"
                       % (where, query, target, margin, r[1][3]))
        lines.append((where, query, target, margin))
    for key in tbl:
        if key not in seen:
            bad.append("tools/qa/palcmd_targets.tsv declares %s %r, which no script types any more" % key)
    return bad, lines


ANCHORS = [
    ("showwelcome", "File: Show Welcome",
     "run 48684064791 wr-c0: the palette ran File: Show Welcome, which opened the tab"),
    ("wrap", "View: Toggle Word Wrap",
     "run 48672663474 F08-RUN PASS: the ranking puts Word Wrap on top for 'wrap'"),
]


def self_test():
    """Every path that can fail, driven with a table that must fail it."""
    missing = load_weights(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    if missing:
        print("  FAIL the weights could not be read out of FuzzySearch.kt: %s" % ", ".join(missing))
        return 2
    names = ["File: Show Welcome", "Settings: Show Welcome on launch (toggle)",
             "Settings: Open Settings", "Preferences: Open Settings (JSON)"]
    cases = []

    def case(name, want_problem, literal, tbl, guards=()):
        bad, _ = validate(names, literal, tbl, guards)
        cases.append((name, bool(bad) == want_problem, bad))

    case("wrong target on an ambiguous query is a problem", True,
         [("s.sh", "Show Welcome", 1)], {("s.sh", "Show Welcome"): "Settings: Show Welcome on launch (toggle)"})
    case("a 2-point margin is a problem even when the target is top", True,
         [("s.sh", "Open Settings", 1)], {("s.sh", "Open Settings"): "Settings: Open Settings"})
    case("the full name with room under it passes", False,
         [("s.sh", "Settings: Open Settings", 1)], {("s.sh", "Settings: Open Settings"): "Settings: Open Settings"})
    case("an absent command with a guard passes", False,
         [("s.sh", "Edit: Select Whole Lines", 1)], {("s.sh", "Edit: Select Whole Lines"): "-"},
         {("s.sh", "Edit: Select Whole Lines")})
    case("an absent command with no guard is a problem", True,
         [("s.sh", "Edit: Select Whole Lines", 1)], {("s.sh", "Edit: Select Whole Lines"): "-"}, set())
    case("calling an existing command absent is a problem", True,
         [("s.sh", "Settings: Open Settings", 1)], {("s.sh", "Settings: Open Settings"): "-"},
         {("s.sh", "Settings: Open Settings")})
    case("an undeclared query is a problem", True,
         [("s.sh", "Show Welcome", 1)], {})
    case("a declared query no script types is a problem", True,
         [], {("s.sh", "Show Welcome"): "File: Show Welcome"})
    case("a target that is not a command is a problem", True,
         [("s.sh", "Settings: Open Settings", 1)], {("s.sh", "Settings: Open Settings"): "Settings: Open Settings Now"})
    # THE READER'S OWN CASE, driven on a real file because the defect was in the regex and not in validate(): a
    # hyphenated token that ENDS in "pal" is not a pal call. remote_open_probe.sh:265 asserts on a dump with
    # `buffer_has remote-pal "Terminal 1/1"`, and reading that as a typed query reded the gate-entry job.
    import tempfile
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, 'tools', 'qa'), exist_ok=True)
    open(os.path.join(d, 'tools', 'qa', 'hyphen.sh'), 'w').write(
        'if buffer_has remote-pal "Terminal 1/1"; then\n  echo no\nfi\n'
        'pal "Settings: Open Settings"\n')
    lit, _var, _g = calls(d)
    cases.append(("a hyphenated name ending in pal is not a palette call, and the real call after it is",
                  lit == [('hyphen.sh', 'Settings: Open Settings', 4)], lit))
    ok = sum(1 for _, good, _ in cases if good)
    for name, good, bad in cases:
        print("  %s %s%s" % ("ok  " if good else "FAIL", name, "" if good else " -> " + "; ".join(bad)))
    print("self-test: %d of %d cases behaved" % (ok, len(cases)))
    return 0 if ok == len(cases) else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    root = a.root
    bad = []
    missing = load_weights(root)
    if missing:
        print("FAIL: FuzzySearch.kt no longer carries %s, so every margin this check prints would be fiction and "
              "nothing was checked" % ", ".join(missing))
        return 2
    names = command_names(root)
    literal, variable, guards = calls(root)
    tbl, malformed = targets(root)
    if len(names) < 50:
        bad.append("parsed only %d commands out of MainActivity.kt: the command table did not parse" % len(names))
    for q, want, why in ANCHORS:
        r = rank(q, names)
        got = r[0][3] if r else "(nothing)"
        if got != want:
            bad.append("the scorer does not reproduce a real run: for %r it ranks %r on top, the app had %r (%s)"
                       % (q, got, want, why))
    for line in malformed:
        bad.append("tools/qa/palcmd_targets.tsv has a malformed line %r (want script<TAB>query<TAB>target)" % line)
    # An unjudged query is not a pass: a query this check cannot resolve fails like one with no declared target.
    for script, lineno, arg in variable:
        bad.append("%s:%d takes %r, which is not a literal: the query it types cannot be ranked, so the row cannot say "
                   "which command it ran - type the command name literally" % (script, lineno, arg))
    for script, lineno, name, body in palette_helpers(root):
        # A helper that types a literal of its own is a palette query like any other. It declares itself the same way a
        # palcmd call does - by typing a command's full name - and a prefix is a failure here for the same reason.
        lit = re.search(r'\btxt\s+"((?:[^"\\]|\\.)*)"', body)
        if lit and lit.group(1) in names:
            continue
        bad.append("%s:%d defines %s(), which types %r into the palette: it names no command exactly, so every row "
                   "that calls it rides a prefix. Type the full command name, or route it through palcmd"
                   % (script, lineno, name, lit.group(1) if lit else "(a variable)"))
    problems, lines = validate(names, literal, tbl, guards)
    bad += problems

    if not a.quiet:
        print("palette queries: %d literal calls, %d declared targets, %d commands parsed, %d calls take a variable"
              % (len({(s, q) for s, q, _ in literal}), len(tbl), len(names), len(variable)))
        for where, query, target, margin in lines:
            print("  %-28s %-46r -> %s (margin %s)"
                  % (where, query, target, "absent, guarded" if margin < 0 else
                     "inf" if margin > 10 ** 5 else margin))
        for script, lineno, arg in variable:
            print("  %-28s takes %r: not checkable here" % ("%s:%d" % (script, lineno), arg))
    if bad:
        print("\nFAIL: %d problem(s)" % len(bad))
        for b in bad:
            print("  - " + b)
        return 1
    print("\nPASS: every palette query lands on the command it declares, at least %d points clear" % NEAR_TIE)
    return 0


if __name__ == "__main__":
    sys.exit(main())
