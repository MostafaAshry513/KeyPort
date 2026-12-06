#!/usr/bin/env bash
# Self-test for UX2-EXITS's verdict. Usage: ux2_exits_selftest.sh
# Three things per bar, and each case below removes exactly one of them, so a case that passes when it should
# not names which half of the row is loose. SABOTAGE=1 replaces the predicate with one that passes everything.
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 (=$3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then echo "SABOTAGE=1: predicate passes everything"; panel_ok() { return 0; }
else . "$HERE/ux2_exits_pred.sh"; fi
ask() { if panel_ok "$@"; then echo 1; else echo 0; fi; }
ck "bar opened, Close tapped, caret moved a line"          1 "$(ask 1 0 7 8)"
ck "the bar never opened: red (a build with no palette)"   0 "$(ask 0 0 7 8)"
ck "the Close tap did nothing: red"                        0 "$(ask 1 1 7 8)"
ck "focus did not return: the caret stayed on line 7"      0 "$(ask 1 0 7 7)"
ck "focus went somewhere else: the caret jumped two lines" 0 "$(ask 1 0 7 9)"
ck "no status line before: red"                            0 "$(ask 1 0 '' 8)"
ck "no status line after: red"                             0 "$(ask 1 0 7 '')"
echo "ux2_exits_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
