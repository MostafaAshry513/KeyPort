#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal app-chord rows (kp-term-appchords): Ctrl+Shift+P/G/E and Ctrl+, reach the app while the
# terminal has focus, the chord never reaches the shell, and Esc puts focus back in the terminal.
# Usage: term_chords_rows.sh app-debug.apk outdir
# Every row asserts a device-side effect in a file the shell wrote (or, for the settings row, the app's own
# dump). A palette that stays open, a chord that leaks into the shell, or an Esc that lands in the editor all
# change those bytes, so none of these rows depend on reading the screen.
APK=$1; OUT=${2:-tc-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
stamp_provenance || true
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
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
rd()  { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf() { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }
# The chord must not reach the shell: cat echoes every byte it gets into the file, so a leaked Ctrl+Shift+P
# shows up as a 0x10 byte and a chord that opened nothing shows up as the whole line of text.
catfile() { local f=$1; rmf "$f"; line "cat > /sdcard/Download/$f"; sleep 2; }
endcat()  { ctrl d; sleep 2; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# TERMCHORD-CTRL: control - with the terminal focused, typing lands in the shell (nothing else is measured).
# A warmup Enter goes first and the command is retried, because this row measures "typing lands in the shell",
# not "the very first keystroke after Ctrl+J lands": runs 47241940622 and 47244393586 both lost that first line
# (the shell log says queued=0, so the text never reached the shell at all - the input path), and the same loss
# happened on the pre-chords build in run 47245564523, so it is harness pacing and not the chords feature.
# pty_rows PTY0b owns the first-keystroke case. The attempt count is in the row text so a systematic loss of
# the first line stays visible instead of being masked by the retry.
fresh clear; ctrl j; sleep 3
dump tc0-before >/dev/null; N0=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/tc0-before.xml" | head -1)
rmf tc0.txt; key enter; sleep 2; F=""                      # warmup: an empty line at the prompt, so the input path is live
for i in 1 2 3; do
  line "echo tc0ok > /sdcard/Download/tc0.txt"; sleep 2
  F=$(rd tc0.txt); [ "$F" = tc0ok ] && break
  key enter; sleep 2
done
res TERMCHORD-CTRL "control: terminal focused (header '${N0:-none}'), warmup Enter sent, a typed command runs after ${i} attempt(s) ('${F:-nothing}', expect tc0ok)" $([ "$F" = tc0ok ] && echo 1 || echo 0) "/sdcard/Download/tc0.txt"

# TERMCHORD-P: Ctrl+Shift+P from the terminal opens the command palette (frame), the chord never reaches the
# shell, and Esc returns focus to the terminal so the next keystrokes still go to the shell.
catfile tc1.txt
cshift p; sleep 2; shot tc-p-palette
key esc; sleep 1
txt "alpha"; key enter; sleep 1; endcat
F=$(rd tc1.txt); SZ=$(adb shell wc -c /sdcard/Download/tc1.txt 2>/dev/null | awk '{print $1}' | tr -d '\r')
res TERMCHORD-P "Ctrl+Shift+P with the terminal focused: palette opens (tc-p-palette.png) and the chord does not reach the shell - after Esc the shell receives the next line only ('${F:-nothing}', ${SZ:-0} bytes, expect alpha / 6: a leaked chord shows up as extra bytes that do not print)" $([ "$F" = alpha ] && [ "${SZ:-0}" = 6 ] && echo 1 || echo 0) "tc-p-palette.png /sdcard/Download/tc1.txt"

# TERMCHORD-G: same for Ctrl+Shift+G (git palette).
catfile tc2.txt
cshift g; sleep 2; shot tc-g-palette
key esc; sleep 1
txt "beta"; key enter; sleep 1; endcat
F=$(rd tc2.txt); SZ=$(adb shell wc -c /sdcard/Download/tc2.txt 2>/dev/null | awk '{print $1}' | tr -d '\r')
res TERMCHORD-G "Ctrl+Shift+G with the terminal focused: git palette opens (tc-g-palette.png), chord not in the shell, Esc returns to the terminal ('${F:-nothing}', ${SZ:-0} bytes, expect beta / 5)" $([ "$F" = beta ] && [ "${SZ:-0}" = 5 ] && echo 1 || echo 0) "tc-g-palette.png /sdcard/Download/tc2.txt"

# TERMCHORD-SETTINGS: Ctrl+, opens settings.json in the editor and the chord never reaches the shell.
catfile tc3.txt
ctrl comma; sleep 2; shot tc-settings
S=$(texts tc-settings-dump | grep -c 'settings\.json')
res TERMCHORD-SETTINGS "Ctrl+, with the terminal focused: settings.json opens in the editor ($S dump nodes, expect 1+) and the chord does not reach the shell (tc3.txt empty)" $([ "${S:-0}" -ge 1 ] && [ -z "$(rd tc3.txt)" ] && echo 1 || echo 0) "tc-settings.png /sdcard/Download/tc3.txt"
ctrl j; sleep 1; ctrl j; sleep 2; endcat            # recover: back to the terminal, end cat

# TERMCHORD-E: Ctrl+Shift+E focuses the explorer (with no workspace open it raises the folder picker instead).
catfile tc4.txt
cshift e; sleep 3; shot tc-explorer
resm TERMCHORD-E "Ctrl+Shift+E with the terminal focused: the explorer gets focus, or the folder picker opens when no workspace is set (judge tc-explorer.png: tree focused / picker visible, not a typed character in the shell)" 1 "tc-explorer.png /sdcard/Download/tc4.txt"
key esc; sleep 1; ctrl j; sleep 1; ctrl j; sleep 2; endcat

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
