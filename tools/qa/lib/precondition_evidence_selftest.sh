#!/usr/bin/env bash
# precondition_evidence_selftest.sh - a NO-SIGNAL that cites a file this run never wrote says so.
#
# WHY THIS EXISTS
#   precondition_row is the shared writer for 17 scripts and it had no evidence rule at all: the reason went into the cell
#   as the caller wrote it. Callers pass bare artifact names there (measured on this tree: 35 such cells in 10 scripts), so
#   a row that measured nothing could still read as "the screen was there and I could not reach it". The rule lives in the
#   writer, not in each caller, because a guard that depends on the writer remembering is an agreement.
#   The refusing case is the SABOTAGE arm: with the rule off, the same row loses the marker, which is what an unguarded
#   writer writes.
# Run: bash tools/qa/lib/precondition_evidence_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
LIB=$PWD
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

# THE ROWS ARE GENERATED INTO A HARNESS THIS TEST RUNS, not emitted from this file's body: a row id in a self-test's own
# body is a row of that self-test as far as doc_rows_check is concerned (measured on lib/dump_abstain_selftest.sh).
cat > "$OUT/harness.sh" <<'EOS2'
#!/usr/bin/env bash
set -u
LIB=$1; id=$2; reason=$3
cd "$LIB"
. ./row_precondition.inc.sh
: > "$OUT/results.md"
precondition_row "$id" 'the feature' "$reason" >/dev/null
EOS2

# 1. a reason that names no file is written exactly as the caller wrote it.
bash "$OUT/harness.sh" "$LIB" P-PLAIN 'no document was open in the fixture'
ok 'a reason naming no file keeps its own sentence' \
   "$(grep -c 'no document was open in the fixture' "$OUT/results.md")" '1'
ok 'and carries no harness marker' "$(grep -c 'HARNESS' "$OUT/results.md")" '0'

# 2. a reason naming a file this run never wrote gains the marker and keeps its verdict.
bash "$OUT/harness.sh" "$LIB" P-MISSING 'the picker never showed the folder, 210-picker.png'
ok 'a reason naming a missing file still writes the verdict its caller gave (MANUAL)' \
   "$(grep 'P-MISSING' "$OUT/results.md" | cut -d'|' -f4 | tr -d ' ')" 'MANUAL'
ok 'and names the file this run did not write' \
   "$(grep 'P-MISSING' "$OUT/results.md" | grep -c 'HARNESS: the evidence names 210-picker.png')" '1'
ok 'and the caller sentence survives inside the cell' \
   "$(grep 'P-MISSING' "$OUT/results.md" | grep -c 'the picker never showed the folder')" '1'

# 3. a file the run DID write is not a missing one.
# A .txt, NOT A .png: the rule reads a png's bytes (signature, IHDR, trailing IEND) and a fake one is correctly called
# "written, but not a complete PNG". This case is about the file being there, not about the reader that judges it.
printf 'a dump the run captured\n' > "$OUT/written.txt"
bash "$OUT/harness.sh" "$LIB" P-WRITTEN 'the picker showed the folder in written.txt'
ok 'a reason naming a file the run wrote carries no marker' \
   "$(grep 'P-WRITTEN' "$OUT/results.md" | grep -c 'HARNESS')" '0'

# 4. SABOTAGE: with the rule off the same row loses the marker.
SABOTAGE_PRECONDITION_EVIDENCE=1 bash "$OUT/harness.sh" "$LIB" P-SABOTAGE 'the picker never showed the folder, 210-picker.png'
ok 'SABOTAGE: with the rule off the missing file goes unnamed (this is the red)' \
   "$(grep 'P-SABOTAGE' "$OUT/results.md" | grep -c 'HARNESS')" '0'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
