#!/usr/bin/env bash
# Probe: what IMEs and subtypes exist on the emulator, and can a Gboard Arabic subtype be enabled from adb?
APK=$1; OUT=${2:-qa-out}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
{
echo '=== ime list -s ==='; adb shell ime list -s
echo '=== ime list -a ==='; adb shell ime list -a
echo '=== enabled_input_methods ==='; adb shell settings get secure enabled_input_methods
echo '=== default_input_method ==='; adb shell settings get secure default_input_method
echo '=== selected_input_method_subtype ==='; adb shell settings get secure selected_input_method_subtype
echo '=== dumpsys input_method (subtype lines) ==='
adb shell dumpsys input_method | grep -iE 'subtype|mEnabled|mCurrent|Arabic|locale' | head -60
echo '=== dumpsys input_method full ==='
adb shell dumpsys input_method
} > "$OUT/ime-probe.txt" 2>&1
# try the naive switch: enable Gboard with an Arabic subtype by hashcode (Arabic subtype hashcode used by Gboard/LatinIME is locale-derived; try enabling all subtypes with -1 then read back)
adb shell settings put secure selected_input_method_subtype -1 2>&1 >> "$OUT/ime-probe.txt"
sleep 1
echo '=== after subtype=-1 ===' >> "$OUT/ime-probe.txt"
adb shell settings get secure selected_input_method_subtype >> "$OUT/ime-probe.txt" 2>&1
adb shell dumpsys input_method | grep -iE 'mCurrentSubtype|subtype' | head -20 >> "$OUT/ime-probe.txt" 2>&1
echo "| ARKB-PROBE | IME/subtype discovery on emulator | MANUAL | see ime-probe.txt |" >> "$OUT/results.md"
echo done
