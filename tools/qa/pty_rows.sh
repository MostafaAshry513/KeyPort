#!/usr/bin/env bash
# KeyPort terminal PTY rows: is the local terminal a real shell on a real PTY?
# Usage: pty_rows.sh app-debug.apk out-dir
# Each row asserts a device-side effect (a file the shell wrote, a terminal state) and fails if
# the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-pty-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$(dirname "$0")/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers the cold start calls, in one home
. "$(dirname "$0")/lib/dump.inc.sh"     # dump_to(): what the screen helpers read through
. "$(dirname "$0")/lib/count.inc.sh"   # dcnt(): occurrence count, or nothing when the file was not written
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE PRIVATE dump() IS GONE, AND THIS IS THE SECOND OF THE THREE SHADOWERS TO LOSE IT. It was defined two lines below
# the source that provides the certified read, so every dump in this driver went through a body that never deletes the
# device file, never checks that uiautomator wrote one, and cats whatever is there when the dump fails. Its outdir showed
# it: on cf5bc1eb five dumps (a0, t0, t11a, td0, ty0) were byte-identical at md5 0f530a97 and two more pairs repeated, so
# this script's 0 FAIL was a verdict read through the same uncertified body as before. lib/dump.inc.sh:139 has the
# signature this driver calls (dump NAME [DEVICE_PATH]), so no call site changes.
# TEXTS READS BOTH ATTRIBUTES A NODE CAN CARRY, IN THE ORDER tap_text MATCHES THEM. The reader itself is
# lib/text_attrs.inc.sh - one copy, with its sidecar - because R06-TERMINAL in caret_rows.sh reads the same surface and a
# second copy is how the two would drift into disagreeing about what the terminal said.
texts() { dump "$1"; text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" "${2:-both}"; }
texts_existing() { text_attrs_read "$OUT/$1.xml" "$OUT/$1.textsrc.txt" "${2:-both}"; }   # parse the dump already on disk
alive() { adb shell pidof $PKG >/dev/null; }

# THE KEYBOARD A ROW IS MEASURED IN, READ FROM THE DEVICE AND THE AVD, NOT ASSUMED. Two runs of one build disagreed about
# the PTY12 chords - the certified gate PASSED PTY12-PALETTE and PTY12-SETTINGS, a verified build on the box FAILED both -
# and neither had recorded hw.keyboard or the IME setting, so neither could say which verdict the build had earned. A
# verdict about a chord is a verdict about a keyboard. qa_guest2.sh reads the same file with the same sed.
hwkeyboard() { # -> the running AVD's hw.keyboard (yes|no|absent), or why it cannot be read
  local name f v n
  name=$(adb emu avd name 2>/dev/null | head -1 | tr -d '\r')
  if [ -n "$name" ]; then
    f="$HOME/.android/avd/$name.avd/config.ini"
  else
    # NOT AN EMULATOR, OR adb emu REFUSED: the config is readable only when the box has exactly one AVD. Two configs is not
    # a choice this reader may make - taking the first would certify these rows in whichever AVD the directory order put
    # first, which is the defect first_of_many_check exists for - so lib/pick.inc.sh's pick_one names every candidate and
    # refuses, and that sentence is what the row's NO-SIGNAL carries instead of a keyboard it guessed at.
    local cfgs=("$HOME"/.android/avd/*.avd/config.ini)
    [ -e "${cfgs[0]}" ] || { echo "unreadable"; return; }
    f=$(pick_one "the AVD config on this box" "${cfgs[@]}" 2>&1) || { _prc=$?
      # A REFUSAL IS NOT AN UNREADABLE BOX. 3 means two AVDs were found and this reader will not choose between them - the
      # row says so with the sentence that names both, instead of reporting a box it could not read.
      [ "$_prc" = 3 ] && { echo "refused: $f"; return; }
      echo "unreadable: $f"; return; }
  fi
  [ -n "$f" ] && [ -f "$f" ] || { echo "unreadable"; return; }
  # A TOLERANT KEY, because the line's spelling is not ours to choose: avdmanager writes "hw.keyboard = no" with spaces around
  # the equals and some tools write "hw.keyboard=no". The strict pattern saw neither of the first kind, so the row reported
  # hw.keyboard=absent on a device that was the right profile the whole time and refused to judge the chord - a blind parser
  # read as a missing keyboard.
  v=$(sed -n 's/^hw\.keyboard *= *//p' "$f" | head -1 | tr -d '\r')
  printf '%s' "${v:-absent}"
}
imehard() { adb shell settings get secure show_ime_with_hard_keyboard 2>/dev/null | tr -d '\r' | head -1; }
nowms() { date +%s%3N; }
# THE SURFACE IS WAITED FOR, NOT READ ON A TIMER. A fixed `sleep 1` before the read is the TT5 shape: on a slower profile the
# row read the screen before the surface existed and called it a product failure. The box's own log at the moment of the
# chord carries "settings-ime bridge show (focus=PALETTE)" and "settings-ime dispatch imeShown=true" - the palette did come
# up - while the row scored "after 0, expect 1". This polls the dump until the needle is on screen or the limit runs out,
# and prints how long it took, because "palette after 0" and "palette after 1.8 s" are different claims and only the second
# one is about the app. The figure is an upper bound: every poll is a full uiautomator dump, which costs about 1.5 s itself.
await_text() { # dump-id  needle-ERE  limit-ms -> "1.8" and 0 when the surface arrived, "" and 1 when it did not
  local id=$1 pat=$2 lim=${3:-8000} t0 t
  t0=$(nowms)
  while :; do
    texts "$id" text > "$OUT/$id.txt" 2>/dev/null
    if grep -qE -- "$pat" "$OUT/$id.txt" 2>/dev/null; then
      t=$(nowms); awk -v d=$((t - t0)) 'BEGIN{printf "%.1f", d/1000}'; return 0
    fi
    t=$(nowms); [ $((t - t0)) -lt "$lim" ] || return 1
    sleep 0.3
  done
}
# A CITED DUMP FILE ALWAYS EXISTS AND SAYS WHAT WAS LOOKED AT. await_text writes the dump's text on every poll, but a poll
# whose dump yields no text leaves the file empty, and an empty cited file is refused by the emitter's evidence check
# (lib/row_cells.inc.sh: a row cannot stand on a file this run "did not write or left empty") - so a row that measured its
# chord correctly goes NO-SIGNAL about its own cell. One line, written only when there is nothing else to write.
await_note() { # dump-id  what-was-looked-for  limit-ms
  [ -s "$OUT/$1.txt" ] || printf '# no dump text for %s within %sms, so this file records the empty read rather than a reading\n' "$2" "${3:-8000}" > "$OUT/$1.txt"
}
logmark() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0; }
since_mark() { tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null; }
# THE APP'S OWN FOCUS FIELD IS THE PORTABLE WITNESS. Every key the app dispatches logs
# `dpad-key code=<k> action=<a> focus=<Focus> edFocus=<b> primary=<b>` (MainActivity.kt:1960), so one keystroke after the
# chord says where the app's focus actually went. That is portable where a dump is not: on the box's kvmtest profile the
# palette takes focus and its rows never reach the uiautomator dump, and a row that greps dump text calls that a product
# FAIL. It also separates the two states a dump alone cannot: "the surface is up and this profile's dump does not carry
# its rows" from "the chord never opened it".
focus_of_key() { # log-mark  keycode -> the focus word of the first such key the app logged, or "" when it logged none
  # BOUNDED, because the log is written by another process: three tries over about three seconds, then the empty answer
  # that makes the row say it cannot tell rather than guessing.
  local i v
  for i in 1 2 3 4; do
    v=$(since_mark "$1" | grep -m1 -oE "dpad-key code=${2} action=[0-9]+ focus=[A-Za-z]+" | sed -E 's/.*focus=//')
    [ -n "$v" ] && { printf '%s' "$v"; return 0; }
    sleep 0.8
  done
  printf '%s' ""
}
imehard_set() { # 0|1 -> the value the device holds afterwards, read back rather than assumed
  adb shell settings put secure show_ime_with_hard_keyboard "$1" >/dev/null 2>&1
  local v; v=$(imehard); printf '%s' "${v:-none}"
}

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature why : the row could not reach its subject; never a PASS, never a FAIL on the feature
  # lib/rows.inc.sh carries this for the non-gated scripts and row_cells.inc.sh carries res() and resm(); this file needs
  # the NO-SIGNAL writer for the injection case and does not source rows.inc.sh, so the contract is repeated here.
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_read(): text and content-desc, one reader
. "$(cd "$(dirname "$0")" && pwd)/lib/pick.inc.sh"   # pick_one(): one candidate, or a refusal that names every one
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"   # tv_type(): type, read back, and only then measure
. "$(cd "$(dirname "$0")" && pwd)/lib/term_verified.inc.sh"   # vline(), one reader for terminal input
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echoes "x y" if found
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
# A read that FAILED and a command that wrote NOTHING must not look the same in the artifact: the content file is
# pure content on a successful read (empty means the command returned nothing), a failed read writes a sentinel line
# into it, and its companion records the adb exit status and the byte count either way (GATE.md:186).
# THE COPY IS NAMED dev-<name>.txt, NOT <name>.txt. PTY0b's own printf below writes $OUT/pty0b.txt, so a function
# writing that path would leave the companion's byte count describing a file the row had already overwritten.
# AND A FAILED READ PRINTS NOTHING TO THE ROW. PTY5 and PTY8 judge their read with a bare -n, so a sentinel on stdout
# would turn a transport failure into a PASS; the sentinel belongs in the file the cell cites, not in the value the
# row judges. On a failure the row reds exactly as it did before, and the file it cites says why.
rd()    { local raw rc n f="$OUT/dev-${1%.txt}.txt"; raw=$(adb shell cat "/sdcard/Download/$1" 2>/dev/null); rc=$?
          if [ "$rc" -eq 0 ]; then printf '%s' "$raw" | tr -d '\r' > "$f"
          else printf '# READ FAILED: adb shell cat /sdcard/Download/%s exited %s\n' "$1" "$rc" > "$f"; fi
          n=$(wc -c < "$f" | tr -d ' ')
          printf 'path=/sdcard/Download/%s exit=%s bytes=%s\n' "$1" "$rc" "$n" > "$f.read.txt"
          if [ "$rc" -eq 0 ]; then cat "$f"; fi; }
rmf()   { for f in "$@"; do adb shell rm -f "/sdcard/Download/$f"; done; }

# A HOST SELF-TEST SOURCES THIS FILE FOR ITS HELPERS, the way r12_rows.sh is sourced with R12_HELPERS_ONLY=1: every
# helper above is defined and nothing below runs, so pty_vline_selftest.sh drives the real vline() against a fake adb
# instead of a copy of it that could pass while the file was broken.
[ "${PTY_HELPERS_ONLY:-0}" = 1 ] && return 0

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
# The launcher on this image hangs and throws an ANR dialog over the app (run 47862863201: "Pixel Launcher isn't
# responding" was the top window when PTY0's Ctrl+J arrived). Suppress the dialog as setup; a real app ANR is still
# caught, because crashed() reads "ANR in $PKG" from logcat rather than looking for the dialog. The put, the read-back
# and the ledger are lib/anr.inc.sh, the one copy every script shares.
anr_suppress "$OUT" setup || true

# terminal open (precondition for every row)
# The mark is the line count of the capture BEFORE this launch: the focus row below reads only lines after it, so a line an
# earlier launch wrote cannot pass it. An empty read after the mark is a FAIL, never 'nothing happened'.
MARK=$(wc -l < "$OUT/logcat-full.txt")
fresh clear
# An ANR dialog from anything on the runner (the launcher hangs on this image) takes the first Ctrl+J and PTY0 then reads
# 'header none' with nothing to show why: measured on run 47853042837, t0.xml was "Pixel Launcher isn't responding". So
# dismiss any dialog and confirm the app is the foreground package before the chord, and print what was on screen if it
# still is not.
# The dismissal used to call tapt(), which this script never defined, so `|| break` fired on the first iteration and
# nothing was ever dismissed (run 47862863201: PTY0 and PTY0f FAIL with the ANR dialog still the top window). Now the
# loop dismisses, relaunches and re-reads until the app itself is the foreground package, and reports what was on
# screen if it never gets there.
fgapp() {
  local i p
  for i in $(seq 1 12); do
    tapt anr1 'Wait|Close app|OK' >/dev/null 2>&1 || true
    adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1
    sleep 2
    texts pre0 >/dev/null 2>&1
    p=$(grep -o 'package="[^"]*"' "$OUT/pre0.xml" 2>/dev/null | sort -u | tr '\n' ' ')
    case "$p" in *app.keyport.ide*) printf '%s' "$p"; return 0;; esac
  done
  printf '%s' "$p"; return 1
}
PRE0=$(fgapp)
ctrl j; sleep 3
dump t0 >/dev/null; H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t0.xml" | head -1)
res PTY0 "Ctrl+J opens the terminal panel (header '${H:-none}')" $([ -n "$H" ] && echo 1 || echo 0) "t0.xml; foreground before the chord: ${PRE0:-no dump}"

# PTY0f: the handoff itself, not the command that follows it. Ctrl+J sets the app's focus state to TERMINAL; this asserts the
# terminal view really took Android focus, and that it did so inside the 3000 ms a person needs before the first keystroke.
# Green means the handoff happened with a measured delay; red means it did not (or took longer), which is the state that loses
# the first typed command with no error anywhere. The delay comes from the app's own 'term: focus ok after=Nms' line.
# 3000 ms is deliberately SHORTER than the app's own 10 s claim budget: the row holds the product to what a person would accept,
# the app keeps trying past that so a slow device still gets a working terminal. Do not make the two numbers match.
# The measurement is anchored to the event, not to the code that starts the claim: the app logs 'term: handoff start t=<uptime>'
# the moment focus is set to TERMINAL, before the pane exists, and 'term: focus ok ... t=<uptime>' when the pane really takes
# Android focus. PTY0f subtracts the two, so moving where the claim is started cannot change what the row measures.
tail -n +$((MARK+1)) "$OUT/logcat-full.txt" > "$OUT/pty0f-tail.txt"
HN=$(grep -nE 'term: handoff start t=[0-9]+' "$OUT/pty0f-tail.txt" | tail -1 | cut -d: -f1)
HSTART=$(sed -n "${HN:-0}p" "$OUT/pty0f-tail.txt" | sed -n 's/.*t=\([0-9][0-9]*\).*/\1/p')
FL=""; [ -n "$HN" ] && FL=$(tail -n +$((HN+1)) "$OUT/pty0f-tail.txt" | grep -E 'term: focus (ok|gave up) after=' | head -1)
FT=$(printf '%s' "$FL" | sed -n 's/.*t=\([0-9][0-9]*\).*/\1/p')
FD=""; [ -n "$HSTART" ] && [ -n "$FT" ] && [ "$FT" -ge "$HSTART" ] && FD=$((FT-HSTART))
res PTY0f "the terminal takes real Android focus after Ctrl+J, inside 3000 ms measured from the handoff marker ('${FL:-no focus line}' - handoff t=${HSTART:-none} -> ${FD:-no delay} ms)" $([ -n "$FD" ] && [ "$FD" -le 3000 ] && echo 1 || echo 0) "logcat-full.txt after line $MARK; handoff marker ${HSTART:-none}, focus ok ${FT:-none}"

# PTY0g: CTRL+J WITH THE SETTINGS OVERLAY OPEN, AND THE KEYSTROKE THAT HAS TO LAND. The defect: the chord set termOpen and
# goFocus(TERMINAL) under an overlay that still covered the window, so ownsFocus() was false and the guard dropped every
# keystroke while the screen said nothing. A row that asserts the overlay closed would PASS on that build, because the
# overlay closing is not the claim - the claim is that the TERMINAL received the next character. So the row types a marker
# at the shell, requires the shell to have run it (the file it writes is read back), and then requires the app's own three
# clocked lines in order: the restore that hands the keyboard back, the handoff that claims the terminal after it, and the
# pane answering that it took focus. All three carry clocks, so the order is assertable rather than assumed.
palcmd "Settings: Open Settings"; sleep 3; texts g0 >/dev/null
CS=$(dcnt "$OUT/g0.xml" 'Close settings')
ctrl j; sleep 3
rmf pty0g.txt
vline "echo pty0g > /sdcard/Download/pty0g.txt" && T0GOK=1 || T0GOK=0
sleep 1; key enter; sleep 3
R0G=$(adb shell cat /sdcard/Download/pty0g.txt 2>/dev/null | tr -d '\r')
tail -n +$((MARK+1)) "$OUT/logcat-full.txt" > "$OUT/pty0g-tail.txt"
SR=$(grep -nE 'settings-return prevFocus=.*restored=.*imeWasUp=.*keyboardUp=' "$OUT/pty0g-tail.txt" | tail -1 | cut -d: -f1)
HS=$(grep -nE 'term: handoff start t=[0-9]+' "$OUT/pty0g-tail.txt" | tail -1 | cut -d: -f1)
FO=$(grep -nE 'term: focus ok after=[0-9]+ t=[0-9]+' "$OUT/pty0g-tail.txt" | tail -1 | cut -d: -f1)
res PTY0g "Ctrl+J with Settings open gives the TERMINAL the next keystroke: the shell ran the marker the row typed ('${R0G:-nothing}'), and the app's own lines run in order - settings-return at ${SR:-none}, term: handoff start at ${HS:-none}, term: focus ok at ${FO:-none}" $([ "${CS:-0}" -ge 1 ] && [ "${T0GOK:-0}" = 1 ] && [ "${R0G:-}" = pty0g ] && [ -n "${SR:-}" ] && [ -n "${HS:-}" ] && [ -n "${FO:-}" ] && [ "$SR" -lt "$HS" ] && [ "$HS" -lt "$FO" ] && echo 1 || echo 0) "g0.xml pty0g-tail.txt pty0g.txt"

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
# THE FIRST COMMAND AFTER THE TERMINAL OPENS IS THE SUBJECT, so nothing may be typed before it - not even a throwaway to
# make a read easier. The typing is verified instead: vline types the command, reads the pane's input line back, and only
# presses Enter once the shell holds exactly what was sent. A delivery that never arrives is NO-SIGNAL about the injection.
rmf pty0b.txt; vline "echo first > /sdcard/Download/pty0b.txt" && T0BOK=1 || T0BOK=0
sleep 2
shot PTY0b; dump PTY0b
# THE TERMINAL'S OWN NODE IS EVIDENCE HERE, NOT A JUDGEMENT. A red PTY0b has to say whether the shell ever echoed the
# command, and the screen is on the node - in content-desc, which the reader could not see before lib/text_attrs.inc.sh.
T0B=$(texts_existing PTY0b | grep -m1 'keyport\$' | cut -c1-160)
T0BSRC=$(head -1 "$OUT/PTY0b.textsrc.txt" 2>/dev/null | cut -c1-80)
F=$(rd pty0b.txt); printf '%s\n' "${F:-<absent>}" > "$OUT/pty0b.txt"
if [ "$T0BOK" = 1 ]; then
  res PTY0b "the first command typed right after the terminal opens runs ('${F:-nothing}')" $([ "$F" = first ] && echo 1 || echo 0) "dev-pty0b.txt dev-pty0b.txt.read.txt; screen PTY0b.png; dump PTY0b.xml; terminal node: '${T0B:-none}' (${T0BSRC:-no sidecar}); typed in ${TV_ATTEMPT} attempt(s)"
else
  resn PTY0b "the first command typed right after the terminal opens runs" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}; nothing was submitted, so this says nothing about the terminal (screen PTY0b.png; dump PTY0b.xml; terminal node: '${T0B:-none}')"
fi
line "true"; sleep 1
# PTY1: is it a tty at all
rmf pty1.txt
if vline "tty > /sdcard/Download/pty1.txt"; then sleep 2
  T=$(rd pty1.txt); res PTY1 "the local terminal is a tty ('${T:-nothing}')" $(echo "$T" | grep -q '/dev/' && echo 1 || echo 0) "dev-pty1.txt dev-pty1.txt.read.txt; typed in ${TV_ATTEMPT} attempt(s)"
else resn PTY1 "the local terminal is a tty" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY2: a real window size, which only a PTY reports
rmf pty2.txt
if vline "stty size > /sdcard/Download/pty2.txt"; then sleep 2
  SZ=$(rd pty2.txt); ROWS=$(echo "$SZ" | awk '{print $1}')
  res PTY2 "the terminal has a real window size (stty size: '${SZ:-nothing}')" $([ -n "$ROWS" ] && [ "$ROWS" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "dev-pty2.txt dev-pty2.txt.read.txt; typed in ${TV_ATTEMPT} attempt(s)"
else resn PTY2 "the terminal has a real window size" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY3: arithmetic and redirection (GT5)
rmf pty3.txt
if vline 'echo $((20+22)) > /sdcard/Download/pty3.txt'; then sleep 2
  A=$(rd pty3.txt); res GT5 "arithmetic and redirection: echo \$((20+22)) gives '${A:-nothing}' (expect 42)" $([ "$A" = 42 ] && echo 1 || echo 0) "dev-pty3.txt dev-pty3.txt.read.txt; typed in ${TV_ATTEMPT} attempt(s)"
else resn GT5 "arithmetic and redirection" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY4: ls and a pipeline (HF4)
rmf pty4.txt
if vline 'ls /system | wc -l > /sdcard/Download/pty4.txt'; then sleep 3
  L=$(rd pty4.txt | tr -d ' '); res HF4 "ls and a pipe: 'ls /system' piped to 'wc -l' gives '${L:-nothing}' (expect >= 10)" $([ -n "$L" ] && [ "$L" -ge 10 ] 2>/dev/null && echo 1 || echo 0) "dev-pty4.txt dev-pty4.txt.read.txt; typed in ${TV_ATTEMPT} attempt(s)"
else resn HF4 "ls and a pipe" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY5: environment variables
rmf pty5.txt
if vline 'echo $HOME > /sdcard/Download/pty5.txt'; then sleep 2
  HM=$(rd pty5.txt); res PTY5 "the shell has an environment ('\$HOME' = '${HM:-nothing}')" $([ -n "$HM" ] && echo 1 || echo 0) "dev-pty5.txt dev-pty5.txt.read.txt; typed in ${TV_ATTEMPT} attempt(s)"
else resn PTY5 "the shell has an environment" "the command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY6: Ctrl+C interrupts a running command (needs a real signal path)
# THE INTERRUPT IS A STATE, NOT A TYPED LINE, SO IT IS READ AS ONE. sleep 30 is verified like any other line; Ctrl+C is a
# keyevent with nothing to read back; what the row can prove is that the shell came back to a bare prompt - without that,
# the marker command would be typed into a shell that is still sleeping and the row would blame the interrupt for a
# dropped keystroke.
rmf pty6.txt
if vline "sleep 30"; then
  sleep 2; ctrl c
  idle_wait pty6idle 10; IRC=$?
  if [ "$IRC" = 2 ]; then resn PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again" "$(pane_unreadable_why pty6idle)"
  elif [ "$IRC" = 0 ]; then
    if vline 'echo INT_OK > /sdcard/Download/pty6.txt'; then sleep 3
      I=$(rd pty6.txt); res PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again ('${I:-nothing}')" $([ "$I" = INT_OK ] && echo 1 || echo 0) "dev-pty6.txt dev-pty6.txt.read.txt; prompt back within the 10 s bound; marker typed in ${TV_ATTEMPT} attempt(s)"
    else resn PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again" "the marker command never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
    fi
  else resn PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again" "the shell never returned to a bare prompt within 10 s of Ctrl+C, so the interrupt cannot be told from a keystroke that never arrived (pty6idle.xml)"
  fi
else resn PTY6 "Ctrl+C interrupts sleep 30 and the prompt answers again" "the 'sleep 30' line never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# HF5 used to sit here and is deleted rather than repaired in place. It grepped a uiautomator dump for
# 'unknown'/'not found', and that dump has no terminal text in it at all - the terminal draws on a canvas - so the
# count was zero on every build and the row could never fail. The property is TXT3 in tools/qa/term_text_rows.sh,
# which reads the pane's accessibility node and needs a marker on screen before 'clear' to call the screen cleared.
# Pointing this row at that node instead would turn the gate red on every branch that does not carry the node yet,
# so the row leaves the gate rather than lying in it: the gate loses a claim it never actually made.

# PTY8: an interactive full-screen program (vi) renders and can write a file
# WHAT CAN BE VERIFIED AND WHAT CANNOT. The command that starts vi is typed into a normal input line, so it is verified
# like any other. Once vi owns the screen there is no input line to read - the pane shows vi's own rendering - so the
# insert and ':wq' are typed blind, and the row says so. What it CAN prove is that vi left: the shell is back at a bare
# prompt. Without that, a dropped keystroke inside vi would look like a product that cannot save.
rmf pty8.txt
if vline "vi /sdcard/Download/pty8.txt"; then
  sleep 4; shot PTY8-vi-open
  adb shell input keyevent ${K[i]}; sleep 1; txt "vi works"; sleep 1; adb shell input keyevent ${K[esc]}; sleep 1
  txt ":wq"; key enter; sleep 3
  V=$(rd pty8.txt)
  idle_wait pty8idle 10; IRC=$?
  if [ "$IRC" = 2 ]; then
    resn PTY8 "vi opens, inserts and writes a file" "$(pane_unreadable_why pty8idle)"
  elif [ "$IRC" = 0 ]; then
    res PTY8 "vi opens, inserts and writes a file ('${V:-nothing}')" $([ "$V" = 'vi works' ] && echo 1 || echo 0) "PTY8-vi-open.png dev-pty8.txt dev-pty8.txt.read.txt; vi was back at a bare prompt within 10 s of :wq, and the file was then read back with cat: the cell's content must EQUAL the typed marker 'vi works', so a dropped keystroke inside vi reds the row instead of passing on any non-empty file - the insert and :wq are still typed blind, because there is no input line to read while a full-screen program owns the pane"
  else
    resn PTY8 "vi opens, inserts and writes a file" "the shell was not back at a bare prompt within 10 s of ':wq', so vi either never exited or never started; the insert and :wq are typed blind, so this says nothing about the product's save path (pty8idle.xml; screen PTY8-vi-open.png)"
  fi
else resn PTY8 "vi opens, inserts and writes a file" "the 'vi /sdcard/Download/pty8.txt' line never reached the shell's input line in ${TV_ATTEMPT} attempt(s): ${TV_WHY}"
fi

# PTY9: exit ends the session and the app stays alive
line "exit"; sleep 3; shot PTY9-exit; texts t9 >/dev/null; dump t9b >/dev/null
LV=$(alive && echo alive || echo gone)
res PTY9 "exit closes the shell and the app stays alive (pidof $PKG: $LV)" $([ "$LV" = alive ] && echo 1 || echo 0) "PTY9-exit.png (judge: the session is closed and the reconnect prompt is on screen); the liveness half is measured from the app's own process, not from the screenshot - a reconnect prompt looks the same on an app that died behind it, so the PNG cannot witness this half"
resm PTY10 "terminal text is monospace and readable after the shell work (judge PTY9-exit.png)" 1 "PTY9-exit.png"

# PTY11: Ctrl+Shift+W closes the (last) terminal and hides the panel; Ctrl+J reopens a fresh shell
fresh clear; ctrl j; sleep 3
dump t11a >/dev/null; H0=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11a.xml" | head -1)
adb shell input keycombination $CTRL $SHIFT ${K[w]}; sleep 2; shot PTY11-closed
dump t11b >/dev/null; H1=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11b.xml" | head -1)
res PTY11-CLOSE "Ctrl+Shift+W closes the last terminal and hides the panel (header before '${H0:-none}', after '${H1:-none}')" $([ -n "$H0" ] && [ -z "$H1" ] && echo 1 || echo 0) "PTY11-closed.png"
ctrl j; sleep 3; dump t11c >/dev/null; H2=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/t11c.xml" | head -1)
rmf pty11.txt; txt "echo pty11ok > /sdcard/Download/pty11.txt"; key enter; sleep 2; R11=$(rd pty11.txt)
res PTY11-REOPEN "Ctrl+J after closing reopens a fresh shell that runs commands (header '${H2:-none}', file says '${R11:-nothing}')" $([ -n "$H2" ] && [ "$R11" = pty11ok ] && echo 1 || echo 0) "t11c.xml dev-pty11.txt dev-pty11.txt.read.txt"; rmf pty11.txt

# PTY12: app chords reach the app while the terminal has focus (Ctrl+Shift+P/G/E, Ctrl+,); shell chords stay the terminal's
# A leak shows as stray text in the shell: "zqx" typed while the overlay is open must not prefix the next command.
#
# THE KEYBOARD IS SET AND NAMED HERE, NOT INHERITED FROM TWENTY LINES ABOVE. PTY0a-hw puts show_ime_with_hard_keyboard back
# to 1 at line 142, so this block sets that half itself and reads it back; hw.keyboard is read from the running emulator's
# own config.ini; and both are printed in every cell, so a PASS says what it measured in.
#
# THE STATE THESE ROWS ARE CERTIFIED IN IS THE PHONE PROFILE, hw.keyboard=no, and every workflow that boots an emulator
# pins exactly that - qa-gate.yml:128, qa-matrix.yml:189, qa-touch.yml:80, qa-release.yml:83, qa-guest2.yml:76, each with
# "no hardware keyboard, so the soft IME shows". It is also the harder state and the one worth measuring: the soft IME is
# up over the pane and the app still has to take Ctrl+Shift+P. A runner with hw.keyboard=yes has no IME in the way, so a
# PASS there is an easier measurement than the gate's and must not be read as the same verdict - the row names the state
# and writes NO-SIGNAL instead of judging. show_ime_with_hard_keyboard is inert under the phone profile (with no hardware
# keyboard the device shows the IME whatever it says), which is why the row records it and does not gate on it.
# no-signal allowed: PTY12-PALETTE - two runner states the row cannot judge in: a hardware keyboard, where the chord takes an easier path than the gate's, and a profile whose dump does not carry the palette's rows even though the app's own log shows the palette took focus (the box's kvmtest profile; the same APK passes on pixel_6) until 2027-01-31
# no-signal allowed: PTY12-GIT - the same two runner states as PTY12-PALETTE until 2027-01-31
# no-signal allowed: PTY12-SETTINGS - the same two runner states as PTY12-PALETTE until 2027-01-31
IME_WAS=$(imehard)
HWKB=$(hwkeyboard); IME=$(imehard_set 0)
KB="hw.keyboard=${HWKB}, show_ime_with_hard_keyboard=${IME}"
if [ "$HWKB" = no ]; then
fresh clear; ctrl j; sleep 3
texts a0 text | grep -q 'View: Toggle Sidebar' && P0=1 || P0=0
cshift p; PTS=$(await_text a1 'View: Toggle Sidebar' 8000); PALRC=$?; await_note a1 'the palette' 8000
shot PTY12-palette
# THE KEY TYPED HERE IS THE LEAK TEST'S OWN INPUT AND THE FOCUS WITNESS BOTH: 'zqx' must not prefix the next command, and
# the app logs where its focus was when it took the key. One keystroke, two readings, and the reading that survives a
# profile whose dump carries no palette rows.
K0=$(logmark); txt zqx; sleep 1; PALFOCUS=$(focus_of_key "$K0" 54); key esc; sleep 1
if [ "$PALRC" = 0 ]; then
  rmf pty12a.txt; line 'echo APPCHORD_OK > /sdcard/Download/pty12a.txt'; sleep 3; Z=$(rd pty12a.txt)
  res PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette (control before: $P0, expect 0; after: 1), Esc returns to the shell and nothing leaked ('${Z:-nothing}')" $([ "$P0" = 0 ] && [ "$Z" = APPCHORD_OK ] && echo 1 || echo 0) "PTY12-palette.png a1.txt dev-pty12a.txt dev-pty12a.txt.read.txt; palette readable after ${PTS:-never} s (polled until it was on screen, limit 8 s, and each poll is a full dump so the figure is an upper bound of about 1.5 s); keyboard measured in: $KB"
elif [ "$PALFOCUS" = PALETTE ]; then
  resn PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette" "the palette holds the app's focus - the app's own log for the key typed after the chord reads focus=PALETTE (MainActivity.kt:1960) - but this profile's uiautomator dump does not carry the palette's rows within 8 s (a1.txt), so the row cannot read the surface it is about. That is the dump and not the chord: the same APK passes this row on a pixel_6-profile AVD, where the rows do reach the dump. keyboard measured in: $KB"
elif [ -z "$PALFOCUS" ]; then
  resn PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette" "the app logged no dpad-key line for the key typed after the chord (logcat-full.txt from line $K0), so this run cannot say where the chord went; nothing here is a verdict about the app. keyboard measured in: $KB"
else
  res PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette (control before: $P0, expect 0)" 0 "the palette never opened: no row text in the dump within 8 s (a1.txt) and the app's own log for the key typed after the chord reads focus=${PALFOCUS}, so the chord was not taken - it went to the ${PALFOCUS} that had focus. keyboard measured in: $KB"
fi
cshift g; GTS=$(await_text a2 'git( |$)' 8000); GRC=$?; await_note a2 'the git palette' 8000
shot PTY12-git
K1=$(logmark); txt zqx; sleep 1; GFOCUS=$(focus_of_key "$K1" 54); key esc; sleep 1
if [ "$GRC" = 0 ]; then
  # THE SAME DUMP ANSWERS BOTH HALVES: the git palette arrived if its own header prefix is there, and the commands list
  # did not if the commands header is absent. A build that opens the commands list waits out the limit and reads it here.
  grep -q 'View: Toggle Sidebar' "$OUT/a2.txt" && G1=1 || G1=0
  rmf pty12b.txt; line 'echo GIT_OK > /sdcard/Download/pty12b.txt'; sleep 3; Z=$(rd pty12b.txt)
  res PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list (commands list shown: $G1, expect 0; the git palette's own header prefix 'git ' present: 1), Esc returns and nothing leaked ('${Z:-nothing}')" $([ "$G1" = 0 ] && [ "$Z" = GIT_OK ] && echo 1 || echo 0) "PTY12-git.png a2.txt dev-pty12b.txt dev-pty12b.txt.read.txt; the palette's header prefix is 'git ' in PalMode.GIT (MainActivity.kt:1925), which is the mechanical witness that the palette that opened is the git one rather than merely not the commands list; PTY12-git.png stays as the judge item for how it renders; the git palette was readable after ${GTS:-never} s (polled, limit 8 s, each poll a full dump); keyboard measured in: $KB"
elif [ "$GFOCUS" = PALETTE ]; then
  resn PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list" "the palette holds the app's focus (the app's own log for the key typed after the chord reads focus=PALETTE) but this profile's dump does not carry its rows within 8 s (a2.txt), so the row cannot say which palette opened. That is the dump and not the chord. keyboard measured in: $KB"
elif [ -z "$GFOCUS" ]; then
  resn PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list" "the app logged no dpad-key line for the key typed after the chord (logcat-full.txt from line $K1), so this run cannot say where the chord went. keyboard measured in: $KB"
else
  res PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list" 0 "no git palette within 8 s (a2.txt) and the app's own log for the key typed after the chord reads focus=${GFOCUS}, so the chord was not taken. keyboard measured in: $KB"
fi
ctrl comma; STS=$(await_text a3 'settings.json' 8000); SRC=$?; await_note a3 'the settings tab' 8000
shot PTY12-settings
K2=$(logmark); txt zqx; sleep 1; SFOCUS=$(focus_of_key "$K2" 54); key esc; sleep 1
# A PRODUCT FILENAME IS NOT A RUN ARTIFACT, AND THE EMITTER READS EVERY *.json/*.txt TOKEN AS ONE. This row's evidence
# cell used to carry "settings.json", so res() looked for a file of that name in the output directory, found none, and
# turned a correct measurement into NO-SIGNAL (run 50475644629). The product file stays named in the CLAIM, which is not
# evidence-checked; the evidence says "the settings tab" and cites the dump the row actually wrote.
# THE SETTINGS TAB TAKES THE EDITOR, so a chord that was taken moves the app's focus to EDITOR; one that was swallowed
# leaves it on TERMINAL. That is the same portable reading the palette rows use, one focus word over.
if [ "$SRC" = 0 ]; then
  res PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json (tab text present: 1)" 1 "PTY12-settings.png a3.txt; the settings tab readable after ${STS:-never} s (polled, limit 8 s, each poll a full dump); keyboard measured in: $KB"
elif [ "$SFOCUS" = EDITOR ]; then
  resn PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json" "the chord moved the app's focus off the terminal into the editor (the app's own log for the key typed after it reads focus=EDITOR), but this profile's dump does not carry the settings tab within 8 s (a3.txt), so the row cannot read the tab it is about. That is the dump and not the chord. keyboard measured in: $KB"
elif [ -z "$SFOCUS" ]; then
  resn PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json" "the app logged no dpad-key line for the key typed after the chord (logcat-full.txt from line $K2), so this run cannot say where the chord went. keyboard measured in: $KB"
else
  res PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json" 0 "no settings tab in the dump within 8 s (a3.txt) and the app's own log for the key typed after the chord reads focus=${SFOCUS}, so the chord was not taken - focus never left the ${SFOCUS}. keyboard measured in: $KB"
fi
else
  # NO-SIGNAL, NOT A FAIL. With no hardware keyboard, or with the soft IME over the pane, the chord is delivered to the IME
  # and the app never sees it - so a red here would be a statement about the runner. Each of the three declarations above
  # is the gate's grammar for exactly this, and each carries the date it has to be re-earned by.
  resn PTY12-PALETTE "Ctrl+Shift+P with the terminal focused opens the command palette" "the keyboard this row is certified in is not the one this run has ($KB; the gate pins hw.keyboard=no, the phone profile where the soft IME is up over the pane and the app still has to take the chord - read from the running AVD's config.ini). With a hardware keyboard there is no IME in the way, so a PASS here would be an easier measurement than the gate's and a FAIL would not be comparable with it; the row names the state rather than judging the build in a state nothing certifies"
  resn PTY12-GIT "Ctrl+Shift+G with the terminal focused opens the git palette, not the commands list" "same keyboard condition as PTY12-PALETTE ($KB): this run is not in the phone profile the gate certifies, so its chord is not the gate's chord"
  resn PTY12-SETTINGS "Ctrl+, with the terminal focused opens settings.json" "same keyboard condition as PTY12-PALETTE ($KB): this run is not in the phone profile the gate certifies, so its chord is not the gate's chord"
fi

# PTY13 IS GONE, AND THIS IS WHY IT IS NOT COMING BACK AS A TYPING ROW. The guard is `ownsFocus()` inside
# TerminalPane.typeText, which is only called from the pane's InputConnection.commitText. Two device attempts failed to
# reach it, and both said so instead of passing:
#   1. `adb shell input text` injects KeyEvents through dispatchKeyEvent. A build with `!showSettingsUi` deleted from the
#      ownsFocus lambda came back green on PTY13 and on its control: the overlay consumed the injected keys, typeText was
#      never called, and the row proved nothing about the guard.
#   2. Tapping the soft keyboard's own key would be a real IME commit, but it cannot be aimed: the uiautomator dump
#      carries the app window only. Measured on the fixed and the violating build, keyboard up, on both: windows in
#      dump: package="app.keyport.ide". Both rows reported NO-SIGNAL naming that.
# The guard is now covered by OverlayImeTest in app/src/androidTest, run by tools/qa/ime_overlay_rows.sh, which commits
# through the pane's real InputConnection and asserts the file the shell would have written. That test reds when the
# overlay flag is deleted from ownsFocus. Do not rewrite this as a typing row.
fresh clear; ctrl j; sleep 3; cshift e; sleep 1; shot PTY12-explorer
resm PTY12-EXPLORER "Ctrl+Shift+E with the terminal focused moves focus to the file tree (judge PTY12-explorer.png: tree focused, explorer panel visible)" 1 "PTY12-explorer.png"
# PTY12-KEEP: terminal-owned chords are not stolen: Ctrl+Shift+V still pastes into the shell (copy mode and close covered above and in PTY11)
fresh clear; ctrl j; sleep 3
cshift f; sleep 1; shot PTY12-copymode
resm PTY12-KEEP "Ctrl+Shift+F in the terminal still enters terminal copy mode / find, not project search (judge PTY12-copymode.png)" 1 "PTY12-copymode.png; keyboard measured in: $KB"
# THE DEVICE IS LEFT AS IT WAS FOUND. The block set the IME half for the whole PTY12 section, including the two manual rows
# above, and another script in the same job may depend on the value this run inherited - so it is put back here rather than
# left at 0 with nothing saying who changed it.
[ -n "$IME_WAS" ] && imehard_set "$IME_WAS" >/dev/null

# ---- A SHELL THAT DIES MID-SESSION MUST SAY SO, AND SAY WHICH KIND OF END IT WAS (product 01fed264) ------------
# THE DEFECT THESE ROWS MEASURE: onSessionFinished called leaveShell, which replaced the dead session's emulator with a
# fresh one and printed a new prompt. The only sentence that said the shell had died - the library's own
# "[Process completed (signal N) - press Enter]" - was deleted with the old buffer, and the prompt that replaced it
# answered "Unknown command" to every keystroke, so from the user's side the terminal looked alive.
# THE REASON IS READ, NOT GUESSED (TerminalPane.kt:303-312): getExitStatus() is negative for a signal (SIGKILL is -9) and
# a code otherwise; an end is deliberate when the user typed exit/exit N/logout at that prompt or a bare Ctrl+D, and a
# signal is never deliberate. Three sentences, told apart by their own words rather than by a shared prefix:
# "shell exited (signal 9) - press R to restart" (offer), "shell exited (signal 9) - restart offer spent, ..." (spent),
# "shell exited (exit code 0)" (deliberate).
# THE SUBMITTED LINE IS THE WITNESS THAT THE END WAS UNEXPECTED. `kill -9 $$` is what the user typed, so the pane's own
# last-line tracker cannot read it as exit/logout and the app must classify it as a signal; nothing here uses run-as or an
# outside pid, so the death is produced by the shell the user is typing in.
# EVERY NOT-ASSERTION IS SCOPED TO THE LAST NOTICE. The pane node carries the VISIBLE ROWS, so after the second death the
# first notice ("press R to restart") is still on screen: a row that grepped the whole pane for the offer sentence would
# red a product that is right, and one that grepped it for "restart offer spent" would pass on a stale line. last_notice()
# cuts at the final "shell exited (" and the cells judge only what follows it. TERM-DEATH-CTL proves that scoping reds.
# THE APP'S OWN LOG LINE IS THE SECOND WITNESS, and it names the branch the app took rather than the words on screen:
# "term: shell exited kind=<kind> deliberate=<b> offer=<b>" (TerminalPane.kt:312).
cgrave() { adb shell input keycombination 113 59 68; sleep 2; }   # Ctrl+Shift+` - new terminal (MainActivity.kt:2085)
pane_text() { # $1 = dump name : the pane node's own text; returns 1 when the node is not on the screen
  text_attrs_node "$OUT/$1.xml" app.keyport.ide.TerminalPane "$OUT/$1.termattr"
}
# A LITERAL CUT, NOT A REGEX, AND THE WHOLE TEXT AS ONE RECORD. The first version used awk -F with an escaped paren, which
# awk read as a literal backslash and an unbalanced group, so it never split; the second used sed line by line, so every
# line before the notice passed through and the "last notice" was still the whole pane. Both faults showed up the same
# way - the two-notice case refused a product that is right - and TERM-DEATH-CTL's second case is what caught them.
pane_wait() { # $1 = dump name, $2 = ERE, $3 = seconds : dump until the pane's own text matches, or give up
  # THE SHELL QUEUES INPUT UNTIL IT RECOGNISES ITS OWN PROMPT (early.ready, with readyCheck at 2500 ms as the fallback), so a
  # row that types and then sleeps its usual 0.8s judges a pane that has not echoed yet and reds for a timing reason. This
  # waits on the pane's text instead of on the clock, and the caller decides what a timeout means.
  local i=0 t=${3:-10}
  while [ "$i" -lt "$t" ]; do
    dump "$1" >/dev/null 2>&1
    if pane_text "$1" 2>/dev/null | grep -qE -- "$2"; then return 0; fi
    i=$((i+1)); sleep 1
  done
  return 1
}
last_notice() { printf '%s' "$1" | tr '\r\n' '  ' | sed 's/.*shell exited (//'; }
# death_cell <pane text> <must contain> <must not contain> : 1 when the LAST notice carries the first and not the second
death_cell() {
  local seg; seg=$(last_notice "$1")
  [ -n "$seg" ] || { echo 0; return; }
  printf '%s' "$seg" | grep -qF -- "$2" || { echo 0; return; }
  if [ -n "$3" ] && printf '%s' "$seg" | grep -qF -- "$3"; then echo 0; return; fi
  echo 1
}
death_log() { # $1 = the logcat line mark taken before the death : the app's own line for that death
  tail -n +$(( ${1:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'term: shell exited' | tail -1
}
# no-signal allowed: TERM-DEATH-NOTICE - the pane draws on a canvas and its accessibility node can be absent or unreadable in the dump taken right after the shell dies (pane_unreadable_why says which), which is a fact about the node and not a reading of the notice until 2026-12-30
# no-signal allowed: TERM-DEATH-RESTART - the restarted shell's pane node can be unreadable in that dump for the same reason, and an unread screen is not a shell that failed to run a command; and a screen where no 'shell exited' notice ever appeared has no restart to judge at all until 2026-12-30
# no-signal allowed: TERM-DEATH-SPENT - the pane node can be unreadable in the dump after the second death, so the spent sentence cannot be read on that screen until 2026-12-30
# no-signal allowed: TERM-DEATH-DELIBERATE - the pane node can be unreadable in the dump after the typed exit, so the deliberate sentence cannot be read on that screen until 2026-12-30
# no-signal allowed: TERM-DEATH-HEADER - the header is a Compose Text with maxLines = 1 and no overflow set (MainActivity.kt:1369), so a dump may carry only the "Terminal n/m" prefix and the header cannot be judged on that screen; the row says so rather than passing or failing on a clipped string until 2026-12-30

# ONE ROW, ONE SENTENCE. Each feature string below is defined once and used on EVERY path the row can take, so two
# ledgers of this script can be compared row by row. Until 2026-12-17 the no-signal paths carried abbreviated strings of
# their own, and "the same rows as the last run" could not be checked by reading the two files side by side.
FEAT_NOTICE="a shell killed mid-session says why and offers one restart"
FEAT_HEADER="the terminal header carries the same notice as the pane"
FEAT_RESTART="R takes the offer and the restarted shell runs a command"
FEAT_SPENT="a second death says the restart offer is spent and does not offer it again"
FEAT_DELIB="a typed exit is told apart from a death: it prints the reason and no restart offer"
FEAT_TOY="a 'shell' command at the local prompt starts a fresh shell in the same root"
FEAT_TOYCTL="a 'shell' command with a live shell starts no second shell and leaves that one running"
feat_for() { # $1 = row id : the one feature sentence that row carries, on every path
  case "$1" in
    TERM-DEATH-NOTICE)     echo "$FEAT_NOTICE" ;;
    TERM-DEATH-HEADER)     echo "$FEAT_HEADER" ;;
    TERM-DEATH-RESTART)    echo "$FEAT_RESTART" ;;
    TERM-DEATH-SPENT)      echo "$FEAT_SPENT" ;;
    TERM-DEATH-DELIBERATE) echo "$FEAT_DELIB" ;;
    TERM-SHELL-TOY)        echo "$FEAT_TOY" ;;
    TERM-SHELL-TOY-CTL)    echo "$FEAT_TOYCTL" ;;
  esac
}
fresh clear; ctrl j; sleep 3
dump td0 >/dev/null; TD0=$(pane_text td0 || true)
if [ -z "${TD0:-}" ]; then
  for r in TERM-DEATH-NOTICE TERM-DEATH-RESTART TERM-DEATH-SPENT TERM-DEATH-DELIBERATE TERM-DEATH-HEADER; do
    resn "$r" "$(feat_for "$r")" "no readable app.keyport.ide.TerminalPane node in td0.xml ($(pane_unreadable_why td0)), so the terminal is not on screen and no death can be produced in it"
  done
else
DMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
line 'kill -9 $$'; sleep 3
dump td1 >/dev/null; TD1=$(pane_text td1 || true); DLOG1=$(death_log "$DMARK")
if [ -z "${TD1:-}" ]; then
  for r in TERM-DEATH-NOTICE TERM-DEATH-HEADER TERM-DEATH-RESTART TERM-DEATH-SPENT TERM-DEATH-DELIBERATE; do
    resn "$r" "$(feat_for "$r")" "the pane node is not readable in td1.xml after 'kill -9 \$\$' ($(pane_unreadable_why td1)), so the notice cannot be read on this screen; the app logged '${DLOG1:-no term: shell exited line}'"
  done
else
HAS_REASON=$(printf '%s' "$TD1" | grep -cF 'shell exited (signal 9)')
NOTICE_CELL=$(death_cell "$TD1" 'press R to restart' 'restart offer spent')
# A SUBMISSION THE PANE DID NOT TAKE IS NOT A VERDICT ON THE NOTICE. Run 49972508967 typed the kill line and the pane
# received a transposition of its first word: the shell answered a command nobody typed, no death was produced, and the
# row redded on that. So the row compares what it typed with what the pane carries back, and when the two differ it is
# NO-SIGNAL naming both strings - the typing path was measured, the notice was not.
TYPED1='kill -9 $$'
RECV1=$(printf '%s' "${TD1:-}" | tr '\r' '\n' | grep -F -- '-9 $$' | tail -1)
ECHO=0; [ -n "$RECV1" ] && printf '%s' "$RECV1" | grep -qF -- "$TYPED1" && ECHO=1
if [ "${ECHO}" != 1 ]; then
resn TERM-DEATH-NOTICE "$FEAT_NOTICE" "the row typed '$TYPED1' and the pane did not take it: the line the pane carries back is '${RECV1:-none in td1.xml}', and the pane's own text ends '$(printf '%s' "${TD1:-}" | tr '\r\n' '  ' | tail -c 200)' (td1.xml, logcat-full.txt). A corrupted submission is not a reading of the notice - the shell answered a command nobody typed, so nothing here says whether a killed shell reports why; the app logged '${DLOG1:-no term: shell exited line}'"
else
res TERM-DEATH-NOTICE "$FEAT_NOTICE (last notice: '$(last_notice "$TD1")', log: '${DLOG1:-none}')" \
  $([ "$HAS_REASON" -gt 0 ] && [ "$NOTICE_CELL" = 1 ] && echo 1 || echo 0) \
  "the submitted line was 'kill -9 \$\$', so the app cannot have read it as exit/logout; the last notice on the pane node reads '$(last_notice "$TD1")'; the reason sentence appears $HAS_REASON time(s) in the pane text; the app logged '${DLOG1:-no term: shell exited line}' (TerminalPane.kt:312); see td1.xml td1.termattr"
fi
HDR=$(grep -o 'text="Terminal [^"]*"' "$OUT/td1.xml" 2>/dev/null | sed 's/^text="//;s/"$//' | head -1)
if [ -z "$HDR" ]; then
  resn TERM-DEATH-HEADER "$FEAT_HEADER" "no 'Terminal n/m' text node in td1.xml, so the header was not on this screen"
elif printf '%s' "$HDR" | grep -qF 'shell exited (signal 9)'; then
  res TERM-DEATH-HEADER "$FEAT_HEADER (header: '$HDR')" 1 \
    "the header text node reads '$HDR', which contains the reason the pane node carries; title is set to the notice itself (TerminalPane.kt:317), so the two surfaces cannot disagree; see td1.xml"
else
  # A RIGHT VERDICT NEEDS A RIGHT REASON. The clipping explanation below is true only when a notice existed and the
  # one-line header cut it; when the pane carried no notice at all, nothing was clipped and the header was never given
  # one - saying otherwise files a layout finding about a screen where the shell never exited.
  if printf '%s' "${TD1:-}" | grep -qF 'shell exited ('; then
    HWHY="the header node reads '$HDR' and does not carry the reason, which is what a maxLines = 1 header with no overflow does to a long notice: the header is clipped by design, so this screen cannot judge it"
  else
    HWHY="the header node reads '$HDR' and carries no reason because the pane carried none either: no 'shell exited' notice appeared after 'kill -9 \$\$' on this screen, so nothing was clipped and the header was never given a notice to carry - this row has no subject on this build"
  fi
  resn TERM-DEATH-HEADER "$FEAT_HEADER" "$HWHY"
fi
key r; sleep 3; line 'echo alive'; sleep 2
dump td2 >/dev/null; TD2=$(pane_text td2 || true)
if [ -z "${TD2:-}" ]; then
  resn TERM-DEATH-RESTART "$FEAT_RESTART" "the pane node is not readable in td2.xml after 'key r' and a typed 'echo alive' ($(pane_unreadable_why td2)), so the restart cannot be read on this screen"
else
  # NO DEATH, NO RESTART TO JUDGE. Without this guard the row reads 'alive' from the shell that never died and reports the
  # ABSENCE of a death as a successful restart - a PASS on a build that carries no death notice at all (run 49944467327 on
  # product 6b1a6a2e, 2026-12-17). The guard reads the notice the pane carries, with the app's own line as the second
  # witness; a screen that has neither has no subject here, which is NO-SIGNAL and not a verdict about the restart.
  if ! printf '%s' "${TD1:-}" | grep -qF 'shell exited (' && ! printf '%s' "${DLOG1:-}" | grep -q 'term: shell exited'; then
    resn TERM-DEATH-RESTART "$FEAT_RESTART" "there was no death to restart: the pane after 'kill -9 \$\$' carried no 'shell exited' notice (it reads '$(last_notice "${TD1:-}")') and the app logged no 'term: shell exited' line, so R had nothing to take and any 'alive' read on this screen belongs to the shell that never died"
  else
  RFAIL=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'term: shell restart failed')
  res TERM-DEATH-RESTART "$FEAT_RESTART ('alive' in the pane: $(printf '%s' "$TD2" | grep -cF 'alive'))" \
    $(printf '%s' "$TD2" | grep -qF 'alive' && echo 1 || echo 0) \
    "after 'key r' the pane node answered a typed 'echo alive' with 'alive', so the restart produced a shell that executes rather than a prompt that draws; the app logged 'term: shell restart failed' $RFAIL time(s) after the death, so a failed start is named rather than left to look like a key that never landed (terminal focus is PTY0f's subject); see td2.xml td2.termattr"
  fi
fi
DMARK2=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
line 'kill -9 $$'; sleep 3
dump td3 >/dev/null; TD3=$(pane_text td3 || true); DLOG3=$(death_log "$DMARK2")
if [ -z "${TD3:-}" ]; then
  resn TERM-DEATH-SPENT "$FEAT_SPENT" "the pane node is not readable in td3.xml after the second 'kill -9 \$\$' ($(pane_unreadable_why td3)); the app logged '${DLOG3:-no term: shell exited line}'"
else
  SPENT_CELL=$(death_cell "$TD3" 'restart offer spent' 'press R to restart')
  # THE SAME COMPARISON ON THE SECOND KILL: a spent offer presupposes a second death, so a corrupted second submission
  # leaves the row with no premise rather than with a product finding.
  TYPED3='kill -9 $$'
  RECV3=$(printf '%s' "${TD3:-}" | tr '\r' '\n' | grep -F -- '-9 $$' | tail -1)
  ECHO=0; [ -n "$RECV3" ] && printf '%s' "$RECV3" | grep -qF -- "$TYPED3" && ECHO=1
  if [ "${ECHO}" != 1 ]; then
  resn TERM-DEATH-SPENT "$FEAT_SPENT" "the row typed '$TYPED3' a second time and the pane did not take it: the line it carries back is '${RECV3:-none in td3.xml}', so there was no second death and no offer to spend; the app logged '${DLOG3:-no term: shell exited line}' (td3.xml, logcat-full.txt)"
  else
  res TERM-DEATH-SPENT "$FEAT_SPENT (last notice: '$(last_notice "$TD3")', log: '${DLOG3:-none}')" \
    $([ "$SPENT_CELL" = 1 ] && echo 1 || echo 0) \
    "judged on the LAST notice only, because the first one is still visible on the pane node; the app logged '${DLOG3:-no term: shell exited line}' with offer=false; see td3.xml td3.termattr"
  fi
fi
cgrave; sleep 3; line 'exit'; sleep 3
dump td4 >/dev/null; TD4=$(pane_text td4 || true); DLOG4=$(death_log "$DMARK2")
if [ -z "${TD4:-}" ]; then
  resn TERM-DEATH-DELIBERATE "$FEAT_DELIB" "the pane node is not readable in td4.xml after a typed 'exit' in a new terminal ($(pane_unreadable_why td4)); the app logged '${DLOG4:-no term: shell exited line}'"
else
  DELIB_CELL=$(death_cell "$TD4" 'exit code 0' 'press R')
  res TERM-DEATH-DELIBERATE "$FEAT_DELIB (last notice: '$(last_notice "$TD4")', log: '${DLOG4:-none}')" \
    $([ "$DELIB_CELL" = 1 ] && echo 1 || echo 0) \
    "the typed line was 'exit', so the app must read the end as deliberate and print 'shell exited (exit code 0)' with no offer - this is the cell that proves the branches are distinguished rather than one prefix passing for both; the app logged '${DLOG4:-no term: shell exited line}'; see td4.xml td4.termattr"
fi
fi
fi
# TERM-DEATH-CTL: the verdict above can go red. Every case is a pane text the product could produce, driven through
# death_cell() with the assertion the matching row uses, so a predicate that ignored the last notice or the branch words
# would pass a stale line and this row names that.
D1='keyport$ kill -9 $$
shell exited (signal 9) - press R to restart
keyport$'
D2='keyport$ kill -9 $$
shell exited (signal 9) - press R to restart
keyport$ echo alive
alive
keyport$ kill -9 $$
shell exited (signal 9) - restart offer spent, Ctrl+Shift+` opens a new terminal'
D3='keyport$ exit
shell exited (exit code 0)'
C1=$(death_cell "$D1" 'press R to restart' 'restart offer spent')
C2=$(death_cell "$D2" 'restart offer spent' 'press R to restart')
C3=$(death_cell "$D2" 'press R to restart' 'restart offer spent')
C4=$(death_cell "$D3" 'exit code 0' 'press R')
C5=$(death_cell "$D3" 'press R to restart' '')
C6=$(death_cell 'keyport$ ls' 'press R to restart' '')
res TERM-DEATH-CTL "the death-notice verdict passes each real notice, refuses the stale first notice after a second death, refuses a deliberate exit as an offer, and refuses a pane with no notice at all" \
  $([ "$C1" = 1 ] && [ "$C2" = 1 ] && [ "$C3" = 0 ] && [ "$C4" = 1 ] && [ "$C5" = 0 ] && [ "$C6" = 0 ] && echo 1 || echo 0) \
  "offer notice -> $C1 (want 1); two-notice pane judged for the spent branch -> $C2 (want 1); the same pane judged for the offer branch -> $C3 (want 0, the first notice is stale); deliberate exit judged as a notice -> $C4 (want 1); the same judged as an offer -> $C5 (want 0); a pane with no notice -> $C6 (want 0)"

# ---- THE WAY BACK FROM A DELIBERATE EXIT IS A COMMAND, NOT ONLY A CHORD (todo todo-01MA05V5BGGDDQNGXCA8WXX9WZ) ------
# THE DEAD END THESE ROWS MEASURE: after the shell exits deliberately - the user typed exit, exit N or logout, or pressed
# Ctrl+D on an empty line - the pane sits at the local prompt with no shell behind it, and the deliberate notice offers
# nothing. The only way back is Ctrl+Shift+` for a new terminal TAB, which loses the tab's scrollback and its root. The
# product change adds a "shell" command to the local prompt's own grammar (TerminalPane.run(): help / key / forget / ssh /
# Unknown command) that starts a fresh shell in the same root.
# THESE ROWS LAND WITH THAT CHANGE, NOT BEFORE IT. On a build without the command TERM-SHELL-TOY reds on "Unknown command",
# which is correct: an absent command is a product gap and not a harness gap, so it is a FAIL and never a NO-SIGNAL. The
# NO-SIGNAL paths below are the pane node being unreadable, the same gap the TERM-DEATH rows declare.
# no-signal allowed: TERM-SHELL-TOY - the pane node can be unreadable in the dump taken after the typed exit or after the command, so neither the notice nor the new shell can be read on that screen until 2026-12-30
# no-signal allowed: TERM-SHELL-TOY-CTL - the pane node can be unreadable in the dump taken with a live shell, so the refusal and the live shell cannot be read on that screen until 2026-12-30
fresh clear; ctrl j; sleep 3
dump ty0 >/dev/null; TY0=$(pane_text ty0 || true)
if [ -z "${TY0:-}" ]; then
  resn TERM-SHELL-TOY "$FEAT_TOY" "no readable app.keyport.ide.TerminalPane node in ty0.xml ($(pane_unreadable_why ty0)), so the terminal is not on screen and no command can be typed in it"
  resn TERM-SHELL-TOY-CTL "$FEAT_TOYCTL" "no readable app.keyport.ide.TerminalPane node in ty0.xml ($(pane_unreadable_why ty0)), so the terminal is not on screen"
else
# THE ROOT IS READ WHILE THE SHELL IS STILL ALIVE, because after the exit there is no shell to ask, and it is read twice
# so the comparison can be made in the resolved form. 'pwd' and 'readlink -f' typed into the shell and read back off the
# device is the method PTY5 and PTY11 already use; the files they land in are cited by the cell, so a failed read says
# why in the evidence rather than becoming a bare empty value. 'pwd' answers with the path the shell was
# started at, and on Android that is the /data/data/<pkg> alias as often as the /data/user/0/<pkg> one the app logs -
# they are the same directory. Run 49955479515 redded on exactly that spelling difference, so the row now compares
# readlink -f's answer against the app's logged cwd, which is canonical on both sides, and prints BOTH spellings so the
# next reader sees an alias rather than having to work one out. Normalising one alias pair in the cell would hardcode a
# spelling and break on the next device that names it another way.
# THE ROOT READ IS POLLED, NOT TIMED, AND IT SAYS SO ITSELF WHEN IT NEVER LANDS. `sleep 1` after typing a command that has to
# run in the shell is a race, and on dc796334 it lost: the device file was there but held no bytes when rd copied it, the
# cell cited dev-pty_toy_root_raw.txt, and row_evidence_missing turned the row into NO-SIGNAL for a file the run had left
# empty. The guard was right and the row was leaning on it. Six reads over six seconds now, and a read that came back as
# rd's own "# READ FAILED" marker is a failed read and not a path, so the row stops writing a verdict about a root it never
# read. When the file never fills, TOY_READ_WHY carries the command, the attempts and the last exit code, and the row
# writes that instead of a verdict.
toy_read() { # device file name, command -> the file's content; 1 with TOY_READ_WHY set when it never held bytes
  local name=$1 cmd=$2 i v last=""
  TOY_READ_WHY=""
  rmf "$name"
  line "$cmd > /sdcard/Download/$name"
  for i in 1 2 3 4 5 6; do
    sleep 1; v=$(rd "$name"); last="$v"
    case "$v" in ''|'# READ FAILED'*) continue ;; esac
    printf '%s' "$v"; return 0
  done
  TOY_READ_WHY="'$cmd > /sdcard/Download/$name' left no readable bytes after 6 reads over 6 s (dev-${name%.txt}.txt.read.txt holds the last exit code and byte count; the last read returned '${last:-nothing}')"
  return 1
}
PWD_RAW=""; PWD_BEFORE=""; TOY_WHY_RAW=""; TOY_WHY_ROOT=""
PWD_RAW=$(toy_read pty_toy_root_raw.txt 'pwd') || TOY_WHY_RAW="$TOY_READ_WHY"
PWD_BEFORE=$(toy_read pty_toy_root.txt 'readlink -f .') || TOY_WHY_ROOT="$TOY_READ_WHY"
line 'exit'; sleep 3
dump ty1 >/dev/null; TY1=$(pane_text ty1 || true)
if [ -z "${TY1:-}" ] || ! printf '%s' "$(last_notice "$TY1")" | grep -qF 'exit code 0'; then
  resn TERM-SHELL-TOY "$FEAT_TOY" "the precondition is a deliberate exit that says so: the last notice reads '$(last_notice "${TY1:-}")', so this screen does not show the dead prompt the command is for"
  resn TERM-SHELL-TOY-CTL "$FEAT_TOYCTL" "the same dead-prompt precondition did not hold (last notice '$(last_notice "${TY1:-}")')"
else
TOYMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
line 'shell'
# WAIT FOR THE SHELL, NOT FOR THE CLOCK: the pane queues what is typed until the new shell recognises its prompt.
PROMPT_OK=no; pane_wait ty2 'keyport\$' 12 && PROMPT_OK=yes
dump ty2 >/dev/null; TY2=$(pane_text ty2 || true); UNK=$(printf '%s' "$TY2" | grep -cF 'Unknown command')
TOYLOG=$(tail -n +$(( ${TOYMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'term: shell toy' | tail -1)
TOYCWD=$(printf '%s' "$TOYLOG" | sed -n 's/.*cwd=\([^ ]*\).*/\1/p')
# BOTH SIDES ARE RESOLVED, BECAUSE THE ALIAS IS NOT THE SAME ON EVERY IMAGE. Which of /data/data/<pkg> and
# /data/user/0/<pkg> is the symlink differs across Android versions and device images - the fix owner and I read it
# opposite ways within ten minutes of each other - so a row that resolves one side is right on one image and wrong on
# the next. Resolving both makes the comparison direction-independent: whichever way the alias points, the two answers
# either land on the same canonical path or they do not.
# THE APP'S SIDE IS READ THE SAME WAY, AND ITS FILES ARE CITED ONLY WHEN THEY WERE WRITTEN. The cell named
# dev-pty_toy_appcwd.txt unconditionally while this block ran only when the app logged a cwd: a build without the command
# logs no line, so the row's verdict was a FAIL about a product gap and the guard rewrote it to NO-SIGNAL over a file that
# could not exist. TOY_CWD_EV is the citation list, empty when nothing was read.
TOYCWD_RES=""; TOY_CWD_EV=""; TOY_WHY_CWD=""
if [ -n "${TOYCWD:-}" ]; then
  TOYCWD_RES=$(toy_read pty_toy_appcwd.txt "readlink -f $TOYCWD") || TOY_WHY_CWD="$TOY_READ_WHY"
  TOY_CWD_EV="dev-pty_toy_appcwd.txt dev-pty_toy_appcwd.txt.read.txt"
fi
line 'echo shelltoy'
ECHO_OK=no; pane_wait ty3 'shelltoy' 12 && ECHO_OK=yes
dump ty3 >/dev/null; TY3=$(pane_text ty3 || true)
  if [ -z "${PWD_BEFORE:-}" ]; then
    resn TERM-SHELL-TOY "$FEAT_TOY" "the root the pane was in before the exit could not be resolved, so this screen cannot say whether the toy shell started in the SAME directory - which is the one thing this row is for: ${TOY_WHY_ROOT:-'readlink -f .' returned nothing}; the shell's own 'pwd' ${PWD_RAW:+answered '$PWD_RAW'}${PWD_RAW:-${TOY_WHY_RAW:-returned nothing}}"
  elif [ -n "${TOYCWD:-}" ] && [ -z "${TOYCWD_RES:-}" ]; then
    resn TERM-SHELL-TOY "$FEAT_TOY" "the app logged the root its toy shell came up in ('$TOYCWD') but that path could not be resolved on the shell's side, and the comparison is between the two RESOLVED paths: $TOY_WHY_CWD"
  else
  res TERM-SHELL-TOY "$FEAT_TOY: a prompt appeared after it ($PROMPT_OK) and 'echo shelltoy' afterwards answers 'shelltoy' in the root the pane was in before the exit (raw pair: pane's pwd '$PWD_RAW' vs the app's cwd '${TOYCWD:-absent}'; resolved pair: '$PWD_BEFORE' vs '${TOYCWD_RES:-absent}'; app log: '${TOYLOG:-none}'; unknown-command lines after the command: $UNK)" \
  $([ "$UNK" -eq 0 ] && [ "$PROMPT_OK" = yes ] && [ "$ECHO_OK" = yes ] && [ -n "${TOYCWD_RES:-}" ] && [ "$TOYCWD_RES" = "$PWD_BEFORE" ] && echo 1 || echo 0) \
  "the root is read twice on the shell's side, both times while it was still alive because after the exit there is no shell to ask: 'pwd' answers the path the shell was started at ('$PWD_RAW'; dev-pty_toy_root_raw.txt dev-pty_toy_root_raw.txt.read.txt) and 'readlink -f .' answers the directory that path names ('$PWD_BEFORE'; dev-pty_toy_root.txt dev-pty_toy_root.txt.read.txt). The app's own 'term: shell toy started cwd=...' line names the root the new shell came up in ('${TOYCWD:-absent}'), and that path is resolved the same way ('${TOYCWD_RES:-absent}'; ${TOY_CWD_EV:-the app logged no cwd line, so there was no path to resolve and no file to cite}), because which of /data/data/<pkg> and /data/user/0/<pkg> is the symlink differs across images - run 49955479515 redded on exactly that difference, one directory under two names, and a row that resolves one side is right on one image and wrong on the next. The verdict requires the two RESOLVED paths to be equal and prints the raw pair beside them so the alias stays visible; a toy shell that started somewhere else still reds, which is the property the row exists for; after the typed 'exit' the last notice read '$(last_notice "$TY1")'; 'shell' was then typed at the local prompt and a shell prompt appeared within 12s ($PROMPT_OK - the pane queues input until the new shell is ready, so this waits on the pane's text rather than on the clock); 'echo shelltoy' then answered 'shelltoy' $(printf '%s' "$TY3" | grep -oF 'shelltoy' | wc -l) time(s) in the pane ($ECHO_OK); the app logged '${TOYLOG:-no term: shell toy line}' (TerminalPane.startToyShell, one line per outcome); 'Unknown command' lines after the command: $UNK (1 means this build does not have the command yet, which is a product gap and not a harness gap); see ty1.xml ty2.xml ty3.xml dev-pty_toy_root.txt dev-pty_toy_root.txt.read.txt dev-pty_toy_root_raw.txt dev-pty_toy_root_raw.txt.read.txt $TOY_CWD_EV"
  fi
line 'echo livebefore'; pane_wait ty4 'livebefore' 12 || true
dump ty4 >/dev/null; TY4=$(pane_text ty4 || true)
# THE CONTROL'S OWN SETUP FIRST. If the probe before the command did not reach a shell, there is no live shell to protect
# and the row has nothing to say - that is NO-SIGNAL, not a second FAIL for the same missing command.
if ! printf '%s' "${TY4:-}" | grep -qF 'livebefore'; then
  resn TERM-SHELL-TOY-CTL "$FEAT_TOYCTL" "the probe 'echo livebefore' before the command was not answered by a shell (pane text holds 'livebefore' 0 time(s)), so no live shell was established to protect; on a build without the command this is the same gap TERM-SHELL-TOY names"
else
CTLMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
line 'shell'; sleep 2
dump ty5 >/dev/null; TY5=$(pane_text ty5 || true)
line 'echo liveafter'; pane_wait ty6 'liveafter' 12 || true
dump ty6 >/dev/null; TY6=$(pane_text ty6 || true)
LIVE_OK=0
printf '%s' "$TY4" | grep -qF 'livebefore' && printf '%s' "$TY6" | grep -qF 'liveafter' && LIVE_OK=1
# NO SECOND SHELL WAS STARTED, READ FROM THE APP'S OWN LINE. With a live shell the PTY owns the keys, so a typed "shell"
# goes to the SHELL and never reaches the dispatcher - the app's refusal branch (TerminalPane.kt:822) is unreachable from
# the prompt, and a row that claimed to have exercised it would describe a path this screen cannot take. What the row can
# prove is the property that branch exists for: no second shell was started, in the app's own words.
TOY2=$(tail -n +$(( ${CTLMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'term: shell toy started')
  res TERM-SHELL-TOY-CTL "$FEAT_TOYCTL: the same session answers 'echo livebefore' and then 'echo liveafter', and the app starts no shell toy (started: $TOY2)" \
  $([ "$LIVE_OK" -eq 1 ] && [ "$TOY2" -eq 0 ] && echo 1 || echo 0) \
  "with the shell that 'shell' started still alive, the SAME session answered both probes ('livebefore' present $(printf '%s' "$TY4" | grep -oF 'livebefore' | wc -l), 'liveafter' present $(printf '%s' "$TY6" | grep -oF 'liveafter' | wc -l)) and the app logged 'term: shell toy started' $TOY2 time(s) in that window, so no second shell was started over the live one; the refusal branch itself is unreachable from the prompt because the PTY owns the keys while a shell is alive (TerminalPane.kt:822 says so), and this row does not claim to have exercised it; see ty4.xml ty5.xml ty6.xml"
fi
fi
fi

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
