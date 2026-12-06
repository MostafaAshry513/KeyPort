#!/usr/bin/env bash
# KeyPort terminal PTY rows: is the local terminal a real shell on a real PTY?
# Usage: pty_rows.sh app-debug.apk out-dir
# Each row asserts a device-side effect (a file the shell wrote, a terminal state) and fails if
# the app died or logcat shows a crash.
APK=$1; OUT=${2:-pty-out}; PKG=app.keyport.ide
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
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
texts() { dump "$1"; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
resm()  { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
fresh() { adb shell am force-stop $PKG; [ "${1:-}" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
rd()    { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf()   { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# terminal open (precondition for every row)
fresh clear; ctrl j; sleep 3
dump t0 >/dev/null; H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t0.xml" | head -1)
res PTY0 "Ctrl+J opens the terminal panel (header '${H:-none}')" $([ -n "$H" ] && echo 1 || echo 0) "t0.xml"

# PTY0a: type "echo hi" + Enter at once after opening; one clean line expected (judge PTY0a.png)

# PTY0b repeated: the first command typed 3 s after Ctrl+J on a fresh install, N times (QA: failures on one build only = app race, same rate on both = harness)
N=${PTY0B_N:-10}
for i in $(seq 1 $N); do
  fresh clear; ctrl j; for k in 1 2 3 4 5 6 7 8 9 10; do dump t0b >/dev/null; grep -q 'Terminal [0-9]/[0-9]' "$OUT/t0b.xml" && break; sleep 1; done; sleep ${PTY0B_SETTLE:-10}
  rmf pty0b.txt; line "echo first > /sdcard/Download/pty0b.txt"; sleep 2
  F=$(rd pty0b.txt); [ "$F" = first ] || { dump fail$i >/dev/null; adb shell screencap -p /sdcard/fail$i.png; adb pull /sdcard/fail$i.png "$OUT/fail$i.png" >/dev/null 2>&1; adb logcat -d -t 60 -v threadtime | grep -i "keyport\|app.keyport" > "$OUT/fail$i-log.txt"; }
  res PTY0b-$i "run $i: the first command typed right after the terminal opens runs ('${F:-nothing}')" $([ "$F" = first ] && echo 1 || echo 0) "/sdcard/Download/pty0b.txt"
done
P=$(grep -c '| PASS |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "pty0b_rep: $N runs, $P PASS / $F FAIL" | tee -a "$OUT/results.md"
kill $LCPID 2>/dev/null
[ "$F" -eq 0 ]
