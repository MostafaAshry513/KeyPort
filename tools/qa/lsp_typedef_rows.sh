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
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="F14-TYPEDEF F14-TYPEDEF-CONTROL"

APK=$1; OUT=${2:-lsp-typedef-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the shared writer
. "$(dirname "$0")/lib/anr.inc.sh"         # crashed(): the windowed crash reader
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_center(): the quote-aware node reader
. "$(dirname "$0")/lib/provenance.inc.sh"  # stamp_provenance: the ledger names its build
. "$(dirname "$0")/lib/expect.inc.sh"      # first_failure(): named conditions, first failure reported
# The frames and dumps the cells below name. row_evidence_missing() reads any .xml/.png/.txt token in an evidence cell as
# a file this run must have written, so the list is the contract: a frame named and never taken reds the row.
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml tdcaret.xml tdjump.xml tdctlcaret.xml tdctlcaret2.xml f14-td-open.png f14-td-caret.png f14-td-jumped.png f14-tdc-caret.png f14-tdc-after.png"
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
# ready.inc.sh's col() asks the calling script for status(): the dump's own "Ln N, Col M". This driver reads the status
# bar through caret_is() below, but the helper it sources needs the name to exist, so it is defined here as it is in the
# other drivers rather than left to a library that does not define it.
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
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [right]=22 [left]=21 [home]=122 [enter]=66)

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
$ADB push "$OUT/td-orig.py" $DIR/td.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/td.py >/dev/null 2>&1

$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0; $ADB shell settings put global transition_animation_scale 0; $ADB shell settings put global animator_duration_scale 0
COLD=0
fresh || COLD=1
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

# The all-files grant, as setup and read back: fresh() starts the app on a cleared profile, which revokes
# MANAGE_EXTERNAL_STORAGE, and a build without it opens Settings' "All files access" page instead of the picker.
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
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== F14-TYPEDEF =====
# The caret goes to line 7, column 1: the 'g' of 'g = Greeter()'. Ctrl+Shift+Y asks for the type of what is there, and
# the answer this fixture has measured is the class's own range, 1:7.
tapt f '^ *td\.py$'; sleep 5; shot f14-td-open
TABWHY=$(tab_is tabchk-td td.py '# a comment line')
if [ -n "$TABWHY" ]; then
  WHY="the app never opened td.py: ${TABWHY} - so nothing below was measured"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "7"; key enter; sleep 3
$ADB shell input keyevent ${K[home]}; sleep 1
shot f14-td-caret
SELWHY=$(caret_is tdcaret "Ln 7, Col 1" "-")
if [ -n "$SELWHY" ]; then
  WHY="the caret is not on the instance this row asks about: ${SELWHY} - the walk needs Ln 7, Col 1 ('g = Greeter()'), so no type definition was requested and nothing below was measured"
  resn F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: an instance's class, in the same file" "$WHY"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keycombination $CTRL $SHIFT ${K[y]}; sleep 1     # Ctrl+Shift+Y: type definition (Y is 53)
TD=$(wait_log 'op=typedef result=ok' 25); W1=$?
shot f14-td-jumped
texts tdjump >/dev/null 2>&1
LANDED=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/tdjump.xml" 2>/dev/null | head -1)
OK1=0
[ "$W1" = 0 ] && printf '%s' "$TD" | grep -q 'word=g ' && printf '%s' "$TD" | grep -q 'at=1:7' && [ "$LANDED" = "Ln 1, Col 7" ] && OK1=1
WHY=$(first_failure \
  "the app logged no type definition at all (no 'op=typedef result=ok' line in logcat-full.txt within 25 s), so the key reached no command or the server never answered - nothing below was measured" "$([ "$W1" = 0 ] && echo 1 || echo 0)" \
  "the app asked about something other than 'g' (op=typedef: '${TD:-nothing}'), so the jump below is about another expression" "$(printf '%s' "$TD" | grep -q 'word=g ' && echo 1 || echo 0)" \
  "the answer was not the class at 1:7 (op=typedef detail: '${TD:-nothing}') - the server measured the class Greeter's own range for this position" "$(printf '%s' "$TD" | grep -q 'at=1:7' && echo 1 || echo 0)" \
  "the caret did not land on the class (status bar after the jump: '${LANDED:-nothing}', expected 'Ln 1, Col 7'), so the answer was logged and not applied" "$([ "$LANDED" = "Ln 1, Col 7" ] && echo 1 || echo 0)")
res F14-TYPEDEF "Ctrl+Shift+Y jumps to the type of the expression under the caret: with the caret on 'g' in 'g = Greeter()' the app logged a type definition for that word ($TD) and the status bar reads '${LANDED:-nothing}' afterwards (expected Ln 1, Col 7 - the class's own line)" "$OK1" "the op=typedef line with its word and its at= target, and the status bar after the jump${WHY:+; FIRST FAILURE: $WHY}; f14-td-open.png, f14-td-caret.png, f14-td-jumped.png"

# ===== F14-TYPEDEF-CONTROL =====
# The blank line 5. The server answers no locations there (measured), so the command must log empty and must NOT move
# the caret: a build that jumped somewhere on every keypress, or that never asked and moved the caret to line 1, fails
# here while the row above still passes. That is the difference between "the jump works" and "the jump is an answer".
ctrl g; sleep 1
txt "5"; key enter; sleep 3
$ADB shell input keyevent ${K[home]}; sleep 1
shot f14-tdc-caret
CSELWHY=$(caret_is tdctlcaret "Ln 5, Col 1" "-")
if [ -n "$CSELWHY" ]; then
  WHY="the caret is not on the blank line this control needs: ${CSELWHY} - the walk needs Ln 5, Col 1, so no type definition was requested and this control measured nothing"
  resn F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere and leaves the caret where it was" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keycombination $CTRL $SHIFT ${K[y]}; sleep 1
TE=$(wait_log 'op=typedef result=empty' 25); W2=$?
shot f14-tdc-after
texts tdctlcaret2 >/dev/null 2>&1
STAYED=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/tdctlcaret2.xml" 2>/dev/null | head -1)
OK2=0
[ "$W2" = 0 ] && [ "$STAYED" = "Ln 5, Col 1" ] && OK2=1
WHY=$(first_failure \
  "the app logged no empty type definition at all (no 'op=typedef result=empty' line within 25 s), so this control cannot say what an unanswered request does - UNMEASURED, not passing" "$([ "$W2" = 0 ] && echo 1 || echo 0)" \
  "the caret moved on an answer that carries no location (status bar: '${STAYED:-nothing}', expected 'Ln 5, Col 1'), so a jump is not tied to an answer" "$([ "$STAYED" = "Ln 5, Col 1" ] && echo 1 || echo 0)")
res F14-TYPEDEF-CONTROL "a position the server answers nothing for jumps nowhere: on the blank line 5 the app logged the empty answer ($TE) and the status bar still reads '${STAYED:-nothing}' (expected Ln 5, Col 1), so the jump in the row above is an answer and not a keypress that always moves the caret" "$OK2" "the op=typedef result=empty line and the status bar after it${WHY:+; FIRST FAILURE: $WHY}; f14-tdc-caret.png, f14-tdc-after.png"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
