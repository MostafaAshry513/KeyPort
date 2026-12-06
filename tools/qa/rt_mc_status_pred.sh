#!/usr/bin/env bash
# The status-line half of RT-MC, as a pure function of five status strings, so a self-test can run it on
# strings whose answer is known (including the exact string run 46974505681 recorded).
# Usage: rtmc_status_ok START SEL3 SEL4 ESC ONE  -> prints 1 or 0
#
# MainActivity:85 appends " (N selected)" when the primary has a selection and " [K carets]" when extra carets
# exist. That is the caret model, and it is readable in the dump. The pixels measure the drawing; this measures
# what the editor thinks it has. A build that paints two blocks while holding one caret (or the reverse) fails
# one of the two, and which one failed is what tells an engineer where to look.
carets() { case "$1" in *"[2 carets]"*) return 0;; *) return 1;; esac; }
sel()    { case "$1" in *"($2 selected)"*) return 0;; *) return 1;; esac; }
rtmc_status_ok() { # start sel3 sel4 esc one
  carets "$1" && return 1                       # started with one caret
  case "$1" in *selected*) return 1;; esac
  carets "$2" && sel "$2" 3 || return 1
  carets "$3" && sel "$3" 4 || return 1
  carets "$4" && return 1                       # Esc dropped the extras
  case "$4" in *selected*) return 1;; esac
  sel "$5" 3 || return 1
  carets "$5" && return 1                       # the control is one caret with the same 3 glyphs
  return 0
}
