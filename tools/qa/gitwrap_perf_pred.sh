#!/usr/bin/env bash
# Verdicts for the word-wrap git-mark performance rows: GIT-WRAP-PERF (target), -CTRL (control),
# -FLOOR (precondition), -1000 (scaling) and -ABS (absolute cost). Sourced by split_rows.sh and tested
# by gitwrap_perf_selftest.sh against strings whose answer is known.
#
# The instrument is `dumpsys gfxinfo` (the janky-frame percentage) plus the app's own `perf:` log lines.
# Nothing here judges a screenshot: the whole point of these rows is that a video of a scroll cannot say
# whether wrap cost anything, and the emulator's software GL cannot say it either unless the floor is low.

# gfx_janky_pct <gfxinfo text> -> the janky percentage as an integer, empty when the line is absent.
gfx_janky_pct() {
  printf '%s' "$1" | grep -o 'Janky frames[^)]*)' | grep -o '([0-9.]*%' | tr -d '(%' | cut -d. -f1 | head -1
}

# The renderer floor: the same file and scrolling in a NON-git folder. On an emulator with software GL a
# plain 5000-line file can already be ~96% janky, and then wrap is not the variable being measured. A floor
# above 80 means the instrument cannot separate anything above it, which is a failed precondition, not a red row.
gitwrap_floor_ok() {  # <floor_pct>
  [ -n "$1" ] || return 1
  case "$1" in *[!0-9]*) return 1;; esac
  [ "$1" -le 80 ]
}

# The control: same file, same scrolling, wrap OFF. It has to be a real measurement, not a saturated one,
# or there is nothing for the wrapped run to be compared against.
gitwrap_ctrl_ok() {  # <off_pct>
  [ -n "$1" ] || return 1
  case "$1" in *[!0-9]*) return 1;; esac
  [ "$1" -lt 100 ]
}

# The target: wrap ON must not be clearly worse than wrap OFF, and the floor has to be low enough that the
# difference is the wrap and not the renderer. 10 points is the margin: one janky frame in ten.
gitwrap_perf_ok() {  # <floor_pct> <off_pct> <on_pct>
  gitwrap_floor_ok "$1" || return 1
  gitwrap_ctrl_ok "$2" || return 1
  [ -n "$3" ] || return 1
  case "$3" in *[!0-9]*) return 1;; esac
  [ "$3" -le $(( $2 + 10 )) ]
}

# The scaling half of the O(n^2) check: 5x the lines (1000 -> 5000) must not cost 25x the time. The bar is
# 12x, which leaves room for noise while still failing anything quadratic.
gitwrap_scale_ok() {  # <ms_1000> <ms_5000>
  [ -n "$1" ] && [ -n "$2" ] || return 1
  case "$1$2" in *[!0-9]*) return 1;; esac
  [ "$1" -gt 0 ] || return 1
  [ $(( $2 * 10 )) -le $(( $1 * 120 )) ]
}
