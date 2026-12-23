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

ROWS="SYMBOL-OPEN SYMBOL-CTRL"

APK=$1; OUT=${2:-symbol-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml sym-open.png sym-palette.png sym-jumped.png symctl-palette.png symctl-after.png"
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59; ALT=57
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status() { texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tap_text() { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  text_attrs_center "$OUT/$1.xml" "$2"; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }

# tab_is TAG NAME MARK [SECONDS]: the file this row is about to measure is the file on screen. Prints a sentence and
# returns 1 when it is not. A tap on a tree row is not proof that its file came to the front: a restored tab keeps its own
# name in the strip and its own text in the editor, so the caret would move inside the wrong file and every answer below
# would be about that file. The load-bearing half is the editor's own text - a string only the fixture carries, which no
# other file this project holds has, so the tab strip naming the file cannot satisfy it on its own.
#
# IT WAITS, BECAUSE ONE DUMP IS A RACE. The first version sampled the screen once, five seconds after the tap, and on
# f17aee25 it read a dump carrying every .py name in the tree and not app.py's own line - while the same run went on to
# rename at uri=.../app.py caret0=2:6, so the file had opened and the dump had caught the tab before its text was on
# screen. A guard that cannot tell "not yet" from "the wrong file" repeats the defect it exists to catch, one layer up, so
# this one polls for the mark and decides only when the deadline passes. On failure it prints the longest text the dump
# carries, which is the editor's own text: that is what says which file the row was actually looking at.
#
# The mark is grepped out of the raw dump, so it must carry no character the XML escapes: a quote arrives as &quot;.
tab_is() {
  local tag=$1 want=$2 mark=$3 secs=${4:-15} end names shown
  end=$(( $(date +%s) + secs ))
  while :; do
    texts "$tag" >/dev/null 2>&1
    grep -qF -- "$mark" "$OUT/$tag.xml" 2>/dev/null && return 0
    [ "$(date +%s)" -ge "$end" ] && break
    sleep 1.5
  done
  names=$(texts "$tag" 2>/dev/null | grep -oE '[A-Za-z0-9_.-]+\.py' | sort -u | paste -sd, -)
  shown=$(python3 - "$OUT/$tag.xml" <<'PYX'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    print(''); raise SystemExit
best = ''
for m in re.finditer(r' text="([^"]*)"', x):
    t = html.unescape(m.group(1))
    if len(t) > len(best):
        best = t
print(best.replace('\n', '\u23ce')[:120])
PYX
)
  if ! grep -qF "text=\"$want\"" "$OUT/$tag.xml" 2>/dev/null; then
    printf 'the tab for %s is not in the dump at all after %ss (the .py names it carries: %s)' "$want" "$secs" "${names:-none}"
    return 1
  fi
  printf 'the editor is not showing %s after %ss: no text carries %s, which only that file has; the longest text on screen reads "%s" (the .py names the dump carries: %s)' "$want" "$secs" "'$mark'" "${shown:-nothing}" "${names:-none}"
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
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [right]=22 [left]=21 [home]=122 [enter]=66 [esc]=111)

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

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

$ADB shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
$ADB shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1
AFG=$($ADB shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r' | grep -c 'MANAGE_EXTERNAL_STORAGE: allow')

OPENED=0
[ "$COLD" = 0 ] && for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 3; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 4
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
tapt f '^ *sym_a\.py$'; sleep 5; shot sym-open
TABWHY=$(tab_is tabchk-syma sym_a.py 'class Alpha:')
if [ -n "$TABWHY" ]; then
  WHY="the app never opened sym_a.py: ${TABWHY} - so nothing below was measured"
  resn SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name, from a file that is not the one on screen" "$WHY"
  resn SYMBOL-CTRL "a name the project does not define commits no row and opens no file" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "2"; key enter; sleep 2
$ADB shell input keyevent ${K[home]}; sleep 1
texts sym-open >/dev/null 2>&1
BEFORE=$(status sym-open)

# Ctrl+T: the palette, and the index build it starts.
$ADB shell input keycombination $CTRL ${K[t]}; sleep 1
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
res SYMBOL-OPEN "Ctrl+T lists the project's definitions and opens the one you name: from sym_a.py the app opened $OPENED_AT and the status bar reads '${LANDED:-nothing}' (expected Ln 1, Col 1); the index it searched was built from the tree and the app said so ($IDX)" "$OK1" "the symbols index line, the symbols open line with its path and line, and the status bar after it${WHY:+; FIRST FAILURE: $WHY}; sym-open.png, sym-palette.png, sym-jumped.png"

# ===== SYMBOL-CTRL =====
# A name the project does not define. Enter must commit no row, no open may be logged, and the caret must stay.
ctrl g; sleep 1
txt "3"; key enter; sleep 2
$ADB shell input keyevent ${K[home]}; sleep 1
texts symctl-before >/dev/null 2>&1
STAY=$(status symctl-before)
N0=$(opens)
$ADB shell input keycombination $CTRL ${K[t]}; sleep 2
txt "zzzznomatch"
shot symctl-palette
SHOWN=$(palette_shows symctl-palette "zzzznomatch"); SHOWOK=$?
key enter; sleep 2
$ADB shell input keyevent ${K[esc]}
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
res SYMBOL-CTRL "a name the project does not define commits no row and opens no file: with the palette showing the typed query on its own screen, Enter wrote '$NONE', the same session's earlier commit came from a list of ${POSOF:-?} ('${POSCOMMIT:-none}'), no symbols-open line was added (${N0:-?} before, ${N1:-?} after) and the status bar still reads '${AFTER:-nothing}' (was '${STAY:-nothing}')" "$OK2" "the palette's screen before the commit, the exact commit line for the unmatched query, the positive leg's commit line as the list it filtered from, and the open count either side${WHY:+; FIRST FAILURE: $WHY}; symctl-palette.png, symctl-after.png"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
