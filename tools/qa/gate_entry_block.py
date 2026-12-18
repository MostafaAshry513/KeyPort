#!/usr/bin/env python3
"""Write a gate-entry block into gate_entry.json without touching what a person wrote there.

WHY THIS EXISTS
  Twice on 2026-12-17 a block printed by gate-entry-post was pasted over gap_rows' entry and the fields a person writes
  disappeared: the named gap at 12:55, and its review_by (2027-01-07) at 18:08. The second cost gate run 50092617583 and
  the entry fix af82550a, and entry_fields_check could not see either one because it compares bytes - a paste that keeps
  every byte it was given is invisible to a byte comparison.

  The paste is the defect, not the reviewer. A person copying a 200-character JSON line over another one cannot be asked
  to notice that the line they copied does not carry a field the line they replaced did. So this tool does the copying:
  it writes the fields the block names, and refuses to run at all if that would drop or change a field the block does not
  name.

THE GRAMMAR IS DEFINED ONCE
  BLOCK_FIELDS below is the single definition of which fields a block owns. gate_entry_check.py builds its paste block
  from block() here rather than from a dict literal, so the two cannot drift; entry-preserve derives its allow-list from
  BLOCK_FIELDS for the same reason. A second copy of this list is the bug this file exists to prevent.

USAGE
  gate_entry_block.py --script gap_rows.sh --block block.json [--entries tools/qa/gate_entry.json] [--write]
      without --write it prints what it would change and exits 0 (a dry run is the default: this edits the record)
  gate_entry_block.py --self-test
"""
import argparse
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

# THE ONE DEFINITION. A field is block-owned when gate-entry-post derives it from a run; everything else in an entry was
# written by a person and no block may touch it.
BLOCK_FIELDS = (
    "script", "basis", "row", "passing_run", "build_run", "run_commit", "product_tree", "product_commit",
    "script_sha256", "sources", "sources_sha256", "row_ids_sha256", "same_rows_as", "date",
)


def block(script, basis, row, passing_run, build_run, run_commit, product_tree, product_commit,
          script_sha256, sources, sources_sha256, row_ids_sha256, same_rows_as, date):
    """The paste block for one script, in BLOCK_FIELDS order. The only place a block is constructed."""
    vals = dict(locals())
    return {k: vals[k] for k in BLOCK_FIELDS}


def person_fields(entry):
    """The fields in an entry that a block does not own: what a person wrote."""
    return {k: v for k, v in entry.items() if k not in BLOCK_FIELDS}


def plan(entry, blk, script):
    """The writes a block would make, and the reasons it must not run.

    Returns (updates, refusals). An empty refusals list means the block is safe to apply.
    """
    refusals = []
    if not isinstance(blk, dict):
        return {}, ["the block is not a JSON object"]
    if blk.get("script") != script:
        refusals.append("the block names script %r, not %r" % (blk.get("script"), script))
    foreign = sorted(k for k in blk if k not in BLOCK_FIELDS)
    if foreign:
        refusals.append("the block carries field(s) it does not own: %s - a block is derived from a run, so a field it "
                        "does not own in it is a person's field being overwritten" % ", ".join(foreign))
    updates = {k: blk[k] for k in BLOCK_FIELDS if k in blk}
    # A field the entry has, that the block does not name, is NOT dropped by writing - but a block that would set a
    # block-owned field to None where the entry holds a value is the same loss by another route.
    for k, v in updates.items():
        if v is None and entry.get(k) is not None:
            refusals.append("the block would clear %s (the entry holds %r) - a run that could not derive a field does "
                            "not get to delete the one that is there" % (k, entry.get(k)))
    return updates, refusals


def apply_block(entries, script, blk):
    """Return (new_entries, changed, refusals). Never mutates the input."""
    refusals = []
    if not isinstance(entries, dict) or "entries" not in entries or not isinstance(entries["entries"], list):
        return entries, {}, ["gate_entry.json is not an object with an entries list"]
    out = json.loads(json.dumps(entries))
    hit = None
    for e in out["entries"]:
        if isinstance(e, dict) and e.get("script") == script:
            hit = e
            break
    if hit is None:
        return out, {}, ["no entry for %s in the file: a block certifies an entry that exists, it does not create one "
                         "(add the entry by hand with its person-written fields first)" % script]
    updates, refusals = plan(hit, blk, script)
    changed = {k: (hit.get(k), v) for k, v in updates.items() if hit.get(k) != v}
    if not refusals:
        hit.update(updates)
    return out, changed, refusals


def main(argv):
    ap = argparse.ArgumentParser()
    ap.add_argument("--script", help="the script this block certifies, as it appears in gate_entry.json")
    ap.add_argument("--block", help="a file holding the block JSON that gate-entry-post printed")
    ap.add_argument("--entries", default=os.path.join(HERE, "gate_entry.json"))
    ap.add_argument("--write", action="store_true", help="write the result; without it this is a dry run")
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args(argv)
    if a.self_test:
        return self_test()
    if not a.script or not a.block:
        ap.error("--script and --block are both required")
    try:
        with open(a.block, encoding="utf-8") as f:
            blk = json.load(f)
    except (OSError, ValueError) as e:
        print("gate entry block: the block is not readable JSON: %s" % e)
        return 2
    try:
        with open(a.entries, encoding="utf-8") as f:
            entries = json.load(f)
    except (OSError, ValueError) as e:
        print("gate entry block: %s is not readable JSON: %s" % (a.entries, e))
        return 2
    out, changed, refusals = apply_block(entries, a.script, blk)
    if refusals:
        for r in refusals:
            print("gate entry block: REFUSED %s: %s" % (a.script, r))
        print("gate entry block: nothing was written")
        return 1
    if not changed:
        print("gate entry block: %s is already what the block says; nothing to write" % a.script)
        return 0
    for k, (old, new) in sorted(changed.items()):
        print("gate entry block: %s %s: %s -> %s" % (a.script, k, json.dumps(old)[:60], json.dumps(new)[:60]))
    kept = person_fields(out["entries"][[e.get("script") for e in out["entries"]].index(a.script)])
    print("gate entry block: %d field(s) a person wrote are untouched: %s" % (len(kept), ", ".join(sorted(kept)) or "-"))
    if not a.write:
        print("gate entry block: dry run - pass --write to apply")
        return 0
    tmp = a.entries + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(out, f, indent=2, sort_keys=False)
        f.write("\n")
    os.replace(tmp, a.entries)
    print("gate entry block: wrote %s" % a.entries)
    return 0


def self_test():
    ok = 0
    bad = []
    entries = {"entries": [
        {"script": "gap_rows.sh", "basis": "gate-same-rows", "passing_run": 1, "date": "2026-12-17",
         "gaps": [{"id": "GAP-FS-REVOKE", "review_by": "2027-01-07", "why": "the revoke cannot be driven"}]},
        {"script": "other.sh", "basis": "gate-same-rows", "passing_run": 2, "date": "2026-12-17"},
    ]}
    blk = block("gap_rows.sh", "gate-same-rows", "PASS", 500, 499, "abc", "tree", "prod", "sha", [], "srcsha",
                "digest", 1, "2026-12-18")

    # 1. the person's gap and its review_by survive a block that does not name them
    out, changed, refusals = apply_block(entries, "gap_rows.sh", blk)
    e = [x for x in out["entries"] if x["script"] == "gap_rows.sh"][0]
    if refusals:
        bad.append("1: a plain block refused: %s" % refusals)
    elif e.get("gaps") != entries["entries"][0]["gaps"]:
        bad.append("1: the person's gaps field changed")
    else:
        ok += 1

    # 2. the block-owned fields DID move
    if e.get("passing_run") == 500 and e.get("date") == "2026-12-18":
        ok += 1
    else:
        bad.append("2: the block did not write its own fields (%r, %r)" % (e.get("passing_run"), e.get("date")))

    # 3. a block carrying a person's field is refused, not merged
    sneaky = dict(blk)
    sneaky["gaps"] = []
    _o, _c, ref = apply_block(entries, "gap_rows.sh", sneaky)
    if any("does not own" in r for r in ref):
        ok += 1
    else:
        bad.append("3: a block carrying a person's field was not refused: %s" % ref)

    # 4. a block that would clear a field the entry holds is refused
    clearing = dict(blk)
    clearing["passing_run"] = None
    _o, _c, ref = apply_block(entries, "gap_rows.sh", clearing)
    if any("would clear passing_run" in r for r in ref):
        ok += 1
    else:
        bad.append("4: a block that would clear a value was not refused: %s" % ref)

    # 5. a block for another script is refused
    _o, _c, ref = apply_block(entries, "gap_rows.sh", dict(blk, script="other.sh"))
    if any("names script" in r for r in ref):
        ok += 1
    else:
        bad.append("5: a block naming another script was not refused: %s" % ref)

    # 6. a block for a script with no entry is refused rather than creating one
    _o, _c, ref = apply_block(entries, "nope.sh", dict(blk, script="nope.sh"))
    if any("does not create one" in r for r in ref):
        ok += 1
    else:
        bad.append("6: a block for an absent entry was not refused: %s" % ref)

    # 7. the grammar is one list: every field the block carries is block-owned, and nothing else is
    if set(blk) == set(BLOCK_FIELDS):
        ok += 1
    else:
        bad.append("7: block() and BLOCK_FIELDS disagree: %s" % (set(blk) ^ set(BLOCK_FIELDS)))

    # 8. the input is never mutated by a refused apply
    _o, _c, _r = apply_block(entries, "gap_rows.sh", sneaky)
    if entries["entries"][0].get("gaps"):
        ok += 1
    else:
        bad.append("8: apply_block mutated the input on a refusal")

    for b in bad:
        print("  FAIL %s" % b)
    print("gate_entry_block self-test: %d passed, %d failed" % (ok, len(bad)))
    return 0 if not bad else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
