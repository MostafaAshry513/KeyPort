#!/usr/bin/env bash
# resn_evidence_selftest.sh - a resn row that cites a file this run never wrote says so.
#
# WHY THIS EXISTS
#   resn in lib/rows.inc.sh is the writer 24 of this tree's 35 bare-filename evidence cells go through, and it had no
#   evidence rule: the cell went out exactly as the caller wrote it. A NO-SIGNAL naming a file nothing wrote reads as "the
#   screen was there and I could not reach it", which is a different finding from "the evidence for this row does not
#   exist". The rule lives in the writer because a guard that depends on the caller remembering is an agreement.
#   The refusing case is the SABOTAGE arm: with the rule off the same row loses the marker.
# Run: bash tools/qa/lib/resn_evidence_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
LIB=$PWD
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

# THE ROWS ARE GENERATED INTO A HARNESS THIS TEST RUNS: a row id in a self-test's own body is a row of that self-test as far
# as doc_rows_check is concerned (measured on lib/dump_abstain_selftest.sh at 0bd744ff).
cat > "$OUT/harness.sh" <<'EOS2'
#!/usr/bin/env bash
set -u
LIB=$1; id=$2; evidence=$3
cd "$LIB"
. ./rows.inc.sh
adb() { case "$*" in *get-state*) echo device; return 0 ;; *) return 0 ;; esac; }
alive() { return 0; }
crashed() { return 1; }
: > "$OUT/results.md"
resn "$id" 'the feature' 0 "$evidence" >/dev/null
EOS2

bash "$OUT/harness.sh" "$LIB" N-PLAIN 'the drawer never opened'
ok 'an evidence cell naming no file keeps its own sentence' "$(grep -c 'the drawer never opened' "$OUT/results.md")" '1'
ok 'and carries no harness marker' "$(grep -c 'HARNESS' "$OUT/results.md")" '0'

bash "$OUT/harness.sh" "$LIB" N-MISSING 'the drawer never opened, 210-drawer.png'
ok 'a NO-SIGNAL citing a missing file keeps its verdict' "$(grep 'N-MISSING' "$OUT/results.md" | cut -d'|' -f4 | tr -d ' ')" 'NO-SIGNAL'
ok 'and names the file this run did not write' "$(grep 'N-MISSING' "$OUT/results.md" | grep -c 'HARNESS: the evidence names 210-drawer.png')" '1'
ok 'and the caller sentence survives inside the cell' "$(grep 'N-MISSING' "$OUT/results.md" | grep -c 'the drawer never opened')" '1'

printf 'a dump the run captured\n' > "$OUT/written.txt"
bash "$OUT/harness.sh" "$LIB" N-WRITTEN 'the drawer never opened, written.txt'
ok 'a file the run wrote carries no marker' "$(grep 'N-WRITTEN' "$OUT/results.md" | grep -c 'HARNESS')" '0'

SABOTAGE_RESN_EVIDENCE=1 bash "$OUT/harness.sh" "$LIB" N-SABOTAGE 'the drawer never opened, 210-drawer.png'
ok 'SABOTAGE: with the rule off the missing file goes unnamed (this is the red)' "$(grep 'N-SABOTAGE' "$OUT/results.md" | grep -c 'HARNESS')" '0'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
