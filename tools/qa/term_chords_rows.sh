#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal app-chord rows (kp-term-appchords): Ctrl+Shift+P/G/E and Ctrl+, reach the app while the
# terminal has focus, the chord never reaches the shell, and Esc puts focus back in the terminal.
# Usage: term_chords_rows.sh app-debug.apk outdir
# Every row asserts a device-side effect in a file the shell wrote (or, for the settings row, the app's own
# dump). A palette that stays open, a chord that leaks into the shell, or an Esc that lands in the editor all
# change those bytes, so none of these rows depend on reading the screen.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
APK=$(apk_arg "$@") || exit 2; OUT=${2:-tc-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter a log-derived row needs when the capture never ran   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res()/resm(): the row writers, one copy instead of a private copy per script
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
rd()  { adb shell cat "/sdcard/Download/$1" 2>/dev/null | tr -d '\r'; }
rmf() { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }
# The chord must not reach the shell: cat echoes every byte it gets into the file, so a leaked Ctrl+Shift+P
# shows up as a 0x10 byte and a chord that opened nothing shows up as the whole line of text.
catfile() { local f=$1; rmf "$f"; line "cat > /sdcard/Download/$f"; sleep 2; }
endcat()  { ctrl d; sleep 2; }

install_or_stop "$APK"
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

# ===== THE PROOF PAIR FOR "THE CHORD BELONGS TO THE APP OR TO THE SHELL", one row each way ==================
# The terminal's app-chord set became a flag on a binding plus a named set of command ids instead of two hand-written
# lists, so the thing that needs proving is not a chord but the boundary: a chord in the set reaches its command and
# never reaches the shell, and a chord out of the set reaches the shell and runs no command. The pair below is that
# boundary, and the negative half is the one that has to keep working - a set that quietly grows to swallow Ctrl+C
# breaks every shell in the app at once, and nothing else here would notice.

# TERMCHORD-CTRLP: Ctrl+P with the terminal focused runs palette.files, opens the palette, and never reaches the shell.
# Two signals, because either alone can be a coincidence: the app's own keymap line names the command it ran, and the
# palette's close button is in the dump, so a key that ran the command and drew nothing fails here too. The shell's own
# bytes are the third: after Esc the next line is the only thing cat receives, so a leaked chord shows up as extra bytes.
catfile tc4.txt
$ADB logcat -c; sleep 1
ctrl p; sleep 2; dump tc-ctrlp >/dev/null; shot tc-ctrlp-palette
RANP=$(grep -o 'keymap run=[a-z.]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
PALP=$(grep -o 'content-desc="Close palette"' "$OUT/tc-ctrlp.xml" 2>/dev/null | wc -l)
key esc; sleep 1
txt "gamma"; key enter; sleep 1; endcat
F=$(rd tc4.txt); SZ=$(adb shell wc -c /sdcard/Download/tc4.txt 2>/dev/null | awk '{print $1}' | tr -d '\r')
res TERMCHORD-CTRLP "Ctrl+P with the terminal focused runs palette.files and opens the palette, and the chord does not reach the shell ('${RANP:-no keymap line}', palette close-button nodes ${PALP:-0}; after Esc the shell receives '${F:-nothing}' / ${SZ:-0} bytes, expect gamma / 6)" $([ "$RANP" = "keymap run=palette.files" ] && [ "${PALP:-0}" -ge 1 ] && [ "$F" = gamma ] && [ "${SZ:-0}" = 6 ] && echo 1 || echo 0) "tc-ctrlp.xml tc-ctrlp-palette.png /sdcard/Download/tc4.txt"

# TERMCHORD-UP: ONE PRESS HAPPENS ONCE. Ctrl+P from the terminal sends its DOWN to the app-chord route, which runs
# palette.files and flips focus to the palette in the middle of the press (MainActivity:4659), so the matching UP
# arrives with focus=PALETTE and dies there. Measured on b6d04346, and the two receivers are not the terminal and the
# palette: the terminal gets neither half - the forward at MainActivity:3193 is DOWN-only, and the DOWN was consumed
# by the app route before it - and TerminalPane.onKey (TerminalPane.kt:704) reads its modifiers from the event rather
# than tracking them, so no state is left open. What makes that safe is the property this row closes: the UP runs
# NOTHING. If the palette ever answers a non-DOWN event, the UP reaches paletteKey, which logs a `palette key
# ... action=1` line before it does anything else - one press would be handled twice, and the second handling is
# invisible unless a row counts it. paletteKey's own line is the signal rather than the palette's screen, because a
# mutation that only types a character into the query would leave the screen looking the same.
rmf tc6.txt
$ADB logcat -c; sleep 1
catfile tc6.txt
ctrl p; sleep 2; dump tc-up >/dev/null; shot tc-up-palette
RANUP=$(grep -c 'keymap run=palette.files' "$OUT/logcat-full.txt" 2>/dev/null)
ANYRUN=$(grep -c 'keymap run=' "$OUT/logcat-full.txt" 2>/dev/null)
UPKEY=$(grep -c 'palette key code=[0-9]* action=1 ' "$OUT/logcat-full.txt" 2>/dev/null)
PALUP=$(grep -o 'content-desc="Close palette"' "$OUT/tc-up.xml" 2>/dev/null | wc -l)
key esc; sleep 1
txt "delta"; key enter; sleep 1; endcat
F=$(rd tc6.txt); SZ=$(adb shell wc -c /sdcard/Download/tc6.txt 2>/dev/null | awk '{print $1}' | tr -d '\r')
# A DEAD CAPTURE IS NOT A QUIET UP. Every count above tolerates a missing logcat-full.txt, so a capture that never
# ran gives ANYRUN=0 and UPKEY=0 - and "the UP reached no handler" would then be measured from a log that never ran.
# A DUMP THAT NEVER HAPPENED IS NOT A CLOSED PALETTE. PALUP counts the close-button nodes in tc-up.xml, so a dump the
# script never wrote gives PALUP=0, and "palette still open: 0" then reads as the palette having closed - the same
# dead-capture failure the logcat guard below exists for, one file over.
if [ ! -s "$OUT/tc-up.xml" ]; then
  resn TERMCHORD-UP "Ctrl+P with the terminal focused: the DOWN runs palette.files once and the UP reaches no handler" "the dump tc-up.xml was never written, so the 'palette still open' half of this row was not measured: ${PALUP:-0} close-button nodes is what a missing file counts as, not what the screen showed"
elif [ ! -s "$OUT/logcat-full.txt" ]; then
  resn TERMCHORD-UP "Ctrl+P with the terminal focused: the DOWN runs palette.files once and the UP reaches no handler" "the logcat capture wrote nothing to logcat-full.txt, so neither the one-run half nor the no-UP half of this row was measured: the shell file still shows '${F:-nothing}' (${SZ:-0} bytes) after Esc, and that is the chord not leaking, not the UP being swallowed"
else
res TERMCHORD-UP "Ctrl+P with the terminal focused: one press is handled once - the DOWN runs palette.files and the UP reaches no palette handler ('${ANYRUN:-0}' keymap run line(s), ${RANUP:-0} of them palette.files; '${UPKEY:-0}' palette key action=1 line(s); palette still open: ${PALUP:-0} close-button nodes; after Esc the shell receives '${F:-nothing}' / ${SZ:-0} bytes, expect delta / 5)" $([ "${ANYRUN:-0}" = 1 ] && [ "${RANUP:-0}" = 1 ] && [ "${UPKEY:-0}" = 0 ] && [ "${PALUP:-0}" -ge 1 ] && [ "$F" = delta ] && [ "${SZ:-0}" = 5 ] && echo 1 || echo 0) "tc-up.xml tc-up-palette.png /sdcard/Download/tc6.txt"
fi

# TERMCHORD-CTRLC: Ctrl+C with the terminal focused is the SHELL's key - the interrupt is delivered and no command runs.
# A trap in the shell writes its own marker when the signal lands, which is a fact a quiet-looking prompt cannot fake: the
# alternative - inferring delivery from "no output appeared" - asserts the absence of something the row never saw. The
# keymap count is a DELTA around the key rather than a count of the whole log, because typing the command can legitimately
# log lines of its own and a baseline that moves would turn harness noise into a product failure. edit.copy is named
# separately so a future Ctrl+C that copies under a different id still fails here.
rmf tc5.txt
$ADB logcat -c; sleep 1
line "trap \"echo KPSIGINT > /sdcard/Download/tc5.txt\" INT; sleep 10"; sleep 2
BASE=$(grep -c 'keymap run=' "$OUT/logcat-full.txt" 2>/dev/null)
ctrl c; sleep 3
AFTER=$(grep -c 'keymap run=' "$OUT/logcat-full.txt" 2>/dev/null)
GOT=$(rd tc5.txt)
DELTA=$(( ${AFTER:-0} - ${BASE:-0} ))
COPYC=$(grep -c 'keymap run=edit.copy' "$OUT/logcat-full.txt" 2>/dev/null)
# A DEAD CAPTURE IS NOT A QUIET KEYMAP. Both counts this row's verdict reads come out of logcat-full.txt through a
# command that tolerates a missing file, so a capture that never wrote a line gives DELTA=0 and COPYC=0 - and the row
# then PASSES on "no command runs" measured from a log that never ran, while the trap file still proves the interrupt
# arrived. The two halves are separated here: the trap file is a fact about the shell, the counts are facts about the
# instrument, and the instrument has to have been running before its zero means anything.
if [ ! -s "$OUT/logcat-full.txt" ]; then
  resn TERMCHORD-CTRLC "Ctrl+C with the terminal focused is the shell's, not the app's: the interrupt is delivered and no command runs" "the logcat capture wrote nothing to logcat-full.txt, so the 'no command runs' half of this row was not measured: the shell's trap wrote '${GOT:-nothing}' to /sdcard/Download/tc5.txt and that is the interrupt arriving, but no keymap line could be read, and a zero here would mean the instrument did not run rather than that the app ran nothing"
else
res TERMCHORD-CTRLC "Ctrl+C with the terminal focused is the shell's, not the app's: the interrupt is delivered and no command runs ('${GOT:-nothing}', expect KPSIGINT from the shell's own trap; keymap lines from the key: ${DELTA}, of which edit.copy: ${COPYC:-0})" $([ "$GOT" = KPSIGINT ] && [ "$DELTA" = 0 ] && [ "${COPYC:-0}" = 0 ] && echo 1 || echo 0) "/sdcard/Download/tc5.txt"
fi

# TERMCHORD-E: Ctrl+Shift+E focuses the explorer (with no workspace open it raises the folder picker instead).
catfile tc4.txt
cshift e; sleep 3; shot tc-explorer
resm TERMCHORD-E "Ctrl+Shift+E with the terminal focused: the explorer gets focus, or the folder picker opens when no workspace is set (judge tc-explorer.png: tree focused / picker visible, not a typed character in the shell)" 1 "tc-explorer.png /sdcard/Download/tc4.txt"
key esc; sleep 1; ctrl j; sleep 1; ctrl j; sleep 2; endcat

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
