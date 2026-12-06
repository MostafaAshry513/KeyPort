#!/usr/bin/env bash
# KeyPort R02 row: the completion popup survives a Settings visit, and only the states that should show it do.
# Usage: r02_popup_rows.sh app-debug.apk outdir
#
# The popup is drawn on the editor's canvas (KpCompletionWindow extends Sora's CompletionWindow), so it has no
# accessibility node and the app logs nothing when it opens: a text grep can only ever be MANUAL here. What the
# popup does own is area, so this row measures it. The caret is put on line 1, and a band is cut below line 1
# (from the editor text node's own bounds). Typing one character repaints the caret line, which is above the
# band; opening the popup repaints a block of rows inside it. popup_band.py counts changed pixels there.
#
# Three states, one row, because they are one behaviour ("completion works for the rest of the session"):
#   S1  fresh launch, no Settings visit        -> popup must appear
#   S2  Settings opened and Esc, no theme change -> popup must still appear (the bug popup_diag was written for)
#   S3  a tap on the editor after S2           -> popup must appear (the workaround the bug report claims)
#   C1  control: a name with no members (zzz.)  -> NO popup. Without this the row would pass on a build that
#       paints a popup for every keystroke, and on a build whose band diff is the typed character itself.
# C1 is what makes S1-S3 mean "the popup opened because there was something to complete".
#
# POPUP_OFF=1 runs the same steps against a build whose popup never opens: mutations/popup-off.patch makes
# KpCompletionWindow.show() a no-op, so the drawing code is untouched and every show() call is stopped. The
# row must FAIL there and POPUPCTL passes only when it does.
#
# MINPX=4000 and the band rule are GUESSES. The row prints changed=/total= for all four states, and the first
# device run's numbers are what should fix the threshold: if a real popup repaints less than 4000 pixels in
# the band, lower MINPX to that run's S1 count minus a margin, and record the number here.
APK=$1; OUT=${2:-r02-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v time > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [dot]=56 [esc]=111 [enter]=66 [del]=67)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
row() { if [ "${POPUP_OFF:-0}" = 1 ]; then
    if [ "$3" = 1 ]; then res "$1-CTRL" "$2 [control build: no popup after Settings]" 0 "$4"; else res "$1-CTRL" "$2 [control build: no popup after Settings]" 1 "$4"; fi
  else res "$1" "$2" "$3" "$4"; fi; }
fresh() { $ADB shell am force-stop $PKG; sleep 1; $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
tap_text() { dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
saf_open() { # name : the file is already in /sdcard/Download
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; ctrl o; sleep 4
  local n=0
  while [ $n -lt 5 ]; do tapt "saf_$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Downloads$'
  n=0; while [ $n -lt 5 ]; do tapt "saf_d$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  return 1; }
# The editor's own text node gives the band: line 1 starts at its top, and the band starts two line heights
# below that, so a repaint of line 1 (the typed character, the caret) cannot reach it.
textbounds() { dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if t and b and sys.argv[2] in t.group(1):
        print(' '.join(b.groups())); sys.exit(0)
sys.exit(1)
PYX
}
# popup? BEFORE AFTER tag -> prints the pixel count and echoes it into $PB; 1 if a block opened in the band
popup() {
  local x1 y1 x2 y2; read -r x1 y1 x2 y2 <<< "$BAND"
  local out; out=$(python3 "$HERE/popup_band.py" "$OUT/$1.png" "$OUT/$2.png" "$x1" $((y1+2*LINEH)) $((x2-x1)) $((y2-y1-2*LINEH)) --min-pixels "${MINPX:-4000}")
  echo "$out"; PB=$(echo "$out" | sed -n 's/.*verdict=\([0-9]\).*/\1/p')
}
printf 'R02TOP\nclass A:\n    def alpha(self):\n        return 1\n    def beta(self):\n        return 2\ndef tail():\n    return A()\n' > /tmp/r02.py
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
$ADB push /tmp/r02.py /sdcard/Download/r02.py >/dev/null

fresh; saf_open r02.py; ctrl g; txt "1"; key enter; sleep 1
read -r BX1 BY1 BX2 BY2 <<< "$(textbounds b0 R02TOP)"
if [ -z "${BY2:-}" ]; then
  res R02-POPUP-LIFE "the editor text node (R02TOP) was not in the dump, so no band can be cut: the row cannot be measured on this run" 0 "b0.xml"
  kill $LCPID 2>/dev/null; echo; echo "results: $OUT/results.md"; exit 1
fi
LINEH=$(python3 -c "print(max(20, int(($BY2-$BY1)/12)))")  # 12 > the 8 buffer lines, so this UNDER-estimates the line height:
# the band then starts below line 1 even if the node carries padding, and a repaint of line 1 stays above it
BAND="$BX1 $BY1 $BX2 $BY2"
echo "band: editor node [$BX1,$BY1][$BX2,$BY2] lineh<=$LINEH -> y from $((BY1+2*LINEH)) to $((BY2-1))"

# ---- S1: popup with no Settings visit -------------------------------------------------------------
shot p1a; txt "A"; key dot; sleep 2; shot p1b
E1=$(popup p1a p1b s1); S1=$PB
# ---- C1: control, a name with no members must not open a popup -------------------------------------
key esc; sleep 1; ctrl z; ctrl z; sleep 1; ctrl g; txt "1"; key enter; sleep 1
shot p2a; txt "zzz"; key dot; sleep 3; shot p2b
E2=$(popup p2a p2b c1); C1=$([ "$PB" = 1 ] && echo 0 || echo 1)
# ---- S2: Settings opened and Esc, no theme change --------------------------------------------------
key esc; sleep 1; ctrl z; ctrl z; sleep 1; ctrl g; txt "1"; key enter; sleep 1
palcmd "Settings"; sleep 2; shot settings; key esc; sleep 2
shot p3a; txt "A"; key dot; sleep 2; shot p3b
E3=$(popup p3a p3b s2); S2=$PB
# ---- S3: the same state after one tap on the editor ------------------------------------------------
key esc; sleep 1; ctrl z; ctrl z; sleep 1; ctrl g; txt "1"; key enter; sleep 1
$ADB shell input tap $((BX1+40)) $((BY1+8)); sleep 1
shot p4a; txt "A"; key dot; sleep 2; shot p4b
E4=$(popup p4a p4b s3); S3=$PB
ST=$(status p4b)

row R02-POPUP-LIFE "completion popup: S1 fresh $S1 ($E1); S2 after Settings+Esc $S2 ($E3); S3 after a tap $S3 ($E4); C1 control 'zzz.' no popup $C1 ($E2); status '$ST'" \
  $([ "$S1" = 1 ] && [ "$S2" = 1 ] && [ "$S3" = 1 ] && [ "$C1" = 1 ] && echo 1 || echo 0) \
  "p1a/p1b.png p2a/p2b.png p3a/p3b.png p4a/p4b.png settings.png; band $BAND lineh<=$LINEH"

if [ "${POPUP_OFF:-0}" = 1 ]; then
  res POPUPCTL "control build (no popup after Settings): R02-POPUP-LIFE must go red" \
    $(grep -q 'R02-POPUP-LIFE-CTRL | .*| PASS |' "$OUT/results.md" && echo 0 || echo 1) \
    "a row that still passes on this build cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
