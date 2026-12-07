#!/usr/bin/env python3
"""Verdicts for the R03 rows that assert a tab, not the disk.

The existing T03 rows all read the filesystem: fa.txt gone, fb.txt there. Every one of them passes a build
that renames the file on disk and leaves the open tab showing the old name, which is the state the user keeps
typing into. These verdicts read the screen instead, from the text of every node in the dump, one per line.
"""
import sys


def count(texts, needle):
    return sum(1 for t in texts if needle in t)


def names(texts, name):
    """Nodes whose whole text is [name], ignoring the dirty bullet.

    A tab and a tree row carry the bare name; a toast carries a sentence that mentions it. Counting substrings
    lets "Renamed to fb.txt" stand in for a second tab, which is how a rename that closed the tab would pass.
    """
    return sum(1 for t in texts if t.replace("\u25cf", "").strip() == name)


def tab_renamed(before, after, old, new, root):
    """Renaming an open file updates its tab, and the tab is still there afterwards.

    Three terms, and each one is a failure this row exists for:
      before: the old name was on screen at least once - there was an open tab to go stale;
      after:  the old name is nowhere - the tab did not keep the old title;
      after:  the new name appears exactly once per place that shows it - the tab plus the tree row, with the
              tree counted by whether the workspace root label is on screen. One fewer means the rename closed
              the tab, one more means a duplicate.
    """
    ob, oa, na = names(before, old), names(after, old), names(after, new)
    tree = 1 if count(after, root) else 0
    want = 1 + tree
    ok = ob >= 1 and oa == 0 and na == want
    return ok, ("before %r x%d (need >=1); after %r x%d (need 0); after %r x%d (need %d = 1 tab + %d tree row)"
                % (old, ob, old, oa, new, na, want, tree))


def tab_kept_after_delete(after, name):
    """Deleting an open file keeps its tab and the editor keeps its caret.

    A tab that silently disappears takes unsaved text with it. What the app says about it is a toast, and an
    Android toast is not in the accessibility tree, so that half is a manual row with a screenshot rather than
    a claim this verdict cannot check.
    """
    n = names(after, name)
    caret = any("Ln " in t for t in after)
    ok = n >= 1 and caret
    return ok, "tab %r x%d (need >=1); editor caret shown: %s" % (name, n, caret)


def expanded_survives_refresh(before, after, child, newfile):
    """r refreshes the tree without collapsing what was expanded.

    The child has to be visible before the refresh, or the folder was never expanded and the row cannot tell a
    collapse from a folder that was closed all along.
    """
    cb, ca, nf = names(before, child), names(after, child), names(after, newfile)
    ok = cb >= 1 and ca >= 1 and nf >= 1
    return ok, "expanded child %r before x%d and after x%d (both need >=1); new file %r after x%d (need >=1)" % (
        child, cb, ca, newfile, nf)


def deleted_says(after):
    """Deleting an open file says the open tab keeps its unsaved text.

    The toast is not in the accessibility tree, but the same sentence is the editor's status line, and that is what
    a person reads on the screen. Two terms, because either one alone is a different failure: the app must say the
    delete happened, and it must say what happens to the open tabs - a status line that only says "Deleted." leaves
    the user to guess whether the buffer survived.
    """
    said = [t for t in after if "Deleted." in t]
    ok = bool(said) and any("open tab" in t and "unsaved text" in t for t in said)
    return ok, "status line: %r" % (said[0] if said else "")


def _read(path):
    with open(path, errors="ignore") as f:
        return [l.rstrip("\n") for l in f if l.strip()]


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "rename":
        ok, why = tab_renamed(_read(sys.argv[2]), _read(sys.argv[3]), sys.argv[4], sys.argv[5], sys.argv[6])
    elif cmd == "delopen":
        ok, why = tab_kept_after_delete(_read(sys.argv[2]), sys.argv[3])
    elif cmd == "delsay":
        ok, why = deleted_says(_read(sys.argv[2]))
    elif cmd == "expand":
        ok, why = expanded_survives_refresh(_read(sys.argv[2]), _read(sys.argv[3]), sys.argv[4], sys.argv[5])
    else:
        sys.exit("unknown verdict %r" % cmd)
    print(why)
    sys.exit(0 if ok else 1)
