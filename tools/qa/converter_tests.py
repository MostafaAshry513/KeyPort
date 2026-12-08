#!/usr/bin/env python3
"""Fail when a conversion in the app has no test at all.

WHAT THIS PROVES
    For each conversion listed below: the function exists in app/src/main/kotlin, it is defined exactly once,
    and its name (or, for a private one, the thing a test would have to go through) appears at least once under
    app/src/test/kotlin.

WHAT IT DOES NOT PROVE
    That any test asserts the conversion's property. A name appearing in a test can be a call whose result is
    ignored, compared to itself, or fed a value that makes the conversion a no-op. This detector only catches the
    cheapest version of the class: a converter with no test whatsoever. It was written because that version is
    what actually happened twice in one morning (2026-12-06) - Diagnostics.check dispatched on a language id
    while every caller passed a TextMate scope, and EditOps.commentPrefix and SnippetEngine.lineComment held two
    different comment-token tables, neither referenced by a test.

WHY THE LIST IS WRITTEN BY HAND
    A discovery rule ("a function whose parameter is named scope/language/file") matched 40-odd functions,
    most of them not conversions, and a detector nobody trusts is worse than none. The list is short on purpose.
    If a listed function disappears from the app, that is a failure too, so the list cannot rot silently.

USAGE
    python3 tools/qa/converter_tests.py [--root DIR] [--self-check]
    Run from the repository root, or pass --root. Exit 0 when every entry has a test, 1 otherwise.
    --self-check runs a synthetic entry that must FAIL and reports whether the failure path works, which is the
    red control for this file itself.
"""
import argparse
import re
import sys
from datetime import date
from pathlib import Path

# name, definition marker (must appear exactly once in app/src/main/kotlin),
# test pattern (must match at least once in app/src/test/kotlin), what conversion it performs.
ENTRIES = [
    ("Diagnostics.check", "fun check(text", r"\bDiagnostics\.check\s*\(",
     "text + language -> diagnostics; the caller passes a TextMate scope, so the dispatch is where it broke"),
    ("Syntax.scopeFor", "fun scopeFor(", r"\bscopeFor\s*\(",
     "file name -> TextMate scope"),
    ("EditOps.commentPrefix", "fun commentPrefix(", r"\bcommentPrefix\s*\(",
     "scope -> line comment token (Ctrl+/)"),
    ("SnippetEngine.lineComment", "fun lineComment(", r"LINE_COMMENT",
     "file -> comment token for snippet variables; private, so a test reaches it through ${LINE_COMMENT}"),
    ("Snippets.languageForFile", "fun languageForFile(", r"\blanguageForFile\s*\(",
     "file name -> snippet language"),
    ("SymbolOutline.languageFor", "fun languageFor(", r"\blanguageFor\s*\(",
     "file name -> outline language"),
    ("RemoteLangs.forScope", "fun forScope(", r"\bforScope\s*\(",
     "scope -> remote language"),
    ("RemoteLangs.languageId", "fun languageId(", r"\blanguageId\s*\(",
     "scope -> LSP language id"),
]

CONTROL = ("__self_check_control__", "fun scopeFor(", r"__this_pattern_matches_nothing__",
           "synthetic entry: a definition that exists and a test pattern that cannot match")

# A KNOWN GAP IS DECLARED HERE, AND THE DECLARATION IS THE EXEMPTION.
# Until 2026-12-08 this check ran in the gate with `continue-on-error: true`, and the comment above it said it "stays
# non-blocking until it reads 8 of 8, and becomes blocking the moment it is green". That switch was a line in a
# workflow that a person had to remember to delete: an exemption with no expiry and no owner, which is the shape that
# has produced every false green in this gate. The declarations below do the same job in the tree instead.
#   an untested converter with no declaration   -> FAIL (as before)
#   an untested converter with a declaration    -> GAP, printed with its reason and its date, and it does not pass
#   a declared converter that now has a test    -> FAIL, the declaration is stale and has to go
#   a declaration past its date                 -> FAIL, the gap has to be re-argued or closed
#   a declaration naming no entry in ENTRIES    -> FAIL, a declaration cannot excuse nothing
# So the check blocks now, and it tightens by itself as the gaps close, with no hand edit to a workflow.
GAPS = {
    "Syntax.scopeFor": ("file name -> extToScope plus three hardcoded names (Dockerfile, Cargo.lock, Pipfile), and it is "
                        "what Doc.scope hands to the status line, the comment command and the outline. It is live and "
                        "nothing is replacing it today: the language-table lane has not started, so a test written now "
                        "would pin the mapping that lane exists to decide", "2026-12-22"),
    "EditOps.commentPrefix": ("one of two comment-token tables that disagree. This one is keyed by scope and knows no "
                              "ruby and no lua; SnippetEngine.lineComment is keyed by extension and answers # for .rb "
                              "and -- for .lua, while scopeFor returns null for both so Ctrl+/ does nothing on either. "
                              "Ruling: this function owns the token, keyed by scope, because the token is a property "
                              "of the language and the editor already resolves a file to one; SnippetEngine delegates "
                              "through scopeFor and scopeFor grows the keys it is missing. Its row asserts both halves "
                              "- Ctrl+/ on .rb and on .lua inserts the token a snippet variable reports for the same "
                              "file, and the two agree - because a row on the delegation alone certifies a delegation",
                              "2026-12-22"),
    "SnippetEngine.lineComment": ("the other half of that pair, and private: reachable only through ${LINE_COMMENT}. "
                                  "It stops deciding and delegates through scopeFor once EditOps.commentPrefix owns "
                                  "the token, and its test is the agreement half of that row rather than a table of "
                                  "its own", "2026-12-22"),
    "Snippets.languageForFile": ("a one-line delegation to canonicalLanguage, and canonicalLanguage is where the "
                                 "contract lives (py/pyw/python -> python, ts/tsx -> javascript). A test of this "
                                 "wrapper alone would assert the delegation, so it closes with canonicalLanguage's own "
                                 "cases plus one path through this function. Nothing blocks it, it is simply not "
                                 "written", "2026-12-15"),
}


def scan(root: Path, entries):
    main_files = sorted((root / "app/src/main/kotlin").rglob("*.kt"))
    test_files = sorted((root / "app/src/test/kotlin").rglob("*.kt"))
    if not main_files:
        raise SystemExit("no app/src/main/kotlin/**/*.kt under %s - run from the repository root" % root)
    main_text = [(p, p.read_text(encoding="utf-8", errors="ignore")) for p in main_files]
    test_text = [(p, p.read_text(encoding="utf-8", errors="ignore")) for p in test_files]
    rows = []
    for name, marker, pattern, why in entries:
        defs = [(p, t.count(marker)) for p, t in main_text if marker in t]
        total_defs = sum(n for _, n in defs)
        hits = [(p, len(re.findall(pattern, t))) for p, t in test_text]
        hits = [(p, n) for p, n in hits if n]
        if total_defs == 0:
            rows.append((name, "FAIL", "not defined in app/src/main/kotlin any more - the list is stale, fix the list", why, False))
        elif total_defs > 1:
            where = ", ".join(str(p.relative_to(root)) for p, _ in defs)
            rows.append((name, "FAIL", "defined %d times (%s) - one conversion, one definition" % (total_defs, where), why, False))
        elif not hits:
            # untested: the caller decides whether that is a FAIL or a declared GAP. The row carries the fact, and
            # one place decides what the fact means - two readers of one rule is how a selector and its emitter drift.
            rows.append((name, "FAIL", "no reference under app/src/test/kotlin - %s is untested" % name, why, True))
        else:
            where = ", ".join("%s x%d" % (p.relative_to(root), n) for p, n in hits[:3])
            rows.append((name, "PASS", "test references: %s" % where, why, False))
    return rows


def classify(rows, gaps, today):
    """(rows to print, FAIL count, live gap count) - the one place that decides what an untested converter means."""
    out, bad, live = [], 0, 0
    declared = {n for n, _m, _p, _w in ENTRIES}
    for name, result, evidence, why, untested in rows:
        if result == "PASS" and name in gaps:
            reason = gaps[name][0]
            result, evidence = "FAIL", ("the declaration is stale: %s has a test now, so remove it from GAPS "
                                        "(it was declared for: %s)" % (name, reason))
        elif untested and name in gaps:
            reason, until = gaps[name]
            if today > until:
                result, evidence = "FAIL", ("the declared gap expired on %s: re-argue it with a new date or close it "
                                            "(declared for: %s)" % (until, reason))
            else:
                result, evidence = "GAP", "declared gap until %s: %s" % (until, reason)
                live += 1
        if result == "FAIL":
            bad += 1
        out.append((name, result, evidence, why))
    for name in sorted(gaps):
        if name not in declared:
            out.append((name, "FAIL", "GAPS declares a converter that is not in ENTRIES, so the declaration excuses "
                                      "nothing - fix the list or the declaration", ""))
            bad += 1
    return out, bad, live


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--self-check", action="store_true",
                    help="run the controls: a synthetic entry that must FAIL, and the gap rules in both directions")
    args = ap.parse_args()
    root = Path(args.root).resolve()

    today = date.today().isoformat()
    rows = scan(root, ENTRIES)
    printed, bad, live = classify(rows, GAPS, today)
    print("| Step | What it shows | Result | Evidence |")
    print("| --- | --- | --- | --- |")
    for name, result, evidence, why in printed:
        print("| CONV | %s: %s | %s | %s |" % (name, why, result, evidence.replace("|", "/")))
    tested = sum(1 for r in rows if r[1] == "PASS")
    print("| CONV | %d of %d conversions have a test that references them; %d declared gap(s) | %s | a name in a test "
          "proves the conversion is reachable from a test, not that the test asserts it |"
          % (tested, len(rows), live, "PASS" if bad == 0 else "FAIL"))

    if args.self_check:
        # The failure path of the detector itself: a definition with no test has to come back FAIL.
        control = scan(root, [CONTROL])
        _, result, evidence, _why, _untested = control[0]
        ok = result == "FAIL"
        print("| CONV-CONTROL | the detector's failure path: a definition with no matching test must report FAIL "
              "| %s | got %s (%s) |" % ("PASS" if ok else "FAIL", result, evidence))
        if not ok:
            bad += 1
        # THE GAP RULES, IN BOTH DIRECTIONS. Without these the declarations would be a second exemption nobody checks:
        # a gap must be a gap rather than a pass, a declaration that has outlived its subject must red, an expired one
        # must red, and a declaration naming no entry must red.
        live_gap = [("Syntax.scopeFor", "FAIL", "untested", "why", True)]
        has_test = [("Syntax.scopeFor", "PASS", "a test", "why", False)]
        controls = [
            ("a declared gap is a gap, not a pass",
             classify(live_gap, {"Syntax.scopeFor": ("reason", "2999-01-01")}, today)[:2], (0, 1)),
            ("a declaration whose subject now has a test reds",
             classify(has_test, {"Syntax.scopeFor": ("reason", "2999-01-01")}, today)[:2], (1, 0)),
            ("an expired declaration reds",
             classify(live_gap, {"Syntax.scopeFor": ("reason", "2000-01-01")}, today)[:2], (1, 0)),
            ("a declaration naming no entry reds",
             classify([], {"NotAConverter": ("reason", "2999-01-01")}, today)[:2], (1, 0)),
        ]
        for label, (printed_c, bad_c), (want_bad, want_live) in controls:
            got_live = sum(1 for r in printed_c if r[1] == "GAP")
            ok = bad_c == want_bad and got_live == want_live
            print("| CONV-CONTROL | %s | %s | %d FAIL, %d GAP (want %d FAIL, %d GAP) |"
                  % (label, "PASS" if ok else "FAIL", bad_c, got_live, want_bad, want_live))
            if not ok:
                bad += 1

    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
