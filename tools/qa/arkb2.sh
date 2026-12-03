#!/usr/bin/env bash
# v3: drive Gboard settings to add Arabic, verify subtype, then try Arabic soft-keyboard typing in KeyPort.
APK=$1; OUT=${2:-qa-out}; GB=com.google.android.inputmethod.latin; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
tapt() { # dump $1, tap center of first node whose text/desc exactly equals $2 (else first ERE contains-match), echo coords
  dump "$1"
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); want=sys.argv[2]
nodes=[]
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    a=list(map(int,b.groups())); cx,cy=(a[0]+a[2])//2,(a[1]+a[3])//2
    txt=(t.group(1) if t else ''); dsc=(d.group(1) if d else '')
    if txt==want or dsc==want: nodes.append((0,cx,cy))
    elif want in txt or want in dsc: nodes.append((1,cx,cy))
nodes.sort()
if nodes: print(nodes[0][1],nodes[0][2]); sys.exit(0)
sys.exit(1)
PYX
}
tap() { local c; c=$(tapt "$1" "$2") && { adb shell input tap $c; echo "tapped '$2' at $c"; sleep 2; } || echo "NOT FOUND: $2"; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed() { grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0; grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
resm() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL; echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }

# -- add Arabic in Gboard --
adb shell am start -n $GB/com.google.android.apps.inputmethod.latin.preference.SettingsActivity >/dev/null 2>&1
sleep 4
tap g0 'Languages'
tap g1 'ADD KEYBOARD'
tap g2 'Search'
adb shell 'input text Arabic'; sleep 2
tap g3 'Arabic'
sleep 1; shot gb-lay; dump gb-lay
tap g4 'Done'
sleep 2; shot gb-added; dump gb-added
adb shell dumpsys input_method > "$OUT/dumpsys-after.txt" 2>&1
grep -ci arabic "$OUT/dumpsys-after.txt" | sed 's/^/arabic hits: /'

# -- typing attempt in KeyPort --
adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8
dump k0; shot kb0
# tap the editor area to focus and raise the soft keyboard
adb shell input tap 540 700; sleep 3; shot kb1; dump kb1
# try tapping a few Arabic letters by content-desc (Gboard keys expose desc); collect what keys exist
dump kbkeys
python3 - "$OUT/kbkeys.xml" > "$OUT/keys-found.txt" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
ds=re.findall(r'content-desc="([^"]+)"',x)
print('\n'.join(dict.fromkeys(ds)))
PYX
# Arabic letters: alef beh teh ... try content descs directly
for L in 'ا' 'ب' 'م' 'ر' 'ح'; do
  c=$(tapt kbk "$L") && adb shell input tap $c && sleep 0.8
done
sleep 1; shot kb2; dump kb2
resm ARKB-ADD "Gboard Arabic subtype added via settings UI" 1 "see dumpsys-after.txt, gb-added.png"
resm ARKB-TYPE "Arabic soft-keyboard typing in editor" 1 "see kb0..kb2.png keys-found.txt"
kill $LCPID 2>/dev/null
echo done
