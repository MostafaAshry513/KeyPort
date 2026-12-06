#!/usr/bin/env bash
# KeyPort code-folding QA rows SPLIT rows SP1-SP5 (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ # v4.6: only the app itself (Process: PKG in FATAL EXCEPTION, ANR in PKG, native crash with Cmdline PKG); child/helper processes are logged as informational
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
fgsnap() { { adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; adb shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; adb exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
skey() { # tap a lowercase letter on the soft keyboard by coordinates (dump does not expose Gboard keys)
  python3 - "$1" <<'PYK' | { read X Y; adb shell input swipe $X $Y $X $Y 120; sleep 0.6; }
import sys
c=sys.argv[1]
rows=[("qwertyuiop",39,1715),("asdfghjkl",75,1870),("zxcvbnm",146,2026)]
for r,x0,y in rows:
    if c in r: print(int((x0+71.2*r.index(c))*1080/719), y); break
PYK
}
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
head -14 /tmp/sp.py > /tmp/zzime.py; adb push /tmp/zzime.py /sdcard/Documents/kpproj/zzime.py >/dev/null
seq 1 200 | sed 's/.*/# scroll line &/' > /tmp/zzscroll200.py; adb push /tmp/zzscroll200.py /sdcard/Documents/kpproj/zzscroll200.py >/dev/null
python3 -c "print('\n'.join('def f%d():\n    return %d' % (i, i) for i in range(60)))" > /tmp/zzfoldlong.py; adb push /tmp/zzfoldlong.py /sdcard/Documents/kpproj/zzfoldlong.py >/dev/null   # pushed BEFORE the project opens so the file index has them
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
tapt t '^ *sp.py$'; sleep 3; want_close

# ===== batch4: rows QA still needed frames/asserts for =====
adb shell settings put system accelerometer_rotation 0
is_land() { adb exec-out screencap -p > /tmp/kpwh.png 2>/dev/null; file /tmp/kpwh.png | grep -oE '[0-9]+ x [0-9]+' | awk -F' x ' '{exit !($1>$2)}'; }
# settings put user_rotation sometimes silently does nothing on this AVD (v3/v4 first land()); verify with real
# screencap pixels, retry the setting, then fall back to the emulator console rotate.
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 2
  for i in $(seq 1 5); do is_land && { echo "land: settings ok at try $i"; return 0; }; sleep 2; done
  adb shell settings put system user_rotation 1; sleep 4; is_land && { echo "land: settings retry"; return 0; }
  adb emu rotate; sleep 3; is_land && { echo "land: emu rotate"; return 0; }
  adb emu rotate; sleep 5; is_land && echo "land: emu rotate retry" || echo "land: FAILED"; is_land; }
port() { adb shell settings put system user_rotation 0; sleep 2
  for i in $(seq 1 5); do is_land || { echo "port: settings ok at try $i"; return 0; }; sleep 2; done
  adb shell settings put system user_rotation 0; sleep 4; is_land || { echo "port: settings retry"; return 0; }
  adb emu rotate; sleep 3; is_land && echo "port: FAILED" || echo "port: emu rotate"; is_land && return 1 || return 0; }
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }

# fixtures: 200 long lines (wrap makes each take 2-3 rows), and 200 long Arabic lines
python3 -c "
for i in range(1,201): print('# wrap line %d ' % i + ' '.join('word%03d' % j for j in range(1,36)))" > /tmp/zzwrap200.py
python3 -c "
for i in range(1,201): print('%d ' % i + ' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*9))" > /tmp/zzwraprtl.txt
for f in zzwrap200.py zzwraprtl.txt; do adb push /tmp/$f /sdcard/Documents/kpproj/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/$f >/dev/null 2>&1; done

# B: MC-SCROLL with word wrap ON, LTR then RTL
for pair in "zzwrap200:mcscroll-wrap" "zzwraprtl:mcscroll-wrap-rtl"; do
  F=${pair%%:*}; T=${pair##*:}
  fresh; ctrl p; sleep 3; txt "$F"; sleep 1; key down; key enter; sleep 5
  wrapk; sleep 1; goto 150; calt down; calt down; sleep 1; shot $T; ST=$(status ${T}s)
  res MC-SCROLL-${T#mcscroll-} "$F with word wrap ON (Alt+Z), goto 150, Ctrl+Alt+Down twice: primary caret on line 152 (status '$ST', expect Ln 152); frame $T.png judges the carets sit on their wrapped lines" $(echo "$ST" | grep -q 'Ln 152,' && echo 1 || echo 0) "see $T.png"
done

# D: kp-inset, three assertions. (a) IME up in the editor, Settings opened from the palette: the panel draws in full and the keyboard hides by design (MainActivity SettingsScreen LaunchedEffect: the keyboard would leave the panel a sliver). (b) Esc closes Settings: caret and editor focus restored, IME comeback state recorded, no stale blank band (frame). (c) rotate landscape to portrait with Settings open: panel still full.
land; fresh; ctrl p; sleep 3; txt "sp.py"; sleep 1; key down; key enter; sleep 5
adb shell input tap 900 300; sleep 2; adb shell input tap 900 300; sleep 2.5
IME1=$(imeup && echo yes || echo no); shot kpinset-ime-before
palcmd "Settings: Open Settings"; sleep 3
texts kis >/dev/null; SETA=$(grep -c 'Close settings' $OUT/kis.xml); IME2=$(imeup && echo yes || echo no)
is_land && ROTA=landscape || ROTA=portrait; shot kpinset-ime-settings                                                    # (a)
port; sleep 3; texts kisp >/dev/null; SETC=$(grep -c 'Close settings' $OUT/kisp.xml); shot kpinset-ime-port   # (c)
adb shell input keyevent 111; sleep 2                                        # Esc closes Settings while still portrait (MainActivity.kt:1686)
STP=$(status kb2p); shot kpinset-ime-port-after                              # wrong-doc probe: the portrait editor surface right after closing must draw sp.py (import os, class A) matching the status, not another tab's text (rotation/tab render check, QA)
land; sleep 3
STB=$(status kb2x); IME3=$(imeup && echo yes || echo no); shot kpinset-ime-after   # (b) STB is recorded-only: with the IME restored the landscape dump can catch the IME window and read empty
res KPINSET-IME "(a) IME up in the editor in landscape (rotation $ROTA, before: $IME1), Settings opened from the palette: panel full (Close settings node: $SETA), keyboard hidden by design ($IME2); (b) Esc: caret and editor focus restored (portrait status '$STP'; landscape status '$STB' recorded-only - the dump can catch the restored IME window), IME after close: $IME3 (stays down unless the editor is tapped - recorded, not asserted), no stale blank band in kpinset-ime-after.png, portrait-after-close frame kpinset-ime-port-after.png must draw sp.py (import os, class A) matching the status - clears or confirms the rotation/wrong-doc question from the v5 port frame; (c) rotated to portrait with Settings open: panel still full (Close settings node: $SETC, kpinset-ime-port.png)" $([ "$IME1" = yes ] && [ "$SETA" -ge 1 ] && [ -n "$STP" ] && [ "$SETC" -ge 1 ] && echo 1 || echo 0) "see kpinset-ime-before.png kpinset-ime-settings.png kpinset-ime-port.png kpinset-ime-port-after.png kpinset-ime-after.png (judged by QA)"
port

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
