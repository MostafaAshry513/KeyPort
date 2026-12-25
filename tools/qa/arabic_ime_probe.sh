#!/usr/bin/env bash
# KeyPort Arabic-through-the-IME probe (R15 follow-up step). Answers one question on the runner: can a device row
# type Arabic through the soft keyboard at all, and which input method would carry it? Usage:
#   arabic_ime_probe.sh app-debug.apk outdir
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/dump.inc.sh"   # dump_to(): the certified dump for the two probe captures below
anr_suppress "$OUT" setup || true
adb wait-for-device
{
echo "# Arabic IME probe"
echo
echo "## enabled input methods"
adb shell settings get secure enabled_input_methods
echo
echo "## ime list -a -s"
adb shell ime list -a -s 2>&1 | head -40
echo
echo "## current method and subtypes"
adb shell dumpsys input_method 2>/dev/null | grep -E "mCurMethodId|mCurId=|mSelectedMethodId|mCurSubtype" | head -10
echo
echo "## gboard arabic subtype present?"
adb shell dumpsys input_method 2>/dev/null | grep -io "ar[-_][a-z]*" | sort | uniq -c | head -10
} > "$OUT/probe.txt" 2>&1
# install and open the app, focus the editor, then try adb input text with Latin (control) and Arabic
adb install -r -g "$APK" >/dev/null 2>&1
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8
adb shell input tap 400 600; sleep 2
adb shell input text "latin" >/dev/null 2>&1; sleep 2
dump_to p1-latin   # the certified dump, same file, with the retry and the freshness proof
adb shell input keyevent 67 67 67 67 67 >/dev/null 2>&1; sleep 1
adb shell input text "مرحبا" >/dev/null 2>&1; sleep 2
dump_to p2-arabic   # the certified dump, same file, with the retry and the freshness proof
adb exec-out screencap -p > "$OUT/probe-arabic.png"
adb shell dumpsys input_method 2>/dev/null | grep -E "mInputShown|mCurMethodId" | head -4 >> "$OUT/probe.txt"
echo "latin nodes: $(grep -o 'latin' "$OUT/p1-latin.xml" 2>/dev/null | wc -l)" >> "$OUT/probe.txt"
echo "arabic nodes: $(grep -o 'مرحبا' "$OUT/p2-arabic.xml" 2>/dev/null | wc -l)" >> "$OUT/probe.txt"
cat "$OUT/probe.txt"
