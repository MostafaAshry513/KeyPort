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
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
# The artifact has been seen both flat (app-debug.apk) and nested (debug/app-debug.apk), so resolve whichever is there.
if [ ! -f "$APK" ]; then ALT=$(find "$(dirname "$APK")" -name 'app-debug.apk' 2>/dev/null | head -1); [ -n "$ALT" ] && APK=$ALT; fi
# The build artifact keeps its directory layout (debug/app-debug.apk, androidTest/debug/app-debug-androidTest.apk), and the
# job flattens only the debug APK, so the test APK is looked for where the artifact actually puts it.
TESTAPK=""
for c in "$(dirname "$APK")/app-debug-androidTest.apk" "$(dirname "$APK")/androidTest/debug/app-debug-androidTest.apk" "$(dirname "$APK")/../androidTest/debug/app-debug-androidTest.apk"; do
  [ -f "$c" ] && { TESTAPK=$c; break; }
done
[ -z "$TESTAPK" ] && TESTAPK=$(find "$(dirname "$APK")/.." -name 'app-debug-androidTest.apk' 2>/dev/null | head -1)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
row() { echo "| $1 | $2 | $3 | $4 |" >> "$OUT/results.md"; echo "$1 $3 $4"; }
if [ ! -f "$TESTAPK" ]; then
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell" MANUAL \
    "NO-SIGNAL: $TESTAPK is not beside $APK, so the instrumented test could not be installed; the guard was not exercised"
  exit 0
fi
adb install -r -t "$APK" >/dev/null 2>&1 || { row IM-OVERLAY "instrumented overlay-IME test" FAIL "the debug APK would not install"; exit 1; }
adb install -r -t "$TESTAPK" >/dev/null 2>&1 || { row IM-OVERLAY "instrumented overlay-IME test" FAIL "the androidTest APK would not install"; exit 1; }
adb shell pm clear "$PKG" >/dev/null 2>&1
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
adb shell am instrument -w -r -e class app.keyport.ide.OverlayImeTest "$PKG.test/androidx.test.runner.AndroidJUnitRunner" > "$OUT/instrument.txt" 2>&1
kill $LCPID 2>/dev/null
# The test carries both halves: OVERLAY (file absent while Settings is open) and CONTROL (same commit, file present).
# A build where typing does nothing cannot pass it, and deleting the overlay flag from ownsFocus reds it on OVERLAY.
# NO SUBJECT IS NOT A FAILURE. The test prints KEYPORT-NO-SIGNAL when the Settings overlay never opened (the palette
# carried no Settings row, or it opened with focus elsewhere), because then the commits would be dropped by the focus
# term and nothing about the guard was measured. Run 47963927077 read that as a product red; this row now says what
# happened instead of implying the guard failed.
if grep -q 'KEYPORT-NO-SIGNAL' "$OUT/instrument.txt"; then
  WHY=$(grep -m1 'KEYPORT-NO-SIGNAL' "$OUT/instrument.txt" | sed 's/.*KEYPORT-NO-SIGNAL: //' | cut -c1-400)
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" NO-SIGNAL \
    "not measured: the overlay never opened, so no commit could test the guard (${WHY:-no reason printed}); logcat-full.txt"
elif grep -q '^OK (1 test)' "$OUT/instrument.txt"; then
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" PASS \
    "instrument.txt: OK (1 test); files /sdcard/Download/ovime_overlay.txt absent, ovime_control.txt present"
else
  MSG=$(grep -m1 -E 'junit.framework.AssertionFailedError|java.lang.AssertionError|AssertionError' -A2 "$OUT/instrument.txt" | tr '\n' ' ' | cut -c1-400)
  row IM-OVERLAY "an IME commit while the Settings overlay is open does not reach the shell, and the same commit with it closed does" FAIL \
    "instrument.txt: ${MSG:-the runner reported no OK line}; logcat-full.txt"
fi
grep -E 'term: dropped|settings' "$OUT/logcat-full.txt" | tail -5 > "$OUT/ime-lines.txt" 2>/dev/null
exit 0
