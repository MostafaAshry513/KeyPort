#!/usr/bin/env bash
# Self-test for the status-line half of RT-MC. Usage: rt_mc_status_selftest.sh
# The strings below are the shapes the app produces; the good set is the one run 46974505681 recorded
# ("Ln 34, Col 10 (4 selected) [2 carets]", with the carets tag gone after Esc). SABOTAGE=1 replaces the
# predicate with one that passes everything: every "must be 0" case then goes red.
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 (=$3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then echo "SABOTAGE=1: predicate passes everything"; rtmc_status_ok() { return 0; }
else . "$HERE/rt_mc_status_pred.sh"; fi
ask() { if rtmc_status_ok "$@"; then echo 1; else echo 0; fi; }
S0='Ln 33, Col 1'; S3='Ln 33, Col 4 (3 selected) [2 carets]'; S4='Ln 34, Col 10 (4 selected) [2 carets]'
SE='Ln 33, Col 1'; S1='Ln 33, Col 4 (3 selected)'
ck "the run-46974505681 shape passes"                      1 "$(ask "$S0" "$S3" "$S4" "$SE" "$S1")"
ck "no carets tag after three Shift+Left: not multi-caret" 0 "$(ask "$S0" 'Ln 33, Col 4 (3 selected)' "$S4" "$SE" "$S1")"
ck "the selection did not grow to 4: red"                  0 "$(ask "$S0" "$S3" "$S3" "$SE" "$S1")"
ck "Esc left the carets tag: red"                          0 "$(ask "$S0" "$S3" "$S4" "$S3" "$S1")"
ck "Esc left a selection behind: red"                      0 "$(ask "$S0" "$S3" "$S4" 'Ln 33, Col 1 (3 selected)' "$S1")"
ck "the control frame still says two carets: red"          0 "$(ask "$S0" "$S3" "$S4" "$SE" "$S3")"
ck "the control frame has no selection: red"               0 "$(ask "$S0" "$S3" "$S4" "$SE" "$S0")"
ck "a start that already has carets: red"                  0 "$(ask "$S3" "$S3" "$S4" "$SE" "$S1")"
echo "rt_mc_status_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
