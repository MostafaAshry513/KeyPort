#!/usr/bin/env bash
# Self-test for gitwrap_perf_pred.sh, without a device. Usage: gitwrap_perf_selftest.sh
# Each case feeds numbers whose answer is known, including the emulator case that matters most: a floor so
# janky that no comparison above it can mean anything, which has to fail the precondition rather than pass.
# SABOTAGE=1 replaces every predicate with one that always says yes, and the test must go red.
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 (=$3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "SABOTAGE=1: every predicate says yes"
  gfx_janky_pct() { echo 0; }; gitwrap_floor_ok() { return 0; }; gitwrap_ctrl_ok() { return 0; }
  gitwrap_perf_ok() { return 0; }; gitwrap_scale_ok() { return 0; }
else . "$HERE/gitwrap_perf_pred.sh"; fi
yn() { if "$@"; then echo 1; else echo 0; fi; }

# dumpsys gfxinfo, in the shape the device prints it (a modern line and the legacy one it also emits)
GFX='Total frames rendered: 250
Janky frames: 106 (42.40%)
Janky frames (legacy): 106 (42.40%)
50th percentile: 9ms
99th percentile: 40ms'
ck "janky percentage from a real gfxinfo block"      42 "$(gfx_janky_pct "$GFX")"
ck "no gfxinfo at all gives an empty percentage"      "" "$(gfx_janky_pct "")"
ck "a gfxinfo block with no janky line gives empty"   "" "$(gfx_janky_pct 'Total frames rendered: 3')"

ck "floor 20%: the instrument can separate"             1 "$(yn gitwrap_floor_ok 20)"
ck "floor 96%: emulator figure meaningless (precondition)" 0 "$(yn gitwrap_floor_ok 96)"
ck "floor absent: precondition fails"                   0 "$(yn gitwrap_floor_ok '')"

ck "control 30% with wrap off is a real measurement"    1 "$(yn gitwrap_ctrl_ok 30)"
ck "control 100% is saturated, nothing to compare"      0 "$(yn gitwrap_ctrl_ok 100)"
ck "control absent fails"                               0 "$(yn gitwrap_ctrl_ok '')"

ck "wrap on 35 vs off 30: passes"                       1 "$(yn gitwrap_perf_ok 20 30 35)"
ck "wrap on 40 vs off 30: exactly the 10-point margin"  1 "$(yn gitwrap_perf_ok 20 30 40)"
ck "wrap on 45 vs off 30: clearly worse, red"           0 "$(yn gitwrap_perf_ok 20 30 45)"
ck "wrap on equal but the floor is 96: red (not reached)" 0 "$(yn gitwrap_perf_ok 96 30 30)"
ck "wrap on with no number: red"                        0 "$(yn gitwrap_perf_ok 20 30 '')"
ck "wrap on 5 is not an accident of an empty off: red"  0 "$(yn gitwrap_perf_ok 20 '' 5)"

ck "scaling 8ms -> 47ms (5.9x for 5x lines) passes"     1 "$(yn gitwrap_scale_ok 8 47)"
ck "scaling 2ms -> 50ms (25x, quadratic) is red"        0 "$(yn gitwrap_scale_ok 2 50)"
ck "scaling with only the 5000 number is red"           0 "$(yn gitwrap_scale_ok '' 47)"
ck "scaling with a zero baseline is red, not a division by zero" 0 "$(yn gitwrap_scale_ok 0 47)"

echo "gitwrap_perf_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
