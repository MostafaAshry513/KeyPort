#!/usr/bin/env bash
# grant_stop_selftest.sh - the sentence a leg says when it never got its grant, and the code it leaves with.
#
# WHAT THIS REPLACES. On 2026-12-28 the grant-failure path in folder_open_rows.sh wrote ten NO-SIGNAL rows and ended with
# `exit 0`, which skips lib/exit_tail.inc.sh: the leg that measured nothing was the one whose exit said it was fine. The
# repair is a count read off the ledger, a reason that says NOT-NAMED when it has none, and an exit of 2 - three things
# that can each be wrong, so they are driven here every host pass instead of being checked once by hand.
#
# SABOTAGE=1 answers 0 instead of 2, which is the shape the leg had, and the cases below must red.
set -u
cd "$(dirname "$0")/../.." || exit 1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }

if [ "${SABOTAGE:-0}" = 1 ]; then
  echo "grant stop selftest: SABOTAGE=1 - the stop answers 0, and the cases below must red"
  # THE SABOTAGE PERTURBS THE REAL BODY; IT DOES NOT REPLACE IT. This arm used to define its own grant_stop() that answered
  # 0, which left the library's body dead for the whole run - so the cases redded against a different function and proved
  # only that a different function can fail, while lib_shadow_check read the file as a script that sources a lib and then
  # shadows it. One line of the sourced lib is changed instead: `return 2` becomes `return 0`, which is exactly the shape
  # the leg had, and every other line of the body is the one the real runs execute.
  sed 's/^  return 2$/  return 0/' tools/qa/lib/grant_stop.inc.sh > "$tmp/grant_stop_sabotaged.inc.sh"
  stub='resn() { printf "| %s | f | MANUAL | NO-SIGNAL: %s |\n" "$1" "$3" >> "$OUT/results.md"; }
. '"$tmp"'/grant_stop_sabotaged.inc.sh'
else
  # THE STUB IS DEFINED AFTER THE LIB, BECAUSE THE LIB SOURCES rows.inc.sh AND THAT resn WOULD OTHERWISE WIN. A stub the
  # subject overrides is a stub that stopped stubbing: the cases below would still pass, on the real emitter, without
  # saying so - which is the shape this suite refuses everywhere else.
  stub='. tools/qa/lib/grant_stop.inc.sh
resn() { printf "| %s | f | MANUAL | NO-SIGNAL: %s |\n" "$1" "$3" >> "$OUT/results.md"; }'
fi

run() { # $1 = the reason, rest = ids -> prints the sentence; sets RC and OUT
  OUT="$tmp/out"; mkdir -p "$OUT"; : > "$OUT/results.md"
  printf '| FO-OPEN | f | MANUAL | NO-SIGNAL: the picker is standing on a location Android 11+ will not grant |\n| FO-FILE | f | MANUAL | NO-SIGNAL: not run |\n' >> "$OUT/results.md"
  RC=0
  bash -c "$stub; OUT=\"\$1\"; shift; grant_stop \"\$@\"" _ "$OUT" "$@" >"$tmp/said" 2>&1 || RC=$?
}

run "the picker is standing on a location Android 11+ will not grant" saf_pick_folder A B C
check 'the stop answers 2'                                "[ '$RC' = 2 ]"
check 'the sentence carries the count read off the ledger' "grep -q '5 row(s) in the ledger are NO-SIGNAL' '$tmp/said'"
check 'and the reason it was given'                        "grep -q 'a location Android 11+ will not grant' '$tmp/said'"
check 'and it does not invent NOT-NAMED over a real reason' "! grep -q NOT-NAMED '$tmp/said'"

run "" saf_pick_folder A B
check 'an empty reason says NOT-NAMED'                     "grep -q 'NOT-NAMED' '$tmp/said'"
check 'and names the pass that returned without one'       "grep -q 'NOT-NAMED: saf_pick_folder returned without a reason' '$tmp/said'"
check 'and still answers 2'                                "[ '$RC' = 2 ]"
check 'and still counts what is in the ledger'             "grep -q '4 row(s) in the ledger are NO-SIGNAL' '$tmp/said'"

echo "grant stop selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
