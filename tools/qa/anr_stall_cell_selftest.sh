#!/usr/bin/env bash
# The ANR-STALL precondition clause must appear when a leg fired nothing and must not appear when it fired. Two cases,
# one switch, so the harness can red it: with SABOTAGE=1 the clause is printed for a leg that did fire.
set -u
. "$(dirname "$0")/lib/anr_stall_cell.inc.sh"
fails=0
chk() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want '$3', got '$2')"; fails=$((fails+1)); fi; }

fired=$(anr_stall_pre 3 150 17 2 88)
quiet=$(anr_stall_pre 0 150 17 2 88)
if [ "${SABOTAGE:-0}" = 1 ]; then fired=$(anr_stall_pre 0 150 17 2 88); fi

chk "a leg that fired says nothing about a precondition" "$fired" ""
chk "a leg that never fired names the bar it missed" "$(echo "$quiet" | grep -c 'passed 150 frames')" "1"
chk "and names the window and what it did see" "$(echo "$quiet" | grep -c '17s window (2 stall(s) seen, largest 88 frames)')" "1"
chk "and says the trigger had nothing to fire on" "$(echo "$quiet" | grep -c 'nothing to fire on')" "1"
chk "a missing reading is printed as a missing reading, not a zero" "$(anr_stall_pre 0 150 '' '' '')" \
    "the armed leg never met its precondition - no stall of this app passed 150 frames in its ?s window (? stall(s) seen, largest none frames), so the trigger had nothing to fire on; "

if [ "$fails" -eq 0 ]; then echo "anr_stall_cell: 5 cases, 5 PASS"; else echo "anr_stall_cell: $fails FAIL"; fi
exit $((fails > 0))
