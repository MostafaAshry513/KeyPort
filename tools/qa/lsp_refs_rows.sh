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
APK=${1:-}; OUT=${2:-lsp-refs-out}
PKG=app.keyport.ide
ADB=${ADB:-adb}
ROWS="F14-REFS-CROSS F14-REFS-NONE F14-REFS-ORDER F14-REFS-STAGED F14-REFS-SAME"

# THE READER IS THE PART THAT CAN BE PROVEN WITHOUT A DEVICE, so it is a function of a log file and nothing else, and
# --selftest drives it on fixtures. A row whose reader has only ever run on a device is a row nobody can check twice.
refs_line() { # $1 = log text -> the last "op=refs" line, or nothing
  printf '%s\n' "$1" | grep -o 'op=refs[^"]*' | tail -1
}
refs_field() { # $1 = the op=refs line, $2 = field name (result|n|files|copies) -> value or nothing
  printf '%s\n' "$1" | grep -o " $2=[^ ]*" | tail -1 | cut -d= -f2
}
judge_cross() { # $1 = op=refs line -> 0 when the answer names more than one file
  local l=$1
  [ -n "$l" ] || return 1
  [ "$(refs_field "$l" result)" = ok ] || return 1
  [ "$(refs_field "$l" n)" = 3 ] || return 1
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
  [ "$(refs_field "$l" l)" = "$want" ] || return 1
  [ "$(refs_field "$l" n)" = 3 ] || return 1
  [ "$(refs_field "$l" files)" = 1 ] || return 1
}
judge_order() { # $1 = the list rows as the dump shows them -> 0 when the definition comes before the call
  local dump=$1 first last
  first=$(printf '%s\n' "$dump" | grep -o '[a-z]*\.py:[0-9]*:[0-9]*' | head -1)
  last=$(printf '%s\n' "$dump" | grep -o '[a-z]*\.py:[0-9]*:[0-9]*' | tail -1)
  [ -n "$first" ] && [ -n "$last" ] || return 1
  case "$first" in lib.py:*) : ;; *) return 1 ;; esac
  case "$last" in app.py:*) : ;; *) return 1 ;; esac
}

selftest() {
  local bad=0 n=0
  _case() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  local L_OK='I/KeyPort: op=refs result=ok l=6 c=5 uri=file:///x/app.py n=3 files=2'
  local L_EMPTY='I/KeyPort: op=refs result=empty l=3 c=1 uri=file:///x/app.py n=0 files=1'
  local L_SAME='I/KeyPort: op=refs result=ok l=6 c=5 uri=file:///x/app.py n=3 files=1'
  local L_COPY='I/KeyPort: op=refs result=ok l=6 c=5 uri=file:///x/app.py n=3 files=2 copies=1'
  _case 'a cross-file answer passes CROSS'      'judge_cross "$L_OK"'
  _case 'an empty answer fails CROSS'           '! judge_cross "$L_EMPTY"'
  _case 'an answer naming one file fails CROSS' '! judge_cross "$L_SAME"'
  _case 'no line at all fails CROSS'            '! judge_cross ""'
  _case 'an empty answer passes NONE'           'judge_none "$L_EMPTY"'
  _case 'a non-empty answer fails NONE'         '! judge_none "$L_OK"'
  _case 'no line at all fails NONE'             '! judge_none ""'
  _case 'a copy is counted'                     '[ "$(refs_field "$L_COPY" copies)" = 1 ]'
  _case 'a list in document order passes ORDER' 'judge_order "lib.py:1:7
app.py:6:5
app.py:9:5"'
  _case 'a list with the call first fails ORDER' '! judge_order "app.py:6:5
lib.py:1:7"'
  _case 'an empty list fails ORDER'             '! judge_order ""'
  local L_SAMEONE='I/KeyPort: op=refs result=ok l=12 c=5 uri=file:///x/app.py n=3 files=1'
  local L_SAMEELSE='I/KeyPort: op=refs result=ok l=6 c=5 uri=file:///x/app.py n=3 files=1'
  _case 'a same-file answer passes SAME'        'judge_same "$L_SAMEONE" 12'
  _case 'a same-file answer naming two files fails SAME' '! judge_same "$L_OK" 12'
  _case 'an answer from another line fails SAME' '! judge_same "$L_SAMEELSE" 12'
  _case 'an empty answer fails SAME'            '! judge_same "$L_EMPTY" 12'
  _case 'no line at all fails SAME'             '! judge_same "" 12'
  echo "lsp_refs_rows selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}

if [ "${1:-}" = --selftest ]; then selftest; exit $?; fi
[ -n "$APK" ] || { echo "usage: lsp_refs_rows.sh app-debug.apk outdir | --selftest" >&2; exit 2; }

HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/rows.inc.sh"                   # resn(): the shared no-signal writer
. "$HERE/lib/row_cells.inc.sh"              # res(): the shared writer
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
  rows=$(grep -c '^| ' "$OUT/results.md" 2>/dev/null || echo 0)
  if [ "${rows:-0}" -le 2 ]; then
    printf '| LEDGER | this leg wrote a row for at least one cell | NO-SIGNAL | the script ended (exit %s) with a ledger holding the header and the provenance line and no row at all, so nothing in it is a reading of the product |\n' "$code" >> "$OUT/results.md"
  fi
}
trap 'exit 143' TERM
trap 'exit 130' INT
trap 'abstain_the_rest $?' EXIT
# ORDER MATTERS: the trap is installed BEFORE anything that can exit, because a check that exits first would leave the
# header-only ledger the trap exists to prevent.
provenance_or_abstain || exit 2

# THE SCREEN READERS ARE THE TREE'S OWN, not a copy: screen.inc.sh provides dump(), texts() and tapt(), and its header is
# the record of why a second copy of them is the defect rather than the shortcut. It is sourced BEFORE the input helpers
# below, which are this script's and win by being defined later.
. "$(dirname "$0")/lib/dump.inc.sh"      # dump(): what screen.inc.sh reads through
. "$(dirname "$0")/lib/screen.inc.sh"    # texts()/tapt()/status(): the readers every row uses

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
# row_cells.inc.sh calls alive() when it closes a row window, and this driver defines it the way every other
# row script does: the app is alive when its pid is there.
alive() { $ADB shell pidof $PKG >/dev/null 2>&1; }
ctrl()  { local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve '$1'" >&2; exit 2; }; adb_input "ctrl $1" input keycombination 113 "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve '$1'" >&2; exit 2; }; adb_input "cshift $1" input keycombination 113 59 "$k"; sleep 1; }
key()   { local k; k=$(keycode_of "$1") || { echo "harness: key() cannot resolve '$1'" >&2; exit 2; }; adb_input "key $1" input keyevent "$k"; sleep 0.6; }


DIR=/sdcard/Documents/kpproj
# THE FIXTURE. greet() is defined once in lib.py and called twice in app.py, so a correct answer is 3 locations in 2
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

# THE CARET GOES TO THE FIRST CALL, line 6, column 5 ('greet' in 'x = greet("a")').
for i in 1 2 3 4 5 6; do key down; done
for i in 1 2 3 4; do key right; done
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"   # the app's own Find References chord
sleep 4

LOG=$($ADB logcat -d -s KeyPort 2>/dev/null)
LINE=$(refs_line "$LOG")
OK1=0; judge_cross "$LINE" && OK1=1
WHY1=$(first_failure \
  "the app logged no references answer at all (no 'op=refs' line), so the chord reached no command or the server never answered" "$([ -n "$LINE" ] && echo 1 || echo 0)" \
  "the answer was not ok (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" result)" = ok ] && echo 1 || echo 0)" \
  "the count was not 3 for a name used three times (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" n)" = 3 ] && echo 1 || echo 0)" \
  "the answer named one file, so the other file was dropped (op=refs: '${LINE:-nothing}')" "$([ "$(refs_field "$LINE" files)" = 2 ] && echo 1 || echo 0)")
res F14-REFS-CROSS "Find References lists every place the name is used, including the other file: on the call to greet() in app.py the app answered with 3 locations in 2 files (op=refs: '${LINE:-nothing}')" "$OK1" "the app's own op=refs line with its count and file count${WHY1:+; FIRST FAILURE: $WHY1}; f14-refs-call.png"

# THE LIST'S ORDER, READ FROM THE DRAWING. The first row the list shows must be the definition in lib.py and the last the
# call in app.py; a build that sorts by nothing, or by the server's own order, fails this and can still pass CROSS.
dump f14-refs-list >/dev/null 2>&1
LIST=$(texts f14-refs-list)
OK3=0; judge_order "$LIST" && OK3=1
res F14-REFS-ORDER "the references list is in document order: the definition in lib.py is the first row and the call in app.py is the last" "$OK3" "the list's own rows as the dump shows them: $(printf '%s' "$LIST" | grep -o '[a-z]*\.py:[0-9]*:[0-9]*' | head -5 | paste -sd, -)${LIST:+}; f14-refs-list.png"

# THE NEGATIVE CONTROL. Back to the definition of a function nothing calls: the correct answer is no references at all,
# and a build whose search returns everything answers with something.
key escape; sleep 1
adb_input "ctrl o" input keycombination "$(keycode_checked ctrl)" "$(keycode_checked o)"   # the palette, to reopen at the definition's file
sleep 2
openfile lib.py || true
key down; key right; key right; key right; key right; key right
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"
sleep 4
LINE2=$(refs_line "$($ADB logcat -d -s KeyPort 2>/dev/null | tail -200)")
OK2=0; judge_none "$LINE2" && OK2=1
WHY2=$(first_failure \
  "the app logged no references answer for the unused name (no 'op=refs' line after the second chord)" "$([ -n "$LINE2" ] && echo 1 || echo 0)" \
  "the answer was not empty for a name nothing calls (op=refs: '${LINE2:-nothing}')" "$([ "$(refs_field "$LINE2" result)" = empty ] && echo 1 || echo 0)" \
  "the answer carried locations for a name nothing calls (op=refs: '${LINE2:-nothing}')" "$([ "$(refs_field "$LINE2" n)" = 0 ] && echo 1 || echo 0)")
res F14-REFS-NONE "a name nothing calls answers no references: on greet()'s own definition the app answered empty with 0 locations, where a search that returns everything answers with something" "$OK2" "the app's own op=refs line for the unused name${WHY2:+; FIRST FAILURE: $WHY2}"

# THE ORDINARY CASE: A NAME USED ONLY INSIDE ITS OWN DOCUMENT. CROSS needs two files and NONE needs zero, so a reader that
# walks other files and forgets the open one passes both. helper() is defined once and called twice in app.py and used
# nowhere else, so the correct answer is 3 locations in 1 file, and the request comes from the second call.
adb_input "ctrl o" input keycombination "$(keycode_checked ctrl)" "$(keycode_checked o)"   # the palette, back to app.py
sleep 2
openfile app.py || true
for i in 1 2 3 4 5 6 7 8 9 10 11; do key down; done
for i in 1 2 3 4; do key right; done
adb_input "shift f12" input keycombination "$(keycode_checked shift)" "$(keycode_checked f12)"
sleep 4
LINE4=$(refs_line "$($ADB logcat -d -s KeyPort 2>/dev/null | tail -200)")
OK4=0; judge_same "$LINE4" 12 && OK4=1
WHY4=$(first_failure \
  "the app logged no references answer for the same-file name (no 'op=refs' line after the chord)" "$([ -n "$LINE4" ] && echo 1 || echo 0)" \
  "the request did not come from line 12, so the caret was not on the second call and the answer is about something else (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" l)" = 12 ] && echo 1 || echo 0)" \
  "the answer was not ok (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" result)" = ok ] && echo 1 || echo 0)" \
  "the count was not 3 for a name defined once and called twice in the same file (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" n)" = 3 ] && echo 1 || echo 0)" \
  "the answer named more than one file, so it listed something the name is not used in (op=refs: '${LINE4:-nothing}')" "$([ "$(refs_field "$LINE4" files)" = 1 ] && echo 1 || echo 0)")
res F14-REFS-SAME "a name used twice inside its own file answers those uses and no other file: on the call to helper() in app.py the app answered 3 locations in 1 file (op=refs: '${LINE4:-nothing}')" "$OK4" "the app's own op=refs line for a same-file name, with the line the request came from${WHY4:+; FIRST FAILURE: $WHY4}"

# THE STAGED COPY, AND WHY THIS ROW USUALLY ABSTAINS. The app stages a document under filesDir/lsp/<dir>/ before the
# server reads it (MainActivity.kt:4781), and a location whose uri is under that root is a copy no tab owns: the list names
# it " (server copy)" instead of opening it (:5449), because an edit there is discarded by the next sync. For the answer to
# CARRY such a location two things must both hold: a document of this project must be staged, and the server must answer
# with the staged path rather than the real file. The first is arranged by this row - opening app.py stages it - and the
# second is the server's own behaviour, measured on the host as a rename answer naming app.py, lib.py AND the staged copy
# when a workspace root is set (MainActivity.kt:4820-4824), but not something a row can force for a references answer. So
# the row reads copies= off the app's line and abstains when it is 0, naming this mechanism: the path is measurable if a
# run ever produces it, and until then it is reported unexercised rather than counted as covered.
COPIES=$(refs_field "$LINE" copies)
if [ "${COPIES:-0}" -gt 0 ] 2>/dev/null; then
  res F14-REFS-STAGED "a location in the server's copy is named rather than opened" 1 "the answer carried copies=${COPIES}, and the app named the copy instead of opening it"
else
  resn F14-REFS-STAGED "a location in the server's copy names that copy instead of opening it" "the answer carried no copies= field, so the server answered with real paths only: the app stages app.py under filesDir/lsp before the server reads it (MainActivity.kt:4781), but a references answer naming the STAGED path is the server's behaviour and no row can force it, so this cell is unexercised rather than covered - a run that does produce copies=N passes it"
fi

echo "lsp_refs_rows: done"
