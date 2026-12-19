#!/usr/bin/env bash
# The terminal's touch-scroll verdicts, pure, so tools/qa/term_scroll_selftest.sh can run them on evidence from a
# build that scrolls, a build that does not (tools/qa/mutations/touch-scroll-off.patch) and the near misses in
# between, with no emulator.
#
# WHAT THE ROWS MEASURE. The pane exposes its VISIBLE region as the accessibility node's text (TerminalPane
# .onInitializeAccessibilityNodeInfo), so a finger that scrolls the buffer changes which lines that text holds.
# The rows print a numbered block past one screen, then swipe and read the node again. A row that only asked
# "did the text change" would pass on a repaint; these ask for the specific lines: the oldest must come INTO the
# window and the newest must leave it, and a swipe the other way must bring the newest back. The second half is
# what stops a pane that scrolled once and then froze from reading as working.

ts_has() { # text needle -> 1 when needle is one of the lines in the node's text, 0 when not
  printf '%s\n' "$1" | grep -qxF -- "$2" && echo 1 || echo 0; }

ts_down_ok() { # before  after  older  newer -> the downward swipe revealed older and pushed the newest out
  { [ "$(ts_has "$1" "$4")" = 1 ] && [ "$(ts_has "$2" "$4")" = 0 ] && [ "$(ts_has "$2" "$3")" = 1 ]; } && echo 1 || echo 0; }

ts_up_ok() { # back  newer -> the return swipe brought the newest line back
  [ "$(ts_has "$1" "$2")" = 1 ] && echo 1 || echo 0; }

ts_still_ok() { # before  after -> the pane did not move at all (the shape a build without touch scroll leaves)
  { [ -n "$1" ] && [ "$1" = "$2" ]; } && echo 1 || echo 0; }
