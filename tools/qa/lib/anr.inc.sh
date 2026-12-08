#!/usr/bin/env bash
# ANR and crash dialogs: suppress them, read the suppression back, and write down whether one was on screen.
#
# WHY THIS IS ONE FILE. On 2026-12-08 the full gate's qa_touch job came back with seven red rows on implicit VIEW. Every
# one of them was false: 24 uiautomator dumps in the artifact carried the system dialog "Pixel Launcher isn't
# responding", the dialog is topmost, so every tap in that block landed on it and KeyPort was never asked to open a
# file at all. The same thing had already been learned twice by hand - fold_rows.sh carries a hide_error_dialogs
# put-and-read-back, pty_rows.sh carries the bare setting - and nobody carried it anywhere else, so seventeen scripts
# could be blinded the same way. A fourth copy is how the pacing bug happened: the fix belongs in one place, and the
# check that every script calls it belongs next to it (anr_setup_check.py).
#
# WHAT IT DOES, and it is deliberately only this:
#   anr_suppress <out-dir> [tag]
#       sets global hide_error_dialogs=1 (the setting fold_rows.sh and pty_rows.sh already use for this dialog), reads
#       it back, dumps the screen once to say whether a system dialog is on it right now, dismisses one by its Wait
#       button only (never Close app - that kills the run), dumps again, and writes one ledger line to <out-dir>/anr.txt
#       and to stdout. Returns non-zero when the setting did not hold, a dialog is still up, or the dialog belongs to the
#       app under test, so a caller that cares can say so; a caller that only wants setup can `|| true` and the ledger
#       still records it.
#
#       WHOSE DIALOG IT IS, AND WHY THAT IS NOT THE CALLER'S BUSINESS. The ledger line carries the dialog's label and the
#       package its own window title names, and a dialog owned by ANR_APP_PKG (app.keyport.ide by default) is never
#       dismissed: pressing Wait on an ANR in the app under test hides a hang in the product, and every caller of this
#       helper would have done that silently. It is recorded as action=kept-app-anr instead.
#   anr_dialog_in <dump.xml>
#       prints the text of a system dialog found in an existing dump, empty when there is none. A row that is about to
#       judge a screen should call this first: a dump of a dialog is not a dump of the app.
#   anr_ledger_line <out-dir> <text>
#       appends one line to <out-dir>/anr.txt (used by the functions above; exported for callers that find a dialog
#       later in a run).
#
# The setting is global and per-device, so it survives a `pm clear` of the app; it does not survive a reboot, which is
# why it is applied at setup of every script rather than once per image.

anr_ledger_line() { # <out-dir> <text>
  local out=${1:-}
  [ -n "$out" ] || return 0
  mkdir -p "$out" 2>/dev/null
  printf '%s\n' "$2" >> "$out/anr.txt"
}

anr_dialog_in() { # <dump.xml> -> the dialog's own text, empty when the dump shows no system dialog
  [ -f "${1:-}" ] || return 0
  grep -o 'text="[^"]*\(isn.t responding\|has stopped\|keeps stopping\)[^"]*"' "$1" 2>/dev/null | head -1 | sed 's/^text="//;s/"$//'
}

_anr_tap_text() { # <dump.xml> <ERE> -> 1 and taps the node's centre when it is there, 0 otherwise
  local AD=${ADB:-adb} xy
  xy=$(python3 - "$1" "$2" <<'PYX' 2>/dev/null
import re, sys
x = open(sys.argv[1], errors="ignore").read() if len(sys.argv) > 1 else ""
pat = re.compile(sys.argv[2] if len(sys.argv) > 2 else "")
for m in re.finditer(r"<node [^>]*>", x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if b and t and pat.search(t.group(1)):
        a = list(map(int, b.groups()))
        print((a[0] + a[2]) // 2, (a[1] + a[3]) // 2)
        break
PYX
)
  [ -n "$xy" ] || return 1
  $AD shell input tap $xy >/dev/null 2>&1
  return 0
}

ANR_APP_PKG=${ANR_APP_PKG:-app.keyport.ide}

_anr_dialog_pkg() { # -> the package in an "Application Not Responding: <pkg>" window title, empty when it is not there
  local AD=${ADB:-adb}
  $AD shell dumpsys window windows 2>/dev/null | grep -m1 -o 'Application Not Responding: [A-Za-z0-9_.]*' | sed 's/.*: //'
}

anr_suppress() { # <out-dir> [tag]
  local AD=${ADB:-adb} out=${1:-} tag=${2:-setup} v="" tries=0 before="" after="" dismissed=0 pkg="" action=none
  $AD wait-for-device >/dev/null 2>&1
  v=$($AD shell settings get global hide_error_dialogs 2>/dev/null | tr -d '\r')
  while [ "$v" != "1" ] && [ "$tries" -lt 3 ]; do
    $AD shell settings put global hide_error_dialogs 1 >/dev/null 2>&1
    sleep 1
    v=$($AD shell settings get global hide_error_dialogs 2>/dev/null | tr -d '\r')
    tries=$((tries+1))
  done
  # One dump to say whether a dialog is on screen right now. A dialog that is already up is not suppressed by the
  # setting - the setting stops new ones - so its owner is read and it is dismissed here by Wait, and the ledger says
  # which dialog it was.
  $AD shell uiautomator dump /sdcard/anr-setup.xml >/dev/null 2>&1
  $AD exec-out cat /sdcard/anr-setup.xml > "$out/anr-setup.xml" 2>/dev/null
  before=$(anr_dialog_in "$out/anr-setup.xml")
  if [ -n "$before" ]; then
    pkg=$(_anr_dialog_pkg)
    if [ "$pkg" = "$ANR_APP_PKG" ]; then
      # AN ANR IN THE APP UNDER TEST IS THE PRODUCT'S, NOT A SETUP PROBLEM: recorded, left on screen, and the caller is
      # told by the non-zero return below. Dismissing it would be the false green this helper exists to prevent.
      action=kept-app-anr
    else
      action=dismissed
      for i in 1 2 3; do
        _anr_tap_text "$out/anr-setup.xml" '^Wait$' || break
        dismissed=$((dismissed+1))
        sleep 1
        $AD shell uiautomator dump /sdcard/anr-setup.xml >/dev/null 2>&1
        $AD exec-out cat /sdcard/anr-setup.xml > "$out/anr-setup.xml" 2>/dev/null
        [ -z "$(anr_dialog_in "$out/anr-setup.xml")" ] && break
      done
      after=$(anr_dialog_in "$out/anr-setup.xml")
    fi
  fi
  local line="anr: tag=$tag hide_error_dialogs=${v:-unset} (expect 1) dialog_at_setup=${before:-none} dialog_pkg=${pkg:-unknown} action=$action dismissed=$dismissed dialog_after=${after:-none}"
  anr_ledger_line "$out" "$line"
  echo "$line"
  [ "$v" = "1" ] || return 1
  [ -z "$after" ] || return 1
  [ "$action" != "kept-app-anr" ] || return 1
  return 0
}
