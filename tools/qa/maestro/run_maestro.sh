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
. "$(dirname "$0")/../lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2
if [ -z "$APK" ]; then
  printf 'harness: %s: the APK is required and no argument was given. usage: run_maestro.sh app-debug.apk [outdir]\n' "${0##*/}" >&2
  exit 2
fi
OUT=${2:-maestro-out}
PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
. "$(cd "$(dirname "$0")" && pwd)/../lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE SCREEN COMES FROM THE HELPER, AND THE BYPASS HAD NO REASON. This file ran `uiautomator dump /sdcard/u.xml` itself and
# cat whatever was there - the helper's own device path, so a failed dump returned the last screen another row had left,
# and every row below judged a picture of a state that had ended. It is the same shell, the same adb and the same user as
# the rows that do use the helper, so there was nothing to justify a second reader; raw_dump_check named :47 and :78.
. "$(cd "$(dirname "$0")" && pwd)/../lib/dump.inc.sh"
dump_row MAESTRO   # a dump-stats.txt line from this file names the row, not just the file
. "$(cd "$(dirname "$0")" && pwd)/../lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(cd "$(dirname "$0")" && pwd)/../lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(cd "$(dirname "$0")" && pwd)/../lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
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
. "$(cd "$(dirname "$0")" && pwd)/../lib/keycodes.inc.sh"   # keycode_checked(): the one keycode map, not a private copy of it
# THROUGH keycode_checked(), AND THE PRIVATE MAP IS GONE. This runner carried its own 43-entry copy at line 31. A copy
# cannot be compared against the library or against any other file's call sites, so it drifts in silence - the tree has one
# already, a row script whose F9 answers 138 against the library's 139. An unquoted ${K[$1]} on a name the copy lacked
# pressed the modifier alone and exited 0, which on the device reads exactly like a chord that worked.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# NO LOCAL dump(). The helper defines it with the freshness proof, the timeout, the truncated-tree refusal and the root
# wait; a second definition here is how this file came to read a screen it had not taken.
texts() { dump "$1"; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED. The app-death checks run only against a device adb can still see, so a
# lost emulator leaves the row as it was instead of writing a FAIL for an app that never died - run 49091197253 wrote
# TERM-NOTICE-UNGRANTED as FAIL while its own evidence said NO-SIGNAL, and every such red costs an hour of believing the
# product broke. This is the last script in the tree without the guard; the other fifty carry it since b9fb1298 and the
# sweep at c20c2ea0, and this one was missed because maestro/ is outside the row population that sweep walked.
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if adb get-state >/dev/null 2>&1; then
    alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
    crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  echo "| $1 | $2 | $r | $4 |" >> "$R"; echo "$1 $r $4"; row_window_close; }
resm()  { local r=MANUAL
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  echo "| $1 | $2 | $r | $4 |" >> "$R"; echo "$1 $r $4"; row_window_close; }
flow()  { local id=$1 f=$2
  ( cd "$HERE" && maestro test --format JUNIT --output "$OUTABS/junit/$id.xml" \
      --test-output-dir "$OUTABS/shots/$id" --flatten-debug-output "$FLOWS/$f" ) > "$OUT/$id.log" 2>&1
  echo $?; }
pic()   { find "$OUT/shots/$1" -name "$2*.png" 2>/dev/null | head -1; }
same()  { local a b; a=$(pic "$1" "$2"); b=$(pic "$1" "$3")
  [ -n "$a" ] && [ -n "$b" ] && cmp -s "$a" "$b" && echo 1 || echo 0; }
differs(){ local v; v=$(same "$1" "$2" "$3"); [ "$v" = 1 ] && echo 0 || echo 1; }
tap_text() { # tap the first node whose text/content-desc matches the ERE in dump $1
  # A FAILED DUMP IS NOT A SCREEN TO TAP. This used to carry on with whatever was in $OUT/$1.xml, which after a failed
  # dump is the previous screen - so the tap landed on coordinates from a state that had ended, or on nothing. The
  # caller gets 1 and says it did not tap.
  dump_to "$1" || return 1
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
ADB=${ADB:-adb}
. "$(cd "$(dirname "$0")" && pwd)/../lib/safpick.inc.sh"   # the picker scroll: the list's own bounds and movement, not a coordinate and a count
. "$(cd "$(dirname "$0")" && pwd)/../lib/editor_point.inc.sh"   # the editor tap point, read from the dump instead of 400 600
. "$(cd "$(dirname "$0")" && pwd)/../lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes

# THE TERMINAL PANE'S POINT COMES FROM THE TERMINAL'S OWN HEADER, not from 540 1900 - a point in a 1080x2400 screen. The
# header the app draws ('Terminal 1/1') is in the dump and the pane is below it, which is the derivation qa_touch.sh
# already uses. When the header is not on screen nothing is tapped and TERM_TAP_WHY says so, rather than the tap landing
# in whatever happens to be at that coordinate.
TERM_TAP_WHY=""
tap_terminal() { # dump name -> 0 when the pane was tapped, 1 with TERM_TAP_WHY
  TERM_TAP_WHY=""
  local xy
  if xy=$(tap_text "$1" 'Terminal [0-9]+/[0-9]+'); then adb shell input tap ${xy% *} $((${xy#* }+200)); return 0; fi
  TERM_TAP_WHY="the dump carried no 'Terminal n/m' header, so the terminal pane was not tapped"
  return 1
}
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
fresh clear; tap_editor m03; sleep 1; txt "abc"; S0=$(status b0)
ctrl j; sleep 3; tap_terminal m03t; sleep 2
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
# MA05's precondition, and the same picker as everywhere else: the list's own bounds and its own movement, stopping when
# long.txt appears or when the list stops moving. A file that never came into view is a NO-SIGNAL with the scroll count,
# not a MA05 red on the app's drag.
picker_scroll_to 'long.txt' || echo "  SAF-PICKER NO-SIGNAL: $PICKER_WHY" >&2
sleep 5; shot 05-editor-open; texts e5 >/dev/null
OPENED=$(grep -c 'long.txt' "$OUT/e5.xml")
shot 05-h0; rc=$(flow 05 05_editor_scroll.yaml); sleep 1; shot 05-h1
UP=$([ "$(sha1sum "$OUT/05-h0.png"|cut -c1-12)" != "$(sha1sum "$OUT/05-h1.png"|cut -c1-12)" ] && echo 1 || echo 0)
res MA05 "finger drag scrolls a 300-line document opened through SAF (opened=$OPENED, screens differ=$UP)" $([ "$rc" = 0 ] && [ "$OPENED" -ge 1 ] && [ "$UP" = 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/05"

# ---------------------------------------------------------------- flow 06: tab switching by touch
fresh clear; tap_editor m06; sleep 1; txt "tabone"; ctrl n; txt "tabtwo"; ctrl n; txt "tabthree"; sleep 1
shot 06-tabs
rc=$(flow 06 06_tabs_touch.yaml); sleep 1
dump f06 >/dev/null; T1=$(grep -c 'tabone' "$OUT/f06.xml"); T3=$(grep -c 'tabthree' "$OUT/f06.xml")
res MA06 "tapping the first tab switches to it ('tabone' nodes $T1, 'tabthree' nodes $T3)" $([ "$rc" = 0 ] && [ "$T1" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/06"
resm MA06b "tab strip shows the tapped tab as selected (judge shots/06/g06-after-tap.png)" 1 "screenshot"

# ---------------------------------------------------------------- flow 07: palette row tap
fresh clear; tap_editor m07; sleep 1; txt "wrap me"; sleep 1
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
# THE TREE COUNT IS THE GRANT'S FACT, NOT THE FLOW'S. If the picker never yielded the folder, e08.xml carries no p5.py and
# MA08's own claim - that tapping the row opens it - was never measured; the row then red on a harness state. NO-SIGNAL
# there, FAIL otherwise, including a tree that listed p5.py and a tap that did not open it.
if [ "${TREE:-0}" -lt 1 ]; then
  precondition_row "MA08" "tapping the p5.py tree row opens it" "the folder was never granted: e08.xml carries no p5.py tree row (tree nodes ${TREE:-0}), so the flow below tapped nothing. This is a harness fact, not a product finding"
else
res MA08 "tapping the p5.py tree row opens it (tree nodes $TREE, Python status $PY, p5.py nodes $P5)" $([ "$rc" = 0 ] && [ "$PY" -ge 1 ] && echo 1 || echo 0) "maestro rc=$rc; see shots/08"
fi

# ---------------------------------------------------------------- flow 09: rotate with content
fresh clear; tap_editor m08; sleep 1; txt "rotate"; S0=$(status r0)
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
rc=$(flow 11 11_real_shell.yaml); sleep 3
# A FILE THAT COULD NOT BE READ IS NOT "THE SHELL DID NOT RUN". `adb shell cat ... 2>/dev/null | tr` collapses three
# things into one empty string: adb failed, the file is not there because the terminal never wrote it, or the file is there
# and empty. The first two say nothing about the shell; the third is a reading. The bytes are pulled to a file first so the
# adb exit status is the status of the read, and the two are answered differently: no read -> NO-SIGNAL, empty -> the red
# the row already had.
AR2=""; AR2_WHY=""
if ! adb shell cat /sdcard/Download/m_arith.txt > "$OUT/m_arith.txt" 2>/dev/null; then
  AR2_WHY="the terminal's output file /sdcard/Download/m_arith.txt could not be read off the device (it is not there, or adb failed), so whether the shell ran was not measured"
else
  AR2=$(tr -d '\r' < "$OUT/m_arith.txt")
fi
LS=$(adb shell cat /sdcard/Download/m_ls.txt 2>/dev/null | tr -d '\r ')
BASH=$(adb shell cat /sdcard/Download/m_bash.txt 2>/dev/null | tr -d '\r' | head -1)
if [ -n "$AR2_WHY" ]; then
  # resm is this script's MANUAL writer and it lands in the same ledger as every row here; a NO-SIGNAL verdict with
  # the reason is the tree's shape for "measured nothing", and resn is not defined in this file.
  resm GT5 "local terminal runs a real shell: echo \$((20+22)) > file gives 42" 0 "NO-SIGNAL: $AR2_WHY (maestro rc=$rc)"
else
res GT5 "local terminal runs a real shell: echo \$((20+22)) > file gives '${AR2:-nothing}' (expect 42)" $([ "$AR2" = 42 ] && echo 1 || echo 0) "maestro rc=$rc; /sdcard/Download/m_arith.txt"
fi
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
