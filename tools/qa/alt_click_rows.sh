#!/usr/bin/env bash
# KeyPort ALT-CLICK-CARET row: Alt+Click toggles a caret on the same line (features/main 7622f097; report 2026-12-26-7622f097).
# Usage: alt_click_rows.sh app-debug.apk out-dir
#
# WHY THIS IS INSTRUMENTED AND NOT AN adb TAP. KpEditor.onTouchEvent (KpEditor.kt:958) takes an Alt+Click only when the
# MotionEvent's metaState carries META_ALT_ON. `adb shell input` sends a keyevent's down and up together and its `tap`
# builds a MotionEvent with metaState 0, so a tap injected from adb never reaches the Alt+Click branch. The row therefore
# runs the androidTest class AltClickCaretAndroidTest through `am instrument`, the same shape ime_overlay_rows.sh uses
# for OverlayImeTest: a real KpEditor on the device, MotionEvents with META_ALT_ON dispatched through
# ed.dispatchTouchEvent, and the verdict printed by the instrumentation.
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
provenance_or_abstain || exit 2
. "$(dirname "$0")/lib/anr.inc.sh"
anr_suppress "$OUT" alt-click || true
TESTAPK=""
for c in "$(dirname "$APK")/app-debug-androidTest.apk" "$(dirname "$APK")/androidTest/debug/app-debug-androidTest.apk"; do
  [ -f "$c" ] && { TESTAPK=$c; break; }
done
if [ -z "$TESTAPK" ]; then
  _c=$(find "$(dirname "$APK")/.." -name 'app-debug-androidTest.apk' 2>/dev/null)
  _n=$(printf '%s\n' "$_c" | grep -c .)
  if [ "$_n" = 1 ]; then TESTAPK=$_c; fi
fi
row() { # id feature result evidence
  printf '| %s | %s | %s | %s |\n' "$1" "$2" "$3" "$4" >> "$OUT/results.md"; echo "$1 $3 $4"
}
FEAT="Alt+Click toggles a caret on the same line: a second Alt+Click adds a caret that types with the primary, Alt+Click on the only caret refuses with 'the last caret stays', inside a selection refuses with 'the click is inside a selection', an Alt drag toggles no caret, and inside a wrapped row the caret lands under the finger"
WRAPFEAT="Alt+Click inside a wrapped visual row places the caret at the character under the finger (word wrap on, a long logical line laid out on several rows), not at the start of the logical line (report 2026-12-27-524622f7, ALT-CLICK-CARET-WRAP)"
if [ -z "$TESTAPK" ]; then
  row ALT-CLICK-CARET "$FEAT" NO-SIGNAL "NO-SIGNAL: the androidTest APK (app-debug-androidTest.apk) was not found beside $APK, so AltClickCaretAndroidTest could not be installed and the gesture was not exercised"
  row ALT-CLICK-CARET-WRAP "$WRAPFEAT" NO-SIGNAL "NO-SIGNAL: the androidTest APK (app-debug-androidTest.apk) was not found beside $APK, so AltClickCaretAndroidTest#altClickInAWrappedRowPlacesTheCaretUnderTheFinger could not be installed"
  cat "$OUT/results.md"; exit 0
fi
$ADB install -r -t "$APK" >/dev/null 2>&1 || { row ALT-CLICK-CARET "$FEAT" FAIL "the debug APK would not install ($APK)"; row ALT-CLICK-CARET-WRAP "$WRAPFEAT" NO-SIGNAL "not run: the debug APK would not install"; cat "$OUT/results.md"; exit 1; }
$ADB install -r -t "$TESTAPK" >/dev/null 2>&1 || { row ALT-CLICK-CARET "$FEAT" FAIL "the androidTest APK would not install ($TESTAPK)"; row ALT-CLICK-CARET-WRAP "$WRAPFEAT" NO-SIGNAL "not run: the androidTest APK would not install"; cat "$OUT/results.md"; exit 1; }
RUNNER="$PKG.test/androidx.test.runner.AndroidJUnitRunner"
$ADB shell am instrument -w -r -e class app.keyport.ide.AltClickCaretAndroidTest "$RUNNER" > "$OUT/instrument.txt" 2>&1
if grep -q '^OK (' "$OUT/instrument.txt"; then
  row ALT-CLICK-CARET "$FEAT" PASS "instrument.txt: $(grep -m1 '^OK (' "$OUT/instrument.txt") - AltClickCaretAndroidTest (5 tests: add+type, only-caret refusal, inside-selection refusal, drag toggles nothing, wrapped-row Alt+Click)"
elif grep -q 'FAILURES' "$OUT/instrument.txt"; then
  row ALT-CLICK-CARET "$FEAT" FAIL "instrument.txt: $(grep -m1 -E '^There (was|were) [0-9]+ failure' "$OUT/instrument.txt"); $(grep -m1 '^FAILURES' "$OUT/instrument.txt")"
else
  row ALT-CLICK-CARET "$FEAT" NO-SIGNAL "NO-SIGNAL: the instrumentation produced neither 'OK (' nor 'FAILURES' (instrument.txt: $(head -c 300 "$OUT/instrument.txt" | tr '\n' ' ')) - the run did not reach the test"
fi
# the wrapped-row case on its own, so the wrap leg has its own row id and its own verdict
$ADB shell am instrument -w -r -e class app.keyport.ide.AltClickCaretAndroidTest#altClickInAWrappedRowPlacesTheCaretUnderTheFinger "$RUNNER" > "$OUT/instrument-wrap.txt" 2>&1
if grep -q '^OK (' "$OUT/instrument-wrap.txt"; then
  row ALT-CLICK-CARET-WRAP "$WRAPFEAT" PASS "instrument-wrap.txt: $(grep -m1 '^OK (' "$OUT/instrument-wrap.txt") - AltClickCaretAndroidTest#altClickInAWrappedRowPlacesTheCaretUnderTheFinger (word wrap on, caret lands under the finger, not at the start of the logical line)"
elif grep -q 'FAILURES' "$OUT/instrument-wrap.txt"; then
  row ALT-CLICK-CARET-WRAP "$WRAPFEAT" FAIL "instrument-wrap.txt: $(grep -m1 -E '^There (was|were) [0-9]+ failure' "$OUT/instrument-wrap.txt"); $(grep -m1 '^FAILURES' "$OUT/instrument-wrap.txt")"
else
  row ALT-CLICK-CARET-WRAP "$WRAPFEAT" NO-SIGNAL "NO-SIGNAL: the wrap instrumentation produced neither 'OK (' nor 'FAILURES' (instrument-wrap.txt: $(head -c 300 "$OUT/instrument-wrap.txt" | tr '\n' ' ')) - the run did not reach the test"
fi
cat "$OUT/results.md"
