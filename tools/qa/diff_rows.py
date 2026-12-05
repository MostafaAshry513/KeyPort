#!/usr/bin/env python3
"""Static check that the working-tree diff view is inside a shipped APK (no device needed).

Usage: diff_rows.py app.apk [reference.apk]

Rows print as 'ID|PASS/FAIL|evidence'. This reads the dex string pool and type descriptors, so it proves the view's
code and its words are packaged in the build; it never proves the pane draws or scrolls. The emulator QA row owns that.
A red row on an older APK is the point: the view was not in that build at all.
"""
import sys, zipfile

# The words the pane itself shows, plus the model's own type. Cheapest proof that this build carries the view:
# the palette entry that opens it, the header it prints, git's note for a file with no final newline, and a key hint.
WANT = [
    ("DIFF1", "palette entry 'Git: Diff View'", "Git: Diff View"),
    ("DIFF2", "pane header 'working tree vs HEAD'", "working tree vs HEAD"),
    ("DIFF3", "no-newline note", "No newline at end of file"),
    ("DIFF4", "key hint 'n next change'", "n next change"),
    ("DIFF5", "type app/keyport/ide/WorkingDiff", "app/keyport/ide/WorkingDiff"),
    ("DIFF6", "type app/keyport/ide/DiffViewState", "app/keyport/ide/DiffViewState"),
]


def row(rid, ok, evidence):
    print("%s|%s|%s" % (rid, "PASS" if ok else "FAIL", evidence))


def dex_blob(path):
    z = zipfile.ZipFile(path)
    names = [n for n in z.namelist() if n.startswith("classes") and n.endswith(".dex")]
    return b"".join(z.read(n) for n in names), names


def main():
    if len(sys.argv) < 2:
        print("usage: diff_rows.py app.apk [reference.apk]")
        return 2
    blob, names = dex_blob(sys.argv[1])
    print("# %s: %d dex file(s), %d bytes of dex" % (sys.argv[1], len(names), len(blob)))
    bad = 0
    for rid, what, needle in WANT:
        hit = needle.encode("utf-8") in blob
        row(rid, hit, "%s: %s" % (what, "found in dex" if hit else "not in this apk"))
        if not hit:
            bad += 1
    # A reference APK (the build before this branch) must be red on the same rows, or the rows prove nothing.
    if len(sys.argv) > 2:
        ref, _ = dex_blob(sys.argv[2])
        for rid, what, needle in WANT:
            hit = needle.encode("utf-8") in ref
            row("REF-" + rid, not hit, "%s: %s in the reference apk" % (what, "found" if hit else "absent, so the row is meaningful"))
    print("# %d row(s) FAIL" % bad)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
