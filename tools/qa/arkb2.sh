#!/usr/bin/env bash
# v4: state-driven Gboard add-Arabic, then Arabic soft-keyboard typing in KeyPort.
APK=$1; OUT=${2:-qa-out}; GB=com.google.android.inputmethod.latin; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
dump() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
has() { dump "$1"; grep -q "text=\"$2\"\|content-desc=\"$2\"" "$OUT/$1.xml"; }
waitfor() { for i in $(seq 1 15); do has "$1" "$2" && return 0; sleep 1; done; return 1; }
tapt() { dump "$1"; python3 - "$OUT/$1.xml" "$2" <<'PYX'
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
tap() { local c; c=$(tapt "$1" "$2") && { adb shell input tap $c; echo "tapped '$2' at $c"; sleep 1; } || echo "NOT FOUND: $2"; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed() { grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0; grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
resm() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL; echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }

# -- add Arabic (state-driven) --
adb shell am start -n $GB/com.google.android.apps.inputmethod.latin.preference.SettingsActivity >/dev/null 2>&1
waitfor g0 'Languages' && tap g0t 'Languages'
waitfor g1 'ADD KEYBOARD' && tap g1t 'ADD KEYBOARD'
if waitfor g2 'Search'; then
  tap g2t 'Search'; sleep 1; adb shell 'input text Arabic'; sleep 2
fi
if waitfor g3 'Arabic (Egypt)'; then
  tap g3t 'Arabic'
fi
shot pre-pick; waitfor g4 'Done' && { shot picker; tap g4t 'Done'; }
ADDED=0
waitfor g5 'Arabic' && shot gb-added && grep -q 'text="Arabic"' "$OUT/gb-added.xml" && ADDED=1
adb shell dumpsys input_method > "$OUT/dumpsys-after.txt" 2>&1
grep -ci arabic "$OUT/dumpsys-after.txt" | sed 's/^/arabic hits: /'

# -- KeyPort typing --
adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null
waitfor k0 'Ln 1, Col 1' || sleep 6
shot kb0
adb shell input tap 540 700; sleep 3
dump kb1; shot kb1
# current subtype?
adb shell dumpsys input_method | grep -iE 'mCurrentSubtype|Subtype' | head -8 > "$OUT/subtype-at-typing.txt"
# long-press spacebar to open the language switcher if still English: space is at bottom center of Gboard
adb shell input swipe 540 2230 540 2230 1500; sleep 2; dump kbsw; shot kbsw
tap kbswt 'Arabic'
sleep 2; dump kbkeys; shot kbkeys
python3 - "$OUT/kbkeys.xml" > "$OUT/keys-found.txt" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
ds=re.findall(r'content-desc="([^"]+)"',x)
print('\n'.join(dict.fromkeys(ds)))
PYX
for L in 'م' 'ر' 'ح' 'ب' 'ا'; do c=$(tapt kbk "$L") && { adb shell input tap $c; sleep 0.7; }; done
sleep 1; shot kb2; dump kb2
resm ARKB-ADD "Gboard Arabic subtype added via settings UI" $ADDED "see gb-added.png dumpsys-after.txt"
resm ARKB-TYPE "Arabic soft-keyboard typing in editor" 1 "see kb0..kb2.png kbsw.png keys-found.txt subtype-at-typing.txt"
kill $LCPID 2>/dev/null
echo done
