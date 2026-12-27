#!/usr/bin/env bash
# KeyPort overlay-IME rows: does an IME commit reach the shell while the Settings overlay is open?
# Usage: ime_overlay_rows.sh app-debug.apk out-dir
#
# WHY THIS IS INSTRUMENTED AND NOT A DEVICE ROW. The guard is `ownsFocus()` inside TerminalPane.typeText, which is only
# called from the pane's InputConnection.commitText. `adb shell input text` injects KeyEvents through dispatchKeyEvent,
# so a tap-and-type row never calls it; the overlay consumes those keys and a build with the guard deleted came back
# green on both PTY13 rows. Tapping the soft keyboard's own keys does not work either: the uiautomator dump carries the
# app window only (measured: windows in dump: package="app.keyport.ide", keyboard up), so the keys have no coordinates.
# Both attempts reported NO-SIGNAL naming that precondition, which is why PTY13's tap rows are gone and this script
# runs OverlayImeTest instead.
#
# THE DIALOG THIS ROW KEPT FAILING ON. It starts the app through `am instrument`, not `am start`, so anr_setup_check.py's
# rule never saw it and it never sourced lib/anr.inc.sh. On a043d15/build 48022492906 it failed twice in a row - run
# 48023401164 in the gate and run 48025569748 solo - with one message: the accessibility root was `android` and the
# labels were the launcher's ANR dialog ("Pixel Launcher isn't responding", Wait, Close app), so the palette's Settings
# row was never in the tree the test read and neither branch of the guard was measured. That dialog was not raised by
# this run: the runner loads the default_boot snapshot on every job and the run's logcat carries no ANR line, so it was
# already on screen before the test started. The shared helper dismisses it before the instrumentation and writes what
# it saw to anr.txt.
#
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
# A ROW THAT CANNOT CHOOSE ITS APK HAS NOT MEASURED ANYTHING. Both resolutions below used to take the first file the
# filesystem offered, so an artifact tree holding two app-debug.apk had one of them installed and measured with nothing in
# the row to say which. The refusal is a row and not an exit: the run reached a real question it cannot answer, which is
# what NO-SIGNAL is for, and the evidence names every candidate so a reader can see the choice that was not made.
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
alive() { adb shell pidof "$PKG" >/dev/null; }   # row_cells.inc.sh's guard reads a dead app as dead
refuse_pick() { # <feature> <evidence>
  printf '| IM-OVERLAY | %s | MANUAL | NO-SIGNAL: %s |\n' "$1" "$2" >> "$OUT/results.md"
  echo "IM-OVERLAY MANUAL NO-SIGNAL: $2"
  exit 0
}
# The artifact has been seen both flat (app-debug.apk) and nested (debug/app-debug.apk), so resolve whichever is there.
if [ ! -f "$APK" ]; then
  _c=$(find "$(dirname "$APK")" -name 'app-debug.apk' 2>/dev/null)
  _n=$(printf '%s\n' "$_c" | grep -c .)
  if [ "$_n" -gt 1 ]; then
    refuse_pick "the debug APK this row installs" "$_n app-debug.apk are under $(dirname "$APK") and this row will not guess which binary to measure: $(printf '%s ' $_c)"
  fi
  if [ "$_n" = 1 ]; then APK=$_c; fi
fi
# The build artifact keeps its directory layout (debug/app-debug.apk, androidTest/debug/app-debug-androidTest.apk), and the
# job flattens only the debug APK, so the test APK is looked for where the artifact actually puts it.
TESTAPK=""
for c in "$(dirname "$APK")/app-debug-androidTest.apk" "$(dirname "$APK")/androidTest/debug/app-debug-androidTest.apk" "$(dirname "$APK")/../androidTest/debug/app-debug-androidTest.apk"; do
  [ -f "$c" ] && { TESTAPK=$c; break; }
done
if [ -z "$TESTAPK" ]; then
  _c=$(find "$(dirname "$APK")/.." -name 'app-debug-androidTest.apk' 2>/dev/null)
  _n=$(printf '%s\n' "$_c" | grep -c .)
  if [ "$_n" -gt 1 ]; then
    refuse_pick "the androidTest APK this row installs" "$_n app-debug-androidTest.apk are under $(dirname "$APK")/.. and this row will not guess which test binary to install: $(printf '%s ' $_c)"
  fi
  if [ "$_n" = 1 ]; then TESTAPK=$_c; fi
fi
adb wait-for-device
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(dirname "$0")/lib/dump.inc.sh"   # DUMP_REASON: row_cells.inc.sh reads the reason dump() left behind, so the lib that assigns it is sourced here too
# FRESH_FAILED IS DECLARED EMPTY HERE AND THAT IS THE READING, NOT A MISSING ONE. lib/row_cells.inc.sh turns a non-empty
# FRESH_FAILED into a NO-SIGNAL row, and lib/ready.inc.sh sets it when fresh() exhausts its wait. This file kept its own
# fresh() when kp-178 moved the shared one, so nothing here sets it, and the guard is -n: empty means the cold start did
# not fail, which is what this file's own fresh() has always meant. It disappears when this file converts.
FRESH_FAILED=""
row() { # id feature verdict evidence
  # THE APP UNDER TEST DYING IS A FINDING, NOT A NOTE. This was the only gate member with no crash guard at all: it wrote
  # its row with no question about the process, so an ANR or a fatal in KeyPort during the instrumentation was invisible
  # and the row still reported whatever the test printed. The shared reader (lib/anr.inc.sh) is asked here, over the
  # window the emitter closed after the previous row, and a crash turns the row into FAIL with the time it happened.
  if [ "$3" != FAIL ] && crashed "${ROWLOG:-}"; then
    set -- "$1" "$2" FAIL "$4 (the app under test died in this row's window: crash at ${CRASH_AT:-unknown}, window began at ${WIN_AT:-unknown})"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL
  echo "| $i | $f | $3 | $e |" >> "$OUT/results.md"; echo "$1 $3 $4"; row_window_close; }
if [ ! -f "$TESTAPK" ]; then
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell" MANUAL \
    "NO-SIGNAL: $TESTAPK is not beside $APK, so the instrumented test could not be installed; the guard was not exercised"
  exit 0
fi
adb install -r -t "$APK" >/dev/null 2>&1 || { row IM-OVERLAY "instrumented overlay-IME test" FAIL "the debug APK would not install"; exit 1; }
adb install -r -t "$TESTAPK" >/dev/null 2>&1 || { row IM-OVERLAY "instrumented overlay-IME test" FAIL "the androidTest APK would not install"; exit 1; }
adb shell pm clear "$PKG" >/dev/null 2>&1
# THE SETUP DISMISSAL IS THE WHOLE COVERAGE THIS ROW CLAIMS, and it is stated that narrowly on purpose. It runs before the
# instrumentation. There is no watcher while the test runs: the instrumentation holds the UiAutomation and a second
# uiautomator reader would take it away from the test, and a dumpsys-based watcher was never observed dismissing anything
# on a device, so describing it as covering the test's own dump would be a claim nobody exercised. What covers that case
# instead is the dump check below: when the screen the test judged is still a system dialog, the row is NO-SIGNAL with
# that tree, never FAIL and never PASS.
. "$(dirname "$0")/lib/anr.inc.sh"
anr_suppress "$OUT" ime-overlay || true
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
adb shell am instrument -w -r -e class app.keyport.ide.OverlayImeTest "$PKG.test/androidx.test.runner.AndroidJUnitRunner" > "$OUT/instrument.txt" 2>&1
kill $LCPID 2>/dev/null
# WHAT THE ROW'S EVIDENCE CARRIES ABOUT DIALOGS. anr.txt lands in the artifact whether or not anything was dismissed, so a
# green row says what it saw instead of staying silent about it.
ANR_EV=""
[ -s "$OUT/anr.txt" ] && ANR_EV="; anr.txt: $(tr '\n' ' ' < "$OUT/anr.txt" | cut -c1-400)"
# The test carries both halves: OVERLAY (file absent while Settings is open) and CONTROL (same commit, file present).
# A build where typing does nothing cannot pass it, and deleting the overlay flag from ownsFocus reds it on OVERLAY.
# NO SUBJECT IS NOT A FAILURE. The test prints KEYPORT-NO-SIGNAL when the Settings overlay never opened (the palette
# carried no Settings row, or it opened with focus elsewhere), because then the commits would be dropped by the focus
# term and nothing about the guard was measured. Run 47963927077 read that as a product red; this row now says what
# happened instead of implying the guard failed.
if grep -q 'KEYPORT-NO-SIGNAL' "$OUT/instrument.txt"; then
  WHY=$(grep -m1 'KEYPORT-NO-SIGNAL' "$OUT/instrument.txt" | sed 's/.*KEYPORT-NO-SIGNAL: //' | cut -c1-400)
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" NO-SIGNAL \
    "not measured: the overlay never opened, so no commit could test the guard (${WHY:-no reason printed}); logcat-full.txt${ANR_EV}"
elif grep -q 'root=android' "$OUT/instrument.txt" && grep -q "isn't responding" "$OUT/instrument.txt"; then
  # THE DUMP IT JUDGED WAS A SYSTEM DIALOG, NOT THE APP - the state runs 48023401164 and 48025569748 were in. A row that
  # cannot see its subject is NO-SIGNAL, never FAIL and never PASS, and the tree it saw goes in the evidence so the
  # allowance can be audited. A dump that is KeyPort's own window still falls through to the FAIL branch below.
  SYS=$(grep -m1 'the palette carried no node mentioning Settings' "$OUT/instrument.txt" | sed 's/^[[:space:]]*//' | cut -c1-500)
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" NO-SIGNAL \
    "not measured: the dump the test judged was a system dialog, not the app (${SYS:-root=android}); instrument.txt${ANR_EV}"
elif grep -q '^OK (1 test)' "$OUT/instrument.txt"; then
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" PASS \
    "instrument.txt: OK (1 test); files /sdcard/Download/ovime_overlay.txt absent, ovime_control.txt present${ANR_EV}"
else
  # THE INSTRUMENT'S OWN SENTENCE, not the wrapper's. Three runs of this row reported "the runner reported no OK line"
  # in the aggregate while instrument.txt held the line that identified the dialog; the longest message line is the one
  # that carries the dump, and it is what the next reader needs in the artifact they already have.
  MSG=$(grep -E '^[A-Za-z][A-Za-z0-9_.]*(Failure|Error|Exception):' "$OUT/instrument.txt" | awk '{ if (length($0) > m) { m = length($0); s = $0 } } END { print s }' | cut -c1-500)
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" FAIL \
    "instrument.txt: ${MSG:-the runner reported no OK line and printed no message line}; logcat-full.txt${ANR_EV}"
fi
grep -E 'term: dropped|settings' "$OUT/logcat-full.txt" | tail -5 > "$OUT/ime-lines.txt" 2>/dev/null
exit 0
