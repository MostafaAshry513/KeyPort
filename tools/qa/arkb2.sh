#!/usr/bin/env bash
# Discovery: drive Gboard settings to add an Arabic keyboard. Screenshots + uiautomator dumps at every step.
APK=$1; OUT=${2:-qa-out}; GB=com.google.android.inputmethod.latin
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
tapt() { # dump $1, tap center of first node matching ERE $2, echo result
  dump "$1"
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
best=None
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); best=((a[0]+a[2])//2,(a[1]+a[3])//2); break
if best:
    print(best[0],best[1]); sys.exit(0)
sys.exit(1)
PYX
}
tap() { local c; c=$(tapt "$1" "$2") && { adb shell input tap $c; echo "tapped $2 at $c"; sleep 2; } || echo "NOT FOUND: $2"; }
adb shell am start -n $GB/com.google.android.apps.inputmethod.latin.preference.SettingsActivity >/dev/null 2>&1
sleep 4; shot gb0; dump gb0
tap gb0l '^Languages$'
shot gb1; tap gb1d 'Add keyboard|ADD KEYBOARD|Add language'
shot gb2; dump gb2
# search path: some Gboard versions have a search icon on the add-language screen
tap gb2s 'Search'
sleep 1
adb shell 'input text Arabic'; sleep 2; shot gb3; dump gb3
tap gb3r 'Arabic'
sleep 1; shot gb4; dump gb4
tap gb4d 'Done|DONE'
sleep 1; shot gb5; dump gb5
echo "| ARKB-GB1 | Gboard add-Arabic discovery | MANUAL | see gb0..gb5 png+xml |" >> "$OUT/results.md"
echo done
