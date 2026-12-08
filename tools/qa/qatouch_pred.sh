# Verdict predicates for the qa_touch rows that used to have no control. Each one names the facts its row reads,
# so a row cannot pass on a subset of them: the row passes only when the predicate says so, and the selftest
# removes one fact at a time and requires a red.
# Sourced by qa_touch.sh and by qatouch_nocontrol_selftest.sh.

# tv_recents_ok <tab-nodes> <recents-panel> <name-nodes> <numeric-id-nodes>
# The tab named the file, the welcome screen showed a Recents panel, the file is listed under its name and not
# under a numeric content id. recents-panel is 1 when the 'Recent files' node was in the dump.
tv_recents_ok() {
  [ "${1:-0}" -ge 1 ] 2>/dev/null || return 1
  [ "${2:-0}" = 1 ] || return 1
  [ "${3:-0}" -ge 1 ] 2>/dev/null || return 1
  [ "${4:-0}" = 0 ] || return 1
  return 0
}

# guest_ok <join-as-guest-node> <guest-screen-opened>
guest_ok() {
  [ "${1:-0}" = 1 ] || return 1
  [ "${2:-0}" = 1 ] || return 1
  return 0
}

# term_menu_ok <panel-after-new> <panel-after-plus> <plus-taps>
# term_menu_ok <panel-before> <panel-after> <plus-taps> <menu-opened>
# The menu-opened fact lives in the predicate rather than in a wrapper at the call site: the wrapper used to read
# `$([ "$MBOK" = 1 ] && $(term_menu_ok ...) || echo 0)`, which runs the substitution's output as a command and
# reds the row whatever the facts say. A fact belongs with the other facts.
term_menu_ok() {
  [ "${4:-0}" = 1 ] || return 1
  [ "${1:-none}" = "Terminal 1/1" ] || return 1
  [ "${2:-none}" = "Terminal 2/2" ] || return 1
  [ "${3:-0}" = 1 ] || return 1
  return 0
}

# term_close_ok <after-1st-x> <after-2nd-x> <x-taps-1> <x-taps-2>
term_close_ok() {
  [ "${1:-none}" = "Terminal 1/1" ] || return 1
  [ -z "${2:-}" ] || return 1
  [ "${3:-0}" = 1 ] || return 1
  [ "${4:-0}" = 1 ] || return 1
  return 0
}

# chooser_verdict <selected> <chooser-stuck> <launch-observed> -> PASS | FAIL | MANUAL
# The implicit-VIEW rows go through the system resolver, and the resolver's "Just once" button is enabled="false"
# until an app row is selected: a tap on it does nothing. So the three outcomes are distinct and the row must not
# collapse them: PASS when the tab opened with the file's content; FAIL when the chooser dismissed and the file did
# not open, or when a launch WAS observed and the app is gone afterwards (it was asked to open the file and died);
# MANUAL - a NO-SIGNAL, never a pass - when the chooser never dismissed and no launch was ever observed, because
# then KeyPort was never asked to open anything and nothing about the product was measured.
chooser_verdict() {
  if [ "${1:-0}" = 1 ]; then echo PASS; return 0; fi
  if [ "${2:-0}" != 1 ]; then echo FAIL; return 0; fi
  if [ "${3:-0}" = 1 ]; then echo FAIL; return 0; fi
  echo MANUAL
}

# link_verdict <marker-count> <selftest-ran-count> -> PASS | FAIL | MANUAL
# The LINK rows read the app's own loopback self-test, which logs a per-area marker only when that area passed
# ("link-share ok", and "link-share FAILED marker=... cwd=..." when it did not). The row used to treat that marker as
# its guard as well as its assertion, so a marker count of 0 - exactly what a regression produces - fell through to
# the NO-SIGNAL branch and the row said "needs a linked second device" instead of FAIL. Seven rows that cannot report
# a broken feature are seven rows that measure nothing. The guard is now whether the self-test ran at all: once it
# ran, a missing marker is a FAIL; MANUAL is kept for the one case that really measured nothing.
link_verdict() {
  if [ "${2:-0}" -ge 1 ] 2>/dev/null; then
    if [ "${1:-0}" -ge 1 ] 2>/dev/null; then echo PASS; else echo FAIL; fi
    return 0
  fi
  echo MANUAL
}
