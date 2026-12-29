#!/usr/bin/env bash
# The ways a published completion list can fail to reach the screen, read out of one window IN ORDER.
#
# Run 52415117359's throttle window carries a "py-complete published jedi=3 snippets=0 prefix='pr'" line and no
# popup-pos line: the request ran, jedi answered and the app published, and the list never drew. Before the app wrote
# the lines this reads, that window could not say which of several things happened, and a row reading "no popup-pos"
# had to guess "the keystroke was dropped" - a cause it never measured. The lines are written by EditorAutoCompletion:
#   popup-publish-dropped this=NS live=NS threadAlive=BOOL    the callback returned at publishIsCurrent
#   popup-publish-unrouted                                    the thread no longer owned the window, so updateList never ran
#   popup-show-skipped cancelShowUp=BOOL enabled=BOOL          show() refused to put a published list up
#   popup-pos ... items=N                                     a list reached the screen
#
# THE READ IS A WALK, NOT A LOOKUP, and that is the whole design. The first version of this file took the last drop
# line in the window and answered from it, so a burst whose first request was superseded and whose retry then DREW its
# list read as SUPERSEDED - a healthy build reded by a reader that never looked at where the lines sat relative to
# each other. Order is the fact here: a drop followed by a draw is a draw, and a draw followed by a drop is a drop. So
# the state is carried through the window in order and each decisive line updates it, which is also what lets a fourth
# decisive event be added without a new clause.
#
# The answer is one token on stdout, and the caller's rc is the read status, never the verdict:
#   UNREAD        the window was not read, or a decisive line carried no readable fields (rc 2)
#   SUPERSEDED    the last decisive line is a drop whose this= and live= differ
#   DEAD-THREAD   the last decisive line is a drop with equal times and threadAlive=false
#   UNROUTED      the last decisive line is a publish that never reached updateList
#   SHOW-SKIPPED  the last decisive line is show() refusing to put the list up
#   DRAWN         the last decisive line is a list that reached the screen
#   NO-EVENT      the window carries no decisive line at all: no route failure seen, and no draw seen either
popup_publish_state() { # logfile -> token on stdout; 2 when the window was not read
  [ -r "$1" ] || { printf 'UNREAD'; return 2; }
  local last
  last=$(grep -n 'popup-pos .*items=[1-9]\|popup-publish-unrouted\|popup-show-skipped\|popup-publish-dropped' "$1" 2>/dev/null | tail -1) || last=""
  case "$last" in
    "") printf 'NO-EVENT'; return 0 ;;
  esac
  local body
  body=${last#*:}
  case "$body" in
    *popup-pos*) printf 'DRAWN'; return 0 ;;
    *popup-publish-unrouted*) printf 'UNROUTED'; return 0 ;;
    *popup-show-skipped*) printf 'SHOW-SKIPPED'; return 0 ;;
  esac
  local this live alive
  this=$(printf '%s' "$body" | sed -n 's/.* this=\([0-9]*\).*/\1/p')
  live=$(printf '%s' "$body" | sed -n 's/.* live=\([0-9]*\).*/\1/p')
  alive=$(printf '%s' "$body" | sed -n 's/.* threadAlive=\([a-z]*\).*/\1/p')
  if [ -z "$this" ] || [ -z "$live" ]; then printf 'UNREAD'; return 2; fi
  if [ "$this" != "$live" ]; then printf 'SUPERSEDED'; return 0; fi
  if [ "$alive" = "false" ]; then printf 'DEAD-THREAD'; return 0; fi
  printf 'UNREAD'; return 2
}
