#!/usr/bin/env bash
# Device-free self-test for tools/qa/lib/term_scroll.inc.sh: every verdict, on evidence from a build that scrolls,
# a build that does not, and the near misses. Run: bash tools/qa/term_scroll_selftest.sh
set -u
. "$(dirname "$0")/lib/term_scroll.inc.sh"
bad=0; n=0
# SABOTAGE=1 FLIPS ONE CASE'S EXPECTATION, and that is the point: tools/qa/mutation_harness.py runs every self-test with
# the switch and requires it to fail. A self-test that cannot be made to fail has not been shown to test anything - it
# passes whether or not the predicate works.
WANT=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT=0; fi
ck() { # name expect got
  n=$((n+1)); if [ "$2" = "$3" ]; then printf '%-46s expect %s got %s  PASS\n' "$1" "$2" "$3"; else printf '%-46s expect %s got %s  FAIL\n' "$1" "$2" "$3"; bad=$((bad+1)); fi; }

# The screen after 40 numbered lines: the newest ten are what the node holds.
NEW=$'L031\nL032\nL033\nL034\nL035\nL036\nL037\nL038\nL039\nL040'
# One swipe down: the window moved ten lines back.
OLD=$'L021\nL022\nL023\nL024\nL025\nL026\nL027\nL028\nL029\nL030'

ck "down: older in, newest out"            "$WANT" "$(ts_down_ok "$NEW" "$OLD" L022 L040)"
ck "down: nothing moved is not a scroll"   0 "$(ts_down_ok "$NEW" "$NEW" L022 L040)"
# The node returning the whole scrollback instead of the visible window: the older line appears, and the newest is
# still there. That is the failure the pane's node was built to prevent, and a "did it move" verdict would pass it.
ck "down: newest still on screen"          0 "$(ts_down_ok "$NEW" "$OLD"$'\n'L040 L022 L040)"
ck "down: older never appeared"            0 "$(ts_down_ok "$NEW" "$OLD" L001 L040)"
ck "down: a repaint that dropped a line"   0 "$(ts_down_ok "$NEW" $'L032\nL033\nL034\nL035\nL036\nL037\nL038\nL039\nL040' L022 L040)"
ck "up: the newest line is back"           1 "$(ts_up_ok "$NEW" L040)"
ck "up: still scrolled away"               0 "$(ts_up_ok "$OLD" L040)"
ck "still: identical text"                 1 "$(ts_still_ok "$NEW" "$NEW")"
ck "still: text that moved"                0 "$(ts_still_ok "$NEW" "$OLD")"
ck "still: an empty dump is not a match"   0 "$(ts_still_ok "" "")"
ck "has: a line present"                   1 "$(ts_has "$NEW" L035)"
ck "has: a prefix is not the line"         0 "$(ts_has "$NEW" L03)"

echo "checks $n, failed $bad"
[ "$bad" = 0 ]
