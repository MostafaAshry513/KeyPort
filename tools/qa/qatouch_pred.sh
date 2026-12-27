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

# chooser_up <dump-file>: 0 when that dump is the system resolver's app chooser.
# WHAT ONLY THE RESOLVER HAS IS ITS TWO BUTTONS, TOGETHER. The probe this replaces grepped the dump for a line that was
# exactly "Open with"; a uiautomator dump is one long line, so the pattern could never match and every run recorded the
# chooser as dismissed - including the run whose frame showed it on screen with KeyPort highlighted. Dropping the anchors
# would match any screen with the words in it (a file picker is titled "Open with" too), so the fact is the pair of buttons
# the resolver puts up and no other screen does. A dump is passed by path: the selftest runs this against fixture dumps.
chooser_up() {
  local x=${1:-}
  [ -n "$x" ] && [ -f "$x" ] || return 1
  grep -q 'text="Just once"' "$x" || return 1
  grep -q 'text="Always"' "$x" || return 1
  return 0
}

# keyport_front <dump-file>: echoes 1 when that dump is KeyPort's own window, read from the dump's package attribute.
# A live pidof is not this fact: it says a process exists, not that the app is what the screen shows.
keyport_front() {
  local x=${1:-}
  [ -n "$x" ] && [ -f "$x" ] || { echo 0; return 1; }
  python3 - "$x" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
m=re.search(r'package="([^"]*)"',x)
print(1 if m and m.group(1)=='app.keyport.ide' else 0)
PYX
}

# chooser_verdict <selected> <chooser-stuck> <launched-by-this-view> -> PASS | FAIL | MANUAL
# The implicit-VIEW rows go through the system resolver, and the resolver's "Just once" button is enabled="false"
# until an app row is selected: a tap on it does nothing. Three facts decide, and each is read from the dump or the
# log lines this row produced:
#   PASS   the tab opened carrying the file's content.
#   MANUAL a NO-SIGNAL, never a pass, whenever the row cannot show the product was asked: the chooser is still on
#          screen (the resolver owns the screen, so the row measured the resolver), or nothing shows KeyPort was
#          launched BY THIS VIEW intent.
#   FAIL   KeyPort was launched by this VIEW intent and no tab carries the file: the product was asked and did not
#          answer. That is the only shape that can red this row.
# THE THIRD FACT IS "BY THIS VIEW INTENT", NOT "THE APP IS RUNNING". The row's own helpers restart the app with a bare
# activity start of KeyPort's own launcher activity; if that counted, the row would red itself on its own scaffolding. So
# the START line has to carry act=android.intent.action.VIEW and a dat=, which no relaunch helper writes. (Said in words
# rather than quoted as a command line: anr_setup_check reads the source as text, and a comment quoting a launch command
# makes this file look like a script that starts the app without suppressing the ANR dialog.)
# The tap record is NOT one of the three. It explains why the chooser is still there - it is printed in the cell - but a
# tap the dump happened to read as disabled does not make a launch that did happen un-happen, and it does not make an
# absent launch a failure.
chooser_verdict() {
  if [ "${1:-0}" = 1 ]; then echo PASS; return 0; fi
  if [ "${2:-0}" = 1 ]; then echo MANUAL; return 0; fi
  if [ "${3:-0}" = 1 ]; then echo FAIL; return 0; fi
  echo MANUAL
}

# link_verdict <marker-count> <selftest-ran-count> [<area-reported-count>] -> PASS | FAIL | MANUAL | NO-SIGNAL
# The LINK rows read the app's own loopback self-test, which logs a per-area marker only when that area passed
# ("link-share ok", and "link-share FAILED marker=... cwd=..." when it did not). The row used to treat that marker as
# its guard as well as its assertion, so a marker count of 0 - exactly what a regression produces - fell through to
# the NO-SIGNAL branch and the row said "needs a linked second device" instead of FAIL. Seven rows that cannot report
# a broken feature are seven rows that measure nothing. The guard is now whether the self-test ran at all: once it
# ran, a missing marker is a FAIL; MANUAL is kept for the one case that really measured nothing.
link_verdict() {
  if [ "${2:-0}" -ge 1 ] 2>/dev/null; then
    # THE THIRD FACT IS WHETHER THE AREA REPORTED AT ALL, and it is not the same question as whether it succeeded. The
    # app runs its areas in sequence and stops on the first abort, so an area behind an abort logs neither its ok line
    # nor its own FAILED line - it was never asked. That is NO-SIGNAL, and only an area that reported and did not
    # succeed is FAIL. The default keeps every two-argument call exactly as it was: a missing marker after a run is
    # still a FAIL, because a regression is what a missing marker usually means.
    if [ "${3:-1}" = 0 ]; then echo NO-SIGNAL; return 0; fi
    if [ "${1:-0}" -ge 1 ] 2>/dev/null; then echo PASS; else echo FAIL; fi
    return 0
  fi
  echo MANUAL
}
