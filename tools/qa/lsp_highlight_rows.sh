#!/usr/bin/env bash
# KeyPort F14 highlight rows: the occurrences of the identifier under the caret, drawn behind the text.
# Usage: lsp_highlight_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. pylsp answers textDocument/documentHighlight (documentHighlightProvider: true, measured on
# python-lsp-server 1.15.0 with the jedi backend the APK installs) and the app never asked: the only way to see where
# else a name is used in the file was Shift+F12, a list that moves the caret away, or reading the file by hand.
#
# WHAT THE COUNT IS, MEASURED RATHER THAN ASSUMED. The server includes the caret's OWN occurrence in the answer: on this
# fixture 'greet' appears three times and the answer is three ranges, and 'only_once' appears once and the answer is
# one range, not zero. So the two rows are a differential - three for a name used three times, one for a name used once
# - and a build that painted every word, or none, or a constant, cannot make both true.
#
# THE ROW WAITS FOR THE ANSWER IT NAMES, not for a fixed sleep. The app debounces the request and answers off a thread,
# so a count read immediately after the caret moves can be the previous word's; each row polls logcat for its own line
# and only then reads the number.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="F14-HIGHLIGHT F14-HIGHLIGHT-CONTROL"

selftest() {
  # A SELFTEST THAT NEEDS A DEVICE IS A SELFTEST NOBODY READS, and this leg had none at all: running it with --selftest
  # used to run the row against a device that was not there. These cases drive the leg's own readers on a capture this
  # test writes, in the app's real line shape - tag KeyPortLsp, caret0=L:C, counts inside detail= - so a reader that stops
  # matching the app reds here in a second instead of on the next device run.
  local bad=0 n=0
  _case() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  local L='I/KeyPortLsp( 4242): op=highlight result=ok caret0=4:0 word=g uri=file:///x/td.py detail=at=1:7 n=3 files=2'
  local T; T=$(mktemp -d)
  printf '%s\n' "$L" > "$T/answer.txt"
  printf '%s\n' 'I/KeyPort ( 4242): lsp.stage wrote path=/x bytes=1 dir=true' > "$T/stage.txt"
  printf '%s\n' 'I/KeyPortLsp( 4242): op=highlight result=error caret0=4:0 word=g uri=file:///x/td.py detail=timeout after 15000 ms' > "$T/err.txt"
  printf '%s\n' 'I/KeyPort ( 4242): keymap run=lsp.highlight' > "$T/none.txt"
  : > "$T/empty.txt"
  _case 'an answer line reads answer'      '[ "$(op_state highlight "$T/answer.txt")" = answer ]'
  _case 'a staged capture with no answer line reads noanswer' '[ "$(op_state highlight "$T/stage.txt")" = noanswer ]'
  _case 'an error line reads error'        '[ "$(op_state highlight "$T/err.txt")" = error ]'
  _case 'a capture with neither reads nosend' '[ "$(op_state highlight "$T/none.txt")" = nosend ]'
  _case 'an absent capture reads nocapture' '[ "$(op_state highlight "$T/missing.txt")" = nocapture ]'
  _case 'an empty capture reads nocapture' '[ "$(op_state highlight "$T/empty.txt")" = nocapture ]'
  _case 'the sentences tell the states apart' '[ "$(op_state_sentence nosend highlight)" != "$(op_state_sentence noanswer highlight)" ]'
  _case 'the word= pattern matches the real line' 'printf "%s" "$L" | grep -q "word=g"'
  rm -rf "$T"
  echo "lsp_highlight_rows.sh selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${1:-}" = --selftest ]; then
  . "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
  selftest; exit $?
fi
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-lsp-highlight-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture: a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
# THE ARTIFACTS THE CELLS BELOW NAME, DECLARED SO THE GATE CAN CHECK THEM. Same rule as the refs leg: a cell that cites
# a frame is refused when this run never wrote that frame, and prose that mentions a file is not a claim.
ROW_OUTPUTS="results.md logcat-full.txt f14-hl-greet.png f14-hl-once.png"
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
# A SCRIPT THAT IS KILLED HAS WRITTEN NOTHING, AND NOTHING IS NOT A VERDICT. Run 51757134828's typedef job ended with a
# ledger carrying the header and the provenance line and no row at all, and the gate could only say "0 PASS rows" - true
# and useless, because the cells that abstain had nothing to abstain in. The traps below are the last word on every path
# out of this script, a kill included: a cell that never ran says so in its own row. A row that did run is never
# overwritten - the trap skips any id already in the ledger.
abstain_the_rest() {
  local code=$1 r
  for r in $ROWS; do
    grep -q "| $r |" "$OUT/results.md" 2>/dev/null && continue
    resn "$r" "the claim this cell makes about the product" "the script ended (exit $code) before this cell ran, so it has no reading: nothing was measured for it and the absence of a row here is not a pass"
  done
  # A LEDGER WITH NO ROW IS A DEFECT, NOT A RESULT. Run 25 Dec's first device reading produced exactly that: the header,
  # the provenance line and nothing else, exit 0 - a reader could not tell a leg that measured nothing from a leg that
  # never ran. If no cell above wrote anything, the ledger now says so in one row instead of ending in silence.
  local rows
  # THE LEDGER IS THE ONE FILE THIS SCRIPT WRITES, AND A FAILED READ OF IT IS NOT AN EMPTY LEDGER. `|| echo 0` turned
  # "results.md could not be read" into "no cell wrote a row", and the sentence below then said the script ended with a
  # ledger holding the header - a fact about this leg that was never observed. The two states are named apart.
  if ! count_read "$OUT/results.md" '^| '; then
    printf '| LEDGER | this leg wrote a row for at least one cell | NO-SIGNAL | the ledger this leg writes (%s) could not be read back (%s), so whether any cell wrote a row is not known - a ledger that cannot be read is not a ledger that holds no row |\n' "$OUT/results.md" "$LC_WHY" >> "$OUT/results.md"
    return 0
  fi
  rows=$LC_N
  if [ "${rows:-0}" -le 2 ]; then
    printf '| LEDGER | this leg wrote a row for at least one cell | NO-SIGNAL | the script ended (exit %s) with a ledger holding the header and the provenance line and no row at all, so nothing in it is a reading of the product |\n' "$code" >> "$OUT/results.md"
  fi
}
trap 'exit 143' TERM
trap 'exit 130' INT
trap 'abstain_the_rest $?' EXIT
# ORDER MATTERS: the trap is installed BEFORE anything that can exit, because a precondition that exits first would
# leave the header-only ledger this trap exists to prevent. Every check that can exit belongs below this line.
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

# THE DEVICE HAS TO BE THERE BEFORE ANY OF THIS IS JUDGED. A device that drops between two calls answers the next one with
# nothing, and a row that reads that as the product has reported a failure about a screen it never saw. The guard asks once,
# and a leg without a device writes one NO-SIGNAL row per cell instead of measuring an absent screen. It runs AFTER the
# libraries are sourced, because the abstention it writes goes through resn().
. "$(dirname "$0")/lib/device_guard.inc.sh"
device_guard || { device_guard_abstain $ROWS; echo "lsp: no device - ${DEVICE_GUARD_WHY}"; exit 2; }
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59
# AN INPUT CALL THAT ERRORED IS NOT A KEYSTROKE THAT DID NOTHING. `input keyevent` with no argument prints "Argument
# expected after keyevent" and exits non-zero, and `input keycombination` refuses a single code - but these helpers used to
# throw away adb's status and its message, so a leg could PASS on an input that never parsed. Run 25 Dec's first device
# reading did exactly that: F14-HIGHLIGHT PASSed while an adb input call inside the leg had errored. Every call below now
# keeps both the status and the text, and a refusal is a harness fault that stops the leg (exit 2, which the EXIT trap
# turns into abstention rows) instead of a verdict about a screen this run never drove.
adb_input() { # adb_input <label> <input words...>
  local label=$1; shift
  local out st w empty=0
  for w in "$@"; do [ -n "$w" ] || empty=1; done
  if [ "$empty" = 1 ]; then
    printf "harness: the input call for '%s' has an empty argument - argv was: adb shell %s - a key name the map cannot resolve becomes an empty word, and adb refuses the whole call rather than pressing nothing; this leg stops instead of judging a screen it never drove\n" "$label" "$*" >&2
    exit 2
  fi
  out=$("$ADB" shell "$@" 2>&1); st=$?
  if [ "$st" -ne 0 ]; then
    printf "harness: the input call for '%s' failed - argv was: adb shell %s - adb exited %s and said: %s\n" "$label" "$*" "$st" "$(printf '%s' "$out" | tr '\n' '|')" >&2
    exit 2
  fi
  case "$out" in
    *"Argument expected"*|*"requires at least"*|*"Unknown command"*|*"Exception"*|*"Error:"*)
      printf "harness: the input call for '%s' was refused - argv was: adb shell %s - adb exited %s and said: %s\n" "$label" "$*" "$st" "$(printf '%s' "$out" | tr '\n' '|')" >&2
      exit 2 ;;
  esac
}
ctrl()  { local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - the map in lib/keycodes.inc.sh answers ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op" >&2; exit 2; }; adb_input "ctrl $1" input keycombination "$CTRL" "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve the chord's final key '$1' - the map in lib/keycodes.inc.sh answers ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op" >&2; exit 2; }; adb_input "cshift $1" input keycombination "$CTRL" "$SHIFT" "$k"; sleep 1; }
key()   { local _k; _k=$(keycode_of "$1") || { echo "harness: key() cannot resolve '$1' - the map in lib/keycodes.inc.sh answers ${#K[@]} names and none of them is that; a key that resolves to nothing presses nothing" >&2; exit 2; }; adb_input "key $1" input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# A DUMP THAT IS PROVEN TO BE THIS ATTEMPT'S. uiautomator writes /sdcard/u.xml and fails without saying so when it cannot
# get an idle state; the file from the previous dump then survives, so a reader that simply cats it re-reads the same stale
# screen for every poll of a wait loop. That is how the highlight guard failed on 01937d56 while later dumps in the same run
# carried the text it was looking for. The device file is removed first, the copy is kept only when it is a real hierarchy,
# and a failed dump therefore yields nothing rather than the last screen that worked.
dump()  { local tag=$1; $ADB shell rm -f /sdcard/u.xml >/dev/null 2>&1
  $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1
  rm -f "$OUT/$tag.xml" 2>/dev/null
  $ADB exec-out cat /sdcard/u.xml > "$OUT/$tag.xml" 2>/dev/null
  grep -q '<hierarchy' "$OUT/$tag.xml" 2>/dev/null || { rm -f "$OUT/$tag.xml" 2>/dev/null; return 1; }
  cat "$OUT/$tag.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tap_text() { dump "$1" >/dev/null 2>&1 || return 1
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }

# tab_is TAG NAME MARK [SECONDS] [FO0] [switch]: the file this row is about to measure is the file on screen. Prints a
# sentence and returns 1 when it is not, and writes the signal that answered - and how many dumps it took - to
# $OUT/tab-signal.txt and $OUT/tab-dumps.txt for the row's cell.
#
# WHY A TAP IS NOT PROOF. A restored tab keeps its own name in the strip and its own text in the editor, so the caret would
# move inside the wrong file and every answer below would be about that file.
#
# TWO SIGNALS, AND THE STRONGER ONE WINS WHEREVER IT EXISTS. The editor's own text, with a mark only that fixture carries,
# is the proof that the fixture's bytes are on screen: the tab strip naming the file cannot satisfy it. The fallback is the
# app's own open line, `file.open name=<file>`, written in openUri() as "the app's own answer to 'open this'", and it can
# still go red because a wrong file never logs its name. The fallback exists because a dump can be wrong in two ways that
# have both been measured: the file it is read from survives a failed uiautomator run, so a poll can read the previous
# screen, and the buffer itself can be dirty from a stray keystroke - on 01937d56 a single 'x' typed into the app turned
# `only_once` into `oxnly_` and every dump carried that, across installs, while the file on disk was clean. A mark that is
# not found therefore cannot, on its own, say "the wrong file": it says "not this text". FO0 is the count of open lines
# taken BEFORE the tap, so a line that was already in the capture cannot satisfy the guard.
#
# IT WAITS, AND EACH POLL IS A FRESH CAPTURE. The first version sampled once, five seconds after the tap, and on f17aee25 it
# read a dump carrying every .py name in the tree and not app.py's own line while the same run renamed at uri=.../app.py.
# The second version polled but read whatever dump() left behind, so a failed capture re-read the same screen for 15 s. The
# count of dumps it took, and which one answered, is printed in the cell.
#
# The mark is grepped out of the raw dump, so it must carry no character the XML escapes: a quote arrives as &quot;.
tabsig() { cat "$OUT/tab-signal.txt" 2>/dev/null || true; }
tabdumps() { cat "$OUT/tab-dumps.txt" 2>/dev/null || true; }
tab_is() {
  local tag=$1 want=$2 mark=$3 secs=${4:-15} fo0=${5:-0} sw=${6:-0} end node nodetext names shown fcount last n=0
  : > "$OUT/tab-signal.txt"; : > "$OUT/tab-dumps.txt"
  end=$(( $(date +%s) + secs ))
  while :; do
    n=$((n + 1))
    texts "$tag" >/dev/null 2>&1
    node=$(grep -o '<node[^>]*CodeEditor[^>]*>' "$OUT/$tag.xml" 2>/dev/null | head -1)
    nodetext=$(printf '%s' "$node" | grep -o 'text="[^"]*"' | head -1 | sed 's/^text="//;s/"$//')
    if [ -n "$nodetext" ]; then
      grep -qF -- "$mark" "$OUT/$tag.xml" 2>/dev/null && { printf 'text' > "$OUT/tab-signal.txt"; printf '%s' "$n" > "$OUT/tab-dumps.txt"; return 0; }
    elif [ "$sw" = 0 ]; then
      # THE POLL COUNTS NOTHING IT COULD NOT READ: a failed read here used to look like "no new file.open line yet" and
      # the wait went on to time out against an instrument that was never listening.
      if ! logcount_capture 'file.open name=' -; then
        printf 'the logcat capture could not be read while waiting for the open, so the wait was measuring nothing: %s' "$LC_WHY"
        return 1
      fi
      fcount=$LC_N
      if [ "$fcount" -gt "$fo0" ]; then
        last=$(grep 'file.open name=' "$OUT/logcat-full.txt" | tail -1)
        case "$last" in *"file.open name=$want"*) printf 'file.open' > "$OUT/tab-signal.txt"; printf '%s' "$n" > "$OUT/tab-dumps.txt"; return 0 ;; esac
      fi
    fi
    [ "$(date +%s)" -ge "$end" ] && break
    sleep 1.5
  done
  printf '%s' "$n" > "$OUT/tab-dumps.txt"
  names=$(texts "$tag" 2>/dev/null | grep -oE '[A-Za-z0-9_.-]+\.py' | sort -u | paste -sd, -)
  shown=$(python3 - "$OUT/$tag.xml" <<'PYX'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    print(''); raise SystemExit
m = re.search(r'<node[^>]*CodeEditor[^>]*>', x)
t = re.search(r' text="([^"]*)"', m.group(0)) if m else None
print(html.unescape(t.group(1)).replace('\n', '\u23ce')[:120] if t else '')
PYX
)
  if [ -n "$shown" ]; then
    printf 'the editor text after %s dumps in %ss reads "%s" and does not carry %s, which only %s has (the .py names the dump carries: %s)' "$n" "$secs" "$shown" "'$mark'" "$want" "${names:-none}"
    return 1
  fi
  if [ "$sw" = 1 ]; then
    printf 'no identity signal after %s dumps in %ss: the dump carries no editor text node and a tab switch logs no file.open line, so this row cannot say which tab is in front (the .py names the dump carries: %s)' "$n" "$secs" "${names:-none}"
    return 1
  fi
  # A COUNT IS A READING ONLY WHEN THE READ SUCCEEDED. `grep -c ... || true` with ${fcount:-0} on top turns "the capture
  # could not be read" into "the app logged no file.open line", which is a product fact this row never observed - and it is
  # the difference between a NO-SIGNAL and a green. logcount_capture tells a successful zero from a failed read, and the
  # failed read leaves this function with a sentence instead of a verdict.
  if ! logcount_capture 'file.open name=' -; then
    printf 'the logcat capture could not be read, so whether this window holds a file.open line was never observed: %s' "$LC_WHY"
    return 1
  fi
  fcount=$LC_N
  if [ "$fcount" -eq 0 ]; then
    printf 'neither signal names a file after %s dumps in %ss: the dump carries no editor text node and the capture holds no file.open line at all in this window, so the app open was never logged (the .py names the dump carries: %s)' "$n" "$secs" "${names:-none}"
    return 1
  fi
  last=$(grep 'file.open name=' "$OUT/logcat-full.txt" | tail -1)
  printf 'the tap did not open %s after %s dumps in %ss: the editor text node is empty and the capture has no new file.open line for it - the last one reads "%s" (the .py names the dump carries: %s)' "$want" "$n" "$secs" "$last" "${names:-none}"
  return 1
}
alive() { $ADB shell pidof $PKG >/dev/null; }
# wait_log PATTERN SECONDS: the last line logcat carries matching PATTERN, or non-zero after SECONDS. A row reads the
# answer the app names instead of sleeping a guessed amount.
wait_log() { local pat=$1 secs=${2:-20} end
  # THE DEADLINE IS COMPUTED ON ITS OWN LINE, AND THAT IS THE WHOLE FIX. Written as
  # `local pat=$1 secs=${2:-N} end=$(( $(date +%s) + secs ))` the arithmetic is expanded before `local` assigns
  # anything, so `secs` is still unset and counts as 0: end becomes now, the loop never runs, and the wait returns
  # "not found" in the same second it was asked. Every wait in this script then reported the app as silent while
  # the app had answered - seen on the device as an op=typedef result=ok line in the capture beside a cell saying
  # "no type definition at all", and reproduced on a desk box in one second.
  end=$(( $(date +%s) + secs ))
  while [ "$(date +%s)" -lt "$end" ]; do
    if grep -q -- "$pat" "$OUT/logcat-full.txt" 2>/dev/null; then grep -- "$pat" "$OUT/logcat-full.txt" | tail -1; return 0; fi
    sleep 1
  done
  return 1; }
# THE SHARED MAP, THEN THIS SCRIPT'S OWN NAMED KEYS ADDED TO IT - see lsp_typedef_rows.sh for what a second map cost: `key
# esc` in the picker loop pressed nothing because esc was in the shared map and not in the local one.
. "$(dirname "$0")/lib/keycodes.inc.sh"
# THE CARET KEYS ARE IN THE MAP NOW. home, left and right were three assignments beside it - a second, smaller map
# in everything but name - and a name the map cannot answer is a refusal rather than a silent no-op.

DIR=/sdcard/Documents/kpproj
# greet appears three times (the def and two calls); only_once appears once. The two answers are the row and its
# control: a build that painted everything, or nothing, or a constant, cannot make both true.
printf 'def greet(name):\n    return "hi " + name\n\nx = greet("a")\ny = greet("b")\nonly_once = 1\n' > "$OUT/hl-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/hl-orig.py" $DIR/hl.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/hl.py >/dev/null 2>&1

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

# THE OPEN IS THE LIBRARY'S, NOT A FOURTH COPY OF THE PICKER. This leg carried its own inline sequence - Ctrl+Shift+O,
# Documents, kpproj, USE THIS FOLDER, ALLOW - and then guessed whether the project had loaded by searching the palette for
# a file name. The picker fix that landed as cee34b9a lives in lib/openfile.inc.sh, so a leg with its own copy drives an
# older app and abstains forever: the box measured exactly that on typedef, "the capture holds no file.open line at all in
# this window". openfile() runs the proven sequence, taps hl.py in the app's own sidebar, and returns 0 only when the app
# logged file.open name=hl.py - so the palette guess is gone with the copy, and the count below is a fact the app wrote.
TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null || true)
OPENED=0; OPEN_WHY=""
[ "$COLD" = 0 ] && for try in 1 2 3; do
  openfile 'hl\.py' kpproj && { OPENED=1; break; }
  OPEN_WHY=${OPENFILE_WHY:-"the open of hl.py returned non-zero and gave no reason"}
  # THE PICKER CAN RAISE THE APP'S OWN ANR DIALOG, and a dialog is not a picker: dismiss it and let the retry run the
  # library's sequence from the top rather than pressing on inside a screen that is not the picker.
  for k in 1 2 3; do tapt "anrw$try$k" '^Wait$' || break; sleep 3; done
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="hl.py was not opened through the library every other row opens with, so nothing below was measured: ${OPEN_WHY:-the app never reached the editor}"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-HIGHLIGHT =====
# The caret goes to 'greet' on line 1 ('def greet(name):'): a selection over the word, collapsed, leaves the caret
# inside it. The row waits for the line the app writes for THIS word and reads the count from it.
# THE FILE IS ALREADY OPEN. openfile() returned 0 only after the app logged file.open name=hl.py, and TABFO was read
# before that open, so tab_is below is still waiting on a line this open produced. The tap that used to stand here
# would have been a second open of the same file, and the palette guess above it a third way of asking the same
# question.
sleep 2; shot f14-hl-open
TABWHY=$(tab_is tabchk-hl hl.py 'only_once = 1' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened hl.py: ${TABWHY} - so nothing below was measured"
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
adb_input "home" input keyevent "$(keycode_checked home)"; sleep 1                # Home
for i in 1 2 3 4 5; do adb_input "shift right" input keycombination "$SHIFT" "$(keycode_checked right)"; sleep 0.2; done   # Shift+Right: select 'greet'
adb_input "right" input keyevent "$(keycode_checked right)"; sleep 1               # Right: collapse, caret inside the word
# A CAPTURE THAT WROTE NOTHING IS NOT AN APP THAT ANSWERED NOTHING. logcap_why() is the suite's own sentence for it, and the
# asserting cells say it instead of judging a screen this run never saw.
CAPWHY=$(logcap_why)
if [ -n "$CAPWHY" ]; then
  resn F14-HIGHLIGHT "the identifier under the caret is asked about and answered" "$CAPWHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$CAPWHY"
  resm F14-HIGHLIGHT-DRAWN "the ranges are drawn as a wash behind the text" 1 "not judged: the capture wrote nothing, so no answer was asserted and there was nothing to judge a frame against"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
LG=$(wait_log 'word=greet' 20); W1=$?
# WHICH OF THE FOUR REQUEST STATES THIS IS. A wait that times out cannot tell a request that was never sent from one that
# was sent and never answered; the cells below carry the state they saw, and the sentence for each is the library's.
STATE1=$(op_state highlight "$OUT/logcat-full.txt")
# lspLogEnabled GATES EVERY id= LINE, AND IT IS FLAG_DEBUGGABLE - these rows run app-debug.apk, so it is on, but a build
# that is not debuggable writes nothing at all and an absent highlight.ranges would then be "I did not look", not "nothing
# happened". Any id= line in the window proves the log was live; without one, this row cannot be red about the app.
# A FAILED READ OF THE CAPTURE IS NOT "THE APP WROTE NO id= LINE". The zero below is what the row reads as lspLogEnabled being
# off - a fact about the build - so a capture that could not be read has to say so instead of borrowing that sentence.
if ! logcount_capture 'id=' -; then LSP_LOG_ON=0; LSP_LOG_WHY="$LC_WHY"; else LSP_LOG_ON=$LC_N; LSP_LOG_WHY=""; fi
if [ -n "$LSP_LOG_WHY" ]; then
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$LSP_LOG_WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$LSP_LOG_WHY"
  resm F14-HIGHLIGHT-DRAWN "the ranges are drawn as a wash behind the text" 1 "not judged: the capture could not be read, so there was nothing to judge"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
if [ "$W1" != 0 ] && [ "$LSP_LOG_ON" -eq 0 ]; then
  WHY="the app wrote no id= line at all in this window (request state: $STATE1), so lspLogEnabled was off (it is FLAG_DEBUGGABLE and these rows run app-debug.apk) and the absence of highlight.ranges is the instrument not looking, not the app not answering"
  resn F14-HIGHLIGHT "the identifier under the caret is highlighted where else it appears, and the count follows the word" "$WHY"
  resn F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three" "$WHY"
  resm F14-HIGHLIGHT-DRAWN "the ranges are drawn as a wash behind the text" 1 "not judged: the answer was never asserted, so there was nothing to judge a frame against"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
shot f14-hl-greet
res F14-HIGHLIGHT "the identifier under the caret is asked about and answered: with the caret on 'greet' (three occurrences in this file) the app's own buffer held 'greet' at that position and the server answered three ranges for it - one id=highlight.ranges line carrying both, so the word comes from the buffer and the count from the server ($LG). The painting is a separate MANUAL cell: no dump in this tree can show a wash" $([ "$W1" = 0 ] && echo "$LG" | grep -q 'ranges=3 word=greet' && echo 1 || echo 0) "the id=highlight.ranges line with the word from the buffer and the server's count, written only when lspLogEnabled is on (FLAG_DEBUGGABLE, $LSP_LOG_ON id= line(s) in this window); f14-hl-greet.png; tab identity: $(tabsig) in $(tabdumps) dump(s); the request state read from the capture was ${STATE1}"

# ===== F14-HIGHLIGHT-CONTROL =====
# A name that appears once. The server still reports the caret's own occurrence, so the answer is ONE range and not zero
# (measured on this fixture). The differential is the pair - three for greet, then one for only_once - so a paint that
# never clears leaves three and a constant cannot be both.
adb_input "ctrl g" input keycombination "$CTRL" "$(keycode_checked g)"; sleep 1      # Ctrl+G (G is 35; 46 is R, and Ctrl+R is not a prompt)
txt "6"; key enter; sleep 3                                 # line 6: only_once = 1
adb_input "home" input keyevent "$(keycode_checked home)"; sleep 1
adb_input "right" input keyevent "$(keycode_checked right)"; sleep 1
L2=$(wait_log 'word=only_once' 20); W2=$?
STATE2=$(op_state highlight "$OUT/logcat-full.txt")
shot f14-hl-once
res F14-HIGHLIGHT-CONTROL "a name that appears once answers one range after a name that answered three: the buffer held 'greet' and the server answered three ranges, then the buffer held 'only_once' and the server answered one ($L2), so a build that answers everything, answers nothing, or reuses the previous word cannot satisfy both" $([ "$W1" = 0 ] && [ "$W2" = 0 ] && echo "$LG" | grep -q 'ranges=3 word=greet' && echo "$L2" | grep -q 'ranges=1 word=only_once' && echo 1 || echo 0) "the two id=highlight.ranges lines in order, and the editor screenshot after the caret moved; f14-hl-once.png; tab identity: $(tabsig) in $(tabdumps) dump(s); the request state read from the capture was ${STATE2}"

# ===== F14-HIGHLIGHT-DRAWN =====
# THE ANSWER IS PROVABLE TODAY; THE PAINTING IS NOT. The row above asserts, from the app's own line, that the buffer held the
# word and the server answered three ranges. Nothing in this tree can assert that those ranges were DRAWN: a range is a view
# field, and a dump carries text, not a wash - there is no node for it to appear in, on any build. This cell is MANUAL for
# that reason: not NO-SIGNAL, because the answer was measured, and not FAIL, because the painting was not judged.
resm F14-HIGHLIGHT-DRAWN "the three ranges are drawn as a wash behind the text: in f14-hl-greet.png 'greet' on lines 1, 4 and 5 carries a background wash and no other word does, and f14-hl-once.png shows a single washed word after the caret moved - a frame a person judges, because a range is a view field and no dump carries a wash" 1 "f14-hl-greet.png and f14-hl-once.png (judged by eye), with the id=highlight.ranges lines the two cells above asserted"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
