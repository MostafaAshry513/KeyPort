#!/usr/bin/env python3
"""Reject an anchored regex (^...$) applied to a whole uiautomator dump, because a dump is one line.

WHY THIS EXISTS
  A uiautomator dump is a single line: the hierarchy is one <hierarchy> element and every node is an attribute of it.
  So `grep -q '^Open with$' "$OUT/chooser.xml"` cannot match, ever, on any screen - the pattern is asking for a line
  that starts and ends with "Open with", and the only line in the file is two megabytes of XML. That is what killed the
  chooser row's MANUAL branch for the script's whole life, and nothing said so: the row simply never took that branch,
  and a branch that never runs looks exactly like a branch that was never needed.

  The same pattern is correct the moment the subject is not the dump: `texts()` splits the dump into one line per text
  node, `bx` applies the pattern to each node's text attribute, and `tap_text ... '^Wait$'` matches a line of that
  split. Anchoring is not the defect; anchoring against the file is.

WHAT IT FLAGS, and it is deliberately narrow
  A grep-family command whose own arguments include a raw dump file (.xml) AND a quoted pattern anchored with ^...$.
  The line is split into command segments on ; && || | ( ) { } first, because a line that greps a dump and separately
  matches a split line is not the defect - fold_mc_rows.sh:193 does exactly that and is right.

WHAT IT DOES NOT CATCH, said out loud
  An anchored pattern applied to a variable that holds a whole dump, or a =~ test against one, is the same defect and
  is not seen here: both need data flow, and a lint that guessed at it would red correct code. That shape belongs in a
  review, not in this file.

BASELINE
  tools/qa/dump_anchor_baseline.txt, one entry per line: "<file> <pattern>". The lint reds on a violation that is not
  listed, and also reds on a listed entry that is no longer a violation, so the list can only shrink. An entry that is
  a deliberate negative control says so in the baseline file itself, above it.

USAGE
  dump_anchor_lint.py [--root .] [--list] [--self-test]
"""
import argparse
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
BASELINE = os.path.join(HERE, "dump_anchor_baseline.txt")

# One command segment: the line split where a shell starts a new command.
SEG_SPLIT = re.compile(r"&&|\|\||[;|(){}]")
GREP = re.compile(r"\b(grep|egrep|fgrep|rg)\b")
# A quoted literal that both starts with ^ and ends with $ (the empty-line filter '^$' is excluded: it is not a match
# against the dump's content, it drops empty lines from a split).
ANCHORED = re.compile(r"""(['"])(\^[^'"]*\$)\1""")


def segments(line):
    return SEG_SPLIT.split(line)


def violations_in(path, text):
    out = []
    for n, line in enumerate(text.splitlines(), 1):
        if ".xml" not in line:
            continue
        for seg in segments(line):
            if not GREP.search(seg) or ".xml" not in seg:
                continue
            for _q, pat in ANCHORED.findall(seg):
                if pat == "^$":
                    continue
                out.append((os.path.basename(path), n, pat, line.strip()))
    return out


def scan(root):
    qa = os.path.join(root, "tools", "qa")
    found = []
    for dirpath, _dirs, files in os.walk(qa):
        for f in sorted(files):
            if not f.endswith(".sh"):
                continue
            p = os.path.join(dirpath, f)
            try:
                text = open(p, errors="replace").read()
            except OSError:
                continue
            for base, n, pat, line in violations_in(p, text):
                rel = os.path.relpath(p, qa)
                found.append((rel, n, pat, line))
    return found


def load_baseline(path=BASELINE):
    entries = set()
    if not os.path.isfile(path):
        return entries
    for line in open(path, errors="replace"):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        parts = line.split(None, 1)
        if len(parts) == 2:
            entries.add((parts[0], parts[1]))
    return entries


def _annotate(where):
    """The GitHub annotation prefix, or nothing when this run is a fixture rather than the tree.

    A SELF-TEST THAT PROVES A REFUSAL MUST NOT ANNOTATE THE RUN. This lint proves it refuses a stale baseline entry by
    driving one, and the proof printed `::error file=tools/qa/rows.sh::the baseline lists ^Open with$ ...` - so a green
    self-test put an error annotation on every host run that read as a stale entry in the tree, and on 21 Dec it cost a
    cycle chasing a UI string that no row had dropped. A fixture's refusal belongs in the log.
    """
    return "::error " + where if where else ""


def run(root, baseline_path=BASELINE, list_only=False, annotate=True):
    found = scan(root)
    base = load_baseline(baseline_path)
    keys = [(f, pat) for f, _n, pat, _l in found]
    new = [(f, n, pat, line) for f, n, pat, line in found if (f, pat) not in base]
    stale = sorted(base - set(keys))
    if list_only:
        for f, n, pat, _line in found:
            print("%s:%d  %s" % (f, n, pat))
        return 0
    for f, n, pat, line in new:
        print(_annotate("file=tools/qa/%s,line=%d::" % (f, n) if annotate else "")
              + ("an anchored pattern %s is applied to a raw uiautomator dump, which is one line with no newlines, so "
                 "this can never match on any screen: %s" % (pat, line[:120])))
    for f, pat in stale:
        print(_annotate("file=tools/qa/%s::" % f if annotate else "")
              + ("the baseline lists %s but no line applies it to a dump any more - remove the entry, so the list keeps "
                 "meaning something" % pat))

    if new or stale:
        print("dump anchors: %d violation(s) not in the baseline, %d stale baseline entry(s), %d known in the baseline"
              % (len(new), len(stale), len(found) - len(new)))
        return 1
    print("dump anchors: %d anchored pattern(s) against a raw dump, every one of them a named entry in the baseline; "
          "no new one" % len(found))
    return 0


def self_test():
    ok = True
    sample = (
        'grep -q \'^Open with$\' "$OUT/chooser.xml" && echo yes\n'
        'texts chooser | grep -v \'^$\'\n'
        'tap_text chooser \'^Wait$\'\n'
        'grep -o "text=\\"[^\\"]*\\"" "$OUT/x.xml" | head -1\n'
    )
    import tempfile
    with tempfile.TemporaryDirectory() as d:
        qa = os.path.join(d, "tools", "qa")
        os.makedirs(qa)
        open(os.path.join(qa, "rows.sh"), "w").write(sample)
        found = scan(d)
        if len(found) == 1 and found[0][2] == "^Open with$":
            print("PASS one violation found: the anchored grep against a dump; the split, the empty-line filter, the "
                  "anchored tap_text and the unanchored grep are all left alone")
        else:
            print("FAIL expected exactly the chooser shape, got %s" % [f[2] for f in found])
            ok = False
        # The baseline entry turns it green, which is the half that makes a ratchet rather than a sweep.
        b = os.path.join(d, "baseline.txt")
        open(b, "w").write("# a deliberate negative control is listed like any other debt\nrows.sh ^Open with$\n")
        rc = run(d, b, annotate=False)
        if rc == 0:
            print("PASS the same violation, listed in the baseline, is green")
        else:
            print("FAIL a baseline entry did not turn the violation green")
            ok = False
        # And a stale entry is red: the list may only shrink, so an entry that stopped applying must be removed.
        open(os.path.join(qa, "rows.sh"), "w").write('texts chooser | grep -v \'^$\'\n')
        rc = run(d, b, annotate=False)
        if rc == 1:
            print("PASS a baseline entry that no longer applies is red, so the list can only shrink")
        else:
            print("FAIL a stale baseline entry was accepted")
            ok = False
    print("self-test: PASS" if ok else "self-test: FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--root", default=".")
    ap.add_argument("--baseline", default=BASELINE)
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    return run(a.root, a.baseline, a.list)


if __name__ == "__main__":
    sys.exit(main())
