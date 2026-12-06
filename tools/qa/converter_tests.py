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
            rows.append((name, "FAIL", "not defined in app/src/main/kotlin any more - the list is stale, fix the list", why))
        elif total_defs > 1:
            where = ", ".join(str(p.relative_to(root)) for p, _ in defs)
            rows.append((name, "FAIL", "defined %d times (%s) - one conversion, one definition" % (total_defs, where), why))
        elif not hits:
            rows.append((name, "FAIL", "no reference under app/src/test/kotlin - %s is untested" % name, why))
        else:
            where = ", ".join("%s x%d" % (p.relative_to(root), n) for p, n in hits[:3])
            rows.append((name, "PASS", "test references: %s" % where, why))
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=".")
    ap.add_argument("--self-check", action="store_true",
                    help="run a synthetic entry that must FAIL, proving this detector can go red")
    args = ap.parse_args()
    root = Path(args.root).resolve()

    rows = scan(root, ENTRIES)
    print("| Step | What it shows | Result | Evidence |")
    print("| --- | --- | --- | --- |")
    bad = 0
    for name, result, evidence, why in rows:
        if result != "PASS":
            bad += 1
        print("| CONV | %s: %s | %s | %s |" % (name, why, result, evidence.replace("|", "/")))
    print("| CONV | %d of %d conversions have a test that references them | %s | a name in a test proves the "
          "conversion is reachable from a test, not that the test asserts it |"
          % (len(rows) - bad, len(rows), "PASS" if bad == 0 else "FAIL"))

    if args.self_check:
        control = scan(root, [CONTROL])
        _, result, evidence, _ = control[0]
        ok = result == "FAIL"
        print("| CONV-CONTROL | the detector's failure path: a definition with no matching test must report FAIL "
              "| %s | got %s (%s) |" % ("PASS" if ok else "FAIL", result, evidence))
        if not ok:
            bad += 1

    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
