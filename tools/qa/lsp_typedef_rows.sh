#!/usr/bin/env bash
# KeyPort F14 type-definition rows: Ctrl+Shift+Y jumps to the type of the expression under the caret.
# Usage: lsp_typedef_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. The server the APK installs answers textDocument/typeDefinition (python-lsp-server 1.15.0 with
# jedi 0.19.2; measured on stdio before a line of this was written) and the app never asked it. With an instance in hand
# the class it came from was reachable only through Find References - a list that moves the caret away - and then reading
# the file. The definition command (F12) answers where the NAME is defined; the type definition answers what the value
# IS, which for 'g = Greeter()' is the class body.
#
# WHAT THE SERVER ANSWERS, MEASURED RATHER THAN ASSUMED. On this fixture, at the caret positions the rows use:
#   line 7 col 1  'g = Greeter()'      -> 1 location, this file, class Greeter at 1:7 (the class's own range)
#   line 5 col 1  a blank line         -> 0 locations
#   line 6 col 1  a comment            -> 0 locations
#   an int literal                     -> the typeshed stub of builtins, i.e. an answer in ANOTHER file
# The control is the blank line, not the literal: a literal is a position the server does answer, so a row that used it
# as "no answer" would red on a correct build.
#
# THE ROW READS THE APP'S OWN LINE, NOT A GUESS. Every outcome of the command writes one log line (op=typedef, and the
# word under the caret, and at=<line>:<col> for a jump inside this file), so the row waits for that line and judges the
# caret it reports afterwards. The precondition is asserted the same way: the status bar is asked for the line, the
# column and the selection length BEFORE the key is sent, because a caret that never arrived and a command that never
# ran look identical from the files on disk - which is what the five earlier row-side causes in the rename rows taught.
#
# A DRIVER THAT ASKS BY COORDINATE PRINTS THE LINE IT ASKED ON. Three measurements in this area were wrong before the
# request ever reached the server - a definition asked on line 1 where the import is line 0, read twice as a server that
# could not resolve an imported name - and each one looked exactly like a finding. So a driver, or a row, that names a
# position prints the text the file has at that index and compares it to what it meant to ask about, before it asks.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="F14-TYPEDEF F14-TYPEDEF-CONTROL F14-TYPEDEF-ELSEWHERE"

# THE FIXTURE ON DISK BEFORE A ROW JUDGES AN ANSWER ABOUT IT. Every expectation below - the class at 1:7, the instance on
# line 7, the blank line at 5, the import that names pkg2 - is a fact about the bytes pushed at the top of this script. A
# push that failed quietly, or a file a previous run left edited, changes the answer without changing the row: the caret
# assertion can still pass while the file under it is not the fixture, and the cell then reports a product red about a
# document this run never wrote. So the bytes are read back and compared, and a mismatch abstains naming the file.
before_state() { # <expected file> <actual file> <label> -> empty when the file is the fixture, else the reason
  cmp -s "$1" "$2" && return 0
  printf '%s on disk is not the fixture this row asks about: expected md5 %s (%s), found %s - the fixture state is unknown, so an answer about it is not an answer about this row' \
    "$3" "$(md5sum "$1" | cut -d' ' -f1)" "$(basename "$1")" "$( [ -s "$2" ] && md5sum "$2" | cut -d' ' -f1 || echo 'no file')"
}

selftest() {
  # A SELFTEST THAT NEEDS A DEVICE IS A SELFTEST NOBODY READS, and this leg had none at all: running it with --selftest
  # used to run the row against a device that was not there. These cases drive the leg's own readers on a capture this
  # test writes, in the app's real line shape - tag KeyPortLsp, caret0=L:C, counts inside detail= - so a reader that stops
  # matching the app reds here in a second instead of on the next device run.
  local bad=0 n=0
  _case() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  local L='I/KeyPortLsp( 4242): op=typedef result=ok caret0=4:0 word=g uri=file:///x/td.py detail=at=1:7 n=3 files=2'
  local T; T=$(mktemp -d)
  printf '%s\n' "$L" > "$T/answer.txt"
  printf '%s\n' 'I/KeyPort ( 4242): lsp.stage wrote path=/x bytes=1 dir=true' > "$T/stage.txt"
  printf '%s\n' 'I/KeyPortLsp( 4242): op=typedef result=error caret0=4:0 word=g uri=file:///x/td.py detail=timeout after 15000 ms' > "$T/err.txt"
  printf '%s\n' 'I/KeyPort ( 4242): keymap run=lsp.typedef' > "$T/none.txt"
  : > "$T/empty.txt"
  _case 'an answer line reads answer'      '[ "$(op_state typedef "$T/answer.txt")" = answer ]'
  _case 'a staged capture with no answer line reads noanswer' '[ "$(op_state typedef "$T/stage.txt")" = noanswer ]'
  _case 'an error line reads error'        '[ "$(op_state typedef "$T/err.txt")" = error ]'
  _case 'a capture with neither reads nosend' '[ "$(op_state typedef "$T/none.txt")" = nosend ]'
  _case 'an absent capture reads nocapture' '[ "$(op_state typedef "$T/missing.txt")" = nocapture ]'
  _case 'an empty capture reads nocapture' '[ "$(op_state typedef "$T/empty.txt")" = nocapture ]'
  _case 'the sentences tell the states apart' '[ "$(op_state_sentence nosend typedef)" != "$(op_state_sentence noanswer typedef)" ]'
  _case 'the word= and at= patterns match the real line' 'printf "%s" "$L" | grep -q "word=g " && printf "%s" "$L" | grep -q "at=1:7"'
  printf 'class Greeter:\n    def welcome(self):\n        return 1\n' > "$T/orig.py"
  printf 'class Greeter:\n    def welcome(self):\n        return 2\n' > "$T/edited.py"
  cp "$T/orig.py" "$T/same.py"
  _case 'the fixture as pushed is a known fixture state' '[ -z "$(before_state "$T/orig.py" "$T/same.py" td.py)" ]'
  _case 'a file a run left edited is not a known fixture state' '[ -n "$(before_state "$T/orig.py" "$T/edited.py" td.py)" ]'
  _case 'an absent file is not a known fixture state' '[ -n "$(before_state "$T/orig.py" "$T/missing.py" td.py)" ]'
  _case 'the reason names the file it could not establish' 'printf "%s" "$(before_state "$T/orig.py" "$T/edited.py" td.py)" | grep -q "td.py on disk is not the fixture"'
  rm -rf "$T"
  echo "lsp_typedef_rows.sh selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${1:-}" = --selftest ]; then
  . "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
  selftest; exit $?
fi
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/adb_argv.inc.sh"   # adb_argv(): ADB is a command AND its arguments, never one quoted word
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-lsp-typedef-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer

# THE DEVICE HAS TO BE THERE BEFORE ANY OF THIS IS JUDGED. A device that drops between two calls answers the next one with
# nothing, and a row that reads that as the product has reported a failure about a screen it never saw. The guard asks once,
# and a leg without a device writes one NO-SIGNAL row per cell instead of measuring an absent screen. It runs AFTER the
# libraries are sourced, because the abstention it writes goes through resn().
. "$(dirname "$0")/lib/device_guard.inc.sh"
device_guard || { device_guard_abstain $ROWS; echo "lsp: no device - ${DEVICE_GUARD_WHY}"; exit 2; }
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture: a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
# The frames and dumps the cells below name. row_evidence_missing() reads any .xml/.png/.txt token in an evidence cell as
# a file this run must have written, so the list is the contract: a frame named and never taken reds the row.
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml openpal.xml tdcaret.xml tdjump.xml tdctlcaret.xml tdctlcaret2.xml f14-td-open.png f14-td-caret.png f14-td-jumped.png f14-tdc-caret.png f14-tdc-after.png f14-tde-open.png f14-tde-caret.png tabchk-tde.xml tdecaret.xml"
# A SCRIPT THAT IS KILLED HAS WRITTEN NOTHING, AND NOTHING IS NOT A VERDICT. Run 51757134828's typedef job ended with a
# results file carrying the header and the provenance line and no row at all, so the gate downstream could only say
# "0 PASS rows, every row measured nothing" - true, and useless: the cells that abstain had nothing to abstain in. The
# exit below is the last word on every path that leaves this script, including a kill, so a cell that never ran says so
# in its own row instead of vanishing. It writes only for ids that are not already in the ledger, so a row that did run
# is never overwritten by the sentence about a run that ended.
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
# A SIGNAL HAS TO BECOME AN EXIT STATUS, or the trap below reports the status of whatever ran last and a kill reads as a
# clean end. These turn TERM and INT into 143 and 130, so the sentence names what actually happened.
trap 'exit 143' TERM
trap 'exit 130' INT
trap 'abstain_the_rest $?' EXIT
# ORDER MATTERS: the trap is installed BEFORE anything that can exit, because a precondition that exits first would
# leave the header-only ledger this trap exists to prevent. Every check that can exit belongs below this line.
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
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
  local -a adbv; adb_argv adbv   # the serial is an argument of the command, not part of its name
  out=$("${adbv[@]}" shell "$@" 2>&1); st=$?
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
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
# ready.inc.sh's col() asks the calling script for status(): the dump's own "Ln N, Col M". This driver reads the status
# bar through caret_is() below, but the helper it sources needs the name to exist, so it is defined here as it is in the
# other drivers rather than left to a library that does not define it.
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
# wait_log PATTERN SECONDS: the last matching logcat line, or non-zero after SECONDS. The rows wait for the line the app
# writes for the thing they did, never for a guessed sleep.
wait_log() { local pat=$1 secs=${2:-25} end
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
# THE SHARED MAP, THEN THIS SCRIPT'S OWN NAMED KEYS ADDED TO IT. This file declared its own map with the letters and four
# named keys, and `key esc` - which the picker loop drives - pressed nothing because esc was in the shared map and not in
# this one. Run 51757134828's job died there with exit 2 and wrote no row at all. A second map beside the shared one is the
# defect; the named keys this script needs go into it instead.
. "$(dirname "$0")/lib/keycodes.inc.sh"
# THE CARET KEYS ARE IN THE MAP NOW. home, left and right were three assignments beside it - a second, smaller map
# in everything but name - and a name the map cannot answer is a refusal rather than a silent no-op.

# THE CARET ASSERTION, READ FROM A FIELD THE STATUS BAR ACTUALLY WRITES. statusText() emits 'Ln N, Col M' and, when
# there is a selection, how many characters it holds - never the word under the caret (that is on the app's op= line,
# not on this one). 'Ln 7, Col 1' with no selection is the app saying the caret is at the start of 'g = Greeter()'.
caret_is() {   # $1 dump tag, $2 expected caret, $3 expected selection or '-' for none; prints the status bar, 1 on mismatch
  local tag=$1 caret sel
  texts "$tag" >/dev/null 2>&1
  caret=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$tag.xml" 2>/dev/null | head -1)
  sel=$(grep -o '([0-9]* selected)' "$OUT/$tag.xml" 2>/dev/null | head -1)
  [ -n "$sel" ] || sel="-"
  if [ "$caret" = "$2" ] && [ "$sel" = "$3" ]; then return 0; fi
  printf 'status bar read %s %s' "${caret:-nothing}" "$sel"
  return 1
}

DIR=/sdcard/Documents/kpproj
# line 1 is the class, line 7 holds the instance, line 5 is blank (the control's position) and line 6 is a comment - the
# server answers nothing at either of those two, which is what makes the control a real 'no answer' and not a guess.
printf 'class Greeter:\n    def welcome(self):\n        return 1\n\n\n# a comment line\ng = Greeter()\n' > "$OUT/td-orig.py"
$ADB shell mkdir -p $DIR
# THE ELSEWHERE FIXTURE: the type lives in another file, and the name it is reached by is one a reader cannot guess.
# pkg1 and pkg2 both hold a util.py, which is the shape a package tree has and the shape a bare file name cannot tell
# apart. The file opened is tdel.py, whose instance is on its own line so the caret assertion is a column, not a hunt.
mkdir -p "$OUT/kp-fixture/pkg1" "$OUT/kp-fixture/pkg2"
printf 'class Thing:\n    pass\n' > "$OUT/kp-fixture/pkg1/util.py"
printf 'class Thing:\n    pass\n' > "$OUT/kp-fixture/pkg2/util.py"
printf 'from pkg2.util import Thing\n# tdel marker\n\ny = Thing()\n' > "$OUT/kp-fixture/tdel.py"
$ADB shell mkdir -p $DIR/pkg1 $DIR/pkg2
$ADB push "$OUT/kp-fixture/pkg1/util.py" $DIR/pkg1/util.py >/dev/null
$ADB push "$OUT/kp-fixture/pkg2/util.py" $DIR/pkg2/util.py >/dev/null
$ADB push "$OUT/kp-fixture/tdel.py" $DIR/tdel.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pkg2/util.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/tdel.py >/dev/null 2>&1
$ADB push "$OUT/td-orig.py" $DIR/td.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/td.py >/dev/null 2>&1
pullfile() { $ADB exec-out cat "$DIR/$1" > "$OUT/$2" 2>/dev/null; }
pullfile td.py td-fixture.py
pullfile tdel.py tdel-fixture.py
FIXSTATE=$(before_state "$OUT/td-orig.py" "$OUT/td-fixture.py" td.py)$(before_state "$OUT/kp-fixture/tdel.py" "$OUT/tdel-fixture.py" tdel.py)
if [ -n "$FIXSTATE" ]; then
  WHY="the fixture this leg asks about was not the one on disk: ${FIXSTATE} - every position below is a fact about the pushed bytes, so an answer read here would be an answer about a document this run did not write, and nothing was measured"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  resn F14-TYPEDEF-ELSEWHERE "a type defined in another file is named the same way in the log and in the sentence the user reads" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
dismiss_anr anr0

# The all-files grant, as setup and read back: fresh() starts the app on a cleared profile, which revokes
# MANAGE_EXTERNAL_STORAGE, and a build without it opens Settings' "All files access" page instead of the picker.
$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$($ADB shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')

# THE OPEN IS THE LIBRARY'S, NOT A FOURTH COPY OF THE PICKER. This leg carried its own inline sequence - Ctrl+Shift+O,
# Documents, kpproj, USE THIS FOLDER, ALLOW - and then guessed whether the project had loaded by searching the palette for
# a file name. The picker fix that landed as cee34b9a lives in lib/openfile.inc.sh, so a leg with its own copy drives an
# older app and abstains forever: the box measured exactly that on typedef, "the capture holds no file.open line at all in
# this window". openfile() runs the proven sequence, taps td.py in the app's own sidebar, and returns 0 only when the app
# logged file.open name=td.py - so the palette guess is gone with the copy, and the count below is a fact the app wrote.
TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null || true)
OPENED=0; OPEN_WHY=""
[ "$COLD" = 0 ] && for try in 1 2 3; do
  openfile 'td\.py' kpproj && { OPENED=1; break; }
  OPEN_WHY=${OPENFILE_WHY:-"the open of td.py returned non-zero and gave no reason"}
  # THE PICKER CAN RAISE THE APP'S OWN ANR DIALOG, and a dialog is not a picker: dismiss it and let the retry run the
  # library's sequence from the top rather than pressing on inside a screen that is not the picker.
  dismiss_anr "anrw$try" 3   # the library's own loop: dump, tap only when the dialog is there, three tries
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="td.py was not opened through the library every other row opens with, so nothing below was measured: ${OPEN_WHY:-the app never reached the editor} (MANAGE_EXTERNAL_STORAGE read back as ${AFG:-unreadable}, 1 = granted)"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  resn F14-TYPEDEF-ELSEWHERE "a type defined in another file is named the same way in the log and in the sentence the user reads" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-TYPEDEF =====
# The caret goes to line 7, column 1: the 'g' of 'g = Greeter()'. Ctrl+Shift+Y asks for the type of what is there, and
# the answer this fixture has measured is the class's own range, 1:7.
# THE FILE IS ALREADY OPEN. openfile() returned 0 only after the app logged file.open name=td.py, and TABFO was read
# before that open, so tab_is below is still waiting on a line this open produced. The tap that used to stand here
# would have been a second open of the same file, and the palette guess above it a third way of asking the same
# question.
sleep 2; shot f14-td-open
TABWHY=$(tab_is tabchk-td td.py '# a comment line' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened td.py: ${TABWHY} - so nothing below was measured"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "7"; key enter; sleep 3
adb_input "home" input keyevent "$(keycode_checked home)"; sleep 1
shot f14-td-caret
SELWHY=$(caret_is tdcaret "Ln 7, Col 1" "-")
if [ -n "$SELWHY" ]; then
  WHY="the caret is not on the instance this row asks about: ${SELWHY} - the walk needs Ln 7, Col 1 ('g = Greeter()'), so no type definition was requested and nothing below was measured"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
adb_input "cshift y" input keycombination "$CTRL" "$SHIFT" "$(keycode_checked y)"; sleep 1     # Ctrl+Shift+Y: type definition (Y is 53)
TD=$(wait_log 'op=typedef result=ok' 25); W1=$?
# WHICH OF THE FOUR STATES THIS IS. A wait that times out cannot tell a request that was never sent from one that was sent
# and never answered, and the sentence below used to say both at once.
STATE1=$(op_state typedef "$OUT/logcat-full.txt")
shot f14-td-jumped
texts tdjump >/dev/null 2>&1
# THE DUMP IS TESTED BEFORE IT IS READ. dump() removes the device file and the copy first, so a failed capture leaves no
# tdjump.xml at all - and a read that tolerates a missing file would then report the caret as 'nothing', which is a
# product sentence about a screen this run never saw. The test is what makes the two cases different.
LANDED=""
if [ -s "$OUT/tdjump.xml" ]; then LANDED=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/tdjump.xml" | head -1); else LANDED=""; fi
OK1=0
[ "$W1" = 0 ] && printf '%s' "$TD" | grep -q 'word=g ' && printf '%s' "$TD" | grep -q 'at=1:7' && [ "$LANDED" = "Ln 1, Col 7" ] && OK1=1
WHY=$(first_failure \
  "$(op_state_sentence "$STATE1" typedef) (state: $STATE1; op=typedef line: '${TD:-none}') - nothing below was measured" "$([ "$W1" = 0 ] && echo 1 || echo 0)" \
  "the app asked about something other than 'g' (op=typedef: '${TD:-nothing}'), so the jump below is about another expression" "$(printf '%s' "$TD" | grep -q 'word=g ' && echo 1 || echo 0)" \
  "the answer was not the class at 1:7 (op=typedef detail: '${TD:-nothing}') - the server measured the class Greeter's own range for this position" "$(printf '%s' "$TD" | grep -q 'at=1:7' && echo 1 || echo 0)" \
  "the caret did not land on the class (status bar after the jump: '${LANDED:-nothing}', expected 'Ln 1, Col 7'), so the answer was logged and not applied" "$([ "$LANDED" = "Ln 1, Col 7" ] && echo 1 || echo 0)")
res F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: with the caret on 'g' in 'g = Greeter()' the app logged a type definition for that word ($TD) and the status bar reads '${LANDED:-nothing}' afterwards (expected Ln 1, Col 7 - the class's own line)" "$OK1" "the op=typedef line with its word and its at= target, and the status bar after the jump${WHY:+; FIRST FAILURE: $WHY}; f14-td-open.png, f14-td-caret.png, f14-td-jumped.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== F14-TYPEDEF-CONTROL =====
# The blank line 5. The server answers no locations there (measured), so the command must log empty and must NOT move
# the caret: a build that jumped somewhere on every keypress, or that never asked and moved the caret to line 1, fails
# here while the row above still passes. That is the difference between "the jump works" and "the jump is an answer".
ctrl g; sleep 1
txt "5"; key enter; sleep 3
adb_input "home" input keyevent "$(keycode_checked home)"; sleep 1
shot f14-tdc-caret
CSELWHY=$(caret_is tdctlcaret "Ln 5, Col 1" "-")
if [ -n "$CSELWHY" ]; then
  WHY="the caret is not on the blank line this control needs: ${CSELWHY} - the walk needs Ln 5, Col 1, so no type definition was requested and this control measured nothing"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
adb_input "cshift y" input keycombination "$CTRL" "$SHIFT" "$(keycode_checked y)"; sleep 1
TE=$(wait_log 'op=typedef result=empty' 25); W2=$?
shot f14-tdc-after
texts tdctlcaret2 >/dev/null 2>&1
STAYED=""
if [ -s "$OUT/tdctlcaret2.xml" ]; then STAYED=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/tdctlcaret2.xml" | head -1); else STAYED=""; fi
OK2=0
[ "$W2" = 0 ] && [ "$STAYED" = "Ln 5, Col 1" ] && OK2=1
WHY=$(first_failure \
  "the app logged no empty type definition at all (no 'op=typedef result=empty' line within 25 s), so this control cannot say what an unanswered request does - UNMEASURED, not passing" "$([ "$W2" = 0 ] && echo 1 || echo 0)" \
  "the caret moved on an answer that carries no location (status bar: '${STAYED:-nothing}', expected 'Ln 5, Col 1'), so a jump is not tied to an answer" "$([ "$STAYED" = "Ln 5, Col 1" ] && echo 1 || echo 0)")
res F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere: on the blank line 5 the app logged the empty answer ($TE) and the status bar still reads '${STAYED:-nothing}' (expected Ln 5, Col 1), so the jump in the row above is an answer and not a keypress that always moves the caret" "$OK2" "the op=typedef result=empty line and the status bar after it${WHY:+; FIRST FAILURE: $WHY}; f14-tdc-caret.png, f14-tdc-after.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== F14-TYPEDEF-ELSEWHERE =====
# THE `file=` BRANCH HAD NO ROW IN ANY SCRIPT. F14-TYPEDEF asserts the at= path (a jump inside the file) and
# F14-TYPEDEF-CONTROL asserts the empty answer, so the branch where the type lives in ANOTHER file was never measured -
# and that is the branch whose wording changed when the target started being named by the shortest unique tail of its
# path instead of by its basename.
#
# WHAT IT GUARDS, AND WHAT IT DOES NOT. It requires the name in the log field and the name in the sentence the user
# reads to be the SAME STRING, both read from the capture, so it reds if the two channels ever disagree again - which is
# the defect the naming change was about. It does NOT red on the commit that made them agree: a definition answer names
# one file, so that file's basename is unique within the answer's own population and the label is the bare name on both
# the old and the new code. Said plainly because a guard that passes on the bug it was written for is not proof of it.
# Neither name is written into this row: both are read back from what the app said, so a fixture that moves does not
# red a row about naming.
TDEWHAT="a type defined in another file is named the same way in the log and in the sentence the user reads"
CAPWHY=$(logcap_why)
if [ -n "$CAPWHY" ]; then
  resn F14-TYPEDEF-ELSEWHERE "$TDEWHAT" "$CAPWHY"
else
  TDEFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null || true); TDEFO=${TDEFO:-0}
  TPWHY=""; tree_pick tdel.py 8 || TPWHY="$TREE_WHY"; sleep 5; shot f14-tde-open
  TDETAB=$(tab_is tabchk-tde tdel.py 'tdel marker' 15 "$TDEFO")
  if [ -n "$TDETAB" ]; then
    resn F14-TYPEDEF-ELSEWHERE "$TDEWHAT" "the app never opened tdel.py, so no type definition was asked for and nothing below was measured: ${TDETAB}${TPWHY:+; $TPWHY}"
  else
    ctrl g; sleep 1
    txt "4"; key enter; sleep 3
    adb_input "home" input keyevent "$(keycode_checked home)"; sleep 1
    adb_input "right" input keyevent "$(keycode_checked right)"; adb_input "right" input keyevent "$(keycode_checked right)"; adb_input "right" input keyevent "$(keycode_checked right)"; adb_input "right" input keyevent "$(keycode_checked right)"; sleep 1
    shot f14-tde-caret
    TDECARET=$(caret_is tdecaret "Ln 4, Col 5" "-")
    if [ -n "$TDECARET" ]; then
      resn F14-TYPEDEF-ELSEWHERE "$TDEWHAT" "the caret is not on the instance this row asks about: ${TDECARET} - the walk needs Ln 4, Col 5 ('y = Thing()'), so no type definition was requested and nothing below was measured"
    else
      adb_input "cshift y" input keycombination "$CTRL" "$SHIFT" "$(keycode_checked y)"; sleep 1
      TE=$(wait_log 'op=typedef result=elsewhere' 25); W3=$?
      TELINE=$(grep -m1 'Type defined outside this file:' "$OUT/logcat-full.txt" 2>/dev/null || true)
      LOGNAME=$(printf '%s' "${TE:-}" | sed -n 's/.*file=\([^:]*\):.*/\1/p')
      SCREENNAME=$(printf '%s' "$TELINE" | sed -n 's/.*Type defined outside this file: \(.*\):[0-9][0-9]*.*$/\1/p')
      TDEWHY=$(first_failure \
        "the app logged no elsewhere answer (no 'op=typedef result=elsewhere' line within 25 s), so either the caret was not on a name the server could resolve or the key reached no command - the branch this row is about was never entered" "$([ "$W3" = 0 ] && echo 1 || echo 0)" \
        "the app logged the answer but wrote no sentence for it (no 'Type defined outside this file' line in the capture), so the two channels cannot be compared" "$([ -n "$TELINE" ] && echo 1 || echo 0)" \
        "the log field and the sentence name the target differently (log: '${LOGNAME:-nothing}', sentence: '${SCREENNAME:-nothing}') - this is the defect the row exists for: one answer, two names" "$([ -n "$LOGNAME" ] && [ -n "$SCREENNAME" ] && [ "$LOGNAME" = "$SCREENNAME" ] && echo 1 || echo 0)")
      OK3=0
      [ "$W3" = 0 ] && [ -n "$LOGNAME" ] && [ -n "$SCREENNAME" ] && [ "$LOGNAME" = "$SCREENNAME" ] && OK3=1
      res F14-TYPEDEF-ELSEWHERE "$TDEWHAT: the answer that points into another file says the same name in the log field and in the sentence, both read from the capture and compared to each other rather than to a literal - log '${TE:-nothing}', sentence '${TELINE:-nothing}'" "$OK3" "the op=typedef result=elsewhere line and the 'Type defined outside this file' line beside it${TDEWHY:+; FIRST FAILURE: $TDEWHY}; f14-tde-open.png, f14-tde-caret.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"
    fi
  fi
fi

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
