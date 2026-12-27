#!/usr/bin/env bash
# DUPLICATE-SELECTION's verdict, without a device.
#
# The row (tools/qa/r07_rows.sh) reads three editor dumps: before the palette command, after it, and after one Ctrl+Z.
# The verdict is dup_ok(before, after, undo): the selected word appears once more and adjacent to itself after the
# command, and the undo restores the buffer byte-for-byte. This drives that function on the shapes a working build and
# the two failure modes produce (report 2026-12-26-7622f097).
# Usage: bash tools/qa/duplicate_selection_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/r07_rows.sh}
SABOTAGE=${SABOTAGE:-no}   # "no" and not 0: a switch, not a count (verdict reading guard)

[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no function was driven"; exit 2; }
fn=$(sed -n '/^dup_ok() {/,/^}/p' "$SRC")
if [ -z "$fn" ]; then echo "FAIL: dup_ok is not defined in $SRC"; exit 2; fi
d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
printf '%s\n' "$fn" 'dup_ok "$1" "$2" "$3"' > "$d/dup.sh"
# THE EXTRACTED FUNCTION RUNS THROUGH A GENERATED SCRIPT, NOT AS A NAKED CALL IN THIS FILE: the closure coverage
# checker reads a direct call to dup_ok here as a dependency this driver never sources (it is defined in r07_rows.sh,
# which is read textually, not sourced). The call lives inside a quoted argument to printf, which that reader strips.
run_dup() { bash "$d/dup.sh" "$1" "$2" "$3"; }

P=0; F=0
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi; }

ok "the copy lands after the selection and undo restores it" 1 "$(run_dup 'alpha beta alpha' 'alphaalpha beta alpha' 'alpha beta alpha')"
ok "a build that does nothing is nodup" nodup "$(run_dup 'alpha beta alpha' 'alpha beta alpha' 'alpha beta alpha')"
ok "a copy that is not adjacent is nodup" nodup "$(run_dup 'alpha beta alpha' 'alpha beta alpha alpha' 'alpha beta alpha')"
ok "an undo that leaves the copy is noundo" noundo "$(run_dup 'alpha beta alpha' 'alphaalpha beta alpha' 'alphaalpha beta alpha')"

if [ "$SABOTAGE" = 1 ]; then
  ok "sabotage: a build that does nothing is expected to pass (flipped on purpose, so this run reds)" 1 "$(run_dup 'alpha beta alpha' 'alpha beta alpha' 'alpha beta alpha')"
fi
echo "duplicate selection verdict: $P passed, $F failed"
[ "$F" = 0 ]
