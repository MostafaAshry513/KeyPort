#!/usr/bin/env bash
# ACCEPT-ROTATE-POPUP-RETRIGGER's verdict, without a device.
#
# Both phases of the row type "A." and then ask whether the completion popup came back. Run 51932400213 read phase 1 as
# +1 +1 (correct) and phase 2 as +0 +0 with a file tail of "...=os.": the period landed and the A did not, because adot()
# sends a Shift+A key combination and then the period as two separate adb calls and the rotation before that press rebuilds
# the editor's input connection. The row reported a popup that failed to re-open without ever having typed the trigger, and
# its own `trig` helper (written for exactly this: "a row that cannot see them abstains instead of judging a key against a
# document that never received one") was never called.
#
# The verdict is now a pure function, and this drives its four cases plus the precedence between them. The proof
# that it CAN fail is the mutation walk: tools/qa/helper_targets.py declares this fixture against merged_flip_rows.sh,
# so the walk inverts rtverdict's comparisons there and requires this file to go red.
# Usage: bash tools/qa/rt_verdict_selftest.sh [merged_flip_rows.sh]
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=${1:-$HERE/merged_flip_rows.sh}

[ -s "$SRC" ] || { echo "FAIL: $SRC is not readable, so no block was driven"; exit 2; }

fn=$(sed -n '/^rtverdict() {/,/^}/p' "$SRC") || { echo "FAIL: could not read $SRC"; exit 2; }
[ -n "$fn" ] || { echo "FAIL: rtverdict is not defined in $SRC"; exit 2; }
eval "$fn"

# SABOTAGE=1 PUTS THE PRE-FIX VERDICT BACK: the trigger is not consulted, so a popup judged against a document that never
# received one reports pass or fail instead of abstaining. That is the shape run 51932400213 shipped - phase 2 read +0 +0
# with a file tail of "...=os." and the row accused the popup of not re-opening, without ever having typed the trigger.
# The pre-fix verdict had no abstention at all, so the three cases that demand one go red and the four that judge a
# measurement stay green - which is the shape the row shipped, not a worse one invented for the test.
if [ "${SABOTAGE:-0}" = 1 ]; then
  rtverdict() { case "$1" in *FM0*) echo abstain-read; return 0;; esac; [ "$4" = 1 ] && echo pass || echo fail; }
fi

P=0; F=0
ok() { if [ "$2" = "$3" ]; then P=$((P+1)); echo "PASS $1"; else F=$((F+1)); echo "FAIL $1: want <$2> got <$3>"; fi }

ok "a read that did not happen abstains, whatever else is true" abstain-read "$(rtverdict ' FA1 RT2' yes yes 1)"
ok "a trigger that never landed is NO-SIGNAL in phase 1"      abstain-trigger "$(rtverdict '' no yes 0)"
ok "a trigger that never landed is NO-SIGNAL in phase 2"      abstain-trigger "$(rtverdict '' yes no 0)"
ok "a trigger that needed the text retry still counts"        pass "$(rtverdict '' yes-text yes 1)"
ok "all four deltas right is a PASS"                          pass "$(rtverdict '' yes yes 1)"
ok "one delta wrong is a FAIL"                                fail "$(rtverdict '' yes yes 0)"
ok "the empty read outranks the missing trigger"              abstain-read "$(rtverdict ' FM0' no no 0)"

echo "rt verdict: $P passed, $F failed"
[ "$F" = 0 ]
