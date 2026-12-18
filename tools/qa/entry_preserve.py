#!/usr/bin/env python3
"""Red when a commit deletes or rewrites a field of gate_entry.json that a person wrote.

WHY THIS EXISTS
  Twice on 2026-12-17 a block printed by gate-entry-post was pasted over gap_rows' entry and the fields a person writes
  disappeared: the named gap at 12:55, and its review_by (2027-01-07) at 18:08. The second cost gate run 50092617583 and
  the entry fix af82550a. entry_fields_check could not see either, because it compares bytes - a paste that keeps every
  byte it was given is invisible to a byte comparison, and the bytes it DROPPED were the ones that mattered.

  gate_entry_block.py stops the paste happening (it writes only the fields a block owns). This is the second line: it
  reads the entry file on both sides of a commit and asks, for every entry, whether a field that is NOT block-owned
  changed or vanished. If it did, the commit has to say so - naming the field and the reason - because there are
  legitimate reasons (retiring a named gap, correcting a review date) and they should be readable in the message rather
  than reconstructed from a diff.

THE ALLOW-LIST IS NOT TYPED HERE
  BLOCK_FIELDS comes from gate_entry_block.py, the same tuple that tool writes from. A second copy of the list is the bug
  this pair exists to prevent: the two would drift and the drift would be silent.

WHAT IT DOES NOT CATCH
  A field whose VALUE changed in a way the commit message names - that is allowed by design, and this check does not
  judge whether the reason is a good one. It also cannot see a change made outside git (an uncommitted edit is the
  prepush case, handled by --worktree), and it says nothing about whether an entry is TRUE - only that what a person
  wrote did not vanish without a word.

USAGE
  entry_preserve.py --base HEAD~1 --head HEAD            # the commit being made
  entry_preserve.py --worktree --base HEAD               # the staged/working edit a prepush pass is about
  entry_preserve.py --self-test
"""
import argparse
import json
import os
import subprocess
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)

import gate_entry_block

ENTRIES = os.path.join(HERE, "gate_entry.json")


def _git(args, root):
    p = subprocess.run(["git"] + args, cwd=root, capture_output=True, text=True)
    if p.returncode != 0:
        raise RuntimeError("git %s failed: %s" % (" ".join(args), p.stderr.strip()[:300]))
    return p.stdout


def read_at(rev, root):
    """The entry file at a revision, as parsed JSON. None when it did not exist there."""
    try:
        raw = _git(["show", "%s:tools/qa/gate_entry.json" % rev], root)
    except RuntimeError:
        return None
    return json.loads(raw)


def read_worktree(root):
    with open(os.path.join(root, "tools", "qa", "gate_entry.json"), encoding="utf-8") as f:
        return json.load(f)


def message_of(rev, root):
    return _git(["log", "-1", "--format=%B", rev], root)


def by_script(doc):
    out = {}
    for e in (doc or {}).get("entries", []):
        if isinstance(e, dict) and e.get("script"):
            out[e["script"]] = e
    return out


def findings(before, after, message):
    """[(script, field, what)] for every person-written field that changed or vanished without a word.

    A field is allowed to move only when the commit message names it AND gives a reason; naming it alone is not enough,
    because "gaps" appears in half the messages this repo writes.
    """
    out = []
    b, a = by_script(before), by_script(after)
    msg = message or ""
    for script, old in sorted(b.items()):
        new = a.get(script)
        if new is None:
            out.append((script, "*", "the entry disappeared from the file entirely"))
            continue
        for field, val in sorted(old.items()):
            if field in gate_entry_block.BLOCK_FIELDS:
                continue
            if field not in new:
                if not names_with_reason(msg, field):
                    out.append((script, field, "the field vanished"))
            elif new[field] != val:
                if not names_with_reason(msg, field):
                    out.append((script, field, "the value changed from %s to %s"
                                % (json.dumps(val)[:70], json.dumps(new[field])[:70])))
    return out


def names_with_reason(message, field):
    """True when the message names the field AND says something about it beyond the name.

    The rule is deliberately about the sentence, not a keyword list: the line carrying the field name must also carry a
    reason, which in practice means it is longer than the bare name and mentions why. A message that merely lists the
    field ("gaps") is the shape that would let any paste through.
    """
    for line in message.splitlines():
        if field not in line:
            continue
        rest = line.replace(field, " ").strip(" :-\t")
        if len(rest.split()) >= 3:
            return True
    return False


def report(found):
    for script, field, what in found:
        print("entry-preserve: RED %s: %s %s, and the commit message does not name it with a reason"
              % (script, field, what))
    return 1 if found else 0


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="HEAD~1")
    ap.add_argument("--head", default="HEAD")
    ap.add_argument("--worktree", action="store_true", help="compare --base against the working tree instead of --head")
    ap.add_argument("--root", default=None)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    root = a.root or os.path.dirname(HERE)
    root = os.path.dirname(root) if os.path.basename(root) == "qa" else root
    before = read_at(a.base, root)
    after = read_worktree(root) if a.worktree else read_at(a.head, root)
    msg = message_of(a.head if not a.worktree else "HEAD", root)
    found = findings(before, after, msg)
    rc = report(found)
    if rc == 0:
        print("entry-preserve: %d entr(ies) compared, no person-written field moved without a word" % len(by_script(after)))
    return rc


def self_test():
    ok, bad = 0, []
    blk = set(gate_entry_block.BLOCK_FIELDS)
    before = {"entries": [
        {"script": "a.sh", "basis": "gate-same-rows", "passing_run": 1, "date": "2026-12-17",
         "gaps": [{"id": "GAP-X", "review_by": "2027-01-07"}]},
        {"script": "b.sh", "basis": "gate-same-rows", "passing_run": 2, "date": "2026-12-17", "deferred": "a reason"},
    ]}

    # 1. a block-only change is allowed
    after = json.loads(json.dumps(before))
    after["entries"][0]["passing_run"] = 9
    after["entries"][0]["date"] = "2026-12-18"
    if findings(before, after, "") == []:
        ok += 1
    else:
        bad.append("1: a block-only change was flagged")

    # 2. a person's field deleted is a finding
    after2 = json.loads(json.dumps(before))
    del after2["entries"][0]["gaps"]
    f = findings(before, after2, "qa: something unrelated")
    if len(f) == 1 and f[0][1] == "gaps":
        ok += 1
    else:
        bad.append("2: a deleted gaps field was not flagged: %s" % f)

    # 3. and it is allowed when the message names it with a reason
    if findings(before, after2, "qa: retire gaps for a.sh, the revoke cannot be driven") == []:
        ok += 1
    else:
        bad.append("3: a named-with-reason removal was still flagged")

    # 4. naming the field alone is NOT a reason
    if findings(before, after2, "qa: gaps"):
        ok += 1
    else:
        bad.append("4: a bare field name was accepted as a reason")

    # 5. a person's field whose value changed is a finding
    after3 = json.loads(json.dumps(before))
    after3["entries"][1]["deferred"] = "another reason"
    f = findings(before, after3, "")
    if len(f) == 1 and f[0][0] == "b.sh" and f[0][1] == "deferred":
        ok += 1
    else:
        bad.append("5: a changed person field was not flagged: %s" % f)

    # 6. a whole entry disappearing is a finding
    after4 = {"entries": [before["entries"][1]]}
    f = findings(before, after4, "")
    if any(x[1] == "*" for x in f):
        ok += 1
    else:
        bad.append("6: a vanished entry was not flagged: %s" % f)

    # 7. the allow-list really is the block grammar, not a copy
    if blk == set(gate_entry_block.BLOCK_FIELDS) and "gaps" not in blk:
        ok += 1
    else:
        bad.append("7: BLOCK_FIELDS is not the block grammar")

    for b in bad:
        print("  FAIL %s" % b)
    print("entry_preserve self-test: %d passed, %d failed" % (ok, len(bad)))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
