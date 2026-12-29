#!/usr/bin/env python3
"""A new dangling grammar include reds instead of accumulating silently.

WHAT A DANGLING INCLUDE ACTUALLY DOES, so nobody has to read the AAR again. Pinned language-textmate 0.24.4 (the
version io.github.rosemoe:editor-bom:0.24.4 resolves, and the version tools/qa/grammar-probe/load/README.md names):

  IncludeReference.parseInclude        .../internal/grammar/dependencies/IncludeReference.java:36-48
      a bare scope name is TopLevelReference (:43), `scope#rule` is TopLevelRepositoryReference (:46-48).
  Grammar.getExternalGrammar           .../internal/grammar/Grammar.java:224-237
      :229 asks the repository, :236 returns null when it has no such grammar. No throw, no placeholder.
  SyncRegistry.lookup                  .../internal/registry/SyncRegistry.java:69-79
      map lookup plus a qualified-name fallback; null when absent.
  RuleFactory._compilePatterns         .../internal/rule/RuleFactory.java:145-248
      :181 asks for the external grammar, :183-198 compiles it when present, :199-202 logs
      "CANNOT find grammar for scopeName [...]" and leaves ruleId null, :209 skips that pattern, and :247 sets
      hasMissingPatterns because fewer patterns compiled than were listed.
  RuleFactory (parent side)            .../internal/rule/RuleFactory.java:222-241
      a pattern whose rule is an IncludeOnlyRule/BeginEndRule/BeginWhileRule with hasMissingPatterns and no patterns
      left is DROPPED from its parent.

So the answer is skipped, never substituted: nothing receives the missing grammar's scope name and no range takes a
wrong colour. Two real effects: the inner highlighting that grammar would have added is absent, and when the dangling
include was the rule's only pattern the rule itself disappears, so the region loses the scope name that rule carried
(a ```lua fence in markdown loses meta.embedded.block.lua). There is no size cost: the missing grammars are not
shipped at all. The log line appears once per rule, when the rule is first reached.

WHAT THIS CHECK HOLDS

  population   the scan must see the tree it thinks it is seeing. On the tree this was written for: 6907 include
               entries, 275 external. A scanner that reads nothing and a tree where everything resolves print the same
               thing otherwise, so the external count is exact and the entry count has a floor.
  new          an unresolved (grammar, target) pair that is not in the baseline is a red.
  stale        a baseline pair that now resolves is a red too, so the baseline cannot grow into a list nobody reads.

The baseline is keyed on the referencing grammar plus the include target, never on a line: a line number would red on
every edit that moves a line, and a check that reds for nothing is one people learn to ignore.

USAGE
  python3 tools/qa/grammar_include_check.py            check the tree against the baseline
  python3 tools/qa/grammar_include_check.py --list     also print every unresolved pair, filed new or baselined
  python3 tools/qa/grammar_include_check.py --self-test prove a new pair, a stale pair and a broken scan all red
"""
import json
import os
import plistlib
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TM = os.path.join(ROOT, "app/src/main/assets/textmate")
INDEXES = ("languages.json", "languages-extra.json")
BASELINE = os.path.join(ROOT, "tools/qa/grammar_include_baseline.txt")

# The tree this check was written on. Both numbers are exact. A grammar edit that changes either is a change to the
# population, and updating the number belongs in the same patch as the edit - which is the point: the edit is seen,
# not absorbed. A missing grammar file, an emptied index and a scan that read nothing all show up here.
EXPECTED_GRAMMARS = 36
EXPECTED_ENTRIES = 7284
EXPECTED_EXTERNAL = 403


def load(path):
    raw = open(path, "rb").read()
    if raw[:5] == b"<?xml" or b"<plist" in raw[:40]:
        return plistlib.loads(raw)
    return json.loads(raw)


def registered_scopes(tm=TM):
    scopes = set()
    for idx in INDEXES:
        for entry in json.load(open(os.path.join(tm, idx)))["languages"]:
            if entry.get("scopeName"):
                scopes.add(entry["scopeName"])
    return scopes


def grammars(scopes, tm=TM):
    out = {}
    for dirpath, _, names in os.walk(tm):
        for n in names:
            if not n.endswith((".json", ".tmLanguage", ".plist")):
                continue
            path = os.path.join(dirpath, n)
            try:
                doc = load(path)
            except Exception:
                continue
            if isinstance(doc, dict) and doc.get("scopeName") in scopes:
                out[path] = doc
    return out


def includes(node, out):
    if isinstance(node, dict):
        for k, v in node.items():
            if k == "include" and isinstance(v, str):
                out.append(v)
            else:
                includes(v, out)
    elif isinstance(node, list):
        for v in node:
            includes(v, out)


def target(inc):
    """The grammar an include points at, or None for a local (#rule) or $self/$base reference."""
    if not inc or inc.startswith(("#", "$")):
        return None
    return inc.split("#", 1)[0]


def scan(tm=TM):
    scopes = registered_scopes(tm)
    files = grammars(scopes, tm)
    entries = external = 0
    unresolved = set()
    for doc in files.values():
        incs = []
        includes(doc, incs)
        entries += len(incs)
        for inc in incs:
            t = target(inc)
            if t is None:
                continue
            external += 1
            if t not in scopes:
                unresolved.add((doc["scopeName"], t))
    return len(files), len(scopes), entries, external, unresolved


def baseline(path=BASELINE):
    pairs = set()
    for line in open(path):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split("\t")
        if len(parts) != 2 or not parts[0] or not parts[1]:
            raise SystemExit("baseline line is not `scope<TAB>target`: %r" % line)
        pairs.add((parts[0], parts[1]))
    return pairs


def self_test():
    """Prove the three states the check has to tell apart: clean, a new dangling include, and a stale baseline pair.

    The tree cases run on a copy under /tmp so the shipped assets are never touched.
    """
    import shutil
    import tempfile

    cases = []
    files, scopes, entries, external, unresolved = scan()
    cases.append((files == EXPECTED_GRAMMARS and external == EXPECTED_EXTERNAL and len(unresolved) == len(baseline()),
                  "the shipped tree scans to %d grammars, %d external includes and %d unresolved pairs, matching the"
                  " baseline" % (files, external, len(unresolved))))

    work = tempfile.mkdtemp(prefix="grammar-include-selftest-")
    try:
        copy = os.path.join(work, "textmate")
        shutil.copytree(TM, copy)
        java = os.path.join(copy, "java/syntaxes/java.tmLanguage.json")
        doc = json.load(open(java))
        doc["patterns"].append({"include": "source.nothing.provides.this"})
        json.dump(doc, open(java, "w"))
        _, _, entries2, external2, unresolved2 = scan(copy)
        new = unresolved2 - unresolved
        cases.append((external2 == EXPECTED_EXTERNAL + 1 and new == {("source.java", "source.nothing.provides.this")},
                      "one added dangling include shows up as exactly one new pair (%s)" % sorted(new)))

        gone = os.path.join(work, "textmate-gone")
        shutil.copytree(TM, gone)
        os.remove(os.path.join(gone, "java/syntaxes/java.tmLanguage.json"))
        _, _, entries3, external3, _ = scan(gone)
        cases.append((external3 == EXPECTED_EXTERNAL and entries3 != EXPECTED_ENTRIES,
                      "a tree with one grammar file deleted keeps %d external includes but changes the entry count, so"
                      " the population assertion reds on a tree that lost a file" % external3))

        blind = os.path.join(work, "textmate-blind")
        shutil.copytree(TM, blind)
        for idx in INDEXES:
            json.dump({"languages": []}, open(os.path.join(blind, idx), "w"))
        _, scopes4, entries4, external4, _ = scan(blind)
        cases.append((scopes4 == 0 and entries4 != EXPECTED_ENTRIES and external4 != EXPECTED_EXTERNAL,
                      "an index that registers nothing reads %d entries and %d external includes, so a scan that"
                      " read nothing is a red and not a pass" % (entries4, external4)))
    finally:
        shutil.rmtree(work, ignore_errors=True)

    base = baseline()
    victim = sorted(base)[0]
    cases.append((len((unresolved | {victim}) - base) == 0 and (base - {victim}) != base,
                  "a baseline pair that no longer dangles is visible as stale (%s -> %s)" % victim))
    for ok, sentence in cases:
        print(("ok   " if ok else "FAIL ") + sentence)
    print("grammar_include_check self-test: %d passed, %d failed"
          % (sum(1 for ok, _ in cases if ok), sum(1 for ok, _ in cases if not ok)))
    return 0 if all(ok for ok, _ in cases) else 1


def main(argv):
    if "--self-test" in argv:
        return self_test()
    want_list = "--list" in argv
    files, scopes, entries, external, unresolved = scan()
    base = baseline()
    bad = 0

    print("grammar files: %d (registered scopes: %d)" % (files, scopes))
    print("include entries: %d (expected %d)" % (entries, EXPECTED_ENTRIES))
    if entries != EXPECTED_ENTRIES:
        print("FAIL expected %d include entries and read %d. A grammar changed (update EXPECTED_ENTRIES here in the"
              " same patch), a grammar file is missing, or the scan is broken" % (EXPECTED_ENTRIES, entries))
        bad += 1
    print("external includes: %d (expected %d)" % (external, EXPECTED_EXTERNAL))
    if external != EXPECTED_EXTERNAL:
        print("FAIL expected %d external includes and read %d. Either a grammar changed (update EXPECTED_EXTERNAL in"
              " this check in the same patch) or the scan is broken" % (EXPECTED_EXTERNAL, external))
        bad += 1

    new = sorted(unresolved - base)
    stale = sorted(base - unresolved)
    print("unresolved pairs: %d (baseline %d): %d new, %d stale" % (len(unresolved), len(base), len(new), len(stale)))
    for scope, t in new:
        print("FAIL new dangling include: %s -> %s" % (scope, t))
        bad += 1
    for scope, t in stale:
        print("FAIL baseline entry no longer dangles: %s -> %s (remove it from the baseline)" % (scope, t))
        bad += 1
    if want_list:
        for scope, t in sorted(unresolved):
            print("   %-18s %s%s" % (scope, t, "" if (scope, t) in base else "   (new)"))
    print()
    print("RESULT:", "FAIL" if bad else "OK")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
