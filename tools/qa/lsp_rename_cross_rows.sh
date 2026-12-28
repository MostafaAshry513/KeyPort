#!/usr/bin/env bash
# KeyPort F14 rename-across-files rows: a rename the server answers for MORE THAN ONE file, applied to the other
# files' bytes on disk. Usage: lsp_rename_cross_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. pylsp answers textDocument/rename with a WorkspaceEdit that carries the other files too, and
# the app read that answer and threw it away: MainActivity refused with "Rename also touches X; not applied (cross-file
# rename is not supported yet)". The user saw a refusal on an operation every IDE they have used performs, and edited
# the other files by hand. The rows here judge the files on disk, not the toast: the file that must change is compared
# with the exact bytes the rename must produce, and a file the rename never mentioned is compared by md5 with itself.
#
# WHAT THE ROWS CANNOT SEE. The open file's own rename stays a buffer edit (it is unsaved until the user saves it), so
# the open file's disk bytes are NOT the subject here - python_lsp_rows.sh's PY4 owns that path. What is new is the
# other files, which are written by this path.
#
# F14-RENAME-CROSS      app.py calls greet() from lib.py; renaming the call renames the definition in lib.py on disk,
#                       byte for byte, and other.py - which the rename never mentioned - keeps its md5.
# F14-RENAME-CROSS-CONTROL  a rename on a name that lives in one file only writes NO file at all: every fixture keeps
#                       its md5. This is what stops the row above passing on a build that rewrites every file in the
#                       project whenever a rename runs.
#
# THE COMPARISON THESE ROWS REST ON WAS NEVER REAL UNTIL 2026-12-20. md5() prefixes $OUT and all fourteen call sites
# prefixed it again, so every before/after pair compared two empty strings, which are equal: the cross-rename rows had
# never had a working comparison, and they had never run before that night either. Read any cross-rename claim in the
# matrix as predating its first measurement, and this header as the record of it.
#
# THE FIFTH ROW-SIDE CAUSE (2026-12-21). The precondition asked the status bar for the word under the caret. The status
# bar does not carry it: statusText() writes 'Ln N, Col M' and a selection length, and StatusLine.text adds the
# language, the enclosing breadcrumb, the theme and the hint. On app.py line 3 the breadcrumb is empty, so that row
# would have reported "the caret is on line 3 but 'greet' is not the symbol under it" and exited before asking the
# server for a rename. The rows now assert 'Ln 3, Col 7' with '(5 selected)' and then read the word the app renamed off
# its own op=rename line, which is a field LspOutcome.line() actually writes.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

# WHICH CELLS THIS RUN MEASURES. The default is all four, so a run that says nothing measures everything, and a run that
# names a subset measures exactly that: ROWS="F14-RENAME-TAB F14-RENAME-TAB-CONTROL" is how the three cells that were
# blocked by a stale hot buffer get re-run without re-running the cross cell that had already passed. The four cells are
# inline arms rather than a loop, so this list is read in three places: the validation below, want(), and the partial-run
# line at the end. AN UNKNOWN ID IS A RED NAMING IT - a selector is exactly where a cell can vanish quietly, and a run that
# silently skips what was asked for reads as a complete ledger.
ALL_ROWS="F14-RENAME-CROSS F14-RENAME-CROSS-CONTROL F14-RENAME-TAB F14-RENAME-TAB-CONTROL LSP-STALE-REFUSE"
ROWS=${ROWS:-$ALL_ROWS}
want() {   # $1 id: 0 when this run measures it
  case " $ROWS " in *" $1 "*) return 0 ;; esac
  return 1
}
# THE WRITERS RESPECT THE SELECTOR, so a cell that is not selected is not emitted by a guard either: a precondition that
# fired for all four would otherwise put four rows in a ledger that asked for two.
res_sel()  { want "$1" && res "$@"; }
resn_sel() { want "$1" && resn "$@"; }

# THE FILE BEFORE THE RENAME, PROVEN AND NOT ASSUMED. Every cell below judges lib.py's bytes AFTER the rename against the
# bytes it must hold, and a lib.py that already held them satisfies that comparison without this run writing a byte: a
# second run in the same session, a push that failed quietly, or a build that skipped the cross-file write all read as the
# same green. So the before bytes are compared with the fixture as pushed, and a mismatch abstains naming the file -
# because "it was already renamed" and "the rename wrote it" are the same md5 afterwards.
before_state() { # <expected file> <actual file> <label> -> empty when the file is the fixture, else the reason
  cmp -s "$1" "$2" && return 0
  printf '%s on disk is not the fixture this row renames before the rename: expected md5 %s (%s), found %s - the before state is unknown, so a matching after state cannot say the rename wrote it' \
    "$3" "$(md5sum "$1" | cut -d' ' -f1)" "$(basename "$1")" "$( [ -s "$2" ] && md5sum "$2" | cut -d' ' -f1 || echo 'no file')"
}

selftest() {
  # A SELFTEST THAT NEEDS A DEVICE IS A SELFTEST NOBODY READS, and this leg had none at all: running it with --selftest
  # used to run the row against a device that was not there. These cases drive the leg's own readers on a capture this
  # test writes, in the app's real line shape - tag KeyPortLsp, caret0=L:C, counts inside detail= - so a reader that stops
  # matching the app reds here in a second instead of on the next device run.
  local bad=0 n=0
  _case() { n=$((n+1)); if ! eval "$2"; then bad=$((bad+1)); echo "FAIL $1"; fi; }
  local L='I/KeyPortLsp( 4242): op=rename result=ok caret0=4:0 word=g uri=file:///x/td.py detail=at=1:7 n=3 files=2'
  local T; T=$(mktemp -d)
  printf '%s\n' "$L" > "$T/answer.txt"
  printf '%s\n' 'I/KeyPort ( 4242): lsp.stage wrote path=/x bytes=1 dir=true' > "$T/stage.txt"
  printf '%s\n' 'I/KeyPortLsp( 4242): op=rename result=error caret0=4:0 word=g uri=file:///x/td.py detail=timeout after 15000 ms' > "$T/err.txt"
  printf '%s\n' 'I/KeyPort ( 4242): keymap run=lsp.rename' > "$T/none.txt"
  : > "$T/empty.txt"
  _case 'an answer line reads answer'      '[ "$(op_state rename "$T/answer.txt")" = answer ]'
  _case 'a staged capture with no answer line reads noanswer' '[ "$(op_state rename "$T/stage.txt")" = noanswer ]'
  _case 'an error line reads error'        '[ "$(op_state rename "$T/err.txt")" = error ]'
  _case 'a capture with neither reads nosend' '[ "$(op_state rename "$T/none.txt")" = nosend ]'
  _case 'an absent capture reads nocapture' '[ "$(op_state rename "$T/missing.txt")" = nocapture ]'
  _case 'an empty capture reads nocapture' '[ "$(op_state rename "$T/empty.txt")" = nocapture ]'
  _case 'the sentences tell the states apart' '[ "$(op_state_sentence nosend rename)" != "$(op_state_sentence noanswer rename)" ]'
  _case 'op=rename and word_of read the real line' 'printf "%s" "$L" | grep -q "op=rename result=" && [ "$(word_of "$L")" = g ]'
  printf '%s\n' 'cat: /data/data/app.keyport.ide/files/hot/manifest.tsv: No such file or directory' > "$T/noent.txt"
  printf '%s\n' 'error: device offline' > "$T/offline.txt"
  _case 'a manifest that exists and was read is a known start state' 'hot_state_after present 0; [ "$HOTSTATE" = known ]'
  _case 'a manifest that exists and could not be read is not known' 'hot_state_after present 1; [ "$HOTSTATE" = unread ]'
  _case 'a store directory with no manifest is the cold start state' 'hot_state_after absent 1; [ "$HOTSTATE" = cold ]'
  _case 'a device that did not answer is not a start state at all' 'hot_state_after denied 1; [ "$HOTSTATE" = unread ]'
  # THE PROBE ITSELF, WITH A FAKE ADB: "run-as answers" and "the store exists" are two facts, and the first one decides
  # whether the second is a reading at all.
  mkdir -p "$T/bin"
  cat > "$T/bin/adb" <<'FAKEADB'
#!/usr/bin/env bash
case "${FAKE_RUNAS:-ok}:$*" in
  ok:*pwd)            exit 0 ;;
  ok:*manifest.tsv)   [ "${FAKE_MAN:-no}" = yes ] && exit 0 || exit 1 ;;
  *)                  exit 1 ;;
esac
FAKEADB
  chmod +x "$T/bin/adb"
  # SABOTAGE=1 puts the store-only probe back - the shape that made a fresh install read as `denied` - and the cold case
  # above must then go red, which is what shows these three cases can fail.
  if [ "${SABOTAGE:-0}" = 1 ]; then
    hot_probe() {
      HOTPROBE=denied
      $ADB shell run-as $PKG ls files/hot/manifest.tsv >/dev/null 2>&1 && { HOTPROBE=present; return 0; }
      $ADB shell run-as $PKG ls files/hot >/dev/null 2>&1 && HOTPROBE=absent
      return 0
    }
  fi
  # THE FAKE'S FLAGS ARE EXPORTED, because the fake adb is a child process and a shell variable set for a function call is not
  # in its environment - the first cut of these three cases failed for exactly that reason, which is the selftest doing its job.
  _case 'run-as answering with no manifest is cold, hot dir or not' 'ADB="$T/bin/adb"; export FAKE_RUNAS=ok FAKE_MAN=no; PKG=p; hot_probe; [ "$HOTPROBE" = absent ]'
  _case 'run-as answering with a manifest is present' 'ADB="$T/bin/adb"; export FAKE_RUNAS=ok FAKE_MAN=yes; PKG=p; hot_probe; [ "$HOTPROBE" = present ]'
  _case 'run-as not answering is denied, not cold' 'ADB="$T/bin/adb"; export FAKE_RUNAS=fail FAKE_MAN=no; PKG=p; hot_probe; [ "$HOTPROBE" = denied ]'
  printf 'def greet():\n    return "hi"\n' > "$T/orig.py"
  printf 'def welcome():\n    return "hi"\n' > "$T/stale.py"
  cp "$T/orig.py" "$T/same.py"
  _case 'the fixture as pushed is a known before state' '[ -z "$(before_state "$T/orig.py" "$T/same.py" lib.py)" ]'
  _case 'a file already holding the renamed text is not a known before state' '[ -n "$(before_state "$T/orig.py" "$T/stale.py" lib.py)" ]'
  _case 'an absent file is not a known before state' '[ -n "$(before_state "$T/orig.py" "$T/missing.py" lib.py)" ]'
  _case 'the reason names the file it could not establish' 'printf "%s" "$(before_state "$T/orig.py" "$T/stale.py" lib.py)" | grep -q "lib.py on disk is not the fixture"'
  rm -rf "$T"
  echo "lsp_rename_cross_rows.sh selftest: $((n-bad)) passed, $bad failed"
  [ "$bad" = 0 ]
}
# word_of IS A PURE READER and it is defined here, above the selftest that drives it and above every device step, so
# the selftest can call it without a device and without a second definition of it.
word_of() { printf '%s' "$1" | sed -n 's/.* word=\([^ ]*\).*/\1/p'; }   # tolerates anything after the word
# THE START STATE IS ASKED OF THE FILESYSTEM, NOT READ OUT OF AN ERROR MESSAGE. Classifying "no manifest" by the phrase `No
# such file` in the device shell's stderr would make every cold run abstain the day a different toybox words it differently -
# an abstention that recurs for the same reason every time and reads as "nothing measured" rather than "this row cannot
# measure". So: does the manifest exist, and does the store directory exist beside it? Those are facts, whatever any text says.
# cat's status then only has to separate a read that returned bytes from one that failed, which is a status, not a phrase.
hot_probe() { # sets HOTPROBE to present|absent|denied
  # RUN-AS IS ASKED SEPARATELY FROM THE STORE, because a fresh install has no hot directory at all - the device box uninstalls
  # between builds, so app data is wiped and files/hot does not exist. Probing the store to decide whether run-as answers made
  # that the `denied` state, and every clean run then abstained for a reason that is not a failure. `pwd` is a question a
  # fresh install can answer; the store is a question only a used install can.
  HOTPROBE=denied
  $ADB shell run-as $PKG pwd >/dev/null 2>&1 || return 0
  HOTPROBE=absent
  $ADB shell run-as $PKG ls files/hot/manifest.tsv >/dev/null 2>&1 && HOTPROBE=present
  return 0
}
hot_state_after() { # <probe> <cat exit> ; sets HOTSTATE - pure, so the selftest drives it without a device
  case "${1:-denied}" in
    present) if [ "${2:-1}" = 0 ]; then HOTSTATE=known; else HOTSTATE=unread; fi ;;
    absent)  HOTSTATE=cold ;;   # the store directory is there and holds no manifest: no tab was ever dirty
    *)       HOTSTATE=unread ;;  # run-as did not answer: not a verdict about the product
  esac
}

if [ "${1:-}" = --selftest ]; then
  . "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
  selftest; exit $?
fi

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/adb_argv.inc.sh"   # adb_argv(): ADB is a command AND its arguments, never one quoted word
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-lsp-rename-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
# VALIDATED BEFORE ANY DEVICE WORK, because a typo in a selector must cost nothing and must never look like a clean run.
for _r in $ROWS; do
  case " $ALL_ROWS " in
    *" $_r "*) ;;
    *) printf '| %s | not a cell in this script | FAIL | ROWS named %s, which this script does not measure; it measures: %s |\n' "$_r" "'$_r'" "$ALL_ROWS" >> "$OUT/results.md"
       echo "rows: unknown id '$_r' in ROWS - this run measures nothing (it measures: $ALL_ROWS)"
       printf '%s\n' "$_r" > "$OUT/rows-selected.txt"
       exit 1 ;;
  esac
done
echo "rows: this run measures $ROWS" | tee "$OUT/rows-selected.txt"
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
# WHAT THIS SCRIPT WRITES. row_evidence_missing() treats any .xml/.png/.txt token in an evidence cell as a file the run
# must have written, and this script's cells carry names in prose as well as frames. Declaring the outputs keeps a quoted
# name from being read as an artifact while a frame the row names and never takes still reds.
ROW_OUTPUTS="results.md logcat-full.txt rows-selected.txt hot-*.tsv openchk.xml cxcaret.xml cxctlcaret.xml cxtabcaret.xml cxtabccaret.xml cxren.xml f14-cross-open.png f14-cross-caret.png f14-cross-renamed.png f14-cross-ctl-open.png f14-cross-ctl-renamed.png f14-tab-app-open.png f14-tab-lib-open.png f14-tab-renamed.png f14-tab-switched.png f14-tabc-app-open.png f14-tabc-lib-open.png f14-tabc-renamed.png"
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
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/openfile.inc.sh"   # openfile(): picker -> USE THIS FOLDER -> ALLOW -> the file in the app sidebar
. "$(dirname "$0")/lib/keycodes.inc.sh"      # keycode_of: the one map. Without this line the helpers below called a function that did not exist and the leg died on its first chord.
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
pull()  { $ADB exec-out cat "/sdcard/Documents/kpproj/$1" > "$OUT/$2" 2>/dev/null; }
md5()   { md5sum "$OUT/$1" | cut -d' ' -f1; }
# THE NAMED KEYS ARE IN THE MAP, NOT ONLY THE LETTERS. key() reads K[$1] and sends it; with no entry the expansion is
# empty and `input keyevent ""` sends nothing at all. That is why four runs never left line 1: Ctrl+G opened the go-to-line
# field, "3" went into it, and `key enter` pressed nothing, so the field stayed open and the caret never moved. A key that
# resolves to nothing is the same defect as a wrong keycode - it just fails quieter.

# ===== THE CARET WALK AND THE ASSERTIONS BUILT ON IT, IN ONE PLACE =====
# THREE ROWS NEED THE SAME FOUR STEPS AND TWO OF THEM STILL HAD THEM WRONG. Ctrl+G to line 3, Home, six unshifted Rights
# to column 7 (the 'g' of greet in 'print(greet())'), then five shifted Rights to select exactly 'greet'. The six SHIFTED
# Rights this replaced select 'print(' - run 50644714532 renamed 'print' to 'welcome' and the row then measured a rename
# that legitimately touches no other file. A row that walks to the wrong word is not measuring its subject, so the walk
# and the assertion that it landed are one thing now, used by every row that renames greet.
goto_greet() {
  ctrl g; sleep 1
  txt "3"; key enter; sleep 3
  $ADB shell input keyevent 122; sleep 1
  # `input keycombination` REFUSES ONE KEYCODE ("requires at least 2 keycodes"), so a single move is a keyevent.
  # Written as keycombination this loop threw on every iteration and the caret never left column 1, which is the
  # `Ln 3, Col 1 (5 selected)` the status bar reported while the row waited for column 7.
  for i in 1 2 3 4 5 6; do adb_input "right" input keyevent "$(keycode_checked right)"; sleep 0.2; done
  for i in 1 2 3 4 5; do adb_input "shift right" input keycombination "$SHIFT" "$(keycode_checked right)"; sleep 0.3; done
}

# THE APP'S OWN ANSWER, READ BEFORE ANYTHING IS TYPED. statusText() writes the line, the column and, when there is a
# selection, how many characters it holds - so 'Ln 3, Col 7' with '(5 selected)' is the app saying the caret is on the
# 'g' of greet with exactly 'greet' selected. THE WORD UNDER THE CARET IS NOT ON THAT LINE. statusText() emits 'Ln N,
# Col M' and nothing else about the caret, and StatusLine.text adds the language, the breadcrumb (the ENCLOSING symbol
# path, which is empty at module level - where app.py's call sits), the theme and the hint. The cut this replaces asked
# the status bar for 'greet' and would have reported "the caret is on line 3 but 'greet' is not the symbol under it" on
# every run, without ever asking the server for a rename: a row that cannot fire, again.
caret_is() {   # $1 dump tag, $2 expected caret, $3 expected selection; prints what the status bar said, 1 on mismatch
  local tag=$1 caret sel
  texts "$tag" >/dev/null 2>&1
  caret=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$tag.xml" 2>/dev/null | head -1)
  sel=$(grep -o '([0-9]* selected)' "$OUT/$tag.xml" 2>/dev/null | head -1)
  if [ "$caret" = "$2" ] && [ "$sel" = "$3" ]; then return 0; fi
  printf 'status bar read %s %s' "${caret:-nothing}" "${sel:-no selection}"
  return 1
}
greet_selected() { caret_is "$1" "Ln 3, Col 7" "(5 selected)"; }

# clear_hot CELL NAMES...: force-stop the app and remove the hot-exit copies of the documents this cell is about to open,
# then start it again and wait for the editor. The hot store is /data/data/<pkg>/files/hot: one <id>.txt per unsaved tab and
# a manifest.tsv naming them (id, uri, name). HotStore.load() skips an entry whose txt is gone, so deleting the txt is
# enough - the manifest line becomes a no-op and no other tab's copy is touched.
#
# WHY EVERY CELL DOES THIS. The cross cell leaves app.py's own buffer dirty with the renamed text - that is the row's own
# subject, the open file's rename stays an unsaved buffer edit - and re-pushing the fixtures to disk does not refresh an
# already-open buffer. On 9e37471c the two TAB cells came back NO-SIGNAL on "the editor text reads from lib import
# welcome", which was cell 1's buffer and not the fixture: the suite blocked itself. Reordering the cells would make each
# cell's correctness depend on which cell ran first; clearing the buffers each cell opens makes every cell independent, and
# makes a one-cell run through ROWS behave exactly like a full run.
#
# ONLY THE NAMED DOCUMENTS ARE CLEARED, never the directory: the prefs and the ssh keypair live next door. And the cell says
# what was cleared, so a reader knows the run started from a known state instead of inferring it.
HOTLINE=""; HOTSTATE=known
clear_hot() {   # $1 cell id, then the document names this cell opens
  local cell=$1; shift
  local names=" $* " ids="" id _ name left="" rc=0 hw=""
  HOTPROBE=denied
  $ADB shell am force-stop $PKG >/dev/null 2>&1
  # THE MANIFEST IS READ, AND THE READ IS PROVEN. `cat ... 2>/dev/null | tr` cannot tell a store that holds no unsaved tab from
  # a manifest that could not be read: both give an empty file, and the cells below then reported a start state they had never
  # established. A MISSING manifest is the normal cold state - the store writes one only when a tab is dirty - so it is a
  # reading, not a failure; anything else that stops the cat is unread.
  hot_probe
  $ADB shell run-as $PKG cat files/hot/manifest.tsv > "$OUT/hot-$cell.raw" 2>"$OUT/hot-$cell.err" || rc=$?
  tr -d '\r' < "$OUT/hot-$cell.raw" > "$OUT/hot-$cell.tsv"
  hot_state_after "$HOTPROBE" "$rc"
  while IFS=$'\t' read -r id _ name; do
    [ -n "$id" ] || continue
    case "$names" in *" $name "*) ids="$ids $id" ;; esac
  done < "$OUT/hot-$cell.tsv"
  for id in $ids; do $ADB shell run-as $PKG rm -f "files/hot/$id.txt" >/dev/null 2>&1; done
  local n; n=$(printf '%s\n' $ids | grep -c . || true); n=${n:-0}
  # THE CLEAR IS VERIFIED, NOT ASSUMED: the start state is known only once the store no longer carries these documents.
  for id in $ids; do
    $ADB shell run-as $PKG ls "files/hot/$id.txt" >/dev/null 2>&1 && left="$left $id"
  done
  [ -z "$left" ] || HOTSTATE=hot
  case "$HOTSTATE" in
    unread) hw=$(head -1 "$OUT/hot-$cell.err" 2>/dev/null)
            HOTLINE="the hot manifest could not be read (${hw:-no reason on stderr}), so no buffer was cleared and the start state is unknown" ;;
    hot)    HOTLINE="the hot copy of id(s)$left is still on the device after the clear, so this run starts from a modified buffer" ;;
    cold)   HOTLINE="no hot manifest on the device, so no unsaved copy of $* existed (the store writes one only when a tab is dirty)" ;;
    *)      HOTLINE="$n buffer(s) for $* (ids:$(printf ' %s' $ids))" ;;
  esac
  fresh || true      # force-stop already happened; this starts the app and waits for the editor
}

# THE WORD THE APP RENAMED, FROM THE LINE THE APP WROTE, AND ONLY ONCE IT HAS WRITTEN IT. LspOutcome.line() puts the word
# under the caret on every op=rename line ('word=greet'), so the row can ask the app which word it took instead of inferring
# it from bytes that a wrong rename leaves untouched. Empty means no rename was logged at all, which is its own condition at
# each call - and that condition has to be about THIS arm's rename, not the arm above it.
#
# WHY A WAIT AND NOT sleep 12 THEN ONE GREP. That shape is what made the typedef rows read a silent app beside a line the
# app had written: a rename that lands at 13 s under load was reported as "the app logged no rename at all", a red about
# the instrument. A bare wait for 'op=rename result=' would be worse still, because every arm below renames something, so
# the arm above satisfies it instantly and this row reads the previous rename's word as its own answer.

# THE SELFTEST RUNS AFTER THE READERS IT DRIVES, not before: word_of() is defined here, and a dispatch above it made the
# case that drives word_of fail with "command not found" - a selftest red about its own ordering rather than about a reader.
# wait_new PATTERN WAS SECONDS: the last line matching PATTERN once the capture holds MORE than WAS of them, or non-zero
# after SECONDS. The count is the whole point: it is what separates this arm's answer from the arm above it. The deadline is
# computed on its own line, not inside `local`, because `local a=$1 b=$(( $(date +%s) + b ))` expands before `local` assigns
# and the wait becomes zero seconds long - the defect the five wait_log copies carried until kp-waitlog.
wait_new() { local pat=$1 was=$2 secs=${3:-25} end now
  end=$(( $(date +%s) + secs ))
  while [ "$(date +%s)" -lt "$end" ]; do
    # THE WAIT'S MARK IS A COUNT IT MUST BE ABLE TO TAKE. A failed read gave 0, and 0 is consistent with "the line has not
    # appeared yet", so the loop kept waiting on an instrument that was not reading and then reported a timeout as the app.
    if ! logcount_capture -- "$pat" -; then WAIT_WHY="$LC_WHY"; return 1; fi
    now=$LC_N
    if [ "$now" -gt "$was" ]; then grep -- "$pat" "$OUT/logcat-full.txt" | tail -1; return 0; fi
    sleep 1
  done
  return 1; }

DIR=/sdcard/Documents/kpproj
# lib.py holds the definition, app.py calls it (so the rename crosses files), other.py is never mentioned by it.
printf 'def greet():\n    return "hi"\n' > "$OUT/lib-orig.py"
printf 'from lib import greet\n\nprint(greet())\n' > "$OUT/app-orig.py"
printf 'x = 1\n' > "$OUT/other-orig.py"
# The bytes lib.py must hold after the call in app.py is renamed.
printf 'def welcome():\n    return "hi"\n' > "$OUT/lib-expect.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null
$ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
$ADB push "$OUT/other-orig.py" $DIR/other.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/lib.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/app.py >/dev/null 2>&1

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
dismiss_anr anr0

# THE ALL-FILES GRANT, AS SETUP, AND READ BACK BEFORE A KEY IS SENT. `fresh` starts the app on a cleared profile, which
# revokes MANAGE_EXTERNAL_STORAGE; on a build without it the app opens Settings' "All files access" page instead of the
# picker. Run 50637809946 was exactly that and measured nothing: all four rows NO-SIGNAL on "the project folder never
# opened through the picker", and its own openchk.xml holds 'Allow access to manage all files', 'All files access' - a
# system settings page, not a picker, so every tap after it landed on a system screen. The same grant accept_rows.sh:322
# and r03_tab_rows.sh:197 make for their folder flows. A grant that was made is not a grant that took, so it is read
# back and the rows below say which one failed rather than pressing on.
$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$($ADB shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')

# THE OPEN IS THE LIBRARY'S. This leg was written before lib/openfile.inc.sh existed - it is not wrong, it is older than the
# one way of opening a document - so it carried the picker sequence itself and then guessed from the dump whether the
# project had loaded. The picker fix that landed as cee34b9a lives in the library, so a leg with its own copy drives an
# older app and abstains forever, which is what the box measured on the other two legs. openfile() runs the proven
# sequence, taps app.py in the app's own sidebar, and returns 0 only when the app logged file.open name=app.py.
# THE INPUT-CALL FAULT IN THIS LEG IS NOT TOUCHED HERE: its 'right' exits 255 on a map that had lost the arm, and the
# arrows patch restores right 22 and makes the resolver refuse an unknown name instead.
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED app.py". This is the cold-open count the tab_is below compares against,
  # so a zero would let an open from an earlier run stand as this one, and every cell below would grade a screen the
  # harness never read. The read's exit is taken first, and the leg stops above the open loop rather than under the
  # branch that already writes these four rows.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened app.py"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$TABREAD"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$TABREAD"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$TABREAD"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
OPENED=0; OPEN_WHY=""
[ "$COLD" = 0 ] && for try in 1 2 3; do
  openfile 'app\.py' kpproj && { OPENED=1; break; }
  OPEN_WHY=${OPENFILE_WHY:-"the open of app.py returned non-zero and gave no reason"}
  dismiss_anr "anrw$try" 3   # the library's own loop: dump, tap only when the dialog is there, three tries
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="app.py was not opened through the library every other leg opens with, so no file could be renamed: ${OPEN_WHY:-the app never reached the editor} (MANAGE_EXTERNAL_STORAGE read back as ${AFG:-unreadable}, 1 = granted)"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-RENAME-CROSS =====
if want F14-RENAME-CROSS; then
clear_hot F14-RENAME-CROSS app.py
# The caret goes to the call site in app.py (line 3, 'print(greet())': Home then six Rights puts it on the 'g' of
# greet), and F2 is textDocument/rename. The rename is answered for lib.py too, and this row reads lib.py's bytes.
# THE FILE IS ALREADY OPEN: openfile() returned 0 only after the app logged file.open name=app.py, and TABFO was read
# before that open, so tab_is below still waits on a line this open produced. A second tap here would have been a second
# open of the same document, which logs a file.open line for it and says "opened" with no open having happened.
sleep 2; shot f14-cross-open
TABWHY=$(tab_is tabchk-app1 app.py 'from lib import greet' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened app.py: ${TABWHY} - so nothing below was measured"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent 122; sleep 1                      # Home
goto_greet                                                  # Ctrl+G, "3", Enter, Home, six Rights, five shifted Rights
shot f14-cross-caret
# THE CARET IS WHERE THE ROW THINKS IT IS, OR NOTHING BELOW IS A MEASUREMENT. Run 50639765807 typed the new name into line
# 1: the screenshot taken after the rename reads "welcomelib import greet" with the status bar at Ln 1, Col 8, because
# Ctrl+G never opened a go-to-line prompt, the "3" went into the buffer at column 1, and the row pressed on and reported a
# verdict about a rename nobody had asked for. The status bar is the app's own answer, so the row reads it before it types.
texts cxcaret >/dev/null 2>&1
# THE SELECTION, NOT ONLY THE LINE, AND READ FROM A FIELD THE STATUS BAR ACTUALLY WRITES. greet_selected() asks the app
# for 'Ln 3, Col 7' and '(5 selected)': the line, the column and the length of the selection, which together say the
# caret holds exactly 'greet' on the line this row renames. Asking it for the word itself was the fifth row-side cause
# tonight - see greet_selected() for why that field does not exist.
SELWHY=$(greet_selected cxcaret)
if [ -n "$SELWHY" ]; then
  WHY="the caret is not on the word this row renames: ${SELWHY} - the walk needs Ln 3, Col 7 with 5 characters selected ('greet' inside 'print(greet())'), so no rename was requested and nothing below was measured"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
pull lib.py cx-lib-before.py; pull other.py cx-other-before.py; pull app.py cx-app-before.py
L0=$(md5 "cx-lib-before.py"); O0=$(md5 "cx-other-before.py"); A0=$(md5 "cx-app-before.py")
# THE BEFORE STATE IS A PRECONDITION, AND AN UNPROVEN PRECONDITION IS AN ABSTENTION, NOT A PASS (see before_state()).
BSTATE=$(before_state "$OUT/lib-orig.py" "$OUT/cx-lib-before.py" lib.py)$(before_state "$OUT/app-orig.py" "$OUT/cx-app-before.py" app.py)
if [ -n "$BSTATE" ]; then
  WHY="the before state of the fixture was not established: ${BSTATE} - a lib.py that already held the renamed text satisfies the comparison below without this run writing anything, so nothing below was measured"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
# AN F2 THAT OPENED NO PROMPT IS NOT A RENAME. python_lsp_rows.sh reads the same prompt for PY4 ("Rename to"), and this
# row types into whatever is up if the prompt never appeared - which is how run 50639765807 put a new name into line 1.
# A CAPTURE THAT WROTE NOTHING IS NOT A RENAME THAT DID NOT HAPPEN. logcap_why() is the suite's own sentence for it.
CAPWHY=$(logcap_why)
if [ -n "$CAPWHY" ]; then
  for r in $ROWS; do resn_sel "$r" "the rename this cell asks about" "$CAPWHY"; done
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
texts cxren >/dev/null 2>&1
if ! grep -q 'Rename to' "$OUT/cxren.xml" 2>/dev/null; then
  WHY="F2 opened no rename prompt (cxren.xml carries no 'Rename to'), so nothing was typed into a rename and nothing below was measured"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$WHY"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
R0RC=0; R0=$(grep -c 'op=rename result=' "$OUT/logcat-full.txt") || R0RC=$?
if [ "${R0RC:-0}" -ge 2 ]; then
  # A FAILED BASELINE READ IS NOT A ZERO. This count is what `wait_new` is handed, and a zero makes every old
  # line look new: the leg would then report an op=rename line from an earlier run as this run's answer, which
  # is a verdict about a screen nobody read. The read's exit is taken first and the leg stops before wait_new
  # is called at all, so nothing is compared and no row below can be graded from a baseline of 0.
  # A NO-SIGNAL IS NOT A PASS: resn_sel writes an abstention, matrix_counts does not count it as a pass, and this
  # branch sits ABOVE the leg rather than under a branch that already wrote a graded row.
  R0READ="logcat-full.txt could not be read (grep exit ${R0RC}), so this run cannot tell which op=rename line is new"
  resn_sel F14-RENAME-CROSS "renaming a call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone" "$R0READ"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
R0=${R0:-0}
txt "welcome"; key enter; sleep 2
# THE RENAME THAT HAPPENED IS THE RENAME THIS ROW ASKS ABOUT. op=rename carries the word the app took under the caret,
# and a run that renamed 'print' logs word=print with result=ok and no other file mentioned - which is why the byte
# comparison below would have been green about a rename nobody wanted.
REN=$(wait_new 'op=rename result=' "${R0:-0}" 25) || REN=""
# WHICH OF THE FOUR REQUEST STATES THIS IS. "no op=rename line" used to mean both "the command never sent a request" and
# "it sent one and nothing came back", and a red here could not be diagnosed between them.
STATE1=$(op_state rename "$OUT/logcat-full.txt")
shot f14-cross-renamed
WORD=$(word_of "$REN")
WORDOK=0; [ "$WORD" = greet ] && WORDOK=1
pull lib.py cx-lib-after.py; pull other.py cx-other-after.py; pull app.py cx-app-after.py
L1=$(md5 "cx-lib-after.py"); O1=$(md5 "cx-other-after.py"); A1=$(md5 "cx-app-after.py")
LIBOK=$(cmp -s "$OUT/lib-expect.py" "$OUT/cx-lib-after.py" && echo 1 || echo 0)
OTHEROK=$([ -n "$O0" ] && [ "$O0" = "$O1" ] && echo 1 || echo 0)
# TWO CONDITIONS, NAMED, EACH FAILING ON ITS OWN. The previous shape collapsed both into one `&&` chain, so a red said the
# row failed and never which of the two it was - and a red that does not name its condition is the same defect as a
# complaint absorbed by a test that was not looking at it.
WHY=$(first_failure \
  "$(op_state_sentence "$STATE1" rename) (state: $STATE1; op=rename line: '${REN:-none}') - nothing was renamed and nothing below was measured" "$([ -n "$REN" ] && echo 1 || echo 0)" \
  "the app renamed '${WORD:-nothing}', not 'greet' (op=rename: '${REN:-nothing}'), so lib.py was correctly left alone and this row's subject was never reached" "$WORDOK" \
  "lib.py on disk is not the bytes the rename must produce (cmp against lib-expect.py failed; lib.py md5 $L0 -> $L1)" "$LIBOK" \
  "other.py changed, and renaming a call must write no other file (md5 $O0 -> $O1)" "$OTHEROK")
if [ "$HOTSTATE" = known ]; then
res_sel F14-RENAME-CROSS "renaming the call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone: lib.py is the expected transform ($LIBOK expect 1), other.py keeps its md5 ($O0 -> $O1, expect equal), and app.py's own disk bytes are not this row's subject (it is renamed in the unsaved buffer; md5 $A0 -> $A1)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "cmp of lib.py against the bytes the rename must produce, md5 of other.py before and after, and the app's own op=rename line naming the word it took ('${REN:-nothing}')${WHY:+; FIRST FAILURE: $WHY}; f14-cross-open.png, f14-cross-caret.png, f14-cross-renamed.png; tab identity: $(tabsig) in $(tabdumps) dump(s); hot cleared: ${HOTLINE:-none}"
else
  resn_sel F14-RENAME-CROSS "renaming the call in app.py renames the definition in lib.py on disk, byte for byte, and leaves other.py alone: lib.py is the expected transform ($LIBOK expect 1), other.py keeps its md5 ($O0 -> $O1, expect equal), and app.py's own disk bytes are not this row's subject (it is renamed in the unsaved buffer; md5 $A0 -> $A1)" "not measured: $HOTLINE"
fi

fi
# ===== F14-RENAME-CROSS-CONTROL =====
if want F14-RENAME-CROSS-CONTROL; then
clear_hot F14-RENAME-CROSS-CONTROL other.py
# A name that lives in one file only. The open file is renamed in its buffer, which is not a disk write, so NO fixture
# may change: a build that rewrote every file in the project whenever a rename ran would fail here and pass the row above.
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED other.py". `|| true` here turned an unreadable dump into a red against the
  # product, and every row below then graded a screen the harness never read. The read's own exit is checked first,
  # and a read that failed says so instead of counting as an absence. Above the abstention branch, not below it:
  # a guard under a branch that already wrote a row is a line that looks like protection and protects nothing.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened other.py"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$TABREAD"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$TABREAD"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
TP1=""; tree_pick other.py 8 || TP1="$TREE_WHY"; sleep 5; shot f14-cross-ctl-open
TABWHY=$(tab_is tabchk-other other.py 'x = 1' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened other.py: ${TABWHY} - so nothing below was measured${TP1:+; $TP1}"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$WHY"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
pull lib.py ctl-lib-before.py; pull other.py ctl-other-before.py; pull app.py ctl-app-before.py
CL0=$(md5 "ctl-lib-before.py"); CO0=$(md5 "ctl-other-before.py"); CA0=$(md5 "ctl-app-before.py")
$ADB shell input keyevent 122; sleep 1                      # Home, caret on 'x'
adb_input "shift right" input keycombination "$SHIFT" "$(keycode_checked right)"; sleep 1          # Shift+Right: select 'x'
# THE CONTROL NEEDS ITS OWN PRECONDITION, BECAUSE ITS PASS IS 'NOTHING HAPPENED'. A caret that never reached 'x' also
# writes no file, so without this the row passes on a rename of nothing at all.
CSELWHY=$(caret_is cxctlcaret "Ln 1, Col 1" "(1 selected)")
if [ -n "$CSELWHY" ]; then
  WHY="the caret is not on 'x' in other.py: ${CSELWHY} - the walk needs Ln 1, Col 1 with 1 character selected, so no rename was requested and this control measured nothing"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "NO-SIGNAL: $WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
# THIS ROW PASSES WHEN NOTHING HAPPENED, so it has to know a rename was attempted: a build that never answered the rename
# writes no file either, and without this wait the control would go green on no answer at all.
R1RC=0; R1=$(grep -c 'op=rename result=' "$OUT/logcat-full.txt") || R1RC=$?
if [ "${R1RC:-0}" -ge 2 ]; then
  # A FAILED BASELINE READ IS NOT A ZERO. This count is what `wait_new` is handed, and a zero makes every old
  # line look new: the leg would then report an op=rename line from an earlier run as this run's answer, which
  # is a verdict about a screen nobody read. The read's exit is taken first and the leg stops before wait_new
  # is called at all, so nothing is compared and no row below can be graded from a baseline of 0.
  # A NO-SIGNAL IS NOT A PASS: resn_sel writes an abstention, matrix_counts does not count it as a pass, and this
  # branch sits ABOVE the leg rather than under a branch that already wrote a graded row.
  R1READ="logcat-full.txt could not be read (grep exit ${R1RC}), so this run cannot tell which op=rename line is new"
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all" "$R1READ"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
R1=${R1:-0}
txt "y"; key enter; sleep 2
CTL_REN=$(wait_new 'op=rename result=' "${R1:-0}" 25) || CTL_REN=""
shot f14-cross-ctl-renamed
pull lib.py ctl-lib-after.py; pull other.py ctl-other-after.py; pull app.py ctl-app-after.py
CL1=$(md5 "ctl-lib-after.py"); CO1=$(md5 "ctl-other-after.py"); CA1=$(md5 "ctl-app-after.py")
CTL_LIB=0; [ -n "$CL0" ] && [ "$CL0" = "$CL1" ] && CTL_LIB=1
CTL_OTH=0; [ -n "$CO0" ] && [ "$CO0" = "$CO1" ] && CTL_OTH=1
CTL_APP=0; [ -n "$CA0" ] && [ "$CA0" = "$CA1" ] && CTL_APP=1
WHY=$(first_failure \
  "the app logged no rename at all for 'x' (no new op=rename line), so 'nothing happened' is a build that never answered and this control is UNMEASURED, not passing" "$([ -n "$CTL_REN" ] && echo 1 || echo 0)" \
  "lib.py changed under a rename that names a one-file symbol (md5 $CL0 -> $CL1)" "$CTL_LIB" \
  "other.py changed under a rename that names a one-file symbol (md5 $CO0 -> $CO1)" "$CTL_OTH" \
  "app.py's disk bytes changed under a rename that names a one-file symbol (md5 $CA0 -> $CA1)" "$CTL_APP")
if [ "$HOTSTATE" = known ]; then
res_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all: the app answered the rename ('${CTL_REN:-nothing}'), and lib.py, other.py and app.py all keep their md5 (lib $CL0 -> $CL1, other $CO0 -> $CO1, app $CA0 -> $CA1, expect each pair equal), so the row above cannot pass on a build that writes every file in the project" "$([ -z "$WHY" ] && echo 1 || echo 0)" "md5 of all three fixtures before and after a single-file rename${WHY:+; FIRST FAILURE: $WHY}; f14-cross-ctl-open.png, f14-cross-ctl-renamed.png; tab identity: $(tabsig) in $(tabdumps) dump(s); hot cleared: ${HOTLINE:-none}"
else
  resn_sel F14-RENAME-CROSS-CONTROL "a rename of a name that lives in one file writes no file at all: the app answered the rename ('${CTL_REN:-nothing}'), and lib.py, other.py and app.py all keep their md5 (lib $CL0 -> $CL1, other $CO0 -> $CO1, app $CA0 -> $CA1, expect each pair equal), so the row above cannot pass on a build that writes every file in the project" "not measured: $HOTLINE"
fi

fi
# ===== F14-RENAME-TAB =====
if want F14-RENAME-TAB; then
clear_hot F14-RENAME-TAB lib.py app.py
# The disk said welcome and an open tab of the same file still said greet, so the next Ctrl+S on that tab put the old
# name back: the rename undone by a save the user thought was harmless. The row keeps lib.py OPEN as a clean tab,
# renames the call from app.py, switches back to that tab and SAVES it - a build without the refresh writes the stale
# buffer over the rename and the bytes say so.
# The fixtures are pushed again first: the rows above renamed them.
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null; $ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
$ADB push "$OUT/other-orig.py" $DIR/other.py >/dev/null
pull lib.py tab-lib-fixture.py
TBSTATE=$(before_state "$OUT/lib-orig.py" "$OUT/tab-lib-fixture.py" lib.py)
if [ -n "$TBSTATE" ]; then
  WHY="the before state of the fixture was not established: ${TBSTATE} - a tab opened on a lib.py that already held the renamed text saves the renamed text back whatever the app does, so this row's subject was never reached"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl p; sleep 2
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED lib.py". `|| true` here turned an unreadable dump into a red against the
  # product, and every row below then graded a screen the harness never read. The read's own exit is checked first,
  # and a read that failed says so instead of counting as an absence. Above the abstention branch, not below it:
  # a guard under a branch that already wrote a row is a line that looks like protection and protects nothing.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened lib.py"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$TABREAD"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
TP2=""; tree_pick lib.py 8 || TP2="$TREE_WHY"; sleep 5; shot f14-tab-lib-open
TABWHY=$(tab_is tabchk-lib1 lib.py '    return' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened lib.py: ${TABWHY} - so nothing below was measured${TP2:+; $TP2}"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl p; sleep 2
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED app.py". `|| true` here turned an unreadable dump into a red against the
  # product, and every row below then graded a screen the harness never read. The read's own exit is checked first,
  # and a read that failed says so instead of counting as an absence. Above the abstention branch, not below it:
  # a guard under a branch that already wrote a row is a line that looks like protection and protects nothing.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened app.py"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$TABREAD"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
TP3=""; tree_pick app.py 8 || TP3="$TREE_WHY"; sleep 5; shot f14-tab-app-open
TABWHY=$(tab_is tabchk-app2 app.py 'from lib import greet' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened app.py: ${TABWHY} - so nothing below was measured${TP3:+; $TP3}"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
# THIS ROW HAD THE SIX-SHIFTED-RIGHTS WALK TOO, so the rename it reported on run 50644714532 took 'print' - and it
# reported a rename that touches no other file, which is exactly what that rename is. goto_greet() is the one walk now,
# and its landing is asserted before the server is asked.
goto_greet
SELWHY=$(greet_selected cxtabcaret)
if [ -n "$SELWHY" ]; then
  WHY="the caret is not on the word this row renames: ${SELWHY} - the walk needs Ln 3, Col 7 with 5 characters selected ('greet' inside 'print(greet())'), so no rename was requested and neither row below was measured"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
R2RC=0; R2=$(grep -c 'op=rename result=' "$OUT/logcat-full.txt") || R2RC=$?
if [ "${R2RC:-0}" -ge 2 ]; then
  # A FAILED BASELINE READ IS NOT A ZERO. This count is what `wait_new` is handed, and a zero makes every old
  # line look new: the leg would then report an op=rename line from an earlier run as this run's answer, which
  # is a verdict about a screen nobody read. The read's exit is taken first and the leg stops before wait_new
  # is called at all, so nothing is compared and no row below can be graded from a baseline of 0.
  # A NO-SIGNAL IS NOT A PASS: resn_sel writes an abstention, matrix_counts does not count it as a pass, and this
  # branch sits ABOVE the leg rather than under a branch that already wrote a graded row.
  R2READ="logcat-full.txt could not be read (grep exit ${R2RC}), so this run cannot tell which op=rename line is new"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$R2READ"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
R2=${R2:-0}
TB0RC=0; TB0=$(grep -c 'id=rename.tabs' "$OUT/logcat-full.txt") || TB0RC=$?
if [ "${TB0RC:-0}" -ge 2 ]; then
  # A FAILED BASELINE READ IS NOT A ZERO. This count is what `wait_new` is handed, and a zero makes every old
  # line look new: the leg would then report an op=rename line from an earlier run as this run's answer, which
  # is a verdict about a screen nobody read. The read's exit is taken first and the leg stops before wait_new
  # is called at all, so nothing is compared and no row below can be graded from a baseline of 0.
  # A NO-SIGNAL IS NOT A PASS: resn_sel writes an abstention, matrix_counts does not count it as a pass, and this
  # branch sits ABOVE the leg rather than under a branch that already wrote a graded row.
  TB0READ="logcat-full.txt could not be read (grep exit ${TB0RC}), so this run cannot tell which op=rename line is new"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$TB0READ"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TB0=${TB0:-0}
txt "welcome"; key enter; sleep 2
REN=$(wait_new 'op=rename result=' "${R2:-0}" 25) || REN=""
WORD=$(word_of "$REN")
WORDOK=0; [ "$WORD" = greet ] && WORDOK=1
wait_new 'id=rename.tabs' "${TB0:-0}" 15 >/dev/null     # the refresh is written after the write, so it is waited for too
T0=$(grep -c 'id=rename.tabs' "$OUT/logcat-full.txt" 2>/dev/null)
T0G=$?      # grep -c exits 1 for a real zero and 2 when the file could not be read: a failed read is not a zero
LTAB=$(grep 'id=rename.tabs' "$OUT/logcat-full.txt" | tail -1)
shot f14-tab-renamed
adb_input "ctrl tab" input keycombination "$CTRL" "$(keycode_checked tab)"; sleep 3   # Ctrl+Tab: back to lib.py's tab
shot f14-tab-switched
TABWHY=$(tab_is tabchk-switch lib.py '    return' 15 0 1)
if [ -n "$TABWHY" ]; then
  WHY="Ctrl+Tab did not bring lib.py's tab to the front: ${TABWHY} - so nothing below was measured"
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write, so saving that tab does not undo the rename" "$WHY"
  # THE ARM BELOW IS ITS OWN ROW AND THE RUN STOPS HERE, so it is reported as unmeasured rather than left out of the table.
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "the run stopped at the row above: ${TABWHY}, so this control's own arm was never reached and it measured nothing"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keycombination $CTRL 47; sleep 6           # Ctrl+S on that tab
pull lib.py tab-lib-after.py
TABOK=$(cmp -s "$OUT/lib-expect.py" "$OUT/tab-lib-after.py" && echo 1 || echo 0)
TAB_LOGGED=0; [ "${T0:-0}" -ge 1 ] && TAB_LOGGED=1
WHY=$(first_failure \
  "the app renamed '${WORD:-nothing}', not 'greet' (op=rename: '${REN:-nothing}'), so no tab of lib.py was ever due a refresh - this row's subject was never reached" "$WORDOK" \
  "the app logged no tab refresh at all (id=rename.tabs count $T0), so this row cannot say the open tab followed the write - it is UNMEASURED, not passing" "$TAB_LOGGED" \
  "saving the open tab of lib.py wrote greet back over the rename, so the tab did not follow the write (cmp against lib-expect.py failed; md5 $L0 -> $L1)" "$TABOK")
if [ "$HOTSTATE" = known ]; then
res_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write: the app logged the refresh ($LTAB, $T0 line(s)) and saving that tab left the file byte-for-byte the renamed text ($TABOK expect 1 - a stale tab writes greet back over the rename)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "cmp of lib.py after saving its open tab against the bytes the rename must produce, the id=rename.tabs line, and the app's own op=rename line naming the word it took ('${REN:-nothing}')${WHY:+; FIRST FAILURE: $WHY}; f14-tab-app-open.png, f14-tab-lib-open.png, f14-tab-renamed.png, f14-tab-switched.png; tab identity: $(tabsig) in $(tabdumps) dump(s); hot cleared: ${HOTLINE:-none}"
else
  resn_sel F14-RENAME-TAB "an open tab of a file the rename wrote follows the write: the app logged the refresh ($LTAB, $T0 line(s)) and saving that tab left the file byte-for-byte the renamed text ($TABOK expect 1 - a stale tab writes greet back over the rename)" "not measured: $HOTLINE"
fi

fi
# ===== F14-RENAME-TAB-CONTROL =====
if want F14-RENAME-TAB-CONTROL; then
clear_hot F14-RENAME-TAB-CONTROL lib.py app.py
# The other side: a tab with an unsaved edit must be SKIPPED, named, and its file left alone. Without this the row above
# could pass on a build that overwrites every open tab whatever the user had in it.
$ADB push "$OUT/lib-orig.py" $DIR/lib.py >/dev/null; $ADB push "$OUT/app-orig.py" $DIR/app.py >/dev/null
pull lib.py tabc-lib-fixture.py
TCSTATE=$(before_state "$OUT/lib-orig.py" "$OUT/tabc-lib-fixture.py" lib.py)
if [ -n "$TCSTATE" ]; then
  WHY="the before state of the fixture was not established: ${TCSTATE} - a lib.py that already held the renamed text keeps its bytes whatever the skip does, so this control's subject was never reached"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl p; sleep 2
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED lib.py". `|| true` here turned an unreadable dump into a red against the
  # product, and every row below then graded a screen the harness never read. The read's own exit is checked first,
  # and a read that failed says so instead of counting as an absence. Above the abstention branch, not below it:
  # a guard under a branch that already wrote a row is a line that looks like protection and protects nothing.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened lib.py"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
TP4=""; tree_pick lib.py 8 || TP4="$TREE_WHY"; sleep 5; shot f14-tabc-lib-open
TABWHY=$(tab_is tabchk-lib2 lib.py '    return' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened lib.py: ${TABWHY} - so nothing below was measured${TP4:+; $TP4}"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
txt "x"; sleep 2                                            # an unsaved edit: this tab is dirty
ctrl p; sleep 2
TABFORC=0; TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null) || TABFORC=$?
if [ "${TABFORC:-0}" -ge 2 ]; then
  # A FAILED READ IS NOT "THE APP NEVER OPENED app.py". `|| true` here turned an unreadable dump into a red against the
  # product, and every row below then graded a screen the harness never read. The read's own exit is checked first,
  # and a read that failed says so instead of counting as an absence. Above the abstention branch, not below it:
  # a guard under a branch that already wrote a row is a line that looks like protection and protects nothing.
  TABREAD="logcat-full.txt could not be read (grep exit ${TABFORC}), so this run cannot say whether the app opened app.py"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$TABREAD"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
TABFO=${TABFO:-0}
TP5=""; tree_pick app.py 8 || TP5="$TREE_WHY"; sleep 5; shot f14-tabc-app-open
TABWHY=$(tab_is tabchk-app3 app.py 'from lib import greet' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened app.py: ${TABWHY} - so nothing below was measured${TP5:+; $TP5}"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
pull lib.py tabc-lib-before.py
C0=$(grep -c 'id=replace.skip' "$OUT/logcat-full.txt" 2>/dev/null)
C0G=$?      # 1 is a real zero, 2 is a read that failed - the difference this row's first failure sentence needs
# THE SAME WALK AS THE OTHER THREE, ASSERTED THE SAME WAY. With six shifted Rights this row renamed 'print', lib.py was
# correctly untouched, and the row's own first condition read "no replace.skip line at all" - a red about the wrong
# thing. The word is checked before the skip is, so a wrong rename cannot be reported as a missing skip.
goto_greet
SELWHY=$(greet_selected cxtabccaret)
if [ -n "$SELWHY" ]; then
  WHY="the caret is not on the word this row renames: ${SELWHY} - the walk needs Ln 3, Col 7 with 5 characters selected ('greet' inside 'print(greet())'), so no rename was requested and this row measured nothing"
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keyevent 132; sleep 6                      # F2: rename (KEYCODE_F1 is 131, F2 is 132)
R3=$(grep -c 'op=rename result=' "$OUT/logcat-full.txt" 2>/dev/null)
R3G=$?      # the wait below counts NEW lines against this baseline, so a failed read must not become a zero baseline
txt "welcome"; key enter; sleep 2
REN=$(wait_new 'op=rename result=' "${R3:-0}" 25) || REN=""
WORD=$(word_of "$REN")
WORDOK=0; [ "$WORD" = greet ] && WORDOK=1
wait_new 'id=replace.skip' "${C0:-0}" 20 >/dev/null      # the skip line is this row's subject, so it is waited for
C1=$(grep -c 'id=replace.skip' "$OUT/logcat-full.txt" 2>/dev/null)
C1G=$?      # same rule as C0: a failed read cannot be reported as "no skip line", which is a product fact
LSK=$(grep 'id=replace.skip' "$OUT/logcat-full.txt" | grep 'lib.py' | tail -1)
shot f14-tabc-renamed
pull lib.py tabc-lib-after.py
M0=$(md5 "tabc-lib-before.py"); M1=$(md5 "tabc-lib-after.py")
TC_SKIP=0
if [ "${C1:-0}" -gt "${C0:-0}" ]; then printf '%s\n' "$LSK" | grep -q 'lib.py reason=unsaved' && TC_SKIP=1; fi
TC_KEPT=0; [ -n "$M0" ] && [ "$M0" = "$M1" ] && TC_KEPT=1
WHY=$(first_failure \
  "the app renamed '${WORD:-nothing}', not 'greet' (op=rename: '${REN:-nothing}'), so no skip was ever due - this row's subject was never reached" "$WORDOK" \
  "the app logged no replace.skip line at all ($C1 after $C0), so nothing says a tab was considered and skipped - UNMEASURED, not passing" "$([ "${C1:-0}" -gt "${C0:-0}" ] && echo 1 || echo 0)" \
  "a tab was skipped but not named lib.py with reason=unsaved (replace.skip: '${LSK:-nothing}'), so a user would not be told which tab was held back" "$TC_SKIP" \
  "lib.py's bytes changed under a rename that skipped its tab (md5 $M0 -> $M1), which is the write the skip exists to prevent" "$TC_KEPT")
if [ "$HOTSTATE" = known ]; then
res_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes: replace.skip named lib.py with the unsaved token ($LSK, $C1 after $C0 before) and lib.py's md5 is unchanged ($M0 -> $M1, expect equal)" "$([ -z "$WHY" ] && echo 1 || echo 0)" "the id=replace.skip line from logcat-full.txt, md5 of lib.py before and after, and the app's own op=rename line naming the word it took ('${REN:-nothing}')${WHY:+; FIRST FAILURE: $WHY}; f14-tabc-app-open.png, f14-tabc-lib-open.png, f14-tabc-renamed.png; tab identity: $(tabsig) in $(tabdumps) dump(s); hot cleared: ${HOTLINE:-none}"
else
  resn_sel F14-RENAME-TAB-CONTROL "a tab with an unsaved edit is skipped and named, and its file keeps its bytes: replace.skip named lib.py with the unsaved token ($LSK, $C1 after $C0 before) and lib.py's md5 is unchanged ($M0 -> $M1, expect equal)" "not measured: $HOTLINE"
fi

fi
# A PARTIAL LEDGER SAYS SO, in its own output and in a file beside the results, so nothing downstream can read two cells as
# a complete run.
# ===== LSP-STALE-REFUSE =====
# THE FILE KEEPS ITS BYTES WHEN THE BUFFER MOVED UNDER THE ANSWER. A rename answer describes the text the server was asked
# about; if the buffer changed while that answer was on its way, folding it in writes the wrong lines - and the product
# refuses instead, on disk, with a sentence. This row reads the refusal token, the bytes on disk, and the sentence.
# THE WINDOW IS CREATED, NOT TIMED. mutations/lsp-answer-window.patch sleeps 1.5s on the request's own thread after the
# answer arrives, so the keystroke below lands in the gap the refusal exists for; on a clean build that gap is milliseconds
# and this row abstains. THAT MAKES THIS A MUTATED-BUILD ROW and its evidence says so: the harness pairs it as
# fixture:LSP-STALE-REFUSE=PASS against a clean half that must name the same row NO-SIGNAL.
# "NO WRITE" IS NOT MEASURED BY ABSENCE: app.py's md5 is read before and after and must be the same string.
STALECLAIM="a rename whose answer describes text the buffer has left is refused and the file keeps its bytes: the app logs op=rename result=stale, app.py's md5 is unchanged, and the status line says the file changed meanwhile"
if want LSP-STALE-REFUSE; then
clear_hot LSP-STALE-REFUSE app.py
if ! openfile 'app\.py' kpproj; then
  resn_sel LSP-STALE-REFUSE "$STALECLAIM" "the harness could not open app.py from the app's own tree, so no rename was asked for and the refusal was never reached"
else
  sleep 2
  $ADB shell input keyevent 122; sleep 1                     # Home
  goto_greet
  shot stale-caret
  SELW=$(greet_selected stale-caret)
  if [ -n "$SELW" ]; then
    resn_sel LSP-STALE-REFUSE "$STALECLAIM" "the caret is not on the word this row renames: ${SELW} - no rename was asked for and nothing below was measured"
  else
    pull app.py stale-app-before.py
    A0S=$(md5 "stale-app-before.py")
    R0S=0; R0S=$(grep -c 'op=rename result=' "$OUT/logcat-full.txt" 2>/dev/null) || R0S=0
    $ADB shell input keyevent 132; sleep 2                   # F2: rename
    shot stale-prompt
    if ! grep -q 'Rename to' "$OUT/stale-prompt.xml" 2>/dev/null; then
      resn_sel LSP-STALE-REFUSE "$STALECLAIM" "F2 opened no rename prompt (stale-prompt.xml carries no 'Rename to'), so no rename was asked for"
    else
      txt "welcome"; key enter
      # THE KEYSTROKE INSIDE THE WINDOW, made by this row rather than left to whatever else ran: the mutation sleeps 1.5s
      # on the request's own thread after the answer arrives, so this lands between the answer and the write.
      $ADB shell input text "x"; sleep 3
      RENS=$(wait_new 'op=rename result=' "${R0S:-0}" 25) || RENS=""
      shot stale-after
      pull app.py stale-app-after.py
      A1S=$(md5 "stale-app-after.py")
      OKTOK=0; printf '%s' "$RENS" | grep -q 'op=rename result=stale' && OKTOK=1
      OKBYTES=0; [ -n "$A0S" ] && [ "$A0S" = "$A1S" ] && OKBYTES=1
      # A FAILED READ IS NOT "THE SENTENCE IS MISSING". `|| true` here turned an unreadable dump into a red against the
      # product, which is a verdict built from a fact about the harness - the defect class this suite named. The read's
      # own exit is checked first, and a read that failed says so instead of counting as an absence.
      SAYRC=0; SAYS=$(texts stale-after 2>/dev/null | grep -m1 -i 'file changed meanwhile') || SAYRC=$?
      if [ "${SAYRC:-0}" -ge 2 ]; then
        resn LSP-STALE-REFUSE "$STALECLAIM" "stale-after could not be read (grep exit ${SAYRC}), so this run cannot say whether the status line carried the sentence - an unreadable screen is not an empty one"
        SAYS=""; OKSAY=-1
      else
        OKSAY=0; [ -n "$SAYS" ] && OKSAY=1
      fi
      WHYS=$(first_failure \
        "no op=rename line came back for the rename this row asked for (newest: '${RENS:-none}'), so nothing was refused and nothing below was measured" "$([ -n "$RENS" ] && echo 1 || echo 0)" \
        "the rename was not refused as stale (line: '${RENS:-none}') - the keystroke did not land inside the window, or the window is not there, which is what mutations/lsp-answer-window.patch creates" "$OKTOK" \
        "app.py changed on disk (md5 $A0S -> $A1S), so a refusal that said no still wrote the file" "$OKBYTES" \
        "the status line does not say the file changed meanwhile (screen text: '${SAYS:-nothing}'), so the refusal never reached the reader" "$OKSAY")
      OKALL=0; [ "$OKTOK" = 1 ] && [ "$OKBYTES" = 1 ] && [ "$OKSAY" = 1 ] && OKALL=1
      # ONE CELL, ONE ROW: when the screen could not be read the NO-SIGNAL above is this row's answer, and a second row
      # here would be a verdict about a sentence nobody could see.
      if [ "${OKSAY:-0}" -lt 0 ]; then OKALL=-1; fi
      [ "${OKALL:-0}" -lt 0 ] || res_sel LSP-STALE-REFUSE "$STALECLAIM: the app logged '${RENS:-none}', app.py kept md5 $A0S, and the status line reads '${SAYS:-nothing}' - MEASURED ON A MUTATED BUILD (mutations/lsp-answer-window.patch), not on main" "$OKALL" "the op=rename line naming result=stale, app.py's md5 before and after, the status-line sentence read from stale-after.png, and the mutation that created the window${WHYS:+; FIRST FAILURE: $WHYS}; mutations/lsp-answer-window.patch"
    fi
  fi
fi
fi

# THE SELECTION COUNT IS A READ, AND A FAILED ONE IS NOT A PARTIAL RUN. `|| true` hid grep's exit 2, so a reader that could
# not count reported the run as partial - a statement about the run taken from an instrument that did not answer.
SELN=0; SELN_WHY=""
_sel_rc=0; SELN=$(printf '%s\n' $ROWS | grep -c .) || _sel_rc=$?
if [ "$_sel_rc" -gt 1 ]; then
  SELN=0; SELN_WHY="counting the selected rows failed (grep exit $_sel_rc), so the selection size is not known"
fi
if [ -n "$SELN_WHY" ]; then
  echo "rows: UNREAD - $SELN_WHY; this ledger is not a complete one and nothing downstream may read it as one" | tee -a "$OUT/rows-selected.txt"
  exit 2
elif [ "${SELN:-0}" -lt 5 ]; then
  echo "rows: PARTIAL RUN - $SELN of 5 cells selected ($ROWS); the others were NOT attempted and this ledger is not a complete one" | tee -a "$OUT/rows-selected.txt"
else
  echo "rows: complete run - all 5 cells selected" | tee -a "$OUT/rows-selected.txt"
fi
printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
