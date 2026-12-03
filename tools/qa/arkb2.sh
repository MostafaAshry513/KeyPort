#!/usr/bin/env bash
# v7: Gboard add-Arabic (shot-verified steps) + Arabic soft-keyboard typing in KeyPort.
APK=$1; OUT=${2:-qa-out}; GB=com.google.android.inputmethod.latin; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
adb install -r -t "$APK" >/dev/null || { echo "| install | APK install | FAIL | adb install failed |" >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put secure show_ime_with_hard_keyboard 1
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
has() { dump "$1"; grep -qF "$2" "$OUT/$1.xml"; }
waitfor() { for i in $(seq 1 ${3:-15}); do has "$1" "$2" && return 0; sleep 1; done; return 1; }
tapt() { dump "$1"; python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); want=sys.argv[2]
nodes=[]
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    if 'EditText' in n: continue
    t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    a=list(map(int,b.groups())); cx,cy=(a[0]+a[2])//2,(a[1]+a[3])//2
    txt=(t.group(1) if t else ''); dsc=(d.group(1) if d else '')
    if txt==want or dsc==want: nodes.append((0,cx,cy))
    elif txt.startswith(want) or dsc.startswith(want): nodes.append((1,cx,cy))
    elif want in txt or want in dsc: nodes.append((2,cx,cy))
nodes.sort()
if nodes: print(nodes[0][1],nodes[0][2]); sys.exit(0)
sys.exit(1)
PYX
}
tap() { local c; c=$(tapt "$1" "$2") && { adb shell input tap $c; echo "tapped '$2' at $c"; sleep 1; } || echo "NOT FOUND: $2"; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed() { grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0; grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
resm() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL; echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; dump boot; grep -qE 'Ln [0-9]+, Col' "$OUT/boot.xml" && break; done; sleep 1; }

# -- add Arabic --
adb shell am start -n $GB/com.google.android.apps.inputmethod.latin.preference.SettingsActivity >/dev/null 2>&1
waitfor g0 'Languages' && tap g0t 'Languages'
waitfor g1 'ADD KEYBOARD' && tap g1t 'ADD KEYBOARD'
waitfor g2 'Search for a language' && tap g2t 'Search'
waitfor g2f 'Clear query' 10 && echo search-active
adb shell 'input text Arabic'; sleep 1
if waitfor g3 'Arabic (Egypt)' 12; then shot filtered; tap g3t 'Arabic (Egypt)'; fi
if waitfor g4 'Done' 12; then shot picker; tap g4t 'Done'; fi
ADDED=0
if waitfor g5 'ADD KEYBOARD' 12; then shot gb-added; grep -q 'text="Arabic"' "$OUT/g5.xml" && ADDED=1; fi
shot after-add; dump after-add
adb shell dumpsys input_method > "$OUT/dumpsys-after.txt" 2>&1
echo "arabic hits: $(grep -ci arabic "$OUT/dumpsys-after.txt")"

# -- KeyPort typing --
fresh clear
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 2
adb shell input keycombination 113 42; sleep 2
adb shell input tap 540 700; sleep 4
dump kb1; shot kb-en
adb shell dumpsys input_method > "$OUT/subtype-at-typing.txt" 2>&1
if ! grep -qiE 'mCurrentSubtype.*Locale.*ar|Subtype.*"ar"' "$OUT/subtype-at-typing.txt"; then
  adb shell input tap 318 2186; sleep 2; shot kbsw   # globe key switches subtype
fi
shot kb-ar; dump kb-ar
adb shell dumpsys input_method > "$OUT/subtype-final.txt" 2>&1
# type مرحبا on the Arabic layout (coords from kb-ar.png, frame 719x1598 x1.502)
adb shell input tap 828 1878; sleep 0.6   # م
adb shell input tap 347 2034; sleep 0.6   # ر
shot kb-mid                                # composing state mid-word
adb shell input tap 924 1720; sleep 0.6   # ح
adb shell input tap 347 1878; sleep 0.6   # ب
adb shell input tap 539 1878; sleep 0.6   # ا
sleep 1; shot kb2; dump kb2
grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/kb2.xml" | head -1
adb shell input keyevent 4; sleep 2   # dismiss the IME so the editor and caret are fully visible
shot kb-caret-late; dump kb3
ST3=$(grep -oE 'Ln [0-9]+, Col [0-9]+' "$OUT/kb3.xml" | head -1)
grep -iE 'Subtype' "$OUT/subtype-final.txt" | head -4
resm ARKB-ADD "Gboard Arabic subtype added via settings UI" $ADDED "see after-add.png dumpsys-after.txt"
resm ARKB-TYPE "Arabic soft-keyboard typing in editor" 1 "see knew/kb1/kb2.png kb1-descs.txt subtype-at-typing.txt"
resm ARKB-CARET "later frame after Arabic typing with the IME dismissed: caret visible at the end of the RTL word (status '$ST3'; logical end after 5 chars is Col 6)" 1 "see kb-caret-late.png"
kill $LCPID 2>/dev/null
echo done
