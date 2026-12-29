#!/usr/bin/env bash
# The publish-route reader has to answer every state, and answer it IN ORDER, or it only ever abstains.
#
# Each case is a fixture window written here, so the reader is driven on the shape a device window carries. The
# sabotage switch restores the FIRST version of the reader - the last drop line in the window, answered without
# looking at what came after it - which is the bug this version exists to fix: a burst whose first request was
# superseded and whose retry then drew its list read as SUPERSEDED there. Case 5 reds on it.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
SABOTAGE=${SABOTAGE:-no}
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
fail=0
. "$HERE/lib/popup_publish.inc.sh" || { echo "FAIL: lib/popup_publish.inc.sh is not readable"; exit 2; }

if [ "$SABOTAGE" = "yes" ]; then
  popup_publish_state() { # v1: the last drop line only, its position in the window never consulted
    [ -r "$1" ] || { printf 'UNREAD'; return 2; }
    local last this live alive
    last=$(grep -o 'popup-publish-dropped[^|]*' "$1" 2>/dev/null | tail -1) || last=""
    [ -n "$last" ] || { printf 'DRAWN'; return 0; }
    this=$(printf '%s' "$last" | sed -n 's/.* this=\([0-9]*\).*/\1/p')
    live=$(printf '%s' "$last" | sed -n 's/.* live=\([0-9]*\).*/\1/p')
    alive=$(printf '%s' "$last" | sed -n 's/.* threadAlive=\([a-z]*\).*/\1/p')
    if [ "$this" != "$live" ]; then printf 'SUPERSEDED'; return 0; fi
    if [ "$alive" = "false" ]; then printf 'DEAD-THREAD'; return 0; fi
    printf 'UNREAD'; return 2
  }
fi

check() { # want-token file case-name
  local got
  got=$(popup_publish_state "$2")
  if [ "$got" = "$1" ]; then echo "  ok   $3 -> $got"; else echo "  FAIL $3 -> '$got' (want $1)"; fail=1; fi
}

printf 'I KeyPort : popup-pos items=3\n' > "$TMP/drawn.txt"
printf 'I KeyPort : popup-publish-dropped this=100 live=200 threadAlive=true\n' > "$TMP/superseded.txt"
printf 'I KeyPort : popup-publish-dropped this=100 live=100 threadAlive=false\n' > "$TMP/dead.txt"
printf 'I KeyPort : popup-publish-unrouted\n' > "$TMP/unrouted.txt"
printf 'I KeyPort : popup-show-skipped cancelShowUp=true enabled=true\n' > "$TMP/skipped.txt"

printf 'I KeyPort : popup-publish-dropped this=100 live=200 threadAlive=true\nI KeyPort : popup-pos items=3\n' > "$TMP/drop-then-draw.txt"
printf 'I KeyPort : popup-pos items=3\nI KeyPort : popup-publish-dropped this=100 live=100 threadAlive=false\n' > "$TMP/draw-then-drop.txt"

: > "$TMP/empty.txt"
check DRAWN       "$TMP/drawn.txt"          "a window with a placement and no drop"
check SUPERSEDED  "$TMP/superseded.txt"     "a publish superseded by a newer request"
check DEAD-THREAD "$TMP/dead.txt"           "a publish whose request was already cancelled"
check UNROUTED    "$TMP/unrouted.txt"       "published items with no route to the screen"
check SHOW-SKIPPED "$TMP/skipped.txt"       "show() refusing to put a published list up"
check DRAWN       "$TMP/drop-then-draw.txt" "a superseded publish whose retry then drew its list"
check DEAD-THREAD "$TMP/draw-then-drop.txt" "a draw followed by a drop is the drop"
check NO-EVENT    "$TMP/empty.txt"          "a window with no decisive line at all"

got=$(popup_publish_state "$TMP/absent.txt"); rc=$?
if [ "$got" = "UNREAD" ] && [ "$rc" = 2 ]; then echo "  ok   an absent window -> UNREAD rc 2"; else echo "  FAIL an absent window -> '$got' rc $rc"; fail=1; fi

if [ "$fail" = 0 ]; then echo "popup_publish_selftest: all cases ok"; else echo "popup_publish_selftest: FAILED"; fi
exit "$fail"

