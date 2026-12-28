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
# THE LIB GUARANTEES THE NAME ITS OWN PATTERN READS, BECAUSE AN EMPTY ONE MATCHES EVERY APP'S ANR LINE. The pattern's whole
# claim is that the line is about THIS package - the header above says the emitting tag was added for exactly that reason -
# and `PKG` is a name the CALLER provides: twenty-odd rows set it from lib/doc_open.inc.sh, and a script that sources this
# file without that one had an empty string in it. `ANR in ` matches the first ANR line in the buffer, from any process,
# which is the defect the tag requirement was added to stop. So the file that depends on the name defines it, defaulted to
# the app's own package, and a caller that sets it still wins.
PKG=${PKG:-$ANR_APP_PKG}

_anr_dialog_pkg() { # -> the package in an "Application Not Responding: <pkg>" window title, empty when it is not there
  local AD=${ADB:-adb}
  $AD shell dumpsys window windows 2>/dev/null | grep -m1 -o 'Application Not Responding: [A-Za-z0-9_.]*' | sed 's/.*: //'
}

# DISMISSING THE ANR DIALOG IS ONE CALL, NOT A LINE COPIED INTO TWENTY-SEVEN SCRIPTS. Two spellings of the same press were
# written by hand across the row scripts - `for i in 1 2 3; do tapt anr0 '^Wait$|^OK$' || break; done` and the same loop
# around `tapt anrw '^Wait$'` with a sleep inside - fifty-four call sites doing one thing in two ways. anr_suppress()
# dismisses a dialog as part of device setup; this is the dismissal on its own, for the scripts that meet one mid-run.
#
# The dump name is the caller's, because the row that reads the screen afterwards reads that file. The sleep is optional and
# is the caller's too: some legs need a beat between taps and some do not, and the two spellings differed in exactly that.
# A MIRROR OF dump_to()'s THREE PROPERTIES, AND ONLY THOSE, BECAUSE THE DEPENDENCY RUNS THE OTHER WAY. lib/screen.inc.sh's
# own header says tapt() uses _anr_tap_text() from this file, so this file cannot source screen.inc.sh - that is a cycle -
# and a lib that calls a helper has to bring it: when dismiss_anr() called tapt(), lib_closure_check reported tapt() missing
# from the closure of twenty-six drivers that source this file and not that one. So the dump is taken here, with the three
# properties that make a failed dump UNREADABLE rather than "the last screen that worked" (the open item
# todo-01M9BX99KAHNCCNDYNTWYPWAAC): the device file is deleted first, the local target is emptied, and the file that
# arrives has to be this call's - non-empty and written no earlier than the moment the dump was asked for.
#
# IT IS NOT dump_to(). dump() retries, retries again with --compressed, and keeps DUMP_REASON; this takes one dump and says
# why it failed in ANR_DUMP_WHY. A caller that wants the full reader keeps using tapt()/dump_to() and the libs that own them.
_anr_dump() { # <dumpname> -> 0 when $OUT/<name>.xml was written by this call, 1 when it was not (ANR_DUMP_WHY says why)
  local AD=${ADB:-adb} d=$1 f=${OUT:-}/$1.xml dev=${DUMP_DEVICE_PATH:-/sdcard/window_dump.xml} t0 after
  ANR_DUMP_WHY=""
  [ -n "${OUT:-}" ] || { ANR_DUMP_WHY='OUT is not set, so there is nowhere to keep the dump'; return 1; }
  rm -f "$f"                                              # 2. the local target is emptied before the device is asked
  $AD shell rm -f "$dev" >/dev/null 2>&1                  # 1. the device file goes first, so a dump that writes nothing
                                                          #    cannot leave the previous screen behind
  t0=$(date +%s)
  $AD shell uiautomator dump "$dev" >/dev/null 2>&1 || { ANR_DUMP_WHY="uiautomator dump failed for $dev"; return 1; }
  $AD exec-out cat "$dev" > "$f" 2>/dev/null || { ANR_DUMP_WHY="the dump could not be read back from $dev"; rm -f "$f"; return 1; }
  [ -s "$f" ] || { ANR_DUMP_WHY="$f is empty after the dump"; rm -f "$f"; return 1; }
  # A STAT THAT FAILS MUST NOT READ AS A FRESH FILE. The fallback used to be `|| echo "$t0"`, which turned a failed stat
  # into exactly the value the freshness test below wants - the guard passed because it had nothing to compare, not because
  # the file was new. A refused read is a refusal here, with its own reason, like every other exit above.
  if ! after=$(stat -c %Y "$f" 2>/dev/null); then
    ANR_DUMP_WHY="$f has no readable modification time, so there is no way to tell whether it is this screen"; rm -f "$f"; return 1
  fi
  [ "${after:-0}" -ge "$t0" ] || { ANR_DUMP_WHY="$f was written before the dump was asked for, so it is not this screen"; rm -f "$f"; return 1; }
  return 0
}

dismiss_anr() { # <dumpname> [sleep after each tap] -> 0 no Wait/OK dialog left, 1 one survived three taps, 2 the screen could not be read
  local d=$1 slp=${2:-1.5} i
  for i in 1 2 3; do
    _anr_dump "$d" || return 2
    _anr_tap_text "$OUT/$d.xml" '^Wait$|^OK$' || return 0
    sleep "$slp"
  done
  return 1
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
  # THE OS KILLS THE APP'S SHELL CHILDREN UNLESS PHANTOM-PROCESS MONITORING IS OFF. Gate 49368943197's gap_rows lost its busybox
  # shell twice to "Process PhantomProcessRecord ... died / received signal 9" (logcat-full.txt 19:16:16 and 19:21:36): typed
  # text then hit the app's toy prompt, GAP-TERM-BASIC wrote FAIL and GAP-PTY-IME and GAP-FS-REVOKE could not measure. The
  # setting is device-wide and every member calls this helper, so it is set once here and READ BACK, and the result is written
  # beside the ledger (device-setup.txt) and printed, so a run says whether it ran with the monitor off.
  local pp_before pp_after
  pp_before=$($AD shell settings get global settings_enable_monitor_phantom_procs 2>/dev/null | tr -d '\r')
  $AD shell settings put global settings_enable_monitor_phantom_procs false >/dev/null 2>&1
  pp_after=$($AD shell settings get global settings_enable_monitor_phantom_procs 2>/dev/null | tr -d '\r')
  if [ -n "$out" ]; then
    echo "settings_enable_monitor_phantom_procs: was '${pp_before:-unset}', set false, read back '${pp_after:-unset}'" >> "$out/device-setup.txt"
  fi
  echo "device setup: settings_enable_monitor_phantom_procs was '${pp_before:-unset}', read back '${pp_after:-unset}' after setting false"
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

# ---------------------------------------------------------------------------------------------------------------------
# crashed(): DID THE APP UNDER TEST DIE, IN THE ROW THAT IS ASKING?
#
# THE LOG IS THE RUN'S; A ROW'S IS A WINDOW. This grepped the whole accumulated logcat, so the ANR at 04:59:53 in run
# 48225957126 marked every row after it FAIL: ALL was failed for a crash while its own evidence read "no crash, no new
# ANR", ANR-REPLAY was failed while its evidence reads "no ANR of this app across 1000 of 1000 events", and four more
# rows that measured and passed were failed by a crash that happened before they ran. Six good readings became FAILs and
# the count stopped being readable. ROWLOG is the log's length when the previous row ended (lib/row_window.inc.sh closes
# it in the emitter), so the window holds exactly what happened while this row was running.
#
# ONE COPY, AND IT IS HERE. Every row script carried its own, in seven slightly different shapes: three of them also
# looked for a native crash ("Cmdline: PKG"), four did not, one read a file named for its phase, one windowed on its own
# marker. The union is below, so a script that had the shorter copy now catches a native crash as well - a stricter
# reader, never a looser one. Nothing that any copy did is dropped.
#
# WHY THE CAPTURE IS CALLED FROM HERE. The first crash of a run is when the ANR trace has to be pulled, and the row that
# saw it is the only place that knows the window it began in. A script that carries no anr_capture_once gets the verdict
# and no capture, which is the old behaviour for every script that had none.
# ONE SENTENCE, ONE COPY, because fourteen scripts printed their own and all fourteen said "a crash or ANR of <pkg>" as if
# the three deaths were one thing. An ANR is the system declaring the app unresponsive after a measured wait and carries the
# system's own reason; an uncaught exception carries a stack; a native death carries a cmdline. A row that calls an ANR a
# crash sends a reader looking for a trace that does not exist, and the 5000 ms wait is the reading either way - what changes
# is the noun and the sentence beside it, never the verdict.
# THE ANR MUST BE THE FRAMEWORK'S OWN SUBJECT, NOT A MENTION OF THE PACKAGE. The reader matched the bare string "ANR in
# <pkg>" anywhere in the window, which a matcher that does not prove what it matched: any line quoting the same words - a
# tool's own record, a dumpsys line captured into logcat, another process's message about this app - set CRASH_KIND=anr and
# the row reported an ANR the framework never declared. The pattern now requires the emitting tag, which is the only thing
# that makes the line the framework's verdict about this package.
# THE PATTERN HAS ONE HOME AND EVERY READER ASKS FOR IT, so a count and a verdict cannot disagree about what an ANR is.
# row_window_selftest.sh extracts BOTH this function and crashed() and sources them together, because a reader extracted
# without the function it calls ran with an empty pattern - which matches every line and reports an ANR on any log at all.
anr_frame_re() { # the extended regex for THIS app's own ANR line: the framework's tag, then the package, then a boundary
  # THE PACKAGE FALLS BACK TO THE APP'S OWN, BECAUSE AN EMPTY ONE MATCHES EVERY APP'S ANR LINE. The pattern's whole claim is
  # that the line is about THIS package - the header above says the tag was added for exactly that reason - and `${PKG}` is
  # a name the caller provides: twenty-odd rows set it from lib/doc_open.inc.sh, and a script that sources this file without
  # that one read an empty string here. `ANR in ` matches the first ANR line in the buffer, from any process, which is the
  # defect the emitting-tag requirement was added to stop. The fallback is the constant this file already carries.
  local esc=${PKG//./\\.}
  printf '(ActivityManager|ActivityTaskManager)[^:]*: ANR in %s([ (:]|$)' "$esc"
}

crash_note() {
  case "${CRASH_KIND:-unknown}" in
    anr) printf 'the system declared %s unresponsive in this window at %s - an ANR, not a crash: %s (the window began at %s)' \
           "${PKG:-the app}" "${CRASH_AT:-unknown}" "${CRASH_WHY:-no reason line in the window}" "${WIN_AT:-unknown}" ;;
    exception) printf '%s died of an uncaught exception in this window at %s: %s (the window began at %s)' \
           "${PKG:-the app}" "${CRASH_AT:-unknown}" "${CRASH_WHY:-no stack line in the window}" "${WIN_AT:-unknown}" ;;
    native) printf "%s's native process died in this window at %s: %s (the window began at %s)" \
           "${PKG:-the app}" "${CRASH_AT:-unknown}" "${CRASH_WHY:-no cmdline line in the window}" "${WIN_AT:-unknown}" ;;
    *) printf '%s died in this window at %s and the log did not say which way (the window began at %s)' \
           "${PKG:-the app}" "${CRASH_AT:-unknown}" "${WIN_AT:-unknown}" ;;
  esac
}

crashed() { # $1 = the window start (the log's length when the previous row ended). REQUIRED: no default, no fallback.
  # WHY IT IS AN ARGUMENT AND NOT ${ROWLOG:-0}. A default of zero is the whole capture, which is the defect this reader
  # was written to remove: a row that never set a cursor read every earlier row's crashes as its own. With the window
  # required, a caller either names the line it is entitled to read from or gets CRASH_KIND=nowindow and a reader that
  # read nothing - so the mistake shows up as a row that says it could not measure, not as a red on the wrong row.
  local win=${1:-} from w
  CRASH_KIND=""; CRASH_WHY=""; CRASH_AT=""; WIN_AT=""
  case "$win" in
    '')      CRASH_KIND=nowindow; CRASH_WHY="the caller named no window, so this reader has no lines it may call this row's"; return 1 ;;
    *[!0-9]*) CRASH_KIND=nowindow; CRASH_WHY="the window '$win' is not a line number"; return 1 ;;
  esac
  from=$(( win + 1 ))
  w=$(tail -n +"$from" "${OUT:-}/logcat-full.txt" 2>/dev/null)
  [ -n "$w" ] || return 1
  local anre; anre=$(anr_frame_re)
  [ -n "$anre" ] || { CRASH_KIND=unknown; return 1; }   # no pattern, no reading: never an empty grep
  if printf '%s\n' "$w" | grep -A3 "FATAL EXCEPTION" | grep -q "Process: $PKG" \
     || printf '%s\n' "$w" | grep -qE "$anre" \
     || printf '%s\n' "$w" | grep -q "Cmdline: $PKG\$"; then
    CRASH_AT=$(printf '%s\n' "$w" | grep -m1 -E "FATAL EXCEPTION|$anre|Cmdline: $PKG\$" | awk '{print $1" "$2}')
    WIN_AT=$(printf '%s\n' "$w" | head -1 | awk '{print $1" "$2}')
    # WHAT KIND OF DEATH IT WAS, AND WHY, because the three are not one thing and the callers said "a crash or ANR" as if
    # they were: an ANR is the system declaring the app unresponsive after a measured wait, a FATAL EXCEPTION is the app
    # dying, and a bare Cmdline line is a native crash. An ANR with a reason is not a crash, and a row that calls it one
    # sends a reader to the wrong place. CRASH_WHY carries the system's own sentence for the ANR case.
    if printf '%s\n' "$w" | grep -qE "$anre"; then
      CRASH_KIND=anr
      CRASH_WHY=$(printf '%s\n' "$w" | grep -A2 -m1 -E "$anre" | tr '\n' ' ' | cut -c1-240)
    elif printf '%s\n' "$w" | grep -A3 "FATAL EXCEPTION" | grep -q "Process: $PKG"; then
      CRASH_KIND=exception
      CRASH_WHY=$(printf '%s\n' "$w" | grep -A3 -m1 "FATAL EXCEPTION" | tr '\n' ' ' | cut -c1-240)
    else
      CRASH_KIND=native
      CRASH_WHY=$(printf '%s\n' "$w" | grep -m1 "Cmdline: $PKG" | tr '\n' ' ' | cut -c1-240)
    fi
    if [ "$(type -t anr_capture_once 2>/dev/null)" = function ]; then anr_capture_once "$from"; fi
    return 0
  fi
  return 1
}
