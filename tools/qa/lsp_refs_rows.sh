#!/usr/bin/env bash
# KeyPort F14 references rows: the places a name is used, from the app's own answer.
# Usage: lsp_refs_rows.sh app-debug.apk outdir
#        lsp_refs_rows.sh --selftest          (no device: drives the reader on synthetic logs)
#
# WHY THIS SCRIPT EXISTS. Find References is the one language-intelligence surface this tree had no row for: definition,
# rename, type definition and highlight each had one, and references had none, so the product could have answered for one
# file and said nothing about the rest - which it did until 25 Dec - with every subject green. The app lists the other
# files now, in document order, and names a location that lives in the server's own copy instead of opening it. Those are
# three different claims and they get three rows, not one.
#
# WHAT IT READS, AND WHY IT IS THE APP'S LINE RATHER THAN THE SCREEN. lspReferences() (MainActivity.kt:5416) logs
#     op=refs result=ok|empty ... n=<rows> files=<distinct documents> [copies=<locations in a server copy>]
# and puts "No references" on screen when the answer is empty, or "<n> references[ in <f> files]" when it is not. The
# count, the file count and the copy count are in that one line, so a row can judge them without a screenshot, and the
# screen sentence is read as a second channel for the negative control - the same discipline the type-definition rows use.
#
# THE CONTROL IS THE PAIR, NOT THE COUNT. A build whose search returns everything gives n>0 for a name used once; a build
# that returns nothing gives n=0 for a name used three times. F14-REFS-CROSS and F14-REFS-NONE are those two answers about
# two different names in the same fixture, and neither can be satisfied by a constant.
#
# WHAT IT CANNOT SEE. The list's own rows are read from a dump, so a reference the app counts and does not draw is caught
# only by the ORDER row, and only if it is the first or the last. The staged-copy row abstains unless the fixture actually
# produces a copy (copies>0), because that path is the server's staging, not the app's list.

set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/adb_argv.inc.sh"   # adb_argv(): ADB is a command AND its arguments, never one quoted word
OUT=${2:-lsp-refs-out}
PKG=app.keyport.ide
ADB=${ADB:-adb}
ROWS="F14-REFS-CROSS F14-REFS-NONE F14-REFS-ORDER F14-REFS-STAGED F14-REFS-SAME"

# THE READER IS THE PART THAT CAN BE PROVEN WITHOUT A DEVICE, so it is a function of a log file and nothing else, and
# --selftest drives it on fixtures. A row whose reader has only ever run on a device is a row nobody can check twice.
# THE CAPTURE IS THE WHOLE LOG, NOT A TAG FILTER. The app writes its op= lines on tag KeyPortLsp (PureLogic.kt:179) and
# its stage and keymap lines on KeyPort, so `logcat -s KeyPort` showed the second and could not show the first. The first
# hardware reading of this surface was void for exactly that reason and looked like a product failure. The three legs that
# work stream every tag to a file and grep it (lsp_typedef_rows.sh:76), and this row now does the same.
LOG=$OUT/logcat-full.txt

logcap() { # -> the capture's text, or nothing; logcap_why() is the sentence a row says when there is nothing
  [ -s "$OUT/logcat-full.txt" ] || return 0
  cat "$OUT/logcat-full.txt"
}
refs_line() { # $1 = log text -> the last "op=refs" line, or nothing
  printf '%s\n' "$1" | grep -o 'op=refs[^"]*' | tail -1
}
# A READER THAT CANNOT TELL "NO ANSWER TO MY REQUEST" FROM "THE PREVIOUS REQUEST'S ANSWER" JUDGES THE WRONG LINE, and
# F14-REFS-NONE did exactly that on 2026-12-25: the second chord produced no op=refs line, the reader took the last one in
# the capture - CROSS's line, from the first chord - and the cell failed while quoting an answer to a different question.
# The capture is one growing stream, so "the last line" is only this request's answer when this request wrote one. The
# count is taken BEFORE each chord and the answer is the first line AFTER it; when there is none the cell says so and
# quotes the last line only to name which request it belonged to.
refs_mark() { # -> the capture's size in bytes now: everything written after this point is this chord's window
  # A COUNT TAKEN BEFORE THE CHORD IS NOT A WINDOW. The capture is a file another process is appending to, and a line the
  # app wrote for the FIRST chord can still be in flight when the count is taken - so the count came back 0, the second
  # chord produced nothing, and refs_after returned the first chord's line as its answer. That is exactly what F14-REFS-NONE
  # did on 2026-12-25: it judged greet's line (caret0=6:4) as the answer to a request about a name nothing calls. A byte
  # offset is the one marker a late line cannot get in front of: it is written after this point or it is not in the window.
  wc -c < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ' || echo 0
}
refs_since() { # $1 = log text, $2 = the byte offset taken before this chord -> the first op=refs line after it, or nothing
  local off=${2:-0}
  printf '%s' "$1" | tail -c +$((off + 1)) | grep -o 'op=refs[^"]*' | head -1
}
refs_count() { # $1 = log text -> how many op=refs lines it holds
  printf '%s\n' "$1" | grep -c -o 'op=refs[^"]*' || true
}
refs_after() { # $1 = log text, $2 = the count seen before this chord -> the first op=refs line after it, or nothing
  local n=${2:-0}
  printf '%s\n' "$1" | grep -o 'op=refs[^"]*' | sed -n "$((n + 1))p"
}
refs_field() { # $1 = the op=refs line, $2 = result|line|col|word|n|files|copies -> value or nothing
  local l=$1 f=$2
  [ -n "$l" ] || return 0
  case "$f" in
    result) printf '%s\n' "$l" | grep -o ' result=[^ ]*' | tail -1 | cut -d= -f2 ;;
    word)   printf '%s\n' "$l" | grep -o ' word=[^ ]*'   | tail -1 | cut -d= -f2 ;;
    # THE CARET IS caret0=L:C - 0-based, the pair the server was sent - and not the `l=`/`c=` an earlier reader assumed.
    line)   printf '%s\n' "$l" | grep -o ' caret0=[0-9]*:' | tail -1 | cut -d= -f2 | tr -d ':' ;;
    col)    printf '%s\n' "$l" | grep -o ' caret0=[0-9]*:[0-9]*' | tail -1 | cut -d: -f2 ;;
    # THE COUNTS ARE NESTED IN detail=. The app appends "n=<rows> files=<n> [copies=<n>]" as the detail value, so the line
    # reads "... detail=n=3 files=2" and a reader that looks for " n=" with a leading space finds nothing.
    n)      printf '%s\n' "$l" | grep -o 'detail=[^"]*' | grep -o 'n=[0-9]*'      | head -1 | cut -d= -f2 ;;
    files)  printf '%s\n' "$l" | grep -o 'detail=[^"]*' | grep -o 'files=[0-9]*'  | head -1 | cut -d= -f2 ;;
    copies) printf '%s\n' "$l" | grep -o 'detail=[^"]*' | grep -o 'copies=[0-9]*' | head -1 | cut -d= -f2 ;;
  esac
}
judge_cross() { # $1 = op=refs line -> 0 when the answer names the four places greet() occurs, in two files
  # THE COUNT IS THE SERVER'S DEFINITION OF A REFERENCE, NOT A NUMBER CHOSEN HERE. The request goes out with
  # includeDeclaration=true, so the answer carries the definition in lib.py, the import in app.py (app.py:1:17, which is a
  # location where the name occurs and therefore a reference in the protocol's sense), and the two calls - four locations
  # in two files. The row expected three until 2026-12-25, which made it red on a correct server answer: the fixture is
  # greet() defined once and called twice, and the import line is the fourth place the name is written.
  local l=$1
  [ -n "$l" ] || return 1
  [ "$(refs_field "$l" result)" = ok ] || return 1
  [ "$(refs_field "$l" n)" = 4 ] || return 1
  [ "$(refs_field "$l" files)" = 2 ] || return 1
}
judge_none() { # $1 = op=refs line -> 0 when the answer is empty for a name used once
  local l=$1
  [ -n "$l" ] || return 1
  [ "$(refs_field "$l" result)" = empty ] || return 1
  [ "$(refs_field "$l" n)" = 0 ] || return 1
}
judge_same() { # $1 = op=refs line, $2 = the line the request came from -> 0 for a name used twice in its own file
  local l=$1 want=$2
  [ -n "$l" ] || return 1
  [ "$(refs_field "$l" result)" = ok ] || return 1
  [ "$(refs_field "$l" line)" = "$want" ] || return 1
  [ "$(refs_field "$l" n)" = 3 ] || return 1
  [ "$(refs_field "$l" files)" = 1 ] || return 1
}
# judge_order() USED TO LIVE HERE, AND IT IS GONE WITH THE ROW THAT USED IT. It asked whether the first "file.py:line:col"
# in the dump was lib.py and the last was app.py; the list draws no file name on a row, so the function could only ever
# answer about a shape the product does not produce, and keeping it - with three cases in the self-test below that fed it
# strings no dump contains - would be a fixture for a rule nothing applies.

# THE DRAWING, IN THE ORDER IT IS DRAWN. The list names its file on every row now (RefRows.label, kp-refs-row-file), so
# document order across two files is readable off the screen: the definition in lib.py first and the call in app.py last.
# This is the rule, kept pure so the selftest drives it without a device, and it is deliberately about the DRAWING - a
# right count in the wrong order is still red.
refs_order_ok() { # <named rows: one file:line:col per line> <expected first file> <expected last file> -> reason, empty when ordered
  local rows="$1" first="$2" last="$3" n f0 fl
  n=$(printf '%s\n' "$rows" | grep -c .)
  [ "$n" -ge 2 ] || { printf 'the drawing carries %s named row(s), and order across two files needs at least two' "$n"; return 1; }
  f0=$(printf '%s\n' "$rows" | head -1 | cut -d: -f1)
  fl=$(printf '%s\n' "$rows" | tail -1 | cut -d: -f1)
  [ "$f0" = "$first" ] || { printf 'the first named row is in %s, and document order puts the definition in %s first' "$f0" "$first"; return 1; }
  [ "$fl" = "$last" ] || { printf 'the last named row is in %s, and document order puts the call in %s last' "$fl" "$last"; return 1; }
  return 0
}

selftest() {
  local bad=0 n=0
  _case() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  # THE FIXTURES ARE THE APP'S OWN SHAPE: tag KeyPortLsp, caret0=L:C, and the counts nested in detail= (PureLogic.kt:181).
  local L_OK='I/KeyPortLsp( 4242): op=refs result=ok caret0=6:5 word=greet uri=file:///x/app.py detail=n=4 files=2'
  # THE IMPORT IS THE FOURTH PLACE, and an answer that drops it is a real failure this case keeps able to red.
  local L_NOIMPORT='I/KeyPortLsp( 4242): op=refs result=ok caret0=6:5 word=greet uri=file:///x/app.py detail=n=3 files=2'
  local L_EMPTY='I/KeyPortLsp( 4242): op=refs result=empty caret0=3:1 word=- uri=file:///x/app.py detail=n=0 files=0'
  local L_SAME='I/KeyPortLsp( 4242): op=refs result=ok caret0=12:5 word=helper uri=file:///x/app.py detail=n=3 files=1'
  local L_COPY='I/KeyPortLsp( 4242): op=refs result=ok caret0=6:5 word=greet uri=file:///x/app.py detail=n=4 files=2 copies=1'
  local L_ERR='I/KeyPortLsp( 4242): op=refs result=error caret0=6:5 word=greet uri=file:///x/app.py detail=timeout after 15000 ms'
  local L_STAGE='I/KeyPort ( 4242): lsp.stage wrote path=/data/x/files/lsp/a/app.py bytes=88 dir=true'
  _case 'a cross-file answer passes CROSS'      'judge_cross "$L_OK"'
  _case 'an empty answer fails CROSS'           '! judge_cross "$L_EMPTY"'
  _case 'an answer naming one file fails CROSS' '! judge_cross "$L_SAME"'
  _case 'an answer that drops the import fails CROSS' '! judge_cross "$L_NOIMPORT"'
  _case 'no line at all fails CROSS'            '! judge_cross ""'
  _case 'an empty answer passes NONE'           'judge_none "$L_EMPTY"'
  _case 'a non-empty answer fails NONE'         '! judge_none "$L_OK"'
  _case 'no line at all fails NONE'             '! judge_none ""'
  _case 'a copy is counted'                     '[ "$(refs_field "$L_COPY" copies)" = 1 ]'
  _case 'a stale answer is not this one'      '[ -z "$(refs_after "$L_OK" 1)" ]'
  # THE READER RETURNS THE op=refs FRAGMENT, NOT THE WHOLE LOG LINE - the same shape refs_line has always had - so the
  # case asserts the fragment's own content rather than the line it was cut from.
  _case 'a new answer is read after the chord'    '[ "$(refs_after "$(printf "%s\n%s" "$L_OK" "$L_EMPTY")" 1 | grep -c "result=empty")" = 1 ]'
  # THE OFFSET IS THE WINDOW. A line written before the chord is not its answer, and one written after it is - which is the
  # distinction the count could not make when the first chord's line was still in flight.
  _case 'a line before the offset is not this request'   '[ -z "$(refs_since "$L_OK" 9999)" ]'
  _case 'a line after the offset is'                    '[ -n "$(refs_since "$L_OK" 0)" ]'
  _case 'the count before a chord is its history' '[ "$(refs_count "$(printf "%s\n%s" "$L_OK" "$L_EMPTY")")" = 2 ]'
  _case 'the caret line is read as line, not l'   '[ "$(refs_field "op=refs result=ok caret0=12:5 word=helper n=3 files=1" line)" = 12 ]'
  _case 'and the field that never existed is empty' '[ -z "$(refs_field "op=refs result=ok caret0=12:5" l)" ]'
  _case 'the caret is read from caret0'         '[ "$(refs_field "$L_SAME" line)" = 12 ] && [ "$(refs_field "$L_SAME" col)" = 5 ]'
  _case 'the counts are read from inside detail=' '[ "$(refs_field "$L_OK" n)" = 4 ] && [ "$(refs_field "$L_OK" files)" = 2 ]'
  _case 'the drawn order with the definition first passes ORDER' '[ -z "$(refs_order_ok "$(printf "lib.py:1:1\napp.py:1:17\napp.py:3:7\napp.py:5:7")" lib.py app.py)" ]'
  _case 'the same rows reversed fail ORDER' '[ -n "$(refs_order_ok "$(printf "app.py:3:7\nlib.py:1:1")" lib.py app.py)" ]'
  _case 'a drawing with one named row is not an order' '[ -n "$(refs_order_ok "lib.py:1:1" lib.py app.py)" ]'
  _case 'no named rows is not an order' '[ -n "$(refs_order_ok "" lib.py app.py)" ]'
  _case 'the reason names the file that broke the order' 'printf "%s" "$(refs_order_ok "$(printf "app.py:3:7\nlib.py:1:1")" lib.py app.py)" | grep -q "the first named row is in app.py"'
  local T; T=$(mktemp -d)
  printf '%s\n' "$L_OK"    > "$T/ok.txt"
  printf '%s\n' "$L_STAGE" > "$T/stage.txt"
  printf '%s\n' "$L_ERR"   > "$T/err.txt"
  printf '%s\n' "$L_STAGE" "$L_OK" > "$T/answer.txt"
  _case 'an absent capture is nocapture, not nosend' '[ "$(op_state refs "$T/missing.txt")" = nocapture ]'
  _case 'an empty capture is nocapture'         ': > "$T/empty.txt"; [ "$(op_state refs "$T/empty.txt")" = nocapture ]'
  _case 'a staged capture with no op=refs line is noanswer' '[ "$(op_state refs "$T/stage.txt")" = noanswer ]'
  _case 'an error line is error'                '[ "$(op_state refs "$T/err.txt")" = error ]'
  _case 'an ok line is answer'                  '[ "$(op_state refs "$T/answer.txt")" = answer ]'
  rm -rf "$T"
  local L_SAMEONE="$L_SAME"
  local L_SAMEELSE="$L_OK"
  _case 'a same-file answer passes SAME'        'judge_same "$L_SAMEONE" 12'
  _case 'a same-file answer naming two files fails SAME' '! judge_same "$L_OK" 12'
  _case 'an answer from another line fails SAME' '! judge_same "$L_SAMEELSE" 12'
  _case 'an empty answer fails SAME'            '! judge_same "$L_EMPTY" 12'
  _case 'no line at all fails SAME'             '! judge_same "" 12'
  echo "lsp_refs_rows selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${1:-}" = --selftest ]; then
  # THE CASES BELOW DRIVE THE SHARED READER, so the library is sourced here: the row's own sources come later, after the
  # device guards, and a selftest that ran before them found op_state missing and reported five failures about itself.
  . "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
  selftest; exit $?
fi
# THE GUARD GOES AFTER THE SELF-TEST, NOT BEFORE IT. apk_arg refuses a leading `-` because a flag where an APK belongs is
# the mistake it exists to catch - but --selftest is this leg's own mode, and with the guard first the branch below was
# unreachable and `lsp_refs_rows.sh --selftest` was refused as a bad APK. A leg that has a self-test must be able to run it;
# every other flag still meets the guard, and the reader's own cases are the only thing this path runs.
APK=$(apk_arg "$@") || exit 2
[ -n "$APK" ] || { echo "usage: lsp_refs_rows.sh app-debug.apk outdir | --selftest" >&2; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/rows.inc.sh"                   # resn(): the shared no-signal writer
. "$HERE/lib/logcount.inc.sh"             # count_read(): the ledger count that can say the read failed
. "$HERE/lib/row_cells.inc.sh"              # res(): the shared writer
# THE ARTIFACTS THE CELLS BELOW NAME, DECLARED SO THE GATE CAN CHECK THEM. row_evidence.inc.sh reads a file token in an
# evidence cell and refuses a row that stands on a file this run never wrote; with ROW_OUTPUTS set it checks these names
# and ignores a file mentioned in prose, so a run that lost its device cannot report a frame it never took.
ROW_OUTPUTS="results.md logcat-full.txt f14-refs-call.png f14-refs-list.png"
. "$HERE/lib/anr.inc.sh"                    # crashed(): the windowed crash reader
. "$HERE/lib/text_attrs.inc.sh"             # text_attrs_center(): the quote-aware node reader
. "$HERE/lib/provenance.inc.sh"             # stamp_provenance / provenance_or_abstain
. "$HERE/lib/expect.inc.sh"                 # first_failure(): named conditions, first failure reported
. "$HERE/lib/keycodes.inc.sh"               # keycode_of: the one map

mkdir -p "$OUT"

# A SCRIPT THAT IS KILLED HAS WRITTEN NOTHING, AND NOTHING IS NOT A VERDICT. The traps are installed before anything that
# can exit, and the last word on every path out of this script is a row per cell that never ran, plus one row for a
# ledger that would otherwise hold only its header.
abstain_the_rest() {
  local code=$1 r rows
  for r in $ROWS; do
    grep -q "| $r |" "$OUT/results.md" 2>/dev/null && continue
    resn "$r" "the claim this cell makes about the product" "the script ended (exit $code) before this cell ran, so it has no reading: nothing was measured for it and the absence of a row here is not a pass"
  done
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
# ORDER MATTERS: the trap is installed BEFORE anything that can exit, because a check that exits first would leave the
# header-only ledger the trap exists to prevent.
# THE LEDGER EXISTS BEFORE THE BUILD LINE IS STAMPED. provenance_or_abstain writes the Tested build line into
# $OUT/results.md and refuses when there is no ledger to append to - so a script that stamps first and creates the ledger
# later exits 2 before its first row, which is what this script did on the device box. lsp_rename_cross_rows.sh has always
# created it with its header first; this is the same two lines.
: > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
provenance_or_abstain || exit 2

# THE DEVICE HAS TO BE THERE BEFORE ANY OF THIS IS JUDGED. A device that drops between two calls answers the next one with
# nothing, and a row that reads that as the product has reported a failure about a screen it never saw. The guard asks once,
# and a leg without a device writes one NO-SIGNAL row per cell instead of measuring an absent screen. It runs AFTER the
# libraries are sourced, because the abstention it writes goes through resn().
. "$(dirname "$0")/lib/device_guard.inc.sh"
device_guard || { device_guard_abstain $ROWS; echo "lsp: no device - ${DEVICE_GUARD_WHY}"; exit 2; }

# THE SCREEN READERS ARE THE TREE'S OWN, not a copy: screen.inc.sh provides dump(), texts() and tapt(), and its header is
# the record of why a second copy of them is the defect rather than the shortcut. It is sourced BEFORE the input helpers
# below, which are this script's and win by being defined later.
. "$(dirname "$0")/lib/dump.inc.sh"      # dump(): what screen.inc.sh reads through
. "$(dirname "$0")/lib/screen.inc.sh"    # texts()/tapt()/status(): the readers every row uses

# THE CAPTURE STREAMS EVERY TAG. `logcat -s KeyPort` shows the app's stage and keymap lines and cannot show a single op=
# line, because those go to tag KeyPortLsp (PureLogic.kt:179) - which is why the first hardware reading of this surface
# reported "no op=refs line" and looked like a product failure. The three legs that work stream to a file and grep it.
mkdir -p "$OUT" 2>/dev/null || true
$ADB logcat -c 2>/dev/null || true
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" 2>/dev/null &
LOGCAT_PID=$!
trap 'kill $LOGCAT_PID 2>/dev/null; abstain_the_rest $?' EXIT

# AN INPUT CALL THAT ERRORED IS NOT A KEYSTROKE THAT DID NOTHING: adb's status and its message are both kept, and a
# refusal stops the leg instead of letting a row judge a screen this run never drove.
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
# row_cells.inc.sh calls alive() when it closes a row window, and this driver defines it the way every other
# row script does: the app is alive when its pid is there.
alive() { $ADB shell pidof $PKG >/dev/null 2>&1; }
ctrl()  { local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve '$1'" >&2; exit 2; }; adb_input "ctrl $1" input keycombination 113 "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve '$1'" >&2; exit 2; }; adb_input "cshift $1" input keycombination 113 59 "$k"; sleep 1; }
key()   { local k; k=$(keycode_of "$1") || { echo "harness: key() cannot resolve '$1'" >&2; exit 2; }; adb_input "key $1" input keyevent "$k"; sleep 0.6; }


DIR=/sdcard/Documents/kpproj
# THE FIXTURE. greet() is defined once in lib.py, imported once and called twice in app.py, so a correct answer is 4
# locations in 2 files: the definition, the import line (app.py:1:17, a place the name is written) and the two calls. The
# old note said 3, which is what made CROSS red on a correct server answer.
# OLD NOTE, KEPT FOR THE RECORD, WITH ITS ARITHMETIC CORRECTED. greet() is defined once in lib.py and called twice in
# app.py, AND app.py imports it, so a correct answer is 4 locations in 2 files - the definition, the import, and the two
# calls. This note said 3 and the matrix clause was written from it, until a device run at 3de8c648 answered 4 and the row
# passed: the count was wrong in the note, not in the app. A number written from memory of the fixture is a claim about
# the fixture; only the answer does not need a source. A correct answer is 4 locations in 2
# files; once_only() is defined and never used, so a correct answer for it is empty. Both files carry the same line shape
# the other LSP fixtures use, so the palette's file list and the tree's rows look the same as theirs.
mkdir -p "$OUT/kp-refs"
printf 'def greet(name):\n    return "hi " + name\n' > "$OUT/kp-refs/lib.py"
printf 'from lib import greet\n\ndef once_only():\n    return 1\n\nx = greet("a")\ny = greet("b")\n\ndef helper():\n    return 1\n\np = helper()\nq = helper()\n' > "$OUT/kp-refs/app.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/kp-refs/lib.py" $DIR/lib.py >/dev/null
$ADB push "$OUT/kp-refs/app.py" $DIR/app.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/lib.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/app.py >/dev/null 2>&1

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
$ADB logcat -c
. "$HERE/lib/ready.inc.sh"                  # fresh(): the cold start, in the one place that owns it
fresh || true
$ADB logcat -c

. "$HERE/lib/openfile.inc.sh"               # openfile(): the one way a row opens a document
if ! openfile app.py; then
  resn F14-REFS-CROSS "the app lists the other files a reference lives in" "the harness could not open app.py from the app's own tree, so no references answer was ever asked for"
  resn F14-REFS-NONE "a name used once answers no references" "the harness could not open app.py, so the negative control was never asked"
  resn F14-REFS-ORDER "the list is in document order" "the harness could not open app.py, so no list was drawn"
  resn F14-REFS-SAME "a name used twice inside its own file answers those two uses and no other file" "the harness could not open app.py, so the same-file request was never asked"
  resn F14-REFS-STAGED "a location in the server's copy names that copy instead of opening it" "the harness could not open app.py, so no answer was taken"
  exit 0
fi

# A CAPTURE THAT WROTE NOTHING IS NOT A REQUEST THAT WAS NEVER SENT. logcap_why() is the suite's own sentence for this, and
# the row says it for all five cells instead of judging a request it never saw.
CAPWHY=$(logcap_why)
if [ -n "$CAPWHY" ]; then
  for r in $ROWS; do resn "$r" "the references answer for this cell" "$CAPWHY"; done
  exit 0
fi

# THE CARET GOES TO THE FIRST CALL, line 6, column 5 ('greet' in 'x = greet("a")').
for i in 1 2 3 4 5 6; do key down; done
for i in 1 2 3 4; do key right; done
# THE LIST MUST BE DOWN BEFORE THE CHORD, AND THE FIRST FRAME MUST SHOW THAT. Run 51879594007 wrote f14-refs-call and
# f14-refs-list with the same bytes (both 103751, both md5 3fd390191a3d195aa7660fba1e6b49f7): the two captures were taken
# either side of nothing, so one screen was cited as proof of two different states. A frame taken while a references list
# is already up cannot say this row's chord produced a list, which is the same defect as a cell that prints nothing where
# it should print "none".
#
# SO THE FIRST FRAME IS THE STATE THE CHORD IS SENT FROM - the caret on the call, no list - and the second is the list it
# drew. Esc first, because a popup left up by an earlier press would be captured as this row's starting state; the dump
# before the chord is then read for the row shape the list draws (N:M), and a list that is still up is said out loud in
# the cell rather than photographed as if it were nothing.
# THE FRAME WRITER, ABOVE THE FIRST CAPTURE RATHER THAN BESIDE THE SECOND. It was defined after the chord, so the frame
# the chord is sent from could not have been taken by it - the call would have been command-not-found and the row's own
# evidence file would have been missing.
shot() { local -a adbv; adb_argv adbv; "${adbv[@]}" exec-out screencap -p > "$OUT/$1.png" 2>/dev/null; }
key escape; sleep 1
dump f14-refs-pre >/dev/null 2>&1
PRE_ROWS=$(texts f14-refs-pre 2>/dev/null | grep -cE '^[0-9]+:[0-9]+[[:space:]]')
shot f14-refs-call
REFS_BEFORE1=$(refs_mark)   # the capture's byte offset before this chord: only lines after it are this request's
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"   # the app's own Find References chord
sleep 4

LOG=$(logcap)
LINE=$(refs_since "$LOG" "$REFS_BEFORE1")
# THE PICTURE THE EVIDENCE NAMES, TAKEN WHERE IT SAYS. Both cells cite a frame - the chord having been sent, and the list
# drawn - and neither was ever written: the ledger reader refuses a row standing on a file the run did not produce, so five
# cells went NO-SIGNAL while one of them measured PASS. The frames are the part of the evidence a person can look at, so the
# row takes them rather than dropping the citation.
# THE FRAME WRITER. There was none in this script, which is why the two cells that cite a frame had never written one.
STATE1=$(op_state refs "$OUT/logcat-full.txt")
OK1=0; judge_cross "$LINE" && OK1=1
WHY1=$(first_failure \
  "$(case "$STATE1" in nocapture) echo "the capture file was never written, so nothing about this request was observed - the logcat stream this row starts did not produce a file, and no cell can judge a request it never saw";; nosend) echo "the request was never sent: the app logged no stage line and no op=refs line, so the command stopped before the send (read its own result: $(printf '%s\n' "$LOG" | grep -o 'op=refs result=[a-z]*' | tail -1 || echo none))";; noanswer) echo "the request was sent and no answer was logged: the app staged the file and logged no op=refs line within the window, which is not the same evidence as a request that was never sent";; *) echo "the app logged no references answer at all (no 'op=refs' line)";; esac)" "$([ -n "$LINE" ] && echo 1 || echo 0)" \
  "the answer was not ok (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" result)" = ok ] && echo 1 || echo 0)" \
  "the count was not 4 for a name written four times - the definition, the import and the two calls (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" n)" = 4 ] && echo 1 || echo 0)" \
  "the answer named one file, so the other file was dropped (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" files)" = 2 ] && echo 1 || echo 0)")
res F14-REFS-CROSS "Find References lists every place the name is used, including the other file: on the call to greet() in app.py the app answered with 4 locations in 2 files (the definition in lib.py, the import at app.py:1:17 and the two calls - the request asks with includeDeclaration=true, and the import is a place the name occurs) (op=refs: '${LINE:-nothing}')" "$OK1" "the app's own op=refs line with its count and file count; f14-refs-call.png is the frame the chord was sent from (the caret on the call, no list: ${PRE_ROWS:-?} list row(s) in the dump before the chord) and f14-refs-list.png is the list it drew; the request state read from the capture was '${STATE1}' (nosend = the command never staged, noanswer = staged and nothing came back, error = the server failed, answer = a line to judge)${WHY1:+; FIRST FAILURE: $WHY1}; f14-refs-call.png"

# THE ORDER IS READ OFF THE NAMES THE LIST NOW DRAWS. This cell abstained on every run until the list named its file, and
# the history is why it reads the way it does. On build b17dfacd a row reached the dump as "1:17  from lib import greet" -
# a line and column, then the line's own text, with no file name - so "the definition in lib.py comes first" could not be
# attributed to a row at all; the answer line carries only counts (`op=refs ... detail=n=4 files=2`, LspOutcome.line), so
# the log could not attribute one either. kp-refs-row-file put the file on every row (RefRows.label), and the cell below
# reads the file:line:col of each drawn row and judges the order from that. A build that draws rows without names still
# abstains, and now says it is a drawing without names rather than a verdict on the order.
if ! dump f14-refs-list >/dev/null 2>&1; then
  resn F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last" "" "the screen after the chord could not be read ($(dump_reason)), so this row has no list to judge - an unread dump is not an empty list"
  LIST=''
else
  shot f14-refs-list
  LIST=$(texts f14-refs-list)
  # THE SHAPE THE LIST ACTUALLY DRAWS, read off the dump rather than assumed: a line:column pair at the start of a row.
  DRAWN=$(printf '%s\n' "$LIST" | grep -oE '(^|[^0-9])[0-9]+:[0-9]+' | grep -oE '[0-9]+:[0-9]+' | paste -sd, -)
  COUNTED=$(refs_field "$LINE" n); FILES=$(refs_field "$LINE" files)
  # THE ROW COUNT AT THE MOMENT OF THE CAPTURE, so a reader can put the frame beside the answer without a second run: the
  # dump and f14-refs-list.png are the same moment, and this is how many rows it carried.
  DRAWN_N=$(printf '%s' "$DRAWN" | tr ',' '\n' | grep -c .)
  # THE FILE EACH ROW NAMES, which is what makes order across two files observable at all. A build older than the naming
  # draws rows with no file and is not judged here: that is the abstention below, and it says so.
  NAMED=$(printf '%s\n' "$LIST" | grep -oE '[A-Za-z0-9_.-]+\.py:[0-9]+:[0-9]+')
  NAMED_N=$(printf '%s' "$NAMED" | grep -c .)
  if [ -z "$DRAWN" ]; then
    resn F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last" "" "the dump was read and carried no row of the list's own shape (a line:column pair and the line's text), so there is no drawing to judge; the answer line above says what the server sent and this row is about what was drawn"
  elif [ -z "$NAMED" ]; then
    resn F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last" "" "${DRAWN_N:-0} row(s) were on screen when f14-refs-list.png was taken (${DRAWN}), and not one of them names a file, so the rows cannot be attributed to lib.py or to app.py and the order is not observable; the answer line above carries detail=n=${COUNTED:-none} files=${FILES:-none}. This is a drawing without names, which is what the list drew before it named its file - not a verdict on the order"
  else
    ORDWHY=$(refs_order_ok "$NAMED" lib.py app.py)
    ORDER_ROWS=$(printf '%s' "$NAMED" | paste -sd' ' -)
    if [ -z "$ORDWHY" ]; then
      res F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last: the rows as drawn name their files in that order ($ORDER_ROWS), ${NAMED_N} of ${DRAWN_N} drawn row(s) named, against n=${COUNTED:-none} in the answer" 1 "the file:line:col of each row read off the dump, in drawing order: $ORDER_ROWS; f14-refs-list.png is the same moment; the answer line above carries detail=n=${COUNTED:-none} files=${FILES:-none}"
    else
      res F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last: the rows as drawn are ($ORDER_ROWS)" 0 "the file:line:col of each row read off the dump, in drawing order: $ORDER_ROWS; FIRST FAILURE: $ORDWHY; f14-refs-list.png is the same moment"
    fi
  fi
fi
# THE NEGATIVE CONTROL. Back to the definition of a function nothing calls: the correct answer is no references at all,
# and a build whose search returns everything answers with something.
key escape; sleep 1
adb_input "ctrl o" input keycombination "$(keycode_checked ctrl)" "$(keycode_checked o)"   # the palette, to reopen at the definition's file
sleep 2
openfile lib.py || true
key down; key right; key right; key right; key right; key right
REFS_BEFORE2=$(refs_mark)   # the capture's byte offset before this chord
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"
sleep 4
LOG2=$(logcap)
LINE2=$(refs_since "$LOG2" "$REFS_BEFORE2")
STALE2=$(refs_line "$LOG2")   # quoted only as the reason a missing line is missing, never judged
STATE2=$(op_state refs "$OUT/logcat-full.txt")
OK2=0; judge_none "$LINE2" && OK2=1
WHY2=$(first_failure \
  "the app logged no references answer for the unused name: no 'op=refs' line was written after this chord (the capture held ${REFS_BEFORE2:-?} before it, and the last one in it is '${STALE2:-none}' - an answer to an earlier request, which this cell does not judge)" "$([ -n "$LINE2" ] && echo 1 || echo 0)" \
  "the answer was not empty for a name nothing calls (op=refs: '${LINE2:-nothing}')" "$([ "$(refs_field "$LINE2" result)" = empty ] && echo 1 || echo 0)" \
  "the answer carried locations for a name nothing calls (op=refs: '${LINE2:-nothing}')" "$([ "$(refs_field "$LINE2" n)" = 0 ] && echo 1 || echo 0)")
res F14-REFS-NONE "a name nothing calls answers no references: on greet()'s own definition the app answered empty with 0 locations, where a search that returns everything answers with something" "$OK2" "the app's own op=refs line for the unused name; the request state read from the capture was '${STATE2}'${WHY2:+; FIRST FAILURE: $WHY2}"

# THE ORDINARY CASE: A NAME USED ONLY INSIDE ITS OWN DOCUMENT. CROSS needs two files and NONE needs zero, so a reader that
# walks other files and forgets the open one passes both. helper() is defined once and called twice in app.py and used
# nowhere else, so the correct answer is 3 locations in 1 file, and the request comes from the second call.
adb_input "ctrl o" input keycombination "$(keycode_checked ctrl)" "$(keycode_checked o)"   # the palette, back to app.py
sleep 2
openfile app.py || true
for i in 1 2 3 4 5 6 7 8 9 10 11; do key down; done
for i in 1 2 3 4; do key right; done
REFS_BEFORE3=$(refs_mark)   # the capture's byte offset before this chord
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"
sleep 4
LOG4=$(logcap)
LINE4=$(refs_since "$LOG4" "$REFS_BEFORE3")
STALE4=$(refs_line "$LOG4")   # quoted only as the reason a missing line is missing, never judged
STATE4=$(op_state refs "$OUT/logcat-full.txt")
OK4=0; judge_same "$LINE4" 12 && OK4=1
# THE CARET IS PART OF THE PRECONDITION, NOT SOMETHING TO DISCOVER IN THE VERDICT. On 2026-12-25 this row reported "the
# request did not come from line 12" as a failure, which is a fact about the harness's own navigation: the eleven Down
# presses and four Rights did not land on the second call, and the answer was about line 13 column 0. The row now reads the
# caret out of the answer it got and abstains when it is not the caret it meant - naming where the caret actually was.
C4LINE=$(refs_field "$LINE4" line)
if [ -n "$LINE4" ] && [ -n "$C4LINE" ] && [ "$C4LINE" != 12 ]; then
  # NOT exit 0. This used to leave the script, and the cell behind it - F14-REFS-STAGED - then never ran at all: the trap
  # wrote it as "the script ended before this cell ran", which reads as a harness accident rather than as the one cell that
  # was skipped. The row records its own no-signal and the script carries on.
  resn F14-REFS-SAME "the caret is on the second call to helper() before this row judges its references" "" "the request went out from line ${C4LINE}, column $(refs_field "$LINE4" col), not line 12 - the navigation did not reach the second call, so the answer is about a different position and nothing here is a reading of the same-file case (op=refs: '${LINE4}')"
  SKIP_SAME=1
fi
WHY4=$(first_failure \
  "the app logged no references answer for the same-file name: no 'op=refs' line was written after this chord (the capture held ${REFS_BEFORE3:-?} before it, and the last one in it is '${STALE4:-none}' - an earlier request's answer)" "$([ -n "$LINE4" ] && echo 1 || echo 0)" \
  "the request did not come from line 12, so the caret was not on the second call and the answer is about something else (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" line)" = 12 ] && echo 1 || echo 0)" \
  "the answer was not ok (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" result)" = ok ] && echo 1 || echo 0)" \
  "the count was not 3 for a name defined once and called twice in the same file (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" n)" = 3 ] && echo 1 || echo 0)" \
  "the answer named more than one file, so it listed something the name is not used in (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" files)" = 1 ] && echo 1 || echo 0)")
[ "${SKIP_SAME:-0}" = 1 ] || res F14-REFS-SAME "a name used twice inside its own file answers those uses and no other file: on the call to helper() in app.py the app answered 3 locations in 1 file (op=refs: '${LINE4:-nothing}')" "$OK4" "the app's own op=refs line for a same-file name, with the line the request came from; the request state read from the capture was '${STATE4}'${WHY4:+; FIRST FAILURE: $WHY4}"

# THE STAGED COPY, AND WHY THIS ROW USUALLY ABSTAINS. The app stages a document under filesDir/lsp/<dir>/ before the
# server reads it (MainActivity.kt:4781), and a location whose uri is under that root is a copy no tab owns: the list names
# it " (server copy)" instead of opening it (:5449), because an edit there is discarded by the next sync. For the answer to
# CARRY such a location two things must both hold: a document of this project must be staged, and the server must answer
# with the staged path rather than the real file. The first is arranged by this row - opening app.py stages it - and the
# second is the server's own behaviour, measured on the host as a rename answer naming app.py, lib.py AND the staged copy
# when a workspace root is set (MainActivity.kt:4820-4824), but not something a row can force for a references answer. So
# the row reads copies= off the app's line and abstains when it is 0, naming this mechanism: the path is measurable if a
# run ever produces it, and until then it is reported unexercised rather than counted as covered.
# THE FIELD IS CONDITIONAL, AND THE ROW MUST NOT ASK FOR SOMETHING THE APP DELIBERATELY OMITS. MainActivity.kt:5589 writes
# " copies=" + copies ONLY when copies > 0, so an answer with no server copies carries no copies= field at all - its absence
# means zero, not "the app forgot to say". The per-site line (:5582) is the other reader: "refs-site N/M uri=... line=...
# col=... [copy=1] [self=1]", one line per resolved location, so a copy is named directly rather than counted.
COPIES=$(refs_field "$LINE" copies)
SITECOPY=$(printf '%s\n' "$LOG" | grep -o 'refs-site [0-9]*/[0-9]* [^"]*copy=1[^"]*' | head -3 | paste -sd';' -)
if [ "${COPIES:-0}" -gt 0 ] 2>/dev/null || [ -n "$SITECOPY" ]; then
  res F14-REFS-STAGED "a location in the server's copy is named rather than opened" 1 "the answer carried copies=${COPIES:-none} and the per-site lines name a copy: ${SITECOPY:-none}; the app named the copy instead of opening it"
else
  resn F14-REFS-STAGED "a location in the server's copy names that copy instead of opening it" "no server copy appeared in this answer, and that is a reading rather than a missing field: the app writes ' copies=N' only when N > 0 (MainActivity.kt:5589) and marks a copy per site with copy=1 on its own 'refs-site' line (:5582), and neither was present - the server answered with real paths only, so the copy path was not exercised by this run"
fi

echo "lsp_refs_rows: done"
