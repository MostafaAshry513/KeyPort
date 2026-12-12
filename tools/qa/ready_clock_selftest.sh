#!/usr/bin/env bash
# ms() must be a clock a duration can be taken from: monotonic, and in milliseconds.
#
# WHY. Run 48949307754 printed am_start at -553ms on one leg and +172ms on the other. ms() was `date +%s%3N`, the host's
# wall clock, and an NTP correction moves it; a step backwards turns every interval it spans into a negative one. The
# reading was not a slow step, it was a broken reference. /proc/uptime is CLOCK_BOOTTIME and cannot go backwards.
# Two cases and one switch: with SABOTAGE=1 ms() is replaced by a clock that steps backwards every other call, and the
# monotonic case must red.
set -u
# ready.inc.sh's functions read $OUT and $PKG; a fixture that adopts the lib provides what the lib reads, so the
# unassigned-reads check is satisfied by setting them here rather than by being exempted there.
OUT=$(mktemp -d); PKG=app.keyport.ide
. "$(dirname "$0")/lib/ready.inc.sh"
if [ "${SABOTAGE:-0}" = 1 ]; then
  _sab=0
  ms() { _sab=$((_sab+1)); if [ $((_sab % 2)) -eq 0 ]; then printf 1000; else printf 2000; fi; }
fi
fails=0
chk() { if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want '$3', got '$2')"; fails=$((fails+1)); fi; }

a=$(ms); sleep 0.3; b=$(ms); sleep 0.4; c=$(ms)
chk "the clock advances across a sleep" "$([ "$b" -gt "$a" ] && echo yes || echo no)" "yes"
chk "and again across the next one" "$([ "$c" -gt "$b" ] && echo yes || echo no)" "yes"
chk "a 300ms sleep reads between 250 and 900ms" \
    "$([ $(( b - a )) -ge 250 ] && [ $(( b - a )) -le 900 ] && echo yes || echo no)" "yes"
chk "the unit is milliseconds, not seconds or tenths" \
    "$([ $(( c - a )) -ge 600 ] && [ $(( c - a )) -le 1500 ] && echo yes || echo no)" "yes"
chk "it is an integer a shell can subtract" "$(case "$a" in ''|*[!0-9]*) echo no;; *) echo yes;; esac)" "yes"

if [ "$fails" -eq 0 ]; then echo "ready_clock: 5 cases, 5 PASS"; else echo "ready_clock: $fails FAIL"; fi
exit $((fails > 0))
