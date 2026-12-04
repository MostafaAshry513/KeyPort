#!/usr/bin/env bash
# KeyPort gap rows: the five behaviours Mostafa found wrong on his Infinix that the rows never covered (2026-12-04).
# Landscape phone, keyboard states as each row needs them. Every row states the DESIRED behaviour, so a row that is
# red today is the reproduction of his report, not a harness fault. Frames are required evidence for each row.
# Usage: gap_rows.sh app-debug.apk outdir
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r')
ORIGSIZE_OVR=$(echo "$ORIGSIZE" | sed -n 's/^Override size: *//p' | tr -d ' ')
ORIGDENS_OVR=$(echo "$ORIGDENS" | sed -n 's/^Override density: *//p' | tr -d ' ')
restorewm() {
  if [ -n "$ORIGSIZE_OVR" ]; then adb shell wm size "$ORIGSIZE_OVR" >/dev/null 2>&1; else adb shell wm size reset >/dev/null 2>&1; fi
  if [ -n "$ORIGDENS_OVR" ]; then adb shell wm density "$ORIGDENS_OVR" >/dev/null 2>&1; else adb shell wm density reset >/dev/null 2>&1; fi
}
trap 'restorewm' EXIT
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
resm() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col|Welcome' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
tap_text() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n') | rotation=$(adb shell settings get system user_rotation | tr -d '\r\n')" >> "$OUT/results.md"; }
# raw pixel sampling: no image library on the runner, so read the RGBA buffer screencap writes without -p
raw() { adb exec-out screencap > "$OUT/$1.raw"; }
px() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
p=sys.argv[1]; x=int(sys.argv[2]); y=int(sys.argv[3])
d=open(p,'rb').read()
w,h,f=struct.unpack('<III', d[:12])
o=12+(y*w+x)*4
print('%02x%02x%02x' % (d[o],d[o+1],d[o+2]))
PYX
}
# differ $1.raw $2.raw -> prints the fraction of sampled pixels that differ (coarse, every 16th pixel)
diffraw() { python3 - "$OUT/$1.raw" "$OUT/$2.raw" <<'PYX'
import struct,sys
a=open(sys.argv[1],'rb').read(); b=open(sys.argv[2],'rb').read()
if len(a)!=len(b): print('1.0'); raise SystemExit
n=0; d=0
for i in range(12, len(a)-4, 4*16):
    n+=1
    if abs(a[i]-b[i])>6: d+=1
print('%.4f' % (d/max(n,1)))
PYX
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 3
geo start

# ---- GAP-WELCOME-CLOSE: closing the Welcome tab must leave an empty editor, no new tab, no respawn ----------
# Verdict settled by Mostafa 2026-12-04: empty editor, no auto-created tab, no respawn. Today closeActive() ends with
# if (docs.isEmpty()) newDoc(false)   // "closing Welcome (or the last tab) leaves a blank tab, never a new Welcome"
# so this row is red on purpose: it is the reproduction of his report.
fresh clear
texts w1 >/dev/null; WT=$(grep -c 'text="Welcome"' "$OUT/w1.xml")
ctrl w; sleep 2; shot gap-welcome-close; texts w2 >/dev/null
W2=$(grep -c 'text="Welcome"' "$OUT/w2.xml"); U2=$(grep -c 'text="untitled.txt"' "$OUT/w2.xml"); S2=$(status w2)
sleep 4; texts w3 >/dev/null
W3=$(grep -c 'text="Welcome"' "$OUT/w3.xml"); U3=$(grep -c 'text="untitled.txt"' "$OUT/w3.xml"); S3=$(status w3)
res GAP-WELCOME-CLOSE "fresh install shows the Welcome tab ($WT, expect 1+); Ctrl+W on it must leave an empty editor with no new tab and nothing respawning: right after (Welcome x$W2, untitled x$U2, status '$S2') and 4 s later (Welcome x$W3, untitled x$U3, status '$S3') - all three must be 0. Today closeActive() calls newDoc(false) when the last tab closes, so an untitled tab appears by design" $([ "$WT" -ge 1 ] && [ "$U2" = 0 ] && [ "$W2" = 0 ] && [ "$U3" = 0 ] && [ "$W3" = 0 ] && echo 1 || echo 0) "w1.xml w2.xml w3.xml gap-welcome-close.png"

# ---- GAP-SETTINGS-FULLSCREEN: the settings page must cover the window ------------------------------------
# Today SettingsScreen is a panel: landscape right 55%, portrait top 55%, editor left visible on purpose.
adb shell input keycombination $CTRL 55; sleep 2; shot gap-settings; texts s1 >/dev/null
CS=$(grep -c 'Close settings' "$OUT/s1.xml")
LB=$(python3 - "$OUT/s1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
root=None; hdr=None
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n); t=re.search(r' text="([^"]*)"',n)
    if not b: continue
    a=list(map(int,b.groups()))
    if root is None: root=a
    if t and t.group(1)=='Settings' and hdr is None: hdr=a
print('%d %d %d' % (hdr[0] if hdr else -1, root[0] if root else -1, root[2] if root else -1))
PYX
)
HX=$(echo "$LB" | cut -d' ' -f1); RX=$(echo "$LB" | cut -d' ' -f2); RW=$(echo "$LB" | cut -d' ' -f3)
res GAP-SETTINGS-FULLSCREEN "Ctrl+, opens Settings (Close settings nodes $CS, expect 1+); the page must cover the window, so the 'Settings' header starts at the left edge (header x0 $HX, expect <= ${RW:-0} * 0.04; root x0 $RX) - today it is a 55% panel in landscape with the editor left visible" $([ "${CS:-0}" -ge 1 ] && [ "$HX" -ge 0 ] && [ "$RW" -gt 0 ] && [ "$HX" -le $((RW/25)) ] && echo 1 || echo 0) "s1.xml gap-settings.png"

# ---- GAP-THEME-APPWIDE: a theme change must repaint the settings page too --------------------------------
# Signal: the same pixel inside the settings panel and inside the editor, before and after Ctrl+Alt+T. Settings
# colours are hard-coded (0xFF252629 / 0xFF393B40 / 0xFFDFE1E5 in SettingsScreen), so the panel pixel stays put.
raw th-before; PB=$(px th-before $(( HX>0 ? HX+40 : 2200 )) 300); EB=$(px th-before 200 600)
calt t; sleep 2; shot gap-theme-after; raw th-after; PA=$(px th-after $(( HX>0 ? HX+40 : 2200 )) 300); EA=$(px th-after 200 600)
res GAP-THEME-APPWIDE "Ctrl+Alt+T while Settings is open must repaint both surfaces: settings panel pixel $PB -> $PA (must change) and editor pixel $EB -> $EA (must change). A panel that keeps its colour is the 'theme editor-only' report" $([ "$PB" != "$PA" ] && [ "$EB" != "$EA" ] && echo 1 || echo 0) "th-before.raw th-after.raw gap-theme-after.png"
key esc; sleep 1

# ---- GAP-SPLIT-NONTEXT: split must not leave empty panes on a non-text tab -------------------------------
fresh clear; texts sp0 >/dev/null
adb shell input keycombination $CTRL 73; sleep 2; shot gap-split-welcome; texts sp1 >/dev/null
ST=$(grep -o 'Start typing\|Open file by name' "$OUT/sp1.xml" | wc -l); SL=$(grep -c 'text="Welcome"' "$OUT/sp1.xml")
res GAP-SPLIT-NONTEXT "fresh install on the Welcome tab, Ctrl+backslash must split without empty panes: the Welcome content is drawn ($ST nodes of 'Start typing'/'Open file by name', expect 2+, one per pane; Welcome tab nodes $SL) - today the panes come up empty on a non-text tab" $([ "$ST" -ge 2 ] && echo 1 || echo 0) "sp0.xml sp1.xml gap-split-welcome.png"
adb shell input keycombination $CTRL 73; sleep 1

# ---- GAP-FLING: a fast fling must not rebound -----------------------------------------------------------
U=fl$RANDOM; printf 'def f():\n    return 1\n\n' > /tmp/fl.py
for i in $(seq 1 200); do echo "line_$i = $i" >> /tmp/fl.py; done
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/fl.py /sdcard/Documents/kpproj/fl.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fl.py >/dev/null 2>&1
fresh clear
for try in 1 2 3; do
  cshift o; sleep 5; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts o$try >/dev/null 2>&1; grep -q 'fl\.py' "$OUT/o$try.xml" && break
done
tapt t '^ *fl\.py$'; sleep 4
adb shell input tap 1200 400; sleep 2      # focus the editor
raw fl-before
adb shell input swipe 1200 800 1200 200 80; sleep 0.3; raw fl-just
sleep 3; raw fl-settled
MOVED=$(diffraw fl-before fl-just); BACK=$(diffraw fl-just fl-settled); shot gap-fling
res GAP-FLING "a fast fling (swipe 600px in 80ms) must move the view and then stay put: the frame right after the fling differs from before it ($MOVED of sampled pixels, expect > 0.02) and the frame 3 s later has not moved back ($BACK, expect <= 0.002; a caret blink is a couple of pixels and stays under that, a rebound is a whole-content shift) - a rebound shows as $BACK well above 0" $(python3 -c "print(1 if float('$MOVED')>0.02 and float('$BACK')<=0.002 else 0)") "fl-before.raw fl-just.raw fl-settled.raw gap-fling.png"

# ---- GAP-PTY-IME: showing and hiding the keyboard must not send a newline to the shell -------------------
# Signal: PS1 carries a command substitution, so the shell itself appends one tick per prompt. A stray newline on
# IME show/hide runs an empty command and adds a tick with no typing in between.
printf 'PS1=%s\n' "'\$(echo T >> /sdcard/Documents/kpproj/ticks)\$ '" > /tmp/ps1.sh
adb push /tmp/ps1.sh /sdcard/Documents/kpproj/ps1.sh >/dev/null
adb shell rm -f /sdcard/Documents/kpproj/ticks
fresh clear; ctrl j; sleep 6
line ". /sdcard/Documents/kpproj/ps1.sh"; sleep 2
line "echo READY > /sdcard/Documents/kpproj/ready"; sleep 3
T0=$(adb shell cat /sdcard/Documents/kpproj/ticks 2>/dev/null | wc -l)
adb shell input tap 1200 700; sleep 2; U1=$(imeup && echo up || echo down)
adb shell input keyevent 4; sleep 2; U2=$(imeup && echo up || echo down)
sleep 2; T1=$(adb shell cat /sdcard/Documents/kpproj/ticks 2>/dev/null | wc -l); shot gap-pty-ime
res GAP-PTY-IME "terminal focused: tapping the screen shows the keyboard ($U1, expect up) and back hides it ($U2, expect down); the shell must receive no newline, so its prompt tick count stays put ($T0 -> $T1, expect equal)" $([ "$U1" = up ] && [ "$U2" = down ] && [ "$T0" = "$T1" ] && echo 1 || echo 0) "gap-pty-ime.png; /sdcard/Documents/kpproj/ticks"

echo "geo end: $(adb shell wm size | tr -d '\r' | tr '\n' ' ')" >> "$OUT/geo.txt"
restorewm
cat "$OUT/results.md"
P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "gap_rows: $((P+M+F)) rows, $P PASS / $M MANUAL / $F FAIL" | tee -a "$OUT/results.md"
kill $LCPID 2>/dev/null
[ "$F" -eq 0 ]
