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
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
# The key's own bounds out of the uiautomator dump, never a hardcoded pixel: a layout or density change moves the
# target instead of missing it. Prints the key's centre, or nothing when the dump has no node for that key.
keyxy() { dump "$1" >/dev/null 2>&1
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); lab=sys.argv[2].strip().lower()
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    vals=[v for v in (re.search(r' text="([^"]*)"',n), re.search(r'content-desc="([^"]*)"',n)) if v]
    if any(v.group(1).strip().lower()==lab for v in vals):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# A row that measured nothing is MANUAL with the reason in front of the evidence, the shape control_assert.py counts
# as NO-SIGNAL. A precondition that was never met is not the feature failing, and it is not a pass either.
resn()  { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# terminal open (precondition for every row)
# The mark is the line count of the capture BEFORE this launch: the focus row below reads only lines after it, so a line an
# earlier launch wrote cannot pass it. An empty read after the mark is a FAIL, never 'nothing happened'.
MARK=$(wc -l < "$OUT/logcat-full.txt")
fresh clear
ctrl j; sleep 3
dump t0 >/dev/null; H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t0.xml" | head -1)
res PTY0 "Ctrl+J opens the terminal panel (header '${H:-none}')" $([ -n "$H" ] && echo 1 || echo 0) "t0.xml"

# PTY0f: the handoff itself, not the command that follows it. Ctrl+J sets the app's focus state to TERMINAL; this asserts the
# terminal view really took Android focus, and that it did so inside the 3000 ms a person needs before the first keystroke.
# Green means the handoff happened with a measured delay; red means it did not (or took longer), which is the state that loses
# the first typed command with no error anywhere. The delay comes from the app's own 'term: focus ok after=Nms' line.
# 3000 ms is deliberately SHORTER than the app's own 10 s claim budget: the row holds the product to what a person would accept,
# the app keeps trying past that so a slow device still gets a working terminal. Do not make the two numbers match.
FL=$(tail -n +$((MARK+1)) "$OUT/logcat-full.txt" | grep -E 'term: focus (ok|gave up) after=' | tail -1)
FD=$(printf '%s' "$FL" | sed -n 's/.*after=\([0-9][0-9]*\).*/\1/p')
res PTY0f "the terminal takes real Android focus after Ctrl+J, inside 3000 ms ('${FL:-no focus line}' -> ${FD:-no delay} ms)" $([ -n "$FD" ] && [ "$FD" -le 3000 ] && echo 1 || echo 0) "logcat-full.txt after line $MARK"

# PTY0a: type "echo hi" + Enter at once after opening; one clean line expected (judge PTY0a.png)
fresh clear; ctrl j; sleep 3; txt "echo hi"; key enter; sleep 2; shot PTY0a
resm PTY0a "echo hi + Enter typed right after opening gives one clean 'hi' line (judge PTY0a.png)" 1 "PTY0a.png"
# PTY0a-hw: same with no soft keyboard (hardware keyboard mode, no IME resize) to test the IME-resize theory
adb shell settings put secure show_ime_with_hard_keyboard 0; fresh clear; ctrl j; sleep 3; txt "echo hi"; key enter; sleep 2; shot PTY0a-hw
resm PTY0a-hw "echo hi typed with no IME shown (no resize): clean line? compare PTY0a.png (judge PTY0a-hw.png)" 1 "PTY0a-hw.png"
adb shell settings put secure show_ime_with_hard_keyboard 1
fresh clear; ctrl j; sleep 3
# PTY0b: the very first command after the terminal opens must run (no throwaway before it). The screen and the dump are kept
# with the row so a red says where the text went: the file alone cannot tell 'never ran' from 'ran, but wrote nothing there'.
rmf pty0b.txt; line "echo first > /sdcard/Download/pty0b.txt"; sleep 2
shot PTY0b; dump PTY0b
F=$(rd pty0b.txt); printf '%s\n' "${F:-<absent>}" > "$OUT/pty0b.txt"
res PTY0b "the first command typed right after the terminal opens runs ('${F:-nothing}')" $([ "$F" = first ] && echo 1 || echo 0) "/sdcard/Download/pty0b.txt; screen PTY0b.png; dump PTY0b.xml; content in pty0b.txt"
line "true"; sleep 1
# PTY1: is it a tty at all
rmf pty1.txt; line "tty > /sdcard/Download/pty1.txt"; sleep 2
T=$(rd pty1.txt); res PTY1 "the local terminal is a tty ('${T:-nothing}')" $(echo "$T" | grep -q '/dev/' && echo 1 || echo 0) "/sdcard/Download/pty1.txt"

# PTY2: a real window size, which only a PTY reports
rmf pty2.txt; line "stty size > /sdcard/Download/pty2.txt"; sleep 2
SZ=$(rd pty2.txt); ROWS=$(echo "$SZ" | awk '{print $1}')
res PTY2 "the terminal has a real window size (stty size: '${SZ:-nothing}')" $([ -n "$ROWS" ] && [ "$ROWS" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "/sdcard/Download/pty2.txt"

# PTY3: arithmetic and redirection (GT5)
rmf pty3.txt; line 'echo $((20+22)) > /sdcard/Download/pty3.txt'; sleep 2
A=$(rd pty3.txt); res GT5 "arithmetic and redirection: echo \$((20+22)) gives '${A:-nothing}' (expect 42)" $([ "$A" = 42 ] && echo 1 || echo 0) "/sdcard/Download/pty3.txt"

# PTY4: ls and a pipeline (HF4)
rmf pty4.txt; line 'ls /system | wc -l > /sdcard/Download/pty4.txt'; sleep 3
L=$(rd pty4.txt | tr -d ' '); res HF4 "ls and a pipe: 'ls /system' piped to 'wc -l' gives '${L:-nothing}' (expect >= 10)" $([ -n "$L" ] && [ "$L" -ge 10 ] 2>/dev/null && echo 1 || echo 0) "/sdcard/Download/pty4.txt"

# PTY5: environment variables
rmf pty5.txt; line 'echo $HOME > /sdcard/Download/pty5.txt'; sleep 2
HM=$(rd pty5.txt); res PTY5 "the shell has an environment ('\$HOME' = '${HM:-nothing}')" $([ -n "$HM" ] && echo 1 || echo 0) "/sdcard/Download/pty5.txt"

# PTY6: Ctrl+C interrupts a running command (needs a real signal path)
rmf pty6.txt; line "sleep 30"; sleep 2; ctrl c; sleep 1
line 'echo INT_OK > /sdcard/Download/pty6.txt'; sleep 3
I=$(rd pty6.txt); res PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again ('${I:-nothing}')" $([ "$I" = INT_OK ] && echo 1 || echo 0) "/sdcard/Download/pty6.txt"

# HF5 used to sit here and is deleted rather than repaired in place. It grepped a uiautomator dump for
# 'unknown'/'not found', and that dump has no terminal text in it at all - the terminal draws on a canvas - so the
# count was zero on every build and the row could never fail. The property is TXT3 in tools/qa/term_text_rows.sh,
# which reads the pane's accessibility node and needs a marker on screen before 'clear' to call the screen cleared.
# Pointing this row at that node instead would turn the gate red on every branch that does not carry the node yet,
# so the row leaves the gate rather than lying in it: the gate loses a claim it never actually made.

# PTY8: an interactive full-screen program (vi) renders and can write a file
rmf pty8.txt; line "vi /sdcard/Download/pty8.txt"; sleep 4; shot PTY8-vi-open
adb shell input keyevent ${K[i]}; sleep 1; txt "vi works"; sleep 1; adb shell input keyevent ${K[esc]}; sleep 1
line ":wq"; sleep 3; V=$(rd pty8.txt)
res PTY8 "vi opens, inserts and writes a file ('${V:-nothing}')" $([ -n "$V" ] && echo 1 || echo 0) "PTY8-vi-open.png /sdcard/Download/pty8.txt"

# PTY9: exit ends the session and the app stays alive
line "exit"; sleep 3; shot PTY9-exit; texts t9 >/dev/null; dump t9b >/dev/null
res PTY9 "exit closes the shell and the app stays alive" $(alive && echo 1 || echo 0) "PTY9-exit.png (judge: session closed, reconnect prompt)"
resm PTY10 "terminal text is monospace and readable after the shell work (judge PTY9-exit.png)" 1 "PTY9-exit.png"

# PTY11: Ctrl+Shift+W closes the (last) terminal and hides the panel; Ctrl+J reopens a fresh shell
fresh clear; ctrl j; sleep 3
dump t11a >/dev/null; H0=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11a.xml" | head -1)
adb shell input keycombination $CTRL $SHIFT ${K[w]}; sleep 2; shot PTY11-closed
dump t11b >/dev/null; H1=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11b.xml" | head -1)
res PTY11-CLOSE "Ctrl+Shift+W closes the last terminal and hides the panel (header before '${H0:-none}', after '${H1:-none}')" $([ -n "$H0" ] && [ -z "$H1" ] && echo 1 || echo 0) "PTY11-closed.png"
ctrl j; sleep 3; dump t11c >/dev/null; H2=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11c.xml" | head -1)
rmf pty11.txt; txt "echo pty11ok > /sdcard/Download/pty11.txt"; key enter; sleep 2; R11=$(rd pty11.txt)
res PTY11-REOPEN "Ctrl+J after closing reopens a fresh shell that runs commands (header '${H2:-none}', file says '${R11:-nothing}')" $([ -n "$H2" ] && [ "$R11" = pty11ok ] && echo 1 || echo 0) "t11c.xml /sdcard/Download/pty11.txt"; rmf pty11.txt

# PTY12: app chords reach the app while the terminal has focus (Ctrl+Shift+P/G/E, Ctrl+,); shell chords stay the terminal's
# A leak shows as stray text in the shell: "zqx" typed while the overlay is open must not prefix the next command.
fresh clear; ctrl j; sleep 3
texts a0 | grep -q 'View: Toggle Sidebar' && P0=1 || P0=0
cshift p; sleep 1; shot PTY12-palette; texts a1 > "$OUT/a1.txt"
grep -q 'View: Toggle Sidebar' "$OUT/a1.txt" && P1=1 || P1=0
txt zqx; key esc; sleep 1
rmf pty12a.txt; line 'echo APPCHORD_OK > /sdcard/Download/pty12a.txt'; sleep 3; Z=$(rd pty12a.txt)
res PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette (control before: $P0, expect 0; after: $P1, expect 1), Esc returns to the shell and nothing leaked ('${Z:-nothing}')" $([ "$P0" = 0 ] && [ "$P1" = 1 ] && [ "$Z" = APPCHORD_OK ] && echo 1 || echo 0) "PTY12-palette.png a1.txt /sdcard/Download/pty12a.txt"
cshift g; sleep 1; shot PTY12-git; texts a2 > "$OUT/a2.txt"
grep -q 'View: Toggle Sidebar' "$OUT/a2.txt" && G1=1 || G1=0
txt zqx; key esc; sleep 1
rmf pty12b.txt; line 'echo GIT_OK > /sdcard/Download/pty12b.txt'; sleep 3; Z=$(rd pty12b.txt)
res PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list (commands list shown: $G1, expect 0; screen differs from the shell: judge PTY12-git.png), Esc returns and nothing leaked ('${Z:-nothing}')" $([ "$G1" = 0 ] && [ "$Z" = GIT_OK ] && echo 1 || echo 0) "PTY12-git.png /sdcard/Download/pty12b.txt"
ctrl comma; sleep 2; shot PTY12-settings; texts a3 > "$OUT/a3.txt"
grep -q 'settings.json' "$OUT/a3.txt" && S1=1 || S1=0
res PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json (tab text present: $S1, expect 1)" $([ "$S1" = 1 ] && echo 1 || echo 0) "PTY12-settings.png a3.txt"

# PTY13: an IME commit while the Settings overlay is open must not reach the shell.
# WHY THIS ROW IS NOT `input text`, and must never be "simplified" back to it. `adb shell input text` injects KeyEvents,
# which the activity routes through dispatchKeyEvent; the guard lives on the pane's InputConnection.commitText
# (TerminalPane.typeText), and that is the path a soft keyboard uses. So a row that types with adb never calls the guarded
# function at all: the first control build, with `!showSettingsUi` deleted from ownsFocus, came back green on PTY13 and on
# PTY13-CTRL, because the overlay consumed the injected keys and nothing ever reached typeText. This row taps the soft
# keyboard's own key instead, so the character arrives as an IME commit, and the key's coordinates come from the
# uiautomator dump of the keyboard view so a layout or density change moves the target instead of missing it.
# THE SHAPE, and why it is not a pure negative. A letter typed at the end of an already-loaded line decides which file
# that line creates:
#   loaded: echo leak > /sdcard/Download/pty13a.txt     then the key 'z'     then Enter
#   guard holds -> the 'z' is dropped -> the line runs as loaded   -> pty13a.txt
#   guard gone  -> the 'z' lands      -> the line runs with a 'z'  -> pty13a.txtz
# PTY13 demands pty13a.txt WITH the shell's own output in it, so it also proves the line ran, and PTY13-CTRL taps the same
# key with no overlay open and demands pty13a.txtz, so a tap that missed the key cannot make PTY13 pass by doing nothing.
rmf pty13a.txt pty13a.txtz; fresh clear; ctrl j; sleep 3
txt "echo leak > /sdcard/Download/pty13a.txt"; sleep 1
ctrl comma; sleep 2
K13=$(keyxy k13 z); IU=$(imeup && echo up || echo down)
W13=$(grep -o 'package="[^"]*"' "$OUT/k13.xml" 2>/dev/null | sort -u | tr '\n' ' ')
if [ "$IU" != up ] || [ -z "$K13" ]; then
  resn PTY13 "an IME commit while the Settings overlay is open does not reach the shell" "the soft keyboard was ${IU} and the 'z' key ${K13:+was at $K13}${K13:-was not in the uiautomator dump} (windows in dump: ${W13:-none}), so the IME path was never exercised"
else
  adb shell input tap $K13; sleep 1; key esc; sleep 1; key enter; sleep 2
  A13=$(rd pty13a.txt); Z13=$(rd pty13a.txtz)
  res PTY13 "an IME key tapped while the Settings overlay is open does not reach the shell (pty13a.txt '${A13:-absent}', pty13a.txtz '${Z13:-absent}', key at $K13)" $([ "$A13" = leak ] && [ -z "$Z13" ] && echo 1 || echo 0) "key at $K13, keyboard ${IU}, windows in dump: ${W13:-none}; files /sdcard/Download/pty13a.txt and pty13a.txtz"
fi
fresh clear; ctrl j; sleep 3
rmf pty13a.txt pty13a.txtz; txt "echo leak > /sdcard/Download/pty13a.txt"; sleep 1
K13C=$(keyxy k13c z); IUC=$(imeup && echo up || echo down)
if [ "$IUC" != up ] || [ -z "$K13C" ]; then
  resn PTY13-CTRL "the same IME key tap with no overlay open lands in the shell" "the soft keyboard was ${IUC} and the 'z' key ${K13C:+was at $K13C}${K13C:-was not in the uiautomator dump}, so the tap that PTY13 depends on was never made"
else
  adb shell input tap $K13C; sleep 1; key enter; sleep 2
  C13=$(rd pty13a.txtz); C13A=$(rd pty13a.txt)
  res PTY13-CTRL "the same IME key tap with no overlay open lands in the shell (pty13a.txtz '${C13:-absent}', pty13a.txt '${C13A:-absent}', key at $K13C)" $([ "$C13" = leak ] && echo 1 || echo 0) "key at $K13C, keyboard ${IUC}; files /sdcard/Download/pty13a.txtz and pty13a.txt"
fi
fresh clear; ctrl j; sleep 3; cshift e; sleep 1; shot PTY12-explorer
resm PTY12-EXPLORER "Ctrl+Shift+E with the terminal focused moves focus to the file tree (judge PTY12-explorer.png: tree focused, explorer panel visible)" 1 "PTY12-explorer.png"
# PTY12-KEEP: terminal-owned chords are not stolen: Ctrl+Shift+V still pastes into the shell (copy mode and close covered above and in PTY11)
fresh clear; ctrl j; sleep 3
cshift f; sleep 1; shot PTY12-copymode
resm PTY12-KEEP "Ctrl+Shift+F in the terminal still enters terminal copy mode / find, not project search (judge PTY12-copymode.png)" 1 "PTY12-copymode.png"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
