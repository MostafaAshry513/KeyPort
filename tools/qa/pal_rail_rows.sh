#!/usr/bin/env bash
# KeyPort palette + rail Settings rows (kp-pal-rail-settings): a palette open when the rail Settings is tapped must not stay open behind Settings.
# Usage: pal_rail_rows.sh app-debug.apk outdir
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
fresh clear; adb shell input keyevent 3; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
settings_open() { texts so$RANDOM >/dev/null 2>&1; grep -q 'Close settings' "$OUT/$1.xml" 2>/dev/null; }
pal_open()  { local f=po$RANDOM; dump $f >/dev/null; grep -q 'File: Save' "$OUT/$f.xml"; }   # palette rows live in the raw dump (QA's PAL-RAIL-SETTINGS reads the same string)
col() { status "$1" | sed -E 's/.*Col ([0-9]+).*/\1/'; }
# PALRAIL-CTRL: control - rail Settings (no palette) -> Esc -> typed text lands in the editor (the rail tap and Esc work at all)
ctrl n; sleep 2      # a fresh install shows the Welcome tab, which has no caret: open an empty editable doc first
adb shell input tap 400 600; sleep 1; txt w; sleep 1      # warmup keystroke: the first input after a fresh start can be dropped; the row measures the next two
C0=$(col c0)
adb shell input tap 60 915; sleep 2; shot palrail-ctrl-settings
texts c1 >/dev/null; S1=$(grep -c 'Close settings' "$OUT/c1.xml")
adb shell input keyevent 111; sleep 2
texts c2 >/dev/null; S2=$(grep -c 'Close settings' "$OUT/c2.xml")
txt zq; sleep 1; C1=$(col c3)
res PALRAIL-CTRL "control: rail Settings opens the panel (Close settings nodes $S1, expect 1+), Esc closes it ($S2, expect 0), typed 'zq' lands in the editor (Col $C0 -> $C1, expect +2)" $([ "${S1:-0}" -ge 1 ] && [ "${S2:-1}" = 0 ] && [ -n "$C0" ] && [ "$C1" = $((C0+2)) ] && echo 1 || echo 0) "palrail-ctrl-settings.png c1.xml c2.xml"
# PALRAIL-ESC: palette open (IME up via the palette bridge) -> tap rail Settings -> Esc: palette gone, Settings gone, typing reaches the editor
adb shell input tap 400 600; sleep 1
cshift p; sleep 2; shot palrail-palette-open
P0=$(pal_open && echo yes || echo no)
adb shell input tap 60 915; sleep 2; shot palrail-after-rail
P1=$(pal_open && echo yes || echo no)
texts r1 >/dev/null; S1=$(grep -c 'Close settings' "$OUT/r1.xml")
adb shell input keyevent 111; sleep 2; shot palrail-after-esc
P2=$(pal_open && echo yes || echo no)
texts r2 >/dev/null; S2=$(grep -c 'Close settings' "$OUT/r2.xml")
C2=$(col r3); txt yy; sleep 1; C3=$(col r4); P3=$(pal_open && echo yes || echo no)
IME=$(adb shell dumpsys input_method | grep -q 'mInputShown=true' && echo yes || echo no)
res PALRAIL-ESC "palette open ($P0, expect yes) -> rail Settings: palette closed ($P1, expect no), Settings open (nodes $S1, expect 1+) -> Esc: Settings closed ($S2, expect 0), palette still closed ($P2, expect no), typed 'yy' lands in the editor (Col $C2 -> $C3, expect +2; palette after typing: $P3, expect no); IME shown after: $IME (recorded)" $([ "$P0" = yes ] && [ "$P1" = no ] && [ "${S1:-0}" -ge 1 ] && [ "${S2:-1}" = 0 ] && [ "$P2" = no ] && [ -n "$C2" ] && [ "$C3" = $((C2+2)) ] && [ "$P3" = no ] && echo 1 || echo 0) "palrail-palette-open.png palrail-after-rail.png palrail-after-esc.png"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
if grep -q "| FAIL |" "$OUT/results.md"; then echo "FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; fi
exit 0
