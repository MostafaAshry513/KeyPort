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
