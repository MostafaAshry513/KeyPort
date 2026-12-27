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
SABOTAGE=${SABOTAGE:-0}

fn=$(sed -n '/^dup_ok() {/,/^}/p' "$SRC")
if [ -z "$fn" ]; then echo "FAIL: dup_ok is not defined in $SRC"; exit 2; fi
eval "$fn"

P=0; F=0
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi; }

ok "the copy lands after the selection and undo restores it" 1 "$(dup_ok 'alpha beta alpha' 'alphaalpha beta alpha' 'alpha beta alpha')"
ok "a build that does nothing is nodup" nodup "$(dup_ok 'alpha beta alpha' 'alpha beta alpha' 'alpha beta alpha')"
ok "a copy that is not adjacent is nodup" nodup "$(dup_ok 'alpha beta alpha' 'alpha beta alpha alpha' 'alpha beta alpha')"
ok "an undo that leaves the copy is noundo" noundo "$(dup_ok 'alpha beta alpha' 'alphaalpha beta alpha' 'alphaalpha beta alpha')"

if [ "$SABOTAGE" = 1 ]; then
  ok "sabotage: a build that does nothing is expected to pass (flipped on purpose, so this run reds)" 1 "$(dup_ok 'alpha beta alpha' 'alpha beta alpha' 'alpha beta alpha')"
fi
echo "duplicate selection verdict: $P passed, $F failed"
[ "$F" = 0 ]
