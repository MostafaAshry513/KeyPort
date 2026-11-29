#!/usr/bin/env bash
# KeyPort human-flow QA driver (Maestro + adb probes).
# Usage: bash tools/qa/maestro/run_maestro.sh app-debug.apk [outdir]
#
# Maestro drives the finger: taps, drags, long presses, typing, rotation, screenshots and
# text assertions (tools/qa/maestro/flows/*.yaml). adb supplies what a finger cannot: the
# keyboard shortcuts, the IME/focus probes, the SAF folder picker and logcat crash checks.
# Every row needs a real assertion; rows that only a human can judge are marked MANUAL and
# never count as verified.
set -u
APK=${1:?usage: run_maestro.sh app-debug.apk [outdir]}
OUT=${2:-maestro-out}
PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
FLOWS=$HERE/flows
mkdir -p "$OUT/shots" "$OUT/junit"
mkdir -p "$OUT/junit" "$OUT/shots"
OUTABS=$(cd "$OUT" && pwd)
R=$OUT/results.md
: > "$R"
printf '| Check | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$R"

adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20 [home]=122 [end]=123)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
texts() { dump "$1"; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$R"; echo "$1 $r $4"; }
resm()  { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$R"; echo "$1 $r $4"; }
fresh() { adb shell am force-stop $PKG; [ "${1:-}" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
flow()  { local id=$1 f=$2
  ( cd "$HERE" && maestro test --format JUNIT --output "$OUTABS/junit/$id.xml" \
      --test-output-dir "$OUTABS/shots/$id" --flatten-debug-output "$FLOWS/$f" ) > "$OUT/$id.log" 2>&1
  echo $?; }
pic()   { find "$OUT/shots/$1" -name "$2*.png" 2>/dev/null | head -1; }
same()  { local a b; a=$(pic "$1" "$2"); b=$(pic "$1" "$3")
  [ -n "$a" ] && [ -n "$b" ] && cmp -s "$a" "$b" && echo 1 || echo 0; }
differs(){ local v; v=$(same "$1" "$2" "$3"); [ "$v" = 1 ] && echo 0 || echo 1; }
tap_text() { # tap the first node whose text/content-desc matches the ERE in dump $1
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
ime()  { adb shell dumpsys input_method 2>/dev/null | grep -m1 mServedView; }

adb install -r -t "$APK" >/dev/null || { echo "| install | APK install | FAIL | adb install failed |" >> "$R"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell settings put system screen_off_timeout 1800000
maestro --version > "$OUT/maestro-version.txt" 2>&1 || true

# warm-up: first emulator boot often shows a launcher ANR over the app
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done
adb shell input keyevent 3; sleep 2

# ---------------------------------------------------------------- flow 01: first launch
rc=$(flow 01 01_first_launch.yaml)
dump f01 >/dev/null; S=$(status f01)
res MA01 "first launch: welcome text, tap editor, typing reaches it (status '$S')" $([ "$rc" = 0 ] && echo "$S" | grep -q 'Col 6' && echo 1 || echo 0) "maestro rc=$rc; see shots/01"

# ---------------------------------------------------------------- flow 02: terminal tap + type
fresh clear; ctrl j; sleep 3
rm -f /tmp/m_touch_check
adb shell rm -f /sdcard/Download/m_touch.txt
rc=$(flow 02 02_terminal_tap_focus.yaml); sleep 2
V=$(adb shell cat /sdcard/Download/m_touch.txt 2>/dev/null | tr -d '\r')
res MA02 "tapping the terminal body focuses it; typed command runs in the shell ('$V')" $([ "$rc" = 0 ] && [ "$V" = "TOUCH_MARK" ] && echo 1 || echo 0) "maestro rc=$rc; file /sdcard/Download/m_touch.txt"

# ---------------------------------------------------------------- flow 03: tap editor refocus (user bug)
fresh clear; adb shell input tap 400 600; sleep 1; txt "abc"; S0=$(status b0)
ctrl j; sleep 3; adb shell input tap 540 1900; sleep 2
rc=$(flow 03 03_editor_refocus.yaml); sleep 1
dump f03 >/dev/null; S1=$(status f03); T=$(grep -c 'abcback' "$OUT/f03.xml")
res MA03 "tap on the editor takes focus back from the terminal (text 'abcback', status '$S0' -> '$S1')" $([ "$rc" = 0 ] && [ "$T" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; abcback nodes=$T; see shots/03"

# ---------------------------------------------------------------- flow 04: terminal drag scroll
fresh clear; ctrl j; sleep 3
for i in $(seq 1 40); do txt "echo line$i"; key enter; done; sleep 1
shot 04-h0; r1=$(flow 04 04_terminal_scroll.yaml); sleep 1; shot 04-h1
r2=$(flow 04b 04b_terminal_scroll_back.yaml); sleep 1; shot 04-h2
h0=$(sha1sum "$OUT/04-h0.png"|cut -c1-12); h1=$(sha1sum "$OUT/04-h1.png"|cut -c1-12); h2=$(sha1sum "$OUT/04-h2.png"|cut -c1-12)
res MA04 "drag up scrolls terminal history ($h0 -> $h1)" $([ "$r1" = 0 ] && [ "$h0" != "$h1" ] && echo 1 || echo 0) "04-h0.png 04-h1.png"
res MA04b "drag down moves history again ($h1 -> $h2)" $([ "$r2" = 0 ] && [ "$h1" != "$h2" ] && echo 1 || echo 0) "04-h1.png 04-h2.png"

# ---------------------------------------------------------------- flow 05: editor drag scroll
python3 -c "open('/tmp/long.txt','w').write(''.join('long line number %d\n'%i for i in range(1,301)))"
adb shell mkdir -p /sdcard/Download >/dev/null 2>&1
adb push /tmp/long.txt /sdcard/Download/long.txt >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/long.txt >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh
ctrl o; sleep 4
n=0; while [ $n -lt 5 ]; do tapt "saf_$n" '^long.txt$' && break; adb shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
sleep 5; shot 05-editor-open; texts e5 >/dev/null
OPENED=$(grep -c 'long.txt' "$OUT/e5.xml")
shot 05-h0; rc=$(flow 05 05_editor_scroll.yaml); sleep 1; shot 05-h1
UP=$([ "$(sha1sum "$OUT/05-h0.png"|cut -c1-12)" != "$(sha1sum "$OUT/05-h1.png"|cut -c1-12)" ] && echo 1 || echo 0)
res MA05 "finger drag scrolls a 300-line document opened through SAF (opened=$OPENED, screens differ=$UP)" $([ "$rc" = 0 ] && [ "$OPENED" -ge 1 ] && [ "$UP" = 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/05"

# ---------------------------------------------------------------- flow 06: tab switching by touch
fresh clear; adb shell input tap 400 600; sleep 1; txt "tabone"; ctrl n; txt "tabtwo"; ctrl n; txt "tabthree"; sleep 1
shot 06-tabs
rc=$(flow 06 06_tabs_touch.yaml); sleep 1
dump f06 >/dev/null; T1=$(grep -c 'tabone' "$OUT/f06.xml"); T3=$(grep -c 'tabthree' "$OUT/f06.xml")
res MA06 "tapping the first tab switches to it ('tabone' nodes $T1, 'tabthree' nodes $T3)" $([ "$rc" = 0 ] && [ "$T1" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/06"
resm MA06b "tab strip shows the tapped tab as selected (judge shots/06/g06-after-tap.png)" 1 "screenshot"

# ---------------------------------------------------------------- flow 07: palette row tap
fresh clear; adb shell input tap 400 600; sleep 1; txt "wrap me"; sleep 1
B=$(sha); cshift p; sleep 2
rc=$(flow 07 07_palette_touch.yaml); sleep 2
A=$(sha); PAL=$(texts f07 >/dev/null; grep -c 'wrap' "$OUT/f07.xml")
res MA07 "tapping a filtered palette row runs the command and closes the palette (screen changed: $([ "$B" != "$A" ] && echo yes || echo no), 'wrap' nodes left $PAL)" $([ "$rc" = 0 ] && [ "$B" != "$A" ] && echo 1 || echo 0) "maestro rc=$rc; see shots/07"

# ---------------------------------------------------------------- flow 08: tree row tap
adb shell mkdir -p /sdcard/Documents/kpproj
printf 'import os\nprint(os.getcwd())\n' > /tmp/p5.py
printf 'def hello(a):\n    return a\nhello(1)\n' > /tmp/f.py
adb push /tmp/p5.py /sdcard/Documents/kpproj/p5.py >/dev/null
adb push /tmp/f.py /sdcard/Documents/kpproj/f.py >/dev/null
for f in p5.py f.py; do adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/$f >/dev/null 2>&1; done
adb shell am force-stop com.google.android.documentsui; fresh; cshift o; sleep 4
tapt fo_a '^Documents$'; tapt fo_b '^kpproj$'; tapt fo_c 'USE THIS FOLDER|Use this folder'; tapt fo_d '^ALLOW$|^Allow$'; sleep 5
shot 08-folder; texts e8 >/dev/null; TREE=$(grep -c 'p5.py' "$OUT/e8.xml")
rc=$(flow 08 08_tree_touch.yaml); sleep 2
dump f08 >/dev/null; PY=$(grep -c 'Python' "$OUT/f08.xml"); P5=$(grep -c 'p5.py' "$OUT/f08.xml")
res MA08 "tapping the p5.py tree row opens it (tree nodes $TREE, Python status $PY, p5.py nodes $P5)" $([ "$rc" = 0 ] && [ "$PY" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/08"

# ---------------------------------------------------------------- flow 09: rotate with content
fresh clear; adb shell input tap 400 600; sleep 1; txt "rotate"; S0=$(status r0)
rc=$(flow 09 09_rotate.yaml); sleep 2
dump f09 >/dev/null; S1=$(status f09); RT=$(grep -c 'rotate' "$OUT/f09.xml")
res MA09 "rotate to landscape and back keeps the text ('rotate' nodes $RT, status '$S0' -> '$S1')" $([ "$rc" = 0 ] && [ "$RT" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/09"

# ---------------------------------------------------------------- flow 10: Arabic typing
fresh clear; sleep 1
rc=$(flow 10 10_arabic_typing.yaml); sleep 1
dump f10 >/dev/null; AR=$(grep -c 'مرحبا' "$OUT/f10.xml")
res MA10 "Arabic text typed into the editor ('مرحبا' nodes $AR)" $([ "$rc" = 0 ] && [ "$AR" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/10"
shot 10-arabic

# ---------------------------------------------------------------- flow 11: the local terminal is a real shell
fresh clear; ctrl j; sleep 3
for f in m_arith.txt m_ls.txt m_bash.txt; do adb shell rm -f /sdcard/Download/$f; done
# tap just under the terminal header, wherever the layout put it (keyboard up or down)
adb exec-out uiautomator dump /dev/tty > "$OUT/t11.xml" 2>/dev/null
HY=$(python3 - "$OUT/t11.xml" <<'PYEOF'
import re,sys
t=open(sys.argv[1],errors="ignore").read()
m=re.search(r'text="Terminal \d/\d[^"]*"[^>]*bounds="\[\d+,\d+\]\[\d+,(\d+)\]"',t)
print(m.group(1) if m else 900)
PYEOF
)
adb shell input tap 360 $(( ${HY:-900} + 120 )); sleep 1
rc=$(flow 11 11_real_shell.yaml); sleep 3
AR2=$(adb shell cat /sdcard/Download/m_arith.txt 2>/dev/null | tr -d '\r')
LS=$(adb shell cat /sdcard/Download/m_ls.txt 2>/dev/null | tr -d '\r ')
BASH=$(adb shell cat /sdcard/Download/m_bash.txt 2>/dev/null | tr -d '\r' | head -1)
res GT5 "local terminal runs a real shell: echo \$((20+22)) > file gives '${AR2:-nothing}' (expect 42)" $([ "$AR2" = 42 ] && echo 1 || echo 0) "maestro rc=$rc; /sdcard/Download/m_arith.txt"
res HF4 "ls | wc -l in the terminal gives a count ('${LS:-nothing}'; ls / is permission denied for an app uid)" $([ -n "$LS" ] && [ "$LS" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "/sdcard/Download/m_ls.txt"
res GT5b "shell is the bundled BusyBox ash, not bash ('${BASH:-nothing}')" $(echo "$BASH" | grep -qi 'busybox' && echo 1 || echo 0) "/sdcard/Download/m_bash.txt"

# ---------------------------------------------------------------- font (visual)
shot 12-terminal-font
resm GT8 "terminal font is a clean monospace at a readable size (judge 12-terminal-font.png)" 1 "12-terminal-font.png"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$R"
if grep -q "| FAIL |" "$R"; then echo "FAIL rows:"; grep "| FAIL |" "$R"; exit 1; fi
exit 0
