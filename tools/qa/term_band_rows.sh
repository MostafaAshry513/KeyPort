#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal band rows (kp-term-band): in landscape the terminal is a band at the bottom of the column and the
# editor keeps the rest, the status line stays on screen, Ctrl+F5 reaches the debugger while the focus is in the
# terminal, and the full-screen toggle gives the terminal the whole column back.
#
# Usage: term_band_rows.sh app-debug.apk outdir
#
# WHAT THESE ROWS ASSERT, AND WHY IT IS NOT A SCREENSHOT. The app logs its own geometry: `layout ... land=1 term=1
# band=<dp> full=<0|1>`. A band that does not compose, a band with no room, and a toggle that does not take effect each
# change that line, so the geometry rows read the app's own numbers. The editor's presence and the status line are read
# from the uiautomator dump, which is what a person would see; the debugger row reads the app's `keymap run=` and
# `debug.pdb` lines, which is the only evidence that Ctrl+F5 left the terminal.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-tb-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/row_window.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"
. "$(dirname "$0")/lib/doc_open.inc.sh"
# NO ready.inc.sh HERE, AND THAT IS THE FIX RATHER THAN A MISSING LINE. Its fresh() is the only thing this driver would
# take from it, and this driver does not call fresh(): it opens a document through doc_open_file and types its marker
# itself. Sourcing it pulled in a closure that calls ctrl(), txt(), texts(), tapt() and status() - five functions each row
# defines for itself, which this one does not - so the lib closure check found five undefined calls in a library this
# script never used. Removing the source is smaller and truer than defining five functions to satisfy it.
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

# KEYS BY NAME. A keycode written as a number is a key nobody can read and a wrong one does not fail - 135 and 133 are one
# digit apart and F5 and F1 are a whole test apart. The names are the same ones the other rows use.
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# The three senders this row uses, resolving each key through the one map. The private copy this file carried
# sent F9 as 138 and F11 as 140 where Android has 139 and 141, so its F9 row pressed F8 and its F11 row
# pressed F10 - a wrong key that did not fail. keycode_checked exits 2 naming a key it cannot resolve.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep "${2:-2}"; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep "${2:-2}"; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep "${2:-2}"; }
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
layout() { grep -o 'layout [^"]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
alive() { $ADB shell pidof $PKG >/dev/null; }
# THE EMITTERS ARE THE SHARED ONES, NOT A COPY. res and resn are lib/row_cells.inc.sh's and lib/rows.inc.sh's: a private
# copy is a second place for the ROW_EXPECT_DEAD exemption, the INPUT_REFUSED_WHY guard and the freshness guard to fall out
# of - which is exactly what happened when this row first shipped, and the plain-copies budget says a new copy costs a
# reviewed line. rows.inc.sh's resn takes both the 3-argument and the 4-argument form, so the call sites here are unchanged.
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"

# --- preconditions ----------------------------------------------------------------------------------------------------
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1
sleep 2
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
# THE FIXTURE IS PLANTED HERE, BECAUSE doc_open_file DOES NOT PLANT IT. Its header said it pushed a fixture under
# /sdcard/Download and its body only tests that one is there, so this driver opened a file it never put on the device: on
# 2026-12-26 all seven band rows abstained with "the fixture /sdcard/Download/kp_band.txt is not on the device, so there
# is nothing to open" - a sentence that reads like a fact about the product and is a fact about this script. Every other
# opener in this tree pushes what it opens (qa_touch, r15a_rows, preview_scale, doc_intent_rows, anr_stall_cell); this
# was the one that did not.
# THE FIXTURE CARRIES NO MARKER. The rows type 'bandmark' into the editor, and a dump that finds it has to have got it
# from the keystrokes rather than from the file - so the file holds lines and nothing else.
BAND_FIX=/tmp/kp_band.txt
{ for i in $(seq 1 40); do echo "band line $i"; done; } > "$BAND_FIX"
# THE TWO FAILURES ARE TWO FACTS AND THE CELL SAYS WHICH. A fixture that never reached the device is this script's
# premise missing; a fixture that is there and a document that never opened is the app not reaching the editor. The rows
# abstain either way - doc_open_file's contract says a failed premise must never become a product verdict - and a reader
# can tell from the cell which of the two to go and fix.
BAND_WHY=""
if ! $ADB push "$BAND_FIX" /sdcard/Download/kp_band.txt > "$OUT/band-push.txt" 2>&1; then
  BAND_WHY="the fixture was never planted: pushing $BAND_FIX to /sdcard/Download/kp_band.txt failed ($(tail -1 "$OUT/band-push.txt" 2>/dev/null)), so there was nothing to open and no row here measured the band"
elif ! doc_open_file kp_band.txt; then
  BAND_WHY="the fixture is on the device and the document never opened (${DOC_OPEN_WHY:-doc_open_file gave no reason}), so the editor beside the band was never on screen and no row here can judge the layout"
fi
if [ -n "$BAND_WHY" ]; then
  for id in TERM-BAND-GEOMETRY TERM-BAND-EDITOR TERM-BAND-STATUS TERM-BAND-DEBUGKEY TERM-BAND-DEBUGKEY-FULL TERM-BAND-FULL TERM-BAND-IME TERM-BAND-DRAWER; do
    resn "$id" "the terminal band in landscape" "$BAND_WHY"
  done
  adb shell settings put system accelerometer_rotation 1
  echo "term_band_rows: stopped, see $OUT/results.md"; exit 2
fi
sleep 2
$ADB shell input text 'bandmark'; sleep 1
# Ctrl+J opens the terminal panel (view.toggleTerminal).
ctrl j 2

L=$(layout)
if ! printf '%s' "$L" | grep -q 'band='; then
  WHY="the layout line has no band= field (${L:-no layout line at all}), so this build cannot say whether a band was composed - either it predates the band or the keymap layer never loaded"
  for id in TERM-BAND-GEOMETRY TERM-BAND-EDITOR TERM-BAND-STATUS TERM-BAND-DEBUGKEY TERM-BAND-DEBUGKEY-FULL TERM-BAND-FULL TERM-BAND-IME TERM-BAND-DRAWER; do
    resn "$id" "the terminal band in landscape" "$WHY"
  done
  exit 0
fi
if ! printf '%s' "$L" | grep -q 'land=1'; then
  WHY="the window is not landscape (${L}), so the band - which exists only in landscape - cannot be measured; the rotation did not take"
  for id in TERM-BAND-GEOMETRY TERM-BAND-EDITOR TERM-BAND-STATUS TERM-BAND-DEBUGKEY TERM-BAND-DEBUGKEY-FULL TERM-BAND-FULL TERM-BAND-IME TERM-BAND-DRAWER; do
    resn "$id" "the terminal band in landscape" "$WHY"
  done
  exit 0
fi
if ! printf '%s' "$L" | grep -q 'term=1'; then
  WHY="the terminal is not open (${L}), so there is nothing to band; Ctrl+J did not open it"
  for id in TERM-BAND-GEOMETRY TERM-BAND-EDITOR TERM-BAND-STATUS TERM-BAND-DEBUGKEY TERM-BAND-DEBUGKEY-FULL TERM-BAND-FULL TERM-BAND-IME TERM-BAND-DRAWER; do
    resn "$id" "the terminal band in landscape" "$WHY"
  done
  exit 0
fi

# --- TERM-BAND-GEOMETRY: the band is composed, with room, and not full-screen ------------------------------------------
BAND=$(printf '%s' "$L" | sed -n 's/.* band=\([0-9]*\).*/\1/p')
FULL=$(printf '%s' "$L" | sed -n 's/.* full=\([0-9]*\).*/\1/p')
if [ "${BAND:-0}" -gt 0 ] && [ "${FULL:-1}" = 0 ]; then
  res TERM-BAND-GEOMETRY "landscape with the terminal open composes a band and keeps the editor" 1 "layout: $L - band=${BAND}dp, full=0, term=1"
else
  res TERM-BAND-GEOMETRY "landscape with the terminal open composes a band and keeps the editor" 0 "layout: $L - expected band>0 and full=0; a band of 0 means the window had no room for both panes, which on this window is the defect this row exists for"
fi

# --- TERM-BAND-EDITOR: the document is on screen beside the band -------------------------------------------------------
SCREEN=$(dump band)
if printf '%s' "$SCREEN" | grep -q 'bandmark'; then
  res TERM-BAND-EDITOR "the editor is on screen with the terminal band" 1 "the document's own text node (bandmark) is in the dump while term=1 and band=${BAND}"
else
  res TERM-BAND-EDITOR "the editor is on screen with the terminal band" 0 "no text node carrying the document's text while term=1 band=${BAND}: the terminal still owns the column, so the band is not composing the editor"
fi

# --- TERM-BAND-STATUS: the status line survives the band ---------------------------------------------------------------
if printf '%s' "$SCREEN" | grep -qE 'Ln [0-9]+, Col [0-9]+'; then
  res TERM-BAND-STATUS "the status line is on screen with the band up" 1 "the status line's cursor reading is in the dump beside the band, so the editor is the primary pane and says so"
else
  res TERM-BAND-STATUS "the status line is on screen with the band up" 0 "no 'Ln n, Col n' node while band=${BAND}: the status line is still being suppressed because a terminal exists"
fi

# --- TERM-BAND-DEBUGKEY: Ctrl+F5 reaches the debugger from the terminal ------------------------------------------------------
# THE RULE THIS ROW JUDGES IS ABOUT THE SURFACE, NOT THE LAYOUT. Whether a debug key reaches the app depends on which pane
# owns the chord, and the band was never the reason it should: it was only the layout the whitelist was first tested in.
# The product moved to that rule deliberately - the same five keys answer from a full-screen terminal - and the second leg
# below is the half that proves it. So band= and full= stay in this row's evidence because a reader needs to know what the
# window looked like, and they must not come back as a condition: a row that required band>0 here would go red for a layout
# the app no longer cares about, and would hide the case that matters.
$ADB logcat -c; sleep 1
ctrl f5 3
RAN=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
PDB=$(grep -o 'debug.pdb [a-z]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
# THE SESSION MOVES THE FOCUS INTO THE TERMINAL, SO THE THREE DEBUG KEYS ARE PRESSED AFTER IT STARTS. Measured on d9009139:
# Ctrl+F5 started pdb and then two F9 presses logged `result=none` with no `bp line=` at all, because the session had put the
# focus in the terminal - the whitelist covered F5 and stopped there. These two presses prove the key left the terminal route
# and reached its command; whether the breakpoint lands is the bp rows' question, not this one's.
key f9 2
RAN9=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
key f11 2
RAN11=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
if printf '%s' "$RAN" | grep -q 'run=debug.start' && printf '%s' "$RAN9" | grep -q 'run=debug.toggleBreakpoint' && printf '%s' "$RAN11" | grep -q 'run=debug.step'; then
  res TERM-BAND-DEBUGKEY "the debug keys reach the app with the focus in the terminal" 1 "from the band (band=${BAND}, full=0 - the geometry is quoted as information, not as the condition this row tests): Ctrl+F5 gave keymap run=debug.start (${PDB:-no debug.pdb line yet}), F9 gave run=debug.toggleBreakpoint and F11 gave run=debug.step - all three left the terminal route instead of being swallowed"
else
  res TERM-BAND-DEBUGKEY "the debug keys reach the app with the focus in the terminal" 0 "from the band (band=${BAND}, full=0, quoted as information): Ctrl+F5 last keymap line ${RAN:-none}, F9 ${RAN9:-none}, F11 ${RAN11:-none} - expected run=debug.start, run=debug.toggleBreakpoint and run=debug.step; a key whose last line is result=none never reached its command"
fi

# --- TERM-BAND-FULL: the toggle gives the terminal the whole column back ------------------------------------------------
cshift p 1   # Ctrl+Shift+P: the command palette
$ADB shell input text 'Terminal%sFull'; sleep 1
key enter 2   # Enter
# THE PALETTE LEAVES THE KEYBOARD UP, AND A SQUEEZED WINDOW HIDES THE TERMINAL BY DESIGN. Measured on d9009139: running the
# toggle from the palette gave `term=0 band=0 full=1` with the editor still on screen, which is the squeezed state - IME up,
# focus in the palette, so Squeeze.squeezed is true and showTerm is false whatever the toggle did. Reading the layout there
# charges the toggle with a defect it does not have. One Back closes the keyboard, and the squeeze field is quoted in every
# evidence cell so a squeezed reading can never be mistaken for a toggle that did nothing.
key back 3   # Back: close the palette's keyboard
L2=$(layout)
BAND2=$(printf '%s' "$L2" | sed -n 's/.* band=\([0-9]*\).*/\1/p')
FULL2=$(printf '%s' "$L2" | sed -n 's/.* full=\([0-9]*\).*/\1/p')
SQ2=$(printf '%s' "$L2" | sed -n 's/.* squeeze=\([0-9]*\).*/\1/p')
SCREEN2=$(dump bandfull)
if [ "${SQ2:-1}" != 0 ]; then
  resn TERM-BAND-FULL "the full-screen toggle gives the terminal the whole column" \
    "the layout after the toggle still reads squeeze=${SQ2:-?} (${L2}), so the keyboard was up and the terminal was hidden by the squeeze rule rather than by the toggle - this reading cannot answer the question"
elif [ "${BAND2:-1}" = 0 ] && [ "${FULL2:-0}" = 1 ] && ! printf '%s' "$SCREEN2" | grep -q 'bandmark'; then
  res TERM-BAND-FULL "the full-screen toggle gives the terminal the whole column" 1 "layout after the toggle: $L2 - squeeze=0 band=0 full=1 and the document's text node is gone, which is the pre-band behaviour on demand"
else
  res TERM-BAND-FULL "the full-screen toggle gives the terminal the whole column" 0 "layout after the toggle: $L2 - expected squeeze=0 band=0 full=1 with no editor node; got band=${BAND2:-?} full=${FULL2:-?}$(printf '%s' "$SCREEN2" | grep -q 'bandmark' && echo ' and the editor node is still there')"
fi

# --- TERM-BAND-IME: the keyboard removes room, and the band comes back when it goes -----------------------------------
# THE RETURN LEG IS THE HALF THAT FAILS. A layout line written when the band composes will look right on the way in and
# stale on the way out, so this row reads the line before the keyboard opens, after it opens, and after it closes, and it
# compares the third with the first rather than accepting any band at all.
BEFORE=$BAND
$ADB shell input tap 400 300; sleep 3        # a tap on the pane raises the IME in landscape
LIME=$(layout)
BAND_IME=$(printf '%s' "$LIME" | sed -n 's/.* band=\([0-9]*\).*/\1/p')
key back 3   # BACK closes the IME
LRET=$(layout)
BAND_RET=$(printf '%s' "$LRET" | sed -n 's/.* band=\([0-9]*\).*/\1/p')
if [ "${BAND_IME:-$BEFORE}" = "$BEFORE" ] && [ "${BAND_RET:-x}" = "$BEFORE" ]; then
  resn TERM-BAND-IME "the band shrinks while the keyboard takes room and returns when it closes" \
    "the band read ${BEFORE}dp before the keyboard, ${BAND_IME:-?}dp after the tap and ${BAND_RET:-?}dp after BACK - it never changed, so the keyboard did not open in this state and the row has nothing to measure (last layout: ${LIME})"
elif [ "${BAND_IME:-$BEFORE}" -lt "$BEFORE" ] && [ "${BAND_RET:-x}" = "$BEFORE" ]; then
  res TERM-BAND-IME "the band shrinks while the keyboard takes room and returns when it closes" 1 "band ${BEFORE}dp -> ${BAND_IME}dp with the keyboard up -> ${BAND_RET}dp after it closed, so the band is measured against the room the column has and the return leg is not stale"
else
  res TERM-BAND-IME "the band shrinks while the keyboard takes room and returns when it closes" 0 "band ${BEFORE}dp before, ${BAND_IME:-?}dp with the keyboard up, ${BAND_RET:-?}dp after it closed - expected it to fall with the keyboard and return to ${BEFORE}dp; a value that only goes one way is a layout line written on the way in and never again"
fi

# --- TERM-BAND-DRAWER: the floating sidebar is not pushed below the terminal in a narrow window ----------------------
# THE PRECONDITION IS THE POINT. The drawer only floats under 600dp wide, and only there does DrawerTop use the terminal
# chrome; a window that is not that narrow cannot answer this question, so it is a NO-SIGNAL rather than a pass.
W=${L##*w=}; W=${W%% *}
if [ -z "${W:-}" ] || ! printf '%s' "$W" | grep -qE '^[0-9]+$'; then
  # THE REFUSAL NAMES THE WIDTH IT MEASURED, so a reader can tell a row that never ran from a row that ran and found
  # nothing. An unreadable width is the first of those, and it is its own sentence rather than a threshold.
  resn TERM-BAND-DRAWER "the floating sidebar sits above the terminal, not below it" \
    "the layout line carried no readable width (${L}), so this row cannot say whether the window is narrow enough for the sidebar to float - it will not guess at the threshold"
elif [ "$W" -ge 600 ]; then
  resn TERM-BAND-DRAWER "the floating sidebar sits above the terminal, not below it" \
    "the window is ${W}dp wide, so the sidebar is docked beside the editor and DrawerTop's terminal term is never used - this row needs a window under 600dp wide (portrait on a phone, or a small landscape) to have anything to measure"
else
  ctrl b 2   # Ctrl+B: the sidebar
  cshift e 2   # Ctrl+Shift+E: the explorer, so the panel has a header
  D=$(dump banddrawer)
  # The sidebar's own header text and the terminal's header text, with the top of each node's bounds.
  SIDE_TOP=$(printf '%s' "$D" | grep -o 'text="Files"[^>]*bounds="\[[0-9]*,[0-9]*\]' | head -1 | sed -n 's/.*bounds="\[[0-9]*, *\([0-9]*\)\].*/\1/p')
  TERM_TOP=$(printf '%s' "$D" | grep -o 'text="Terminal [0-9]*/[0-9]*[^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]' | head -1 | sed -n 's/.*bounds="\[[0-9]*, *\([0-9]*\)\].*/\1/p')
  if [ -z "${SIDE_TOP:-}" ] || [ -z "${TERM_TOP:-}" ]; then
    resn TERM-BAND-DRAWER "the floating sidebar sits above the terminal, not below it" \
      "the dump carried no sidebar header (${SIDE_TOP:-none}) or no terminal header (${TERM_TOP:-none}), so the two positions cannot be compared - a row that cannot read both tops will not guess"
  elif [ "$SIDE_TOP" -lt "$TERM_TOP" ]; then
    res TERM-BAND-DRAWER "the floating sidebar sits above the terminal, not below it" 1 "sidebar header top=${SIDE_TOP}px is above the terminal header top=${TERM_TOP}px, so DrawerTop did not push the drawer below the terminal it shares the column with"
  else
    res TERM-BAND-DRAWER "the floating sidebar sits above the terminal, not below it" 0 "sidebar header top=${SIDE_TOP}px is at or below the terminal header top=${TERM_TOP}px: the drawer was placed below the terminal, which is what DrawerTop does when it is handed the terminal's bottom instead of its top"
  fi
fi

# --- TERM-BAND-DEBUGKEY-FULL: the same three keys, with the terminal owning the whole column ---------------------------
# THE SECOND LEG OF THE RULE ABOVE, AND THE ONE THE PRODUCT CHANGE IS ABOUT. The band leg passing proves nothing about this
# one: before the change the five debug keys answered only while the band was up, so a full-screen terminal swallowed them.
# This row puts the terminal in exactly that state - the toggle the FULL row already proved - and asks the same three keys
# for the same three answers. It sits at the end of the script because it leaves the terminal full-screen, and a state
# change that late cannot reach a row that has already written its verdict.
ctrl b 1   # the drawer row above left the sidebar open
cshift p 1   # the command palette
$ADB shell input text 'Terminal%sFull'; sleep 1
key enter 2
key back 3   # Back closes the palette's keyboard
LF=$(layout)
BANDF=$(printf '%s' "$LF" | sed -n 's/.* band=\([0-9]*\).*/\1/p')
FULLF=$(printf '%s' "$LF" | sed -n 's/.* full=\([0-9]*\).*/\1/p')
SQF=$(printf '%s' "$LF" | sed -n 's/.* squeeze=\([0-9]*\).*/\1/p')
if [ "${SQF:-1}" != 0 ] || [ "${FULLF:-0}" != 1 ]; then
  resn TERM-BAND-DEBUGKEY-FULL "the debug keys reach the app from a full-screen terminal too" \
    "the layout after the toggle reads squeeze=${SQF:-?} full=${FULLF:-?} band=${BANDF:-?} (${LF}), so the terminal does not own the column and this row has nothing to measure - a keyboard that was still up would hide the terminal for a reason that is not the toggle"
else
  $ADB logcat -c; sleep 1
  ctrl f5 3
  GF1=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  key f9 2
  GF2=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  key f11 2
  GF3=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  if printf '%s' "$GF1" | grep -q 'run=debug.start' && printf '%s' "$GF2" | grep -q 'run=debug.toggleBreakpoint' && printf '%s' "$GF3" | grep -q 'run=debug.step'; then
    res TERM-BAND-DEBUGKEY-FULL "the debug keys reach the app from a full-screen terminal too" 1 "with the terminal full-screen (band=${BANDF:-0}, full=${FULLF:-1}): Ctrl+F5 gave keymap run=debug.start, F9 gave run=debug.toggleBreakpoint and F11 gave run=debug.step - the same three answers the band leg got, so the route is decided by which pane owns the chord and not by how the terminal is docked"
  else
    res TERM-BAND-DEBUGKEY-FULL "the debug keys reach the app from a full-screen terminal too" 0 "with the terminal full-screen (band=${BANDF:-0}, full=${FULLF:-1}): Ctrl+F5 last keymap line ${GF1:-none}, F9 ${GF2:-none}, F11 ${GF3:-none} - expected run=debug.start, run=debug.toggleBreakpoint and run=debug.step. A swallowed key here is the pre-change behaviour: the whitelist answered only while the band was up"
  fi
fi

adb shell settings put system accelerometer_rotation 1
echo "term_band_rows: done, see $OUT/results.md"
