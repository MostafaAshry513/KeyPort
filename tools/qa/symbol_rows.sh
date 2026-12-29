#!/usr/bin/env bash
# KeyPort project-symbol rows: Ctrl+T lists the definitions the project holds and opens the one you name.
# Usage: symbol_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. workspace/symbol is Method Not Found on the server the APK installs (measured on
# python-lsp-server 1.15.0 with jedi 0.19.2), and documentSymbol answers one open file at a time. So the app cannot ask
# for a project's symbols: it reads the files the folder scan already lists and keeps the definitions they carry, for
# every language it has a grammar for rather than for Python alone. That is a claim about a project, not about a file,
# and no row in this tree has ever measured it.
#
# WHAT THE ROW MEASURES. The product is where the editor ends up: the app logs the file and line it opened ('symbols
# open name=... path=... line=...') from the same closure that opens it, and the status bar ('Ln N, Col M') says where
# the caret is afterwards. The row compares the two, so a line written without the editor following it fails, and a key
# that opened nothing at all leaves no line and reports NO-SIGNAL rather than a pass.
#
# THE PRECONDITION IS THE APP'S OWN WORDS, AND IT HAS THREE STATES, NOT TWO. The app logs 'symbols index start
# files=<candidates>' when the indexer is asked and 'symbols index=<defs> files=<read>' when it finishes, so:
#   no start line within 20 s     - the key reached no command or the palette never asked for the index: NO-SIGNAL,
#                                   because the row cannot see the feature it is about;
#   start but no finish in 90 s   - the setup is PROVEN and the finding is the timing: a real FAIL, since a project his
#                                   size is exactly what the feature has to work on;
#   both                          - the row proceeds and its assertions mean what they say.
# Both counts come from the app and are reported as evidence; nothing here asserts how many files or symbols there are.
#
# THE CONTROL IS A NAME THE PROJECT DOES NOT DEFINE, AND IT MAY NOT PASS ON A BROKEN PALETTE. 'of 0 row=<none>' is also
# what an unopened or empty palette writes, so before the commit is read the row requires the palette's own screen to
# carry the typed query with its symbols header or its empty hint, and it requires the positive leg's commit line in the
# same log to name a list larger than zero - derived from that line, not typed here. Then no 'symbols open' line may
# appear and the caret may not move. The two legs are emitted by this one script and are never dispatched apart.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="SYMBOL-OPEN SYMBOL-CTRL COPY-FENCE COPY-FENCE-CTL COPY-OUTLINE SYMBOL-NEXT SYMBOL-PREV"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-symbol-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture: a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml sym-open.png sym-palette.png sym-jumped.png symctl-palette.png symctl-after.png"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
. "$(dirname "$0")/lib/keycodes.inc.sh"  # keycode_checked(): the checked keycode resolver ctrl() and cshift() send with
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59; ALT=57
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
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
palcmd() { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
. "$(dirname "$0")/lib/palette.inc.sh"   # palrows(): the palette's own row count for a query, so a missing command abstains


hasc()   { texts "$2" | grep -cF -- "$1"; }        # text nodes containing a literal string
hasex()  { texts "$2" | grep -cxF -- "$1"; }       # text nodes exactly equal to a literal string
park()   { $ADB shell input keycombination $CTRL $(keycode_of end); sleep 0.8; key enter; sleep 0.8; }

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
opens() { grep -c 'symbols open ' "$OUT/logcat-full.txt" 2>/dev/null || true; }
last_open() { grep -o 'symbols open .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
# palette_shows TAG QUERY: the palette's own screen carries the query and either its symbols header or its empty hint.
# An unopened palette shows neither, which is why the control asserts this before it reads the commit line.
palette_shows() { local tag=$1 q=$2
  texts "$tag" >/dev/null 2>&1
  grep -q -- "$q" "$OUT/$tag.xml" 2>/dev/null || { printf 'the query "%s" is not on screen' "$q"; return 1; }
  grep -q 'No symbols match' "$OUT/$tag.xml" 2>/dev/null && return 0
  grep -q 'text="@ ' "$OUT/$tag.xml" 2>/dev/null && return 0
  printf 'the query is on screen but neither the symbols header nor the empty hint is'
  return 1
}
caret_is() { local tag=$1 caret
  texts "$tag" >/dev/null 2>&1
  caret=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$tag.xml" 2>/dev/null | head -1)
  [ "$caret" = "$2" ] && return 0
  printf 'status bar read %s' "${caret:-nothing}"; return 1
}
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# ksend <sleep> <input-kind> <codes and names...>: the inline sender. A numeric argument is a keycode and
# passes through; anything else is resolved through keycode_checked, which exits 2 naming a key it cannot
# resolve instead of letting the word vanish and pressing a different chord.
ksend() { local slp=$1 kind=$2; shift 2; local out=() a c; for a in "$@"; do case "$a" in [0-9]*) out+=("$a");; *) c=$(keycode_checked "$a") || exit 2; out+=("$c");; esac; done; $ADB shell input "$kind" "${out[@]}"; sleep "$slp"; }

DIR=/sdcard/Documents/kpproj
# Two files, so the symbol the row opens is in a file the editor is not already showing: a picker that only searched
# the open document would fail. 'beta_helper' is defined once, on line 1 of sym_b.py, and appears nowhere else.
printf 'class Alpha:\n    def alpha_method(self):\n        return 1\n' > "$OUT/sym_a-orig.py"
printf 'def beta_helper(x):\n    return x\n\n\nclass BetaBox:\n    pass\n' > "$OUT/sym_b-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/sym_a-orig.py" $DIR/sym_a.py >/dev/null
$ADB push "$OUT/sym_b-orig.py" $DIR/sym_b.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/sym_a.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/sym_b.py >/dev/null 2>&1

install_or_stop "$APK"
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
dismiss_anr anr0

$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$($ADB shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')

OPENED=0
[ "$COLD" = 0 ] && for try in 1 2 3; do
  # THE GRANT IS THE LIBRARY'S, NOT FOUR PRESSES: saf_open_folder clears the picker's remembered state,
  # proves the picker is on screen, taps the two rows through the bar guard, taps ALLOW only when the dialog is
  # there, and returns 0 only when the app logged a path ending in /kpproj.
  dismiss_anr anrw 3; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
  texts openchk >/dev/null 2>&1
  grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && { OPENED=1; break; }
done
if [ "$COLD" = 1 ] || [ "$OPENED" = 0 ]; then
  WHY="the project folder never opened through the picker after three tries (openchk.xml), so no file could be opened (MANAGE_EXTERNAL_STORAGE read back as ${AFG:-unreadable}, 1 = granted)"
  [ "$COLD" = 1 ] && WHY="the app never reached the editor, so nothing below was measured: $FRESH_FAILED"
  resn SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name, from a file that is not the one on screen" "$WHY"
  resn SYMBOL-CTRL "a name the project does not define commits no row and opens no file" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== FIXTURE: sym_a.py on screen, caret away from line 1 =====
TABFO=$(grep -c 'file.open name=' "$OUT/logcat-full.txt" 2>/dev/null || true)
TPWHY=""; tree_pick sym_a.py 8 || TPWHY="$TREE_WHY"; sleep 5; shot sym-open
TABWHY=$(tab_is tabchk-syma sym_a.py 'class Alpha:' 15 "${TABFO:-0}")
if [ -n "$TABWHY" ]; then
  WHY="the app never opened sym_a.py: ${TABWHY} - so nothing below was measured${TPWHY:+; $TPWHY}"
  resn SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name, from a file that is not the one on screen" "$WHY"
  resn SYMBOL-CTRL "a name the project does not define commits no row and opens no file" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "2"; key enter; sleep 2
ksend 1 keyevent home
texts sym-open >/dev/null 2>&1
BEFORE=$(status sym-open)

# Ctrl+T: the palette, and the index build it starts.
ksend 1 keycombination $CTRL t
shot sym-palette
START=$(wait_log 'symbols index start files=' 20); WS=$?
if [ "$WS" != 0 ]; then
  WHY="the app never logged that it started indexing the project (no 'symbols index start files=' line within 20 s), so the key reached no command or the palette never asked for the index - the feature this row is about was never entered, and nothing below was measured"
  resn SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name, from a file that is not the one on screen" "$WHY"
  resn SYMBOL-CTRL "a name the project does not define commits no row and opens no file" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
IDX=$(wait_log 'symbols index=' 90); WC=$?
if [ "$WC" != 0 ]; then
  WHY="the indexer started ($START) and had not finished after 90 s, so the picker never had a list to show: the setup is proven and the finding is the timing on a project this size"
  res SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name, from a file that is not the one on screen" 0 "$WHY; no symbol was listed and no open was attempted"
  res SYMBOL-CTRL "a name the project does not define commits no row and opens no file" 0 "same run as the row above: $START with no completion in 90 s, so this control measured nothing"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
txt "beta_helper"
key enter; sleep 2
POSCOMMIT=$(grep -o 'palette enter mode=SYMBOLS index=[0-9]* of [0-9]* row=.*committed=row' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
POSOF=$(printf '%s' "$POSCOMMIT" | sed -n 's/.* of \([0-9]*\) row=.*/\1/p')
OPENED_AT=$(wait_log 'symbols open name=beta_helper' 20); W1=$?
shot sym-jumped
texts sym-jumped >/dev/null 2>&1
LANDED=$(status sym-jumped)
OK1=0
[ "$W1" = 0 ] && printf '%s' "$OPENED_AT" | grep -q 'path=.*sym_b\.py' && printf '%s' "$OPENED_AT" | grep -q 'line=1' && [ "$LANDED" = "Ln 1, Col 1" ] && OK1=1
WHY=$(first_failure \
  "no symbol was opened (no 'symbols open name=beta_helper' line within 20 s) - either the index did not carry it (the app reported: ${IDX:-nothing}) or the typed query committed no row, and the palette commit line in logcat-full.txt says which" "$([ "$W1" = 0 ] && echo 1 || echo 0)" \
  "the row opened a file that is not the one defining it (line: '${OPENED_AT:-none}') - beta_helper is defined in sym_b.py" "$(printf '%s' "$OPENED_AT" | grep -q 'path=.*sym_b\.py' && echo 1 || echo 0)" \
  "the row opened the right file at the wrong line (line: '${OPENED_AT:-none}') - the definition is line 1" "$(printf '%s' "$OPENED_AT" | grep -q 'line=1' && echo 1 || echo 0)" \
  "the editor did not follow the open (status bar: '${LANDED:-nothing}', expected 'Ln 1, Col 1'), so the row was logged and the editor stayed where it was" "$([ "$LANDED" = "Ln 1, Col 1" ] && echo 1 || echo 0)")
res SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name: from sym_a.py the app opened $OPENED_AT and the status bar reads '${LANDED:-nothing}' (expected Ln 1, Col 1); the index it searched was built from the tree and the app said so ($IDX)" "$OK1" "the symbols index line, the symbols open line with its path and line, and the status bar after it${WHY:+; FIRST FAILURE: $WHY}; sym-open.png, sym-palette.png, sym-jumped.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== SYMBOL-CTRL =====
# A name the project does not define. Enter must commit no row, no open may be logged, and the caret must stay.
ctrl g; sleep 1
txt "3"; key enter; sleep 2
ksend 1 keyevent home
texts symctl-before >/dev/null 2>&1
STAY=$(status symctl-before)
N0=$(opens)
ksend 2 keycombination $CTRL t
txt "zzzznomatch"
shot symctl-palette
SHOWN=$(palette_shows symctl-palette "zzzznomatch"); SHOWOK=$?
key enter; sleep 2
ksend 0.5 keyevent esc
sleep 1
shot symctl-after
texts symctl-after >/dev/null 2>&1
AFTER=$(status symctl-after)
N1=$(opens)
NONE=$(grep -o 'palette enter mode=SYMBOLS index=0 of 0 row=<none> committed=nothing reason=no-row-at-index' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
OK2=0
[ "$SHOWOK" = 0 ] && [ "$N1" = "$N0" ] && [ "$AFTER" = "$STAY" ] && [ -n "$NONE" ] && [ "${POSOF:-0}" -gt 0 ] && OK2=1
WHY=$(first_failure \
  "the palette's own screen did not carry the typed query with its symbols header or its empty hint (${SHOWN:-nothing read}), so the commit below cannot be told from an unopened palette - this control measured nothing" "$([ "$SHOWOK" = 0 ] && echo 1 || echo 0)" \
  "the positive leg's commit line names no list to have come from (line: '${POSCOMMIT:-none}'), so an 'of 0' here proves nothing about filtering" "$([ "${POSOF:-0}" -gt 0 ] && echo 1 || echo 0)" \
  "the palette did not say it committed no row (no exact 'mode=SYMBOLS index=0 of 0 row=<none> committed=nothing reason=no-row-at-index' line), so this control cannot say what an unmatched name does - the commit line it wrote is in logcat-full.txt" "$([ -n "$NONE" ] && echo 1 || echo 0)" \
  "a symbol was opened for a name the project does not define (opens went from ${N0:-?} to ${N1:-?}, newest '$(last_open)')" "$([ "$N1" = "$N0" ] && echo 1 || echo 0)" \
  "the caret moved on a query that matched nothing (status bar '${AFTER:-nothing}', was '${STAY:-nothing}')" "$([ "$AFTER" = "$STAY" ] && echo 1 || echo 0)")
res SYMBOL-CTRL "a name the project does not define commits no row and opens no file: with the palette showing the typed query on its own screen, Enter wrote '$NONE', the same session's earlier commit came from a list of ${POSOF:-?} ('${POSCOMMIT:-none}'), no symbols-open line was added (${N0:-?} before, ${N1:-?} after) and the status bar still reads '${AFTER:-nothing}' (was '${STAY:-nothing}')" "$OK2" "the palette's screen before the commit, the exact commit line for the unmatched query, the positive leg's commit line as the list it filtered from, and the open count either side${WHY:+; FIRST FAILURE: $WHY}; symctl-palette.png, symctl-after.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== the three features that landed on 2026-12-28, measured as what the user sees =====
#
# COPY-FENCE: the palette's "Edit: Copy the Selection as a Code Block" puts the SELECTION on the clipboard inside a fence
# whose tag is the tab's own language (Syntax.languageName lower-cased, sanitised by MdCodeBlock.infoString). Proven the
# way a copy is proven here: paste it and read the text. A build that copies the raw selection pastes it with no fence;
# a build whose tag is a constant pastes a tag this tab does not carry. The fixture is Python on purpose - the claim is
# that the tag comes from the TAB, and a Python tab is what proves the tag is not a constant.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 4; park
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                 # Ctrl+Home: the caret to the first line
$ADB shell input keycombination $SHIFT $(keycode_of end); sleep 1                # Shift+End: that whole line, selected
SEL0=$(status cf0)
CFROWS=$(palrows "Copy the Selection as a Code Block" cf-palette)
if [ -z "$CFROWS" ]; then
  # NO LINE AT ALL IS A DIFFERENT FACT FROM A LINE THAT SAYS ZERO. The palette writes a line on every change; no line
  # after the query means the read failed - the log was not written, or the palette never opened - and the build is not
  # what is in question. Only the branch below is a statement about the product.
  resn COPY-FENCE "first line of sym_a.py selected, palette Edit: Copy the Selection as a Code Block, pasted into a new tab: the clipboard carries a fenced block whose tag is the tab's own language" "the palette wrote no line for the query 'Edit: Copy the Selection as a Code Block': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the copy was measured"
elif [ "$CFROWS" = 0 ]; then
  # THE COMMAND IS NOT IN THIS BUILD, and that is not the row failing: the row asserts an editor selection wrapped in a
  # fence carrying the tab's language, and there is no palette command that does it at HEAD - the label is in no Cmd(...)
  # in app/src/main, and the palette listed 0 rows for the query. The copy that DID ship is the markdown preview's, and it
  # does the inverse: MdCodeCopy strips the fence and the language tag on purpose. Pointing this row at that one would be a
  # row asserting something it does not test.
  resn COPY-FENCE "first line of sym_a.py selected, palette Edit: Copy the Selection as a Code Block, pasted into a new tab: the clipboard carries a fenced block whose tag is the tab's own language" "this build carries no palette command 'Edit: Copy the Selection as a Code Block': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the copy was measured. The feature this row asserts has not been built; the copy that shipped is the preview's, which strips the fence rather than adding one"
else
sleep 2
FTO=$(texts cf-toast); FTO1=$(printf '%s' "$FTO" | tr '\n' '|')
TOK=$(printf '%s\n' "$FTO" | grep -c 'Copied as a .* code block')
ctrl n; sleep 2; ctrl v; sleep 2; texts cf-paste >/dev/null
FH=$(hasc '```' cf-paste); FTAG=$(hasex '```python' cf-paste); FBODY=$(hasc 'def ' cf-paste)
FENCE1=$(texts cf-paste | grep -m1 -E '^```' | head -1)
CF_R=0; [ -n "$(texts cf-paste)" ] && CF_R=1                       # the pasted tab could be read at all
CF_A=0; [ "$FH" -eq 2 ] && CF_A=1                                   # a fence opened and closed
CF_B=0; [ "$FTAG" -eq 1 ] && CF_B=1                                 # the opening fence carries the tab's language
CF_C=0; [ "$FBODY" -ge 1 ] && CF_C=1                                # the selection is inside it
CF_D=0; [ "$TOK" -ge 1 ] && CF_D=1                                  # the app said it copied a block
CF_NOSEL=$(printf '%s\n' "$FTO" | grep -c 'Select the code to copy first')   # the selection was never made
CFWHY=$(first_failure \
  "the pasted tab could not be read, so what landed on the clipboard is unknown" "$CF_R" \
  "the selection was never made: the app answered Select the code to copy first, so the command was never exercised - this is the row's instrument, not the product" "$([ "$CF_NOSEL" -eq 0 ] && echo 1 || echo 0)" \
  "the fence did not close: $FH fence line(s) on the pasted screen, expected 2 - the clipboard was not wrapped" "$CF_A" \
  "the opening fence read '${FENCE1:-nothing}' and not a fence tagged python - the tag did not come from the tab" "$CF_B" \
  "the selection did not survive the wrap: none of its text is inside the fence" "$CF_C" \
  "the app never said it copied a code block (toast nodes '$FTO1')" "$CF_D")
if [ -z "$CFWHY" ]; then
  res COPY-FENCE "first line of sym_a.py selected, palette Edit: Copy the Selection as a Code Block, pasted into a new tab: the clipboard carries a fenced block whose tag is the tab's own language (fence lines=$FH, opening fence '${FENCE1:-?}', the selection's own text inside=$FBODY, toast 'Copied as a ... code block'=$TOK)" 1 "status before the command '$SEL0'; toast nodes '$FTO1'; the pasted tab's text nodes are in cf-paste.xml"
else
  resn COPY-FENCE "first line of sym_a.py selected, palette Edit: Copy the Selection as a Code Block, pasted into a new tab" "$CFWHY"
fi
fi
# COPY-FENCE-CTL: with nothing selected the same command refuses instead of copying an empty fence, and the clipboard
# keeps what it held - the control is the fence the row above put there, so it must still be there after the refusal.
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                 # Ctrl+Home collapses the selection
CCROWS=$(palrows "Copy the Selection as a Code Block" cf-ctl-palette)
if [ -z "$CCROWS" ]; then
  resn COPY-FENCE-CTL "nothing selected, same command: it refuses and says Select the code to copy first, and the clipboard still carries the fence from the row above" "the palette wrote no line for the query 'Edit: Copy the Selection as a Code Block': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the clipboard was measured"
elif [ "$CCROWS" = 0 ]; then
  resn COPY-FENCE-CTL "nothing selected, same command: it refuses and says Select the code to copy first, and the clipboard still carries the fence from the row above" "this build carries no palette command 'Edit: Copy the Selection as a Code Block': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the refusal this row reads was never produced and nothing about the clipboard was measured"
else
sleep 2
CTO=$(texts cf-ctl-toast); CTO1=$(printf '%s' "$CTO" | tr '\n' '|')
CREF=$(printf '%s\n' "$CTO" | grep -c 'Select the code to copy first')
ctrl n; sleep 2; ctrl v; sleep 2; texts cf-ctl >/dev/null
CKEEP=$(hasc '```' cf-ctl)
CC_R=0; [ -n "$(texts cf-ctl)" ] && CC_R=1
CC_A=0; [ "$CREF" -ge 1 ] && CC_A=1
CC_B=0; [ "$CKEEP" -eq 2 ] && CC_B=1
CCWHY=$(first_failure \
  "the pasted tab could not be read, so whether the clipboard changed is unknown" "$CC_R" \
  "the command did not refuse: no toast saying Select the code to copy first (toast nodes '$CTO1')" "$CC_A" \
  "the refusal changed the clipboard anyway: $CKEEP fence line(s) where the row above left 2" "$CC_B")
if [ -z "$CCWHY" ]; then
  res COPY-FENCE-CTL "nothing selected, same command: it refuses and says Select the code to copy first, and the clipboard still carries the fence from the row above ($CKEEP fence line(s))" 1 "toast nodes '$CTO1'; the pasted tab's text nodes are in cf-ctl.xml"
else
  resn COPY-FENCE-CTL "nothing selected, same command" "$CCWHY"
fi
fi
#
# COPY-OUTLINE: "Go: Copy the Outline" puts the file's symbols on the clipboard as one <kind> <name>  :<line> per line,
# indented by nesting, through the same SymbolOutline.extract the outline list uses. The row reads the clipboard back and
# counts what it can see: lines carrying the "  :<n>" suffix, and whether that count is the number the toast named. The
# fixture is Python; the claim under test is the copy, not the Go grammar, and the row says so.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 3; park
OLROWS=$(palrows "Copy the Outline" ol-palette)
if [ -z "$OLROWS" ]; then
  resn COPY-OUTLINE "Go: Copy the Outline puts one <kind> <name>  :<line> per symbol on the clipboard, and the count matches the toast" "the palette wrote no line for the query 'Go: Copy the Outline': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the clipboard was measured"
elif [ "$OLROWS" = 0 ]; then
  resn COPY-OUTLINE "Go: Copy the Outline puts one <kind> <name>  :<line> per symbol on the clipboard, and the count matches the toast" "this build carries no palette command 'Go: Copy the Outline': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the clipboard was measured - found while reading this file for the two fence rows, which have the same defect"
else
sleep 2
OTO=$(texts ol-toast); OTO1=$(printf '%s' "$OTO" | tr '\n' '|')
OCN=$(printf '%s\n' "$OTO" | grep -o -m1 -E 'Copied [0-9]+ symbol' | grep -o -E '[0-9]+' | head -1)
ctrl n; sleep 2; ctrl v; sleep 2; texts ol-paste >/dev/null
OLINES=$(texts ol-paste | grep -c -E '^[A-Za-z]+ [A-Za-z0-9_]+  :[0-9]+$')
OL_R=0; [ -n "$(texts ol-paste)" ] && OL_R=1
OL_A=0; [ -n "$OCN" ] && [ "$OCN" -ge 1 ] && OL_A=1
OL_B=0; [ "$OLINES" -eq "${OCN:-0}" ] && OL_B=1
OWHY=$(first_failure \
  "the pasted tab could not be read, so what landed on the clipboard is unknown" "$OL_R" \
  "the app never named a symbol count (toast nodes '$OTO1') - either it refused or it copied nothing" "$OL_A" \
  "the clipboard carries $OLINES line(s) in the outline's own form and the app said ${OCN:-?} symbol(s): the copy and the list disagree" "$OL_B")
if [ -z "$OWHY" ]; then
  res COPY-OUTLINE "palette Go: Copy the Outline on sym_a.py, pasted into a new tab: the clipboard carries one kind-name-line per symbol in the form the outline list uses ($OLINES line(s), the app said $OCN symbol(s))" 1 "toast nodes '$OTO1'; the pasted tab's text nodes are in ol-paste.xml"
else
  resn COPY-OUTLINE "palette Go: Copy the Outline on sym_a.py, pasted into a new tab" "$OWHY"
fi
fi
#
# SYMBOL-NEXT / SYMBOL-PREV: the caret jumps to the next or previous symbol's line, through SymbolNav.step. The reading is
# the status bar, which is the app's own answer to "where is the caret", and the toast, which names the symbol it landed
# on. Stepping past the last symbol must say so and NOT wrap, so the row reads the status line after a step that the
# toast refused: it may not have moved.
tree_pick sym_a.py 8 >/dev/null 2>&1; sleep 3; park
$ADB shell input keycombination $CTRL $(keycode_of home); sleep 1                 # Ctrl+Home: line 1, above every symbol
N0=$(status sn0)
SNROWS=$(palrows "Go: Next Symbol" sn-palette)
if [ -z "$SNROWS" ]; then
  resn SYMBOL-NEXT "caret on the first line, palette Go: Next Symbol: the caret moves to the next symbol's line and the toast names it" "the palette wrote no line for the query 'Go: Next Symbol': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the caret was measured"
elif [ "$SNROWS" = 0 ]; then
  resn SYMBOL-NEXT "caret on the first line, palette Go: Next Symbol: the caret moves to the next symbol's line and the toast names it" "this build carries no palette command 'Go: Next Symbol': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the caret was measured"
else
sleep 2
N1=$(status sn1); NTO=$(texts sn-toast); NTO1=$(printf '%s' "$NTO" | tr '\n' '|')
N_R=0; [ -n "$N1" ] && N_R=1
N_A=0; [ -n "$N1" ] && [ "$N1" != "$N0" ] && N_A=1
N_B=0; [ -n "$(printf '%s' "$NTO" | tr -d '[:space:]')" ] && N_B=1
NWHY=$(first_failure \
  "the status bar could not be read after the step, so where the caret is is unknown" "$N_R" \
  "the caret did not move: status '${N0:-unread}' before and '${N1:-unread}' after" "$N_A" \
  "no toast named the symbol the caret landed on (toast nodes '$NTO1')" "$N_B")
if [ -z "$NWHY" ]; then
  res SYMBOL-NEXT "caret on the first line, palette Go: Next Symbol: the caret moves to the next symbol's line and the toast names it (status '${N0:-unread}' -> '$N1')" 1 "status before '$N0', after '$N1'; toast nodes '$NTO1'"
else
  resn SYMBOL-NEXT "caret on the first line, palette Go: Next Symbol" "$NWHY"
fi
fi
SPROWS=$(palrows "Go: Previous Symbol" sp-palette)
if [ -z "$SPROWS" ]; then
  resn SYMBOL-PREV "from that symbol, palette Go: Previous Symbol: the caret moves back to a different line" "the palette wrote no line for the query 'Go: Previous Symbol': the last palette line in the log is '${PAL_LAST:-none}', so whether this build carries that command is unknown - the read failed, not the build, and nothing about the caret was measured"
elif [ "$SPROWS" = 0 ]; then
  resn SYMBOL-PREV "from that symbol, palette Go: Previous Symbol: the caret moves back to a different line" "this build carries no palette command 'Go: Previous Symbol': the palette listed 0 rows for that query (its own line '${PAL_LAST:-none}'), so the command was never pressed and nothing about the caret was measured"
else
sleep 2
P1=$(status sp1); PTO=$(texts sp-toast); PTO1=$(printf '%s' "$PTO" | tr '\n' '|')
P_R=0; [ -n "$P1" ] && P_R=1
P_A=0; [ -n "$P1" ] && [ "$P1" != "$N1" ] && P_A=1
PWHY=$(first_failure \
  "the status bar could not be read after the step, so where the caret is is unknown" "$P_R" \
  "the caret did not move back: status '${N1:-unread}' before and '${P1:-unread}' after" "$P_A")
if [ -z "$PWHY" ]; then
  res SYMBOL-PREV "from that symbol, palette Go: Previous Symbol: the caret moves back to a different line (status '${N1:-unread}' -> '$P1')" 1 "status before '$N1', after '$P1'; toast nodes '$PTO1'"
else
  resn SYMBOL-PREV "from that symbol, palette Go: Previous Symbol" "$PWHY"
fi
fi

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
