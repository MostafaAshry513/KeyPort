#!/usr/bin/env bash
# file_open.inc.sh - open a file in the editor through the app's own VIEW intent, and prove the editor came up.
#
# WHY THIS EXISTS. The landing rows opened their fixture by tapping it in the tree: three taps on the drawer, each with its
# own probability. On 2026-12-28 eight of them abstained with the caret at "Ln 1, Col 1" and "Files" in the toasts - the
# taps went to the drawer, the file never opened, and the rows read as product reds about features they never reached. A
# device check settled what was broken: `am start -a VIEW -d file:///...` opens the file in one command, and one DPAD_DOWN
# moved the caret to "Ln 2, Col 1" - the editor works, the way in did not.
#
# THE SETUP IS DETERMINISTIC AND THE TAPS BELONG TO THE FEATURE. A row about what the app does with a selection should
# spend its risk on the selection. tree_pick() stays where the tree itself is what is being measured, and for the rows that
# read the project's own index: a VIEW intent opens a document, and a row that needs the folder open still opens it the
# way the folder is opened.
#
# CONTRACT
#   file_open_direct REMOTE_PATH [MIME] [WAIT]
#       0 when an editor is up on that file, 1 with FILE_OPEN_WHY when it is not, 2 when the file is not on the device
#   FILE_OPEN_WHY     the named reason, for a precondition row
#   FILE_OPEN_STATUS  the status line that proved it, e.g. "Ln 1, Col 1"
#   FILE_OPEN_PID     the app's pid at the moment the editor was proved - a row that compares it later can tell a screen
#                     that stayed from a screen a new process drew
# Callers must have: $OUT, $ADB (or adb on PATH), and the dump helpers every row script already carries: status().
file_open_direct() {
  local path="$1" mime="${2:-text/plain}" wait="${3:-6}" i=0 st="" pid_before="" pid_after=""
  FILE_OPEN_WHY=""; FILE_OPEN_STATUS=""; FILE_OPEN_PID=""
  pid_before=$(${ADB:-adb} shell pidof "${PKG:-app.keyport.ide}" 2>/dev/null | tr -d '\r' | awk '{print $1}')
  [ -n "$path" ] || { FILE_OPEN_WHY="no path was given, so nothing was opened"; return 2; }
  # THE FILE HAS TO BE THERE BEFORE THE INTENT IS SENT. An intent naming a path that does not exist opens the app on a blank
  # editor, and the row then reads as a feature that did nothing rather than as a fixture that never arrived.
  if ! ${ADB:-adb} shell "test -f '$path'" >/dev/null 2>&1; then
    FILE_OPEN_WHY="the device has no file at $path, so nothing was opened"
    return 2
  fi
  ${ADB:-adb} shell am start -a android.intent.action.VIEW -d "'file://$path'" -t "$mime" \
    --grant-read-uri-permission >/dev/null 2>&1
  while [ "$i" -lt "$wait" ]; do
    sleep 1; i=$((i + 1))
    st=$(status "fo$i" 2>/dev/null)
    # THE STATUS LINE IS THE PROOF, AND IT IS THE SAME READING THE ROWS USE. An editor with a document in front carries
    # "Ln N, Col M"; a dump without that line is a screen that has not opened the document, whatever else is on it.
    if [ -n "$st" ]; then
      # A SCREEN IS NOT EVIDENCE IF THE PROCESS THAT DREW IT DIED. On 2026-12-28 the app's pid went from 21286 to 25200 in
      # the middle of a run and the index it had built (98 files) died with it: "no editor open" and "the setup was lost
      # with the process" look exactly alike on screen, and the row would have read the second as the first. The pid is
      # checked here, at the moment the screen is believed, and a change is a named reason rather than a verdict.
      pid_after=$(${ADB:-adb} shell pidof "${PKG:-app.keyport.ide}" 2>/dev/null | tr -d '\r' | awk '{print $1}')
      if [ -n "$pid_before" ] && [ "$pid_before" != "$pid_after" ]; then
        FILE_OPEN_WHY="the process restarted between open and read (pid ${pid_before} -> ${pid_after:-gone}): the editor on screen belongs to a new process, so the setup this row proved is not the setup it read"
        return 1
      fi
      FILE_OPEN_PID="$pid_after"; FILE_OPEN_STATUS="$st"; return 0
    fi
  done
  FILE_OPEN_WHY="the app showed no editor for $path after ${wait}s: none of the ${wait} dumps carried a status line reading 'Ln N, Col M'"
  return 1
}
