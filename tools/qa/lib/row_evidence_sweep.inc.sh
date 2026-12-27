# row_evidence_sweep.inc.sh - one line a script runs at exit so no row stands on bytes the run never wrote.
#
# WHY A SWEEP AND NOT A WRITER GATE. lib/row_evidence.inc.sh already says a row may not stand on a file this run never
# wrote, and row_cells' res/resn/resm apply it - but 54 of the 100 writers that append to results.md are local copies in
# their own scripts and never call it. Wiring each copy is 54 edits with 54 chances to change a row's shape; the ledger
# they all write is one file with one shape. So the rule is applied once, to the ledger, at exit: a row that cites what
# the run did not produce stops being a PASS or a FAIL and becomes NO-SIGNAL naming the name it could not stand on.
#
# WHAT IT DOES NOT TOUCH. A row that already says NO-SIGNAL is already saying this, in the caller's own words; a token
# with a slash is a device path; a token that exists under the repository root is a source file. Only a bare artifact
# name that this run neither wrote nor wrote non-empty is a citation of bytes that are not there.
#
# THE ROOT IS THREE LEVELS UP, AND IT IS ABSOLUTE. This file lives in tools/qa/lib, so `dirname/../..` is `tools` - one
# short - and the sweep then read tools/tools/qa, found no script there, and printed a population of zero as if the tree
# had none. Measured on f5f01809, folder_open_rows.sh's own exit: "0 script(s) under tools/qa, 0 write rows" where the
# same tree at the real root has 206 scripts and 131 that write rows. The root is not only a denominator: it is the set
# that decides whether a cited name is a source file, so at `tools` a row citing a real file outside tools/ was rewritten
# to NO-SIGNAL - a false red, not a wrong count. Absolute, because a relative path here is right only when the caller's
# working directory happens to be the repository root, and the caller is every script that sources this.
row_evidence_sweep() {
  [ -n "${OUT:-}" ] && [ -f "$OUT/results.md" ] || return 0
  local here root
  here=$(cd "$(dirname "${BASH_SOURCE[0]}")" 2>/dev/null && pwd) || return 0
  root=$(cd "$here/../../.." 2>/dev/null && pwd) || return 0
  python3 "$here/../row_evidence_sweep.py" \
    --results "$OUT/results.md" --out "$OUT" --repo-root "$root"
  return 0
}
