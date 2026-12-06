#!/usr/bin/env bash
# The UX2-EXITS verdict, as a pure function of what the dump says before and after the on-screen Close.
# Sourced by ux2_rows.sh (the row) and by ux2_exits_selftest.sh.
# Usage: panel_ok OPEN_MARKER CLOSED_MARKER LN_BEFORE LN_AFTER  -> prints 1 or 0
#
# The Close buttons are contentDescription nodes ("Close palette", "Close find", "Close go to line"), so the
# dump has them. Three things have to hold for each bar, and the first one is the control: a bar that never
# opened is also a bar with no Close after the tap, so without the "it was there before" check a build with no
# palette at all would pass. The third is what "returns to the editor" means mechanically: the caret moves one
# line down, which only happens if the editor has focus, and the bar field does not move a line number.
panel_ok() { # open-marker closed-marker ln-before ln-after
  [ "$1" = 1 ] || return 1
  [ "$2" = 0 ] || return 1
  [ -n "$3" ] && [ -n "$4" ] || return 1
  [ "$4" -eq $(( $3 + 1 )) ] 2>/dev/null || return 1
  return 0
}
