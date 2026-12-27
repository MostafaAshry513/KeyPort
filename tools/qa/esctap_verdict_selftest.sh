#!/usr/bin/env bash
# ACCEPT-ESC-TAP's verdict, without a device.
#
# The row taps the sp.py tab strip after Esc and judges "the editor still responds". It used to FAIL when its own tap
# missed (tapped=no): run mf-cb6's cell reads "tap the sp.py tab strip right after (tapped=no): editor still responds
# (status 'Ln 13, Col 7')" - a FAIL whose evidence says the editor answered - and qa_touch.sh:769 names this row as the
# example of the swallowed-action family. A tap that missed measured nothing, so it is NO-SIGNAL naming the tap, and the
# product verdict is only taken when the tap landed.
#
# This test reads the row's own `esctap_ok` out of merged_flip_rows.sh and drives its three cases.
# Usage: bash tools/qa/esctap_verdict_selftest.sh
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/merged_flip_rows.sh}
SABOTAGE=${SABOTAGE:-no}   # "no" and not 0: this is a switch, not a count, and a defaulted counter here reads as a reading
# THE SOURCE IS READ, SO SAY SO BEFORE READING IT. A tolerant read of a missing file gives an empty block and
# the test then says the block "is not in" the script, which is a statement about the file it never opened.
[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no block was driven"; exit 2; }

fn=$(sed -n '/^esctap_ok() {/,/^}/p' "$SRC") || { echo "FAIL: could not read $SRC"; exit 2; }
[ -n "$fn" ] || { echo "FAIL: esctap_ok is not defined in $SRC"; exit 2; }
eval "$fn"

P=0; F=0
ok() { # name want got
  if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi
}

ok "a missed tap is NO-SIGNAL, not a FAIL" nosignal "$(esctap_ok no 'Ln 13, Col 7')"
ok "a landed tap with a status line passes" 1 "$(esctap_ok yes 'Ln 13, Col 7')"
ok "a landed tap with no status line fails" 0 "$(esctap_ok yes '')"

if [ "$SABOTAGE" = 1 ]; then
  # the flip: the missed-tap case must change the answer, or this file cannot fail
  got=$(esctap_ok no 'Ln 13, Col 7')
  if [ "$got" = nosignal ]; then echo "FAIL sabotage: the missed-tap case still answers nosignal"; F=$((F+1)); else P=$((P+1)); echo "PASS sabotage"; fi
fi

echo "esctap verdict: $P passed, $F failed"
[ "$F" = 0 ]
