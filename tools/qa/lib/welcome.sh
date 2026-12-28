#!/usr/bin/env bash
# The one copy of the "is the app still showing its start document" guard, sourced by every QA script that reads
# the screen. The app's first tab after a clean start is Welcome, not a file: MainActivity.startDoc() calls
# newDoc(true), so the editor area holds the WelcomePanel and the status line reads "Plain text  Ln 1, Col 1" for
# that document. A status-line wait therefore proves nothing about whether an editor is there, and a row that reads
# a dump without this guard can pass on a screen with no editor on it.
#
# CONTRACT, deliberately narrow: welcome_marker answers "is the Welcome tab still present", and nothing else. It does
# not assert a status line, an editor, or a focus state. A row that needs an editor asserts the editor itself; making
# this guard a proxy for that would be claiming something it cannot see.
#
# Needs: OUT (the artifact directory) set by the caller. Writes its own dump file so it never overwrites a
# caller's dump: a row's evidence must still say what it said when the row read it.
# THE READER IS LOADED, NOT ASSUMED. The header said "needs dump_to (lib/dump.inc.sh)" and nothing enforced it: a row that
# sourced this file without the library got `dump_to: command not found`, and the guard answered 2 for every screen it was
# asked about - an abstention that looks like a device problem and is a missing source line. helper_defs_check now names
# that shape, and the fix is to load what this file calls.
. "$(dirname "${BASH_SOURCE[0]}")/dump.inc.sh"

welcome_marker() { # [$1 = dump basename, default welcome] echoes the marker that matched; exit 0 when present
  local f=${1:-welcome}
  # A DUMP THAT WAS NEVER WRITTEN IS NOT "NO WELCOME TAB". Both used to return 1, so a failed cat arrived at every caller as
  # the one answer this guard exists to give, and r12's WELCOME-TAB wrote a PASS from it. 2 is the third answer: nothing was
  # read, so the caller has no reading and says so instead of a verdict.
  #
  # THE READ IS THE LIBRARY'S. dump_to() deletes the device file before the dump so the previous screen cannot survive, and
  # refuses with the reason in DUMP_REASON when the exit code, the file, its freshness or the hierarchy check fails. What
  # used to be here asked `[ -s "$OUT/$f.xml" ]`, which is a question about a file that outlives the call: the same name
  # read twice in one run finds the first screen still on disk and passes. The check that can tell a fresh screen from an
  # old one lives in one place now, and this function only maps its refusal to 2.
  if [ "${SABOTAGE:-0}" = 1 ]; then
    # THE FIXTURE'S OWN SWITCH, AND THE ONLY RAW DUMP LEFT IN THIS FILE: SABOTAGE=1 reads the old way, with no guard at
    # all, so welcome_selftest.sh can prove the refusing case below goes red when the guard is taken away. It exists to be
    # wrong, and it is not a call site.
    adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
    adb exec-out cat /sdcard/u.xml > "$OUT/$f.xml" 2>/dev/null
  else
    dump_to "$f" || { echo "the dump was not written: $DUMP_REASON"; return 2; }
  fi
  # Any one of these is the start document. Three markers rather than one, because a copy change in the panel would
  # otherwise turn the guard off silently and the next row would fail for a reason that is not its own.
  grep -q 'Close tab Welcome' "$OUT/$f.xml" 2>/dev/null && { echo 'tab strip node "Close tab Welcome"'; return 0; }
  grep -q "Don't show this again" "$OUT/$f.xml" 2>/dev/null && { echo 'start panel button'; return 0; }
  grep -q 'Start typing, or:' "$OUT/$f.xml" 2>/dev/null && { echo 'start panel copy'; return 0; }
  return 1
}

close_welcome_tab() { # [$1 = tries, default 3] 0 when gone; echoes the marker that matched when it is still there
  local n=${1:-3} i m wrc
  for i in $(seq 1 "$n"); do
    m=$(welcome_marker); wrc=$?
    # 2 IS NOT "GONE". The loop used to return 0 for any non-match, so an unread dump ended it as "the tab closed" and the
    # row went on to judge a screen nobody had seen.
    [ "$wrc" = 2 ] && { echo "$m"; return 2; }
    [ "$wrc" = 0 ] || return 0
    # Ctrl+W, not a tap: the panel's "Don't show this again" is clickable and runs closeWelcomeTabs()
    # (MainActivity.kt:1380) and Ctrl+W runs closeActive on the active tab, so both end in the same place, but a key
    # has no coordinate that can land in the wrong place. Esc is not part of this: Esc in a document does not close it.
    adb shell input keycombination 113 51; sleep 2
  done
  m=$(welcome_marker); wrc=$?
  [ "$wrc" = 2 ] && { echo "$m"; return 2; }
  [ "$wrc" = 0 ] && { echo "$m"; return 1; }
  return 0
}
