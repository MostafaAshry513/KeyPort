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
row_evidence_sweep() {
  [ -n "${OUT:-}" ] && [ -f "$OUT/results.md" ] || return 0
  python3 "$(dirname "${BASH_SOURCE[0]}")/../row_evidence_sweep.py" \
    --results "$OUT/results.md" --out "$OUT" --repo-root "$(dirname "${BASH_SOURCE[0]}")/../.."
  return 0
}
