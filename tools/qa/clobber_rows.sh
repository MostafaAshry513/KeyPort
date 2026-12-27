#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# clobber_rows.sh - a save must not silently discard a change another writer made to the file underneath it.
# Usage: clobber_rows.sh app-debug.apk outdir
#
# WHY THIS EXISTS. On 2026-12-22 a fixture pushed to /sdcard/Download/kp_run.sh was replaced by the app's own buffer: the
# file was open in the editor, something else rewrote it on disk, and the app's next save wrote its buffer back over that
# change. Nothing reloaded and nothing warned, so whoever wrote that file lost silently. That was found while fixing a
# different row, not by looking for it.
#
# WHAT THIS ROW ASSERTS, AND WHY IT IS NOT "WHICH BYTES WIN". The verdict is NO SILENT LOSS: after the app saves, the
# change made underneath it is either still on disk, or the app said something about it in its own words. Either half
# alone is a defensible design - a reload keeps the external bytes, a warning keeps the buffer and tells the user - so
# this row is written to be right whichever the product chooses, and it does not choose. Today neither happens, and the
# row reds for that reason.
#
# FIVE ARMS, AND THE FIRST THREE EXIST SO THE LAST TWO CANNOT LIE. "The app clobbered it" and "nothing happened at all"
# are the same observation unless the row proves each write landed on its own:
#   CLOBBER-PUSH    the fixture is on the device byte for byte before the app touches it.
#   CLOBBER-OPEN    the app opened that file and its buffer starts equal to it, read from the editor's own text.
#   CLOBBER-NOSAVE  a rewrite from outside lands on the device and nothing has saved yet, so the next save is the app's.
#   CLOBBER-SAVE    the save, and which bytes are on disk afterwards.
#   CLOBBER-CTRL    a second fixture pushed and never opened keeps its bytes through all of the above: the push survives
#                   a run without the app's involvement.
#
# EVIDENCE IS THE DEVICE'S BYTES, NEVER THE EDITOR'S TEXT: a sha256 read on the device (the primitive bigfile_rows.sh
# uses), with the file pulled afterwards so a later reader can diff it. The dump is a second witness at open time only.
#
# WHAT A GREEN HERE PROVES, AND WHAT IT DOES NOT. A green on CLOBBER-SAVE proves the SAVE path does not lose an external
# change silently: either the bytes on disk are still the other writer's, or the app said something about the change
# before writing. It does not prove the app as a whole cannot lose one. On 2026-12-22 the box found no op=save line in the
# window where a fixture was overwritten, so the write that raised this todo may not have come through this path at all,
# and the other writers (autosave on a changed file, the phone-link host write, cross-file rename, replace-in-files,
# undo-replace) each need their own arm and their own id rather than this row's green. The row says which route it
# observed, so a later reader is not left inferring it.
#
# AUTOSAVE IS THE ONE THING THAT CAN BREAK ARM 3'S QUIET WINDOW. The app has "Auto save (on focus loss)", off by default
# (MainActivity.kt:1665 reads the pref with a false default). If it is on, a focus change can save the buffer between this
# row's external write and its own, and the row would report the app's autosave as the external write landing. So the row
# reads the app's own prefs before it starts and refuses with NO-SIGNAL when autosave is on or unreadable, rather than
# measuring a window it cannot guarantee.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-clobber-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
HERE=$(dirname "$0")
. "$HERE/lib/rows.inc.sh"        # resn(): the NO-SIGNAL emitter
. "$HERE/lib/row_cells.inc.sh"   # res(): the shared writer
. "$HERE/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$HERE/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$HERE/lib/ready.inc.sh"       # fresh(): the cold start
. "$HERE/lib/screen.inc.sh"      # texts(): the screen reader the open arm reads the editor through
. "$HERE/lib/keycodes.inc.sh"    # K[] and keycode_of(): the one keycode map
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT

CTRL=113; SHIFT=59; ALT=57
DIR=/sdcard/Documents/kpproj
NAME_A=clob_a.txt; NAME_B=clob_ctrl.txt
PATH_A=$DIR/$NAME_A; PATH_B=$DIR/$NAME_B
MARK_A='CLOB-A-original'; MARK_B='CLOB-B-external'

# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
alive() { adb shell pidof "$PKG" >/dev/null; }   # row_cells.inc.sh's guard reads a dead app as dead
dev_sha() { $ADB shell "sha256sum '$1' 2>/dev/null" | tr -d '\r' | awk '{print $1}'; }
loc_sha() { sha256sum "$1" | awk '{print $1}'; }
autosave_state() { # on|off|unknown, read from the app's own prefs rather than from a screen
  local v
  v=$($ADB shell "run-as $PKG cat /data/data/$PKG/shared_prefs/${PKG}_preferences.xml 2>/dev/null" | tr -d '\r' \
      | grep -o 'name="autosave" value="[a-z]*"' | grep -o 'value="[a-z]*"' | cut -d'"' -f2)
  case "$v" in true) printf on ;; false) printf off ;; *) printf unknown ;; esac
}
open_by_palette() { # name -> sleeps; the caller reads the editor's text to decide whether it opened
  $ADB shell input keycombination $CTRL ${K[p]}; sleep 1.5
  $ADB shell "input text '$1'"; sleep 1.5
  $ADB shell input keyevent 66; sleep 4
}

# --- the refusal that keeps every arm below honest -------------------------------------------------------------------
AUTOSAVE=$(autosave_state)
if [ "$AUTOSAVE" != off ]; then
  WHY="the app's own prefs say autosave is '${AUTOSAVE}' - on focus change that can save the buffer between this row's external write and its own, so the row could not tell the app's autosave from the external write landing; a row that cannot name which save it measured does not measure the save"
  for id in CLOBBER-PUSH CLOBBER-OPEN CLOBBER-NOSAVE CLOBBER-SAVE CLOBBER-CTRL; do
    resn "$id" "the save path under this arm" "$WHY"
  done
  printf '\n' >> "$OUT/results.md"; exit 0
fi

fresh "$OUT" setup || true

# --- arm 1: the push lands, before the app touches anything ----------------------------------------------------------
printf '%s\n' "$MARK_A" > "$OUT/$NAME_A"
printf '%s\n' "$MARK_B" > "$OUT/$NAME_B"
$ADB shell "mkdir -p '$DIR'" >/dev/null 2>&1
$ADB push "$OUT/$NAME_A" "$PATH_A" >/dev/null 2>&1
$ADB push "$OUT/$NAME_B" "$PATH_B" >/dev/null 2>&1
PUSH_A_LOC=$(loc_sha "$OUT/$NAME_A"); PUSH_A_DEV=$(dev_sha "$PATH_A")
PUSH_B_LOC=$(loc_sha "$OUT/$NAME_B"); PUSH_B_DEV=$(dev_sha "$PATH_B")
if [ -z "$PUSH_A_DEV" ]; then
  WHY="the device did not answer for $PATH_A, so nothing was pushed and no arm below can say what the app did"
  for id in CLOBBER-PUSH CLOBBER-OPEN CLOBBER-NOSAVE CLOBBER-SAVE CLOBBER-CTRL; do resn "$id" "the save path under this arm" "$WHY"; done
  printf '\n' >> "$OUT/results.md"; exit 0
fi
res CLOBBER-PUSH "the fixture is on the device byte for byte before the app opens it" \
  $([ "$PUSH_A_DEV" = "$PUSH_A_LOC" ] && echo 1 || echo 0) \
  "$NAME_A: device $PUSH_A_DEV, local $PUSH_A_LOC (the same hash proves the push, not the app)"
res CLOBBER-CTRL "a file pushed and never opened keeps its bytes through this whole run" \
  $([ "$PUSH_B_DEV" = "$PUSH_B_LOC" ] && echo 1 || echo 0) \
  "$NAME_B: device $PUSH_B_DEV at push time, local $PUSH_B_LOC (re-read after the save below)"

# --- arm 2: the app opens that file, and its buffer starts equal to it -----------------------------------------------
open_by_palette "$NAME_A"
texts clob_open >/dev/null 2>&1
OPEN_DEV=$(dev_sha "$PATH_A")
if ! grep -qF "$MARK_A" "$OUT/clob_open.xml" 2>/dev/null; then
  WHY="the editor's own text does not carry '$MARK_A' after opening $NAME_A, so the file this row pushed is not the file on screen and every arm below would be about something else"
  for id in CLOBBER-OPEN CLOBBER-NOSAVE CLOBBER-SAVE; do resn "$id" "the save path under this arm" "$WHY"; done
  res CLOBBER-CTRL "a file pushed and never opened keeps its bytes through this whole run" \
    $([ "$(dev_sha "$PATH_B")" = "$PUSH_B_LOC" ] && echo 1 || echo 0) "$NAME_B re-read after the open arm"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
res CLOBBER-OPEN "the app opened the pushed file and its buffer starts equal to it" \
  $([ "$OPEN_DEV" = "$PUSH_A_LOC" ] && echo 1 || echo 0) \
  "$NAME_A on screen with '$MARK_A'; device hash still $OPEN_DEV (clob-open.xml)"

# --- arm 3: a change lands from outside, and nothing has saved yet ---------------------------------------------------
$ADB push "$OUT/$NAME_B" "$PATH_A" >/dev/null 2>&1
EXT_LOC=$(loc_sha "$OUT/$NAME_B"); EXT_DEV=$(dev_sha "$PATH_A")
if [ "$EXT_DEV" != "$EXT_LOC" ]; then
  WHY="the rewrite from outside did not land on $PATH_A (device ${EXT_DEV:-nothing}, local $EXT_LOC), so the row's own write failed and a save that follows would be compared against the wrong bytes"
  for id in CLOBBER-NOSAVE CLOBBER-SAVE; do resn "$id" "the save path under this arm" "$WHY"; done
  printf '\n' >> "$OUT/results.md"; exit 0
fi
res CLOBBER-NOSAVE "a change made to the open file from outside reaches the disk before any save" 1 \
  "$NAME_A now holds '$MARK_B' on the device ($EXT_DEV): the external write landed and the app has not saved"

# --- arm 4: the save, and what is on disk afterwards -----------------------------------------------------------------
$ADB shell input text 'Z'; sleep 0.5
$ADB shell input keycombination $CTRL ${K[s]}; sleep 3
$ADB exec-out cat "$PATH_A" > "$OUT/$NAME_A.after" 2>/dev/null
AFTER_DEV=$(dev_sha "$PATH_A"); AFTER_LOC=$(loc_sha "$OUT/$NAME_A.after")
# THE APP'S OWN WORDS ABOUT THE SAVE, which is the half of "no silent loss" a hash cannot show. This build logs the save
# decision with the fields it compared (recordedMtime/diskMtime/wroteMtime/wroteHash on the KeyPortLsp tag) and toasts
# 'changed on disk ... Save again to overwrite it' when it refuses, so a refusal is visible twice. Either one counts as
# the app having said something; neither, on a file that changed underneath, is the silent case this row is for.
SAY=$(grep -a -E 'op=save|changed on disk|wroteMtime|diskMtime' "$OUT/logcat-full.txt" 2>/dev/null | tail -3)
if [ -z "$AFTER_DEV" ]; then
  WHY="the device did not answer for $PATH_A after the save, so this row cannot say what the save wrote"
  resn CLOBBER-SAVE "a save does not silently discard a change made underneath it" "$WHY"
else
  if [ "$AFTER_DEV" = "$EXT_LOC" ]; then
    RES=1; WHAT="the external bytes are still on disk, so the save did not overwrite them"
  elif [ -n "$SAY" ]; then
    RES=1; WHAT="the app wrote, and it said so first: the change underneath it was announced rather than lost silently"
  elif [ "$AFTER_DEV" = "$PUSH_A_LOC" ]; then
    RES=0; WHAT="the buffer the app opened was written back over the external change, and the log carries no line about it: silent loss"
  else
    RES=0; WHAT="neither the external bytes nor the pushed bytes are on disk ($AFTER_DEV), and no save line explains it"
  fi
  res CLOBBER-SAVE "a save does not silently discard a change made underneath it" $RES \
    "device $AFTER_DEV, pulled $AFTER_LOC, external $EXT_LOC, pushed $PUSH_A_LOC: $WHAT; the app's own line: ${SAY:-none in the log} (clob_a.txt.after is the file as it was left)"
fi

# --- arm 5: the control, re-read after the save ---------------------------------------------------------------------
CTRL_DEV=$(dev_sha "$PATH_B")
res CLOBBER-CTRL "a file pushed and never opened keeps its bytes through this whole run" \
  $([ "$CTRL_DEV" = "$PUSH_B_LOC" ] && echo 1 || echo 0) \
  "$NAME_B: device $CTRL_DEV after the save, pushed $PUSH_B_LOC"

printf '\n' >> "$OUT/results.md"
