#!/usr/bin/env bash
# Self-test for UX2-MENUSCROLL's verdict. Usage: ux2_menuscroll_selftest.sh
# Each case removes one of the four facts the row needs, including the precondition, so a case that passes
# when it should not names which fact the row is not really checking. SABOTAGE=1 passes everything.
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 (=$3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then echo "SABOTAGE=1: predicate passes everything"; menuscroll_ok() { return 0; }
else . "$HERE/ux2_menuscroll_pred.sh"; fi
ask() { if menuscroll_ok "$@"; then echo 1; else echo 0; fi; }
ck "F10 opened File, View then Terminal: passes"           1 "$(ask 1 2 3 1)"
ck "the menu never opened: red (precondition)"             0 "$(ask 0 0 0 0)"
ck "the menu opened but View's items are absent: red"      0 "$(ask 1 0 3 1)"
ck "View is right but Terminal's items are absent: red"    0 "$(ask 1 2 0 1)"
ck "Terminal is open but its label is off screen: red"     0 "$(ask 1 2 3 0)"
# A helper that is called but never defined prints "command not found" and writes NO row, so the row
# vanishes silently instead of failing. Check the caller file itself, not the predicate.
undefined=$(for fn in res resm resn; do grep -qE "^$fn\(\)" "$HERE/ux2_rows.sh" || printf "%s " "$fn"; done)
ck "every row helper ux2_rows.sh calls is defined in it" "" "$undefined"
echo "ux2_menuscroll_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
