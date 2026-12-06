#!/usr/bin/env bash
# KeyPort R05 row: the terminal copy-mode selection reaches the system clipboard.
# Usage: r05_copy_rows.sh app-debug.apk outdir
#
# R05's acceptance line says "the selection is highlighted", which only a picture can judge. The property
# this row asserts instead is what a selection is for: the copied text. A terminal is a canvas with no
# accessibility text, so the clipboard is proven the way the bar clipboard rows prove it - paste it into an
# editor tab and read the editor's own text node. The sentinel is unique per run, so a clipboard left over
# from an earlier run cannot satisfy the row, and the row also requires that the whole transcript did NOT
# get copied (that is what Ctrl+Shift+C does, and it is the near miss here).
#
# COPY_OFF=1 runs the same steps against a build whose terminal copy never reaches the clipboard
# (tools/qa/mutations/term-copy-off.patch). The row must FAIL there and COPYCTL passes only when it does.
APK=$1; OUT=${2:-r05-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111 [space]=62 [up]=19 [down]=20 [home]=122 [end]=123)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
row() { if [ "${COPY_OFF:-0}" = 1 ]; then
    if [ "$3" = 1 ]; then res "$1-CTRL" "$2 [control build: terminal copy off]" 0 "$4"; else res "$1-CTRL" "$2 [control build: terminal copy off]" 1 "$4"; fi
  else res "$1" "$2" "$3" "$4"; fi; }
fresh() { $ADB shell am force-stop $PKG; sleep 1; $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
tapup() { $ADB shell input tap 400 600; sleep 2; }
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; sleep 1

# ===== R05-SEL: a copy-mode selection of one line reaches the clipboard =====
# The terminal: Ctrl+J opens the panel on the bundled ash shell. The sentinel is echoed on a line of its own,
# then copy mode is entered with Ctrl+Shift+M (Ctrl+Shift+Space is the IME switch on many keyboards), the
# cursor goes up one line to that output, Home puts it at column 0, Space anchors the selection, End extends
# it to the end of the line, and y copies. Then the panel is hidden, a new tab is opened and Ctrl+V pastes.
SENT="R05S$RANDOM$RANDOM"
fresh; ctrl j; sleep 4
txt "echo $SENT"; key enter; sleep 3
shot r05a
cshift m; sleep 1
key up; key home; key space; key end; key y; sleep 2
shot r05b
ctrl j; sleep 2
ctrl n; sleep 2; tapup; sleep 1
ctrl v; sleep 3
shot r05c
NODE=$(texts r05c | grep -F "$SENT" | head -1)
PROMPT=$(texts r05c | grep -cF 'keyport$')
CMD=$(texts r05c | grep -cF "echo $SENT")
row R05-SEL "copy mode (Ctrl+Shift+M, Up, Home, Space, End, y) puts the selected line on the clipboard: pasting it into a new tab shows '$SENT' and nothing else (editor node '${NODE:-none}', transcript prompt nodes $PROMPT expect 0, the echo command itself $CMD expect 0)" \
  $([ -n "$NODE" ] && [ "$PROMPT" = 0 ] && [ "$CMD" = 0 ] && echo 1 || echo 0) "r05a.png r05b.png r05c.png r05c.xml"

# The grep below is satisfied by any PASS on a line whose first cell is R05-SEL-CTRL. That is safe only
# while this script is the sole producer of that id: a second producer would let this row certify on a
# result it did not cause.
if [ "${COPY_OFF:-0}" = 1 ]; then
  res COPYCTL "control build (terminal copy off): R05-SEL must go red" $(grep -q 'R05-SEL-CTRL | .*| PASS |' "$OUT/results.md" && echo 1 || echo 0) \
    "a row that still passes on this build cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
