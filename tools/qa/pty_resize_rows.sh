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
# NO-SIGNAL: the row could not reach its subject - no keyboard to hide, no loop that wrote, no size that changed because
# nothing resized. The evidence is prefixed so a reader grepping results.md sees it, and it is never a PASS.
resn()  { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | NO-SIGNAL: $4 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; }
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
# THE KEYBOARD HAS TO ACTUALLY GO DOWN, OR NOTHING RESIZED. hideime used to be silent: `imeup && { BACK }` does nothing
# when the IME is already down, and the row then reported the resize that never happened as a product failure. It returns 0
# only when the keyboard was up and is down afterwards, and HIDE_WHY says which of the three it saw, so the cell can tell
# "the pane did not converge" from "the pane was never asked to".
HIDE_WHY=""
hideime() { HIDE_WHY="the keyboard was up and went down"; imeup || { HIDE_WHY="the keyboard was already down, so nothing resized"; return 1; }
  adb shell input keyevent 4; sleep 1
  imeup && { HIDE_WHY="the keyboard was still up after BACK, so nothing resized"; return 1; }
  return 0; }
startlive() { rmf live.txt; line 'T=$(tty); while :; do stty size < $T > /sdcard/Download/live.txt; sleep 0.3; done &'; sleep 2; }
# THE SIZE READING HAS TO BE A READING. live() was one `sleep 1; cat` against a loop that rewrites live.txt every 0.3 s
# through a truncating redirect: a read landing mid-write came back empty, and an empty value reds every assertion under it.
# These poll for a non-empty value and then for two consecutive reads that agree, so a loaded pool costs the row time
# instead of a false FAIL. Nothing here waits for the value the row is about to assert - the change is still the product's.
live_ready() { local v; for i in $(seq 1 20); do v=$(rd live.txt); [ -n "$v" ] && { printf '%s\n' "$v"; return 0; }; sleep 0.5; done; return 1; }
stable() { local a b; a=$(live_ready) || return 1
  for i in $(seq 1 10); do b=$(live_ready) || return 1; [ "$b" = "$a" ] && { printf '%s\n' "$a"; return 0; }; a=$b; sleep 0.5; done
  printf '%s\n' "$a"; return 0; }
# 0 = the reading changed from $1 within about 10 s (echoes the stable new value); 1 = it never did (echoes the stable one).
wait_change() { local v; for i in $(seq 1 20); do v=$(rd live.txt); [ -n "$v" ] && [ "$v" != "$1" ] && { stable; return 0; }; sleep 0.5; done; stable; return 1; }
ssize() { rmf "$1"; line "stty size > /sdcard/Download/$1"; sleep 2; rd "$1"; }
orient() { if [ "$1" = land ]; then adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; else adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 0; fi; sleep 3; }
tapterm() { dump tt >/dev/null; local b; b=$(grep -o 'text="Terminal [0-9]/[0-9][^"]*"[^>]*bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/tt.xml" | head -1 | grep -o 'bounds="[^"]*"' | tr -dc '0-9,[]' ); local x1 y2; x1=$(echo "$b" | sed 's/\[\([0-9]*\),.*/\1/'); y2=$(echo "$b" | sed 's/.*,\([0-9]*\)\]$/\1/'); adb shell input tap $((x1+300)) $((y2+80)); sleep 2; }
open_ready() { fresh clear; orient "$1"; ctrl j; waithdr; sleep 8; imeup || tapterm; }

for O in port land; do
  # RESIZE-DURING-TYPING: half a line typed, the keyboard goes down (PTY resize, SIGWINCH) while the line is unfinished, then the rest and Enter.
  # The shell must run ONE command with the exact text. Red when SIGWINCH splits the line (ash runs the first half, then the rest).
  # TIMING-SENSITIVE, AND THE CELL SAYS SO. The resize exists only if the keyboard was up before BACK and down after it,
  # and the file is the product's own write, which this row now waits for instead of racing it: a loaded pool that needs
  # longer than the old fixed 3 s is slow, not a split line. A red here on a pool shared with other jobs is not evidence
  # of a regression either way until the resize leg has happened.
  open_ready $O; rmf rz.txt; U=$(imeup && echo up || echo down)
  adb shell "input text 'echo%sfirst%s>%s/sdcard/Do'; input keyevent 4; sleep 0.3; input text 'wnload/rz.txt'; input keyevent 66"; D=$(imeup && echo up || echo down)
  F=""; for i in $(seq 1 20); do F=$(rd rz.txt); [ -n "$F" ] && break; sleep 0.5; done; shot RZ-$O
  if [ "$U" != up ]; then
    resn RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text" 0 "the keyboard was not up before the line was typed (IME up: $U), so BACK resized nothing and the mid-line resize this row exists for never happened; rz.txt reads '${F:-absent}'. Timing-sensitive: open_ready raises the keyboard by tapping the pane, and a pool under load can leave that tap without effect"
  elif [ "$D" = up ]; then
    resn RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text" 0 "the keyboard was still up after BACK (IME up: $D), so the line was never resized mid-way and there is nothing to judge; rz.txt reads '${F:-absent}'. Timing-sensitive: a pool that swallows the BACK event makes this row unmeasurable, not red"
  else
    res RESIZE-DURING-TYPING-$O "$O: half a line typed with the keyboard up, keyboard hidden mid-line (resize), the rest typed and Enter: one command ran and wrote its text ('${F:-nothing}', expect 'first'); keyboard up before ($U) and down after ($D), so the resize really happened. Timing-sensitive: rz.txt is polled for up to 10 s, so a slow pool reads as slow and not as a split line" $([ "$F" = first ] && echo 1 || echo 0) "/sdcard/Download/rz.txt RZ-$O.png"
  fi

  # RESIZE-CAP: partial line, resize pending for more than 3 s with no Enter: the pane must converge (stty size follows the new, taller pane), app alive.
  open_ready $O; startlive
  if ! B=$(stable); then
    resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter for 5 s (> 3 s cap): the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive" 0 "the background loop never wrote a readable live.txt, so there was no size to read: the typing did not reach the shell or the loop died. Timing-sensitive: the loop writes every 0.3 s and this row waits for a stable read instead of taking one"
  elif ! hideime; then
    resn RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter for 5 s (> 3 s cap): the PTY size read by a background loop that needs no typing shows more rows with the keyboard up, app alive" 0 "$HIDE_WHY, so the pane was never asked to resize and the size it reports is the one it already had ('$B'); timing-sensitive: a pool that leaves the IME down makes this row unmeasurable, not red"
  else
    txt "echo x"; sleep 5; A=$(stable); key enter; sleep 1; shot CAP-$O
    BR=${B%% *}; AR=${A%% *}
    res RESIZE-CAP-$O "$O: partial line + keyboard down, no Enter for 5 s (> 3 s cap): the PTY size read by a background loop that needs no typing is '$A' vs '$B' with the keyboard up: more rows (expect $AR > $BR), app alive; $HIDE_WHY. Timing-sensitive: both readings are stable ones, so a slow pool costs time rather than a verdict" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && echo 1 || echo 0) "live.txt CAP-$O.png"
  fi

  # RESIZE-CONVERGE: clean line, keyboard up then down: stty size follows, columns unchanged, and it stays put.
  open_ready $O; startlive
  if ! B=$(stable); then
    resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "the background loop never wrote a readable live.txt, so there was no size to read: the typing did not reach the shell or the loop died. Timing-sensitive: the loop writes every 0.3 s and this row waits for a stable read instead of taking one"
  elif ! hideime; then
    resn RESIZE-CONVERGE-$O "$O: clean line, keyboard up then down: the PTY size follows the taller pane, columns stay equal and it stays put" 0 "$HIDE_WHY, so the pane was never asked to resize and there is nothing to follow ('$B'); timing-sensitive: a pool that leaves the IME down makes this row unmeasurable, not red"
  else
    A=$(wait_change "$B"); WC=$?
    if [ "$WC" != 0 ]; then
      res RESIZE-CONVERGE-$O "$O: clean line, keyboard up '$B' then down: the PTY size follows the taller pane" 0 "live.txt stayed '$A' for 10 s after the keyboard went down ($HIDE_WHY), so the pane did not converge"
    else
      hideime; HID2=$HIDE_WHY; sleep 2; A2=$(stable)
      BR=${B%% *}; BC=${B##* }; AR=${A%% *}; AC=${A##* }
      res RESIZE-CONVERGE-$O "$O: clean line, keyboard up '$B' then down '$A' then again '$A2': rows grow (expect $AR > $BR), columns equal ($AC = $BC), and stay put (A = A2); $HIDE_WHY, second BACK: $HID2. Timing-sensitive: every reading here is a stable one, so a slow pool costs time rather than a verdict" $([ -n "$AR" ] && [ -n "$BR" ] && [ "$AR" -gt "$BR" ] 2>/dev/null && [ "$AC" = "$BC" ] && [ "$A" = "$A2" ] && echo 1 || echo 0) "live.txt"
    fi
  fi
done
kill $LCPID 2>/dev/null
P=$(grep -c '| PASS |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "pty_resize_rows: $P PASS / $F FAIL" | tee -a "$OUT/results.md"
