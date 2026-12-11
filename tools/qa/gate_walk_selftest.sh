#!/usr/bin/env bash
# W14's JUDGEMENT, WITHOUT A DEVICE.
#
# gate_walk's regression step runs every prior feature's row script on the same build and decides whether any of them
# reported a FAIL. Until GATE 20 the exit code carried that answer, so reading rc was enough. A row script with a FAIL
# row now exits 0 - that is the whole point of the cut, because a mutation leg asks for a FAIL - so rc alone would have
# read a red regression as green. The judgement moved to the ledger, and this drives it.
#
# The case that matters is the second one: a FAIL row on a script that exited 0. That is the shape that would have gone
# green, and nothing in the walk would have said so.
#
# The function is read out of gate_walk.sh rather than sourced: gate_walk.sh is a driver and sourcing it would start a
# walk. If the function is not there, this test exits 2 - a test that reached nothing is not a pass.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
fn=$(awk '/^reg_verdict\(\)/{on=1} on{print} on && /^}$/{exit}' "$HERE/gate_walk.sh")
if [ -z "$fn" ]; then
  echo "gate_walk_selftest: could not read reg_verdict out of gate_walk.sh; the judgement this test exists for is not there"
  exit 2
fi
eval "$fn"
fails=0
check() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want $3, got $2)"; fails=$((fails+1)); fi; }
v() { reg_verdict "$1" "$2" && echo green || echo red; }

echo "a clean script:"
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_GW=green; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_GW=__sabotaged__; fi
check "no FAIL row and rc 0 -> green" "$(v 0 0)" "$WANT_GW"
echo "the case that used to be silent:"
check "a FAIL row on a script that exited 0 -> red" "$(v 1 0)" red
echo "a script that died:"
check "rc 1 with no FAIL row -> red" "$(v 0 1)" red
check "rc 2 with a FAIL row -> red" "$(v 1 2)" red
echo "gate_walk_selftest: 4 checks, $fails failed"
[ "$fails" = 0 ]
