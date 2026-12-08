#!/usr/bin/env bash
# KeyPort terminal PTY rows: is the local terminal a real shell on a real PTY?
# Usage: pty_rows.sh app-debug.apk out-dir
# Each row asserts a device-side effect (a file the shell wrote, a terminal state) and fails if
# the app died or logcat shows a crash.
APK=$1; OUT=${2:-pty-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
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

imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
waithdr() { for k in $(seq 1 12); do dump hdr >/dev/null; grep -q 'Terminal [0-9]/[0-9]' "$OUT/hdr.xml" && return 0; sleep 1; done; return 1; }
hideime() { imeup && { adb shell input keyevent 4; sleep 1; }; }
startlive() { rmf live.txt; line 'T=$(tty); while :; do stty size < $T > /sdcard/Download/live.txt; sleep 0.3; done &'; sleep 2; }
live() { sleep 1; rd live.txt; }
ssize() { rmf "$1"; line "stty size > /sdcard/Download/$1"; sleep 2; rd "$1"; }
orient() { if [ "$1" = land ]; then adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; else adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 0; fi; sleep 3; }
tapterm() { dump tt >/dev/null; local b; b=$(grep -o 'text="Terminal [0-9]/[0-9][^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/tt.xml" | head -1 | grep -o 'bounds="[^"]*"' | tr -dc '0-9,[]' ); local x1 y2; x1=$(echo "$b" | sed 's/\[\([0-9]*\),.*/\1/'); y2=$(echo "$b" | sed 's/.*,\([0-9]*\)\]$/\1/'); adb shell input tap $((x1+300)) $((y2+80)); sleep 2; }
open_ready() { fresh clear; orient "$1"; ctrl j; waithdr; sleep 8; imeup || tapterm; }

for O in port land; do
  # RESIZE-DURING-TYPING: half a line typed, the keyboard goes down (PTY resize, SIGWINCH) while the line is unfinished, then the rest and Enter.
  # The shell must run ONE command with the exact text. Red when SIGWINCH splits the line (ash runs the first half, then the rest).
  open_ready $O; rmf rz.txt; U=$(imeup && echo up || echo down)
  adb shell "input text 'echo%sfirst%s>%s/sdcard/Do'; input keyevent 4; sleep 0.3; input text 'wnload/rz.txt'; input keyevent 66"; D=$(imeup && echo up || echo down); sleep 3; F=$(rd rz.txt); shot RZ-$O
  res RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard $U, keyboard hidden mid-line (resize), the whole sequence takes well under the 3 s cap; keyboard after ($D), rest typed + Enter: one command ran and wrote its text ('${F:-nothing}', expect 'first'); keyboard up before ($U, expect up) so the resize really happened" $([ "$F" = first ] && [ "$U" = up ] && echo 1 || echo 0) "/sdcard/Download/rz.txt RZ-$O.png"

  # RESIZE-CAP: partial line, resize pending for more than 3 s with no Enter: the pane must converge (stty size follows the new, taller pane), app alive.
  open_ready $O; startlive; B=$(live); txt "echo x"; hideime; sleep 5; A=$(live); key enter; sleep 1; shot CAP-$O
  BR=${B%% *}; AR=${A%% *}
  res RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter for 5 s (> 3 s cap): the PTY size read by a background loop that needs no typing is '$A' vs '$B' with the keyboard up: more rows (expect $AR > $BR), app alive" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && echo 1 || echo 0) "live.txt CAP-$O.png"

  # RESIZE-CONVERGE: clean line, keyboard up then down: stty size follows, columns unchanged, and it stays put.
  open_ready $O; startlive; B=$(live); hideime; sleep 2; A=$(live); hideime; sleep 2; A2=$(live)
  BR=${B%% *}; BC=${B##* }; AR=${A%% *}; AC=${A##* }
  res RESIZE-CONVERGE-$O "$O: clean line, keyboard up '$B' then down '$A' then again '$A2': rows grow (expect $AR > $BR), columns equal ($AC = $BC), and stay put (A = A2)" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && [ "$AC" = "$BC" ] && [ "$A" = "$A2" ] && echo 1 || echo 0) "live.txt"
done
kill $LCPID 2>/dev/null
P=$(grep -c '| PASS |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "pty_resize_rows: $P PASS / $F FAIL" | tee -a "$OUT/results.md"
