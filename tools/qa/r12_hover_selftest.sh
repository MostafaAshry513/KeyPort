#!/usr/bin/env bash
# Self-test for R12-HOVER's verdict. Usage: r12_hover_selftest.sh
# The row is a text assertion now, so the thing that can be wrong is the predicate: too loose and "No info"
# passes as a hover, too tight and a real signature fails. Each case below is a dump state whose answer is
# known. SABOTAGE=1 replaces the predicate with one that always passes; every "must be 0" case then goes red,
# which is the check that this self-test is not vacuous.
HERE=$(cd "$(dirname "$0")" && pwd)
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 (=$3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }
if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "SABOTAGE=1: predicate replaced by one that calls everything a hover"
  r12hover_ok() { return 0; }
else
  . "$HERE/r12_hover_pred.sh"
fi
ask() { if r12hover_ok "$@"; then echo 1; else echo 0; fi; }
SIG='(property) n: number'
ck "a type signature from the server is a hover"            1 "$(ask '' "$SIG" '')"
ck "the app's own 'No info' is not a hover"                 0 "$(ask '' 'No info' '')"
ck "the app's own 'Loading...' is not a hover"              0 "$(ask '' 'Loading...' '')"
ck "'Hover failed: timeout' is not a hover"                 0 "$(ask '' 'Hover failed: timeout' '')"
ck "'Language server failed to start' is not a hover"       0 "$(ask '' 'Language server failed to start' '')"
ck "an empty panel is not a hover"                          0 "$(ask '' '' '')"
ck "a two-word stub is too short to be a signature"         0 "$(ask '' 'n number' '')"
ck "Esc leaving the panel up is not a closed hover"         0 "$(ask '' "$SIG" "$SIG")"
ck "a panel already up before Alt+H is not this hover"      0 "$(ask 'old' "$SIG" '')"
echo "r12_hover_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
