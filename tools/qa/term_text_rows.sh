#!/usr/bin/env bash
# KeyPort terminal-text rows: the terminal's VISIBLE text, read from the accessibility node the pane now exposes.
# Usage: term_text_rows.sh app-debug.apk outdir
#
# Why this script exists. The terminal draws on a canvas, so uiautomator saw an empty View where the terminal is and
# four rows in the tree were manual only because nothing could read what the terminal showed: PTY0a (one clean line
# after typing), PTY10 (text after the shell work), HF5 ('clear' leaves no unknown-command text) and SH-1-key ('key'
# twice prints the public key twice). They are asserted here against the pane's own node
# (TerminalPane.onInitializeAccessibilityNodeInfo, class app.keyport.ide.TerminalPane) instead of against a screenshot.
#
# WHAT THE NODE IS, because the rows depend on it: the visible region of the active buffer, rows top..top+mRows-1,
# the same slice the renderer draws - not the scrollback. TXT5 is the row that proves the bound rather than trusting it.
#
# WHAT IT COSTS: nothing per frame. The node is built PER QUERY, inside onInitializeAccessibilityNodeInfo, which
# onDraw never calls - so a keystroke in the terminal costs what it cost before this node existed. One query copies
# the visible region once: mRows x mColumns characters, a few KB. Do not add a cache to fix a per-frame cost that
# does not exist; the thing to watch is a dump rate, not a frame rate.
#
# EXPECT=fix (default): every row must pass.
# EXPECT=notext: the same steps against a build without the node (tools/qa/mutations/terminal-text-off.patch). The six
# text rows must come back RED and the two route rows must stay GREEN, so a red row is attributable to the missing node
# and not to a route that never reached the terminal. Dispatch it with tools/qa/term_text_control_rows.sh.
#
# The rows are named TXT0..TXT5, not TT0..TT5: TT0-TT6 are the touch and IME rows in qa_touch*.sh (QA_MATRIX F06) and
# a second row answering to TT2 would make a matrix entry ambiguous.
#
# NOT COVERED, and not claimed: whether the text is MONOSPACE and readable - that is a font and pixels judgement and
# stays the visual one the old PTY10 made (the Roborazzi screenshot tests are where a font change would show).
#
# ---- row predicates: each row's verdict, pure, so tools/qa/term_text_selftest.sh can run every one of them on
# ---- evidence from a build with the node, a build without it, and the near misses in between, with no emulator.
t_lines() { # text needle -> how many lines are exactly needle
  printf '%s\n' "$1" | grep -cxF -- "$2" || true; }
t_occ() { # text needle -> how many times the fixed string occurs
  printf '%s\n' "$1" | grep -oF -- "$2" | wc -l; }
t_count() { # text -> how many non-empty lines
  printf '%s\n' "$1" | grep -c . || true; }
t_at() { # text needle -> 1-based line number of the first line that is exactly needle, 0 when absent
  printf '%s\n' "$1" | grep -nxF -- "$2" | head -1 | cut -d: -f1 | grep . || echo 0; }

tt0_ok() { # terminal text -> the node carries the pane's own text
  { [ -n "$1" ] && [ "$(t_count "$1")" -ge 1 ]; } && echo 1 || echo 0; }
tt1_ok() { # terminal text  marker -> exactly one line equal to the marker
  { [ "$(t_lines "$1" "$2")" = 1 ]; } && echo 1 || echo 0; }
tt2_ok() { # terminal text  first  second  third -> each appears once, in the order they were printed
  local a b c; a=$(t_at "$1" "$2"); b=$(t_at "$1" "$3"); c=$(t_at "$1" "$4")
  { [ "$(t_lines "$1" "$2")" = 1 ] && [ "$(t_lines "$1" "$3")" = 1 ] && [ "$(t_lines "$1" "$4")" = 1 ] \
    && [ "$a" -ge 1 ] && [ "$a" -lt "$b" ] && [ "$b" -lt "$c" ]; } && echo 1 || echo 0; }
tt3_ok() { # terminal text  marker -> the marker is gone, the screen still holds the prompt, no unknown-command text
  # The non-empty check is load-bearing: on a build with no node the text is empty, and "the marker is absent" is then
  # true for the wrong reason. This is the row that replaced HF5, whose old form passed on a dump with no terminal text.
  { [ "$(t_count "$1")" -ge 1 ] && [ "$(t_occ "$1" "$2")" = 0 ] && [ "$(t_occ "$1" unknown)" = 0 ] \
    && [ "$(t_occ "$1" 'not found')" = 0 ] && [ "$(t_occ "$1" 'command not')" = 0 ]; } && echo 1 || echo 0; }
tt4_ok() { # terminal text -> the public key was printed exactly twice
  { [ "$(t_occ "$1" 'ssh-rsa')" = 2 ]; } && echo 1 || echo 0; }
tt5_ok() { # terminal text  last  first -> the newest line is there, the oldest is not, and the node is screen-sized
  { [ "$(t_count "$1")" -le 60 ] && [ "$(t_lines "$1" "$2")" = 1 ] && [ "$(t_lines "$1" "$3")" = 0 ]; } && echo 1 || echo 0; }

# The verdict of a whole run: 0 when the rows held, non-zero otherwise. A function so the self-test can feed it
# results files it builds itself - the accounting is the one thing here no device run can test.
tt_bad() { # results.md  expect
  local f=$1 exp=$2 bad route
  case "$exp" in
    notext)
      # A control run is green only when the text rows came back RED and the route rows stayed GREEN.
      bad=$(grep -cE '\| (TXT0|TXT1|TXT2|TXT3|TXT4|TXT5) \|.*\| PASS \|' "$f" || true)
      route=$(grep -cE '\| (TXT-OPEN|TXT-ROUTE) \|.*\| FAIL \|' "$f" || true)
      echo "text rows that must have gone red on this build: $bad; route rows that must have passed: $route" >&2
      echo $((bad + route))
      ;;
    *)
      grep -c '| FAIL |' "$f" || true
      ;;
  esac
}

# The self-test sources this file for the predicates alone. Everything below this line starts an emulator run.
if [ "${TT_PREDICATES_ONLY:-0}" = 1 ]; then return 0 2>/dev/null || exit 0; fi

APK=$1; OUT=${2:-term-text-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [enter]=66 [esc]=111 [del]=67 [space]=62 [1]=8 [2]=9)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
texts() { dump "$1"; grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -v '^$'; }
rd()    { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf()   { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0; return 1; }
res()   { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
fresh() { adb shell am force-stop $PKG; [ "${1:-}" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }

# The terminal's visible text, off the pane's own node. Empty when the build has no such node, which is exactly what
# the control build looks like: the rows then fail instead of passing on a screenshot nobody read.
termtext() { # dump-name
  dump "$1"
  python3 - "$OUT/$1.xml" <<'PYX'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(r'<node [^>]*>', x):
    n = m.group(0)
    if 'class="app.keyport.ide.TerminalPane"' not in n:
        continue
    d = re.search(r'content-desc="([^"]*)"', n)
    sys.stdout.write(html.unescape(d.group(1)) if d else '')
    sys.exit(0)
PYX
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# ---- TXT-OPEN: the route every text row rides on. Reads the Compose header, not the pane's node, so it passes on a
# ---- build without the node and a red text row can be blamed on the node rather than on the terminal not opening.
fresh clear; ctrl j; sleep 4
texts open >/dev/null
H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/open.xml" | head -1)
res TXT-OPEN "Ctrl+J opens the terminal panel (header '${H:-none}')" $([ -n "$H" ] && echo 1 || echo 0) "open.xml"

# ---- TXT-ROUTE: the terminal takes typed input and its shell runs the command. A file on the device, read back, so
# ---- this row is independent of the node as well: it is the second route row the control run leans on.
NONCE=$(date +%s)
rmf tt_route.txt; line "echo TTSHELL > /sdcard/Download/tt_route.txt"; sleep 3
R=$(rd tt_route.txt)
res TXT-ROUTE "the terminal's shell runs a typed command (file says '${R:-nothing}')" $([ "$R" = TTSHELL ] && echo 1 || echo 0) "/sdcard/Download/tt_route.txt"

# ---- TXT0: the node itself.
T=$(termtext n0); N=$(t_count "$T")
res TXT0 "the pane exposes its visible text on its own accessibility node (${N} line(s) read)" $(tt0_ok "$T") "n0.xml"

# ---- TXT1 (was PTY0a): one clean line, not two and not none.
fresh clear; ctrl j; sleep 4
M1="TXT1OK$NONCE"; line "echo $M1"; sleep 3
T=$(termtext n1); C=$(t_lines "$T" "$M1")
res TXT1 "echo typed right after the terminal opens gives exactly ONE clean line of output ('$M1' x$C)" $(tt1_ok "$T" "$M1") "n1.xml"

# ---- TXT2 (was PTY10, the content half): three commands accumulate in the order they were run.
A="TXT2A$NONCE"; B="TXT2B$NONCE"; C="TXT2C$NONCE"
line "echo $A"; sleep 1; line "echo $B"; sleep 1; line "echo $C"; sleep 2
T=$(termtext n2)
res TXT2 "after shell work the visible text holds the last three outputs, once each, in the order they ran" $(tt2_ok "$T" "$A" "$B" "$C") "n2.xml"

# ---- TXT3 (was HF5): 'clear' actually empties the screen. The marker is what makes this a row: before the node existed
# ---- the old row only looked for the words 'unknown'/'not found' in a dump that had no terminal text at all, so it
# ---- passed on any build. Now it can see both the error text and the screen it was supposed to clear.
M3="TXT3MARK$NONCE"; line "echo $M3"; sleep 2
T=$(termtext n3a); BEFORE=$(t_occ "$T" "$M3")
line "clear"; sleep 3
T=$(termtext n3); AFTER=$(t_occ "$T" "$M3"); CLEAN=$(tt3_ok "$T" "$M3")
# The marker has to have been on screen first, or "it is gone" proves nothing about clear.
res TXT3 "'clear' empties the screen (marker before x$BEFORE, after x$AFTER) and prints no unknown-command text" \
  $([ "$BEFORE" -ge 1 ] && [ "$CLEAN" = 1 ] && echo 1 || echo 0) "n3a.xml n3.xml"

# ---- TXT4 (was SH-1-key): 'key' twice in the SAME tab prints the public key twice.
line "key"; sleep 3; line "key"; sleep 3
T=$(termtext n4); K=$(t_occ "$T" 'ssh-rsa')
res TXT4 "'key' typed twice in the same tab prints the public key twice (ssh-rsa x$K)" $(tt4_ok "$T") "n4.xml"

# ---- TXT5: the node is the VISIBLE REGION, not the scrollback. 200 lines through a 24-row screen: the newest is on
# ---- screen, the oldest has scrolled out of the node, and the node is screen-sized rather than transcript-sized.
seq -f 'L%03g' 1 200 > "$OUT/tt200.txt" 2>/dev/null || python3 -c "print('\n'.join('L%03d' % i for i in range(1,201)))" > "$OUT/tt200.txt"
adb push "$OUT/tt200.txt" /data/local/tmp/tt200.txt >/dev/null 2>&1; adb shell chmod 644 /data/local/tmp/tt200.txt
line "cat /data/local/tmp/tt200.txt"; sleep 6
T=$(termtext n5); L=$(t_count "$T")
res TXT5 "the node is the visible region, not the scrollback (${L} line(s), L200 x$(t_lines "$T" L200), L001 x$(t_lines "$T" L001))" $(tt5_ok "$T" L200 L001) "n5.xml"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
BAD=$(tt_bad "$OUT/results.md" "$EXPECT")
echo "rows that must not have failed: $BAD"
[ "$BAD" = 0 ]
