#!/usr/bin/env bash
# KeyPort parse-notice rows: an empty answer says which of three facts it is.
# Usage: parse_notice_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. The server answers an empty location list for more than one reason, and the app used to say
# "No definition found" for all of them: the symbol is not defined, the file does not parse, or the document was never
# given to the server. The app now has three sentences, and this script holds it to the one the tab's own diagnostics
# justify. "This file does not parse: line N: message" reports a fact the app knows from its own checker; it does not
# claim the server went silent because of it.
#
# WHAT IS MEASURED AND WHAT IS NOT. Measured on python-lsp-server 1.15.0 with jedi 0.19.2, the server the APK
# installs: typeDefinition on a blank line answers empty, in a file that parses and in a file that does not; and a uri
# the server was never sent answers empty with no error. NOT measured, and no longer claimed anywhere: that a syntax
# error makes the server answer nothing for the whole module. An earlier version of this header said that, from a probe
# that asked at a line the fixture did not have; asked at a line that exists, the same files answer normally. The rows
# below therefore do not depend on the server failing: they put the caret where an empty answer is certain, and judge
# only the sentence the app chooses.
#
# WHAT THE ROW MEASURES. Two facts, both from the app: the structured op= line (which method answered, and that it
# answered empty) and the status line's own text, read from the dump. Both are required, so a build that logs the right
# thing and says the wrong thing fails, and a build that says nothing fails.
#
# THE PRECONDITION IS THE APP'S OWN DIAGNOSTIC. The parse sentence needs the tab's diagnostics to have landed, so the
# row waits for the status bar to carry a problem count first and reports NO-SIGNAL if it never appears: the checker
# never ran, and the row cannot judge a sentence the app had no way to choose.
#
# THE CONTROL HAS A PROBLEM BUT NO PARSE ERROR. Its tab shows one undefined name, so the diagnostics are not empty;
# the same key on a blank line there must say "No type definition found" and must NOT say the file does not parse. A
# build that printed the parse sentence whenever anything was wrong fails here while the row above still passes.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="PARSE-NOTICE PARSE-NOTICE-CTRL"

APK=$1; OUT=${2:-parse-notice-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/text_attrs.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"
. "$(dirname "$0")/lib/expect.inc.sh"
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml pn-open.png pn-before.png pn-after.png pnctl-open.png pnctl-before.png pnctl-after.png"
stamp_provenance || true
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"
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
last_status_text() { texts "$1" | grep -iE 'does not parse|No answer|No definition found|No type definition found' | tail -1; }
problems_count() { texts "$1" | grep -o -m1 -E '[0-9]+ problems?' | head -1; }
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [right]=22 [left]=21 [home]=122 [enter]=66 [esc]=111 [f12]=142 [y]=53)

DIR=/sdcard/Documents/kpproj
# pnbad.py does not parse: line 4 opens a bracket that is never closed, which python's own compile() reports as
# "line 4: '(' was never closed". The caret goes on line 3, a blank line, where typeDefinition answers empty in a file
# that parses just as it does in this one - so the empty answer is certain and the sentence is the only variable.
printf 'class Thing:\n    pass\n\nx = (\n' > "$OUT/pnbad-orig.py"
# pnctl.py parses, carries one ordinary problem (an undefined name) and has a blank line 3 for the same certain empty
# answer, so what it tests is the sentence when the diagnostics say nothing about parsing.
printf 'value = 1\nprint(missing_thing)\n\nclass Thing:\n    pass\n' > "$OUT/pnctl-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/pnbad-orig.py" $DIR/pnbad.py >/dev/null
$ADB push "$OUT/pnctl-orig.py" $DIR/pnctl.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pnbad.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pnctl.py >/dev/null 2>&1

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
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== PARSE-NOTICE: pnbad.py, caret on the blank line 3, Ctrl+Shift+Y =====
tapt f '^ *pnbad\.py$'; sleep 6; shot pn-open
TABWHY=$(tab_is tabchk-pnbad pnbad.py 'x = (')
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pnbad.py: ${TABWHY} - so nothing below was measured"
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "3"; key enter; sleep 2
$ADB shell input keyevent ${K[home]}; sleep 1
shot pn-before
texts pn-before >/dev/null 2>&1
PN=$(problems_count pn-before)
if [ -z "$PN" ]; then
  WHY="the checker never reported a problem for a file that does not parse (no problem count in the status bar, dump: pn-before.xml), so the app had no diagnostic to choose the parse sentence from and this row measured nothing"
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
$ADB shell input keycombination $CTRL $SHIFT ${K[y]}; sleep 1     # Ctrl+Shift+Y: type definition
DEF=$(wait_log 'op=typedef result=empty' 25); W1=$?
shot pn-after
texts pn-after >/dev/null 2>&1
SAID=$(last_status_text pn-after)
OK1=0
[ "$W1" = 0 ] && printf '%s' "$SAID" | grep -qi 'does not parse' && printf '%s' "$SAID" | grep -qE 'line [0-9]+' && OK1=1
WHY=$(first_failure \
  "the app logged no empty type-definition answer (no 'op=typedef result=empty' line within 25 s), so the key reached no command or the server was never asked" "$([ "$W1" = 0 ] && echo 1 || echo 0)" \
  "the status line does not name the parse error (it reads '${SAID:-nothing}'), so a user is still told their symbol does not exist" "$(printf '%s' "$SAID" | grep -qi 'does not parse' && echo 1 || echo 0)" \
  "the status line names no line (it reads '${SAID:-nothing}'), so the sentence does not say where the file stops parsing" "$(printf '%s' "$SAID" | grep -qE 'line [0-9]+' && echo 1 || echo 0)")
res PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line: the app logged '$DEF' and the status line reads '$SAID' while the checker reports $PN" "$OK1" "the op=def result=empty line and the status line's own text${WHY:+; FIRST FAILURE: $WHY}; pn-open.png, pn-before.png, pn-after.png"

# ===== PARSE-NOTICE-CTRL: pnctl.py parses, has one ordinary problem, caret on its blank line 3 =====
tapt g '^ *pnctl\.py$'; sleep 6; shot pnctl-open
TABWHY=$(tab_is tabchk-pnctl pnctl.py 'print(missing_thing)')
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pnctl.py: ${TABWHY} - so nothing below was measured"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "3"; key enter; sleep 2
$ADB shell input keyevent ${K[home]}; sleep 1
shot pnctl-before
texts pnctl-before >/dev/null 2>&1
CT=$(problems_count pnctl-before)
$ADB shell input keycombination $CTRL $SHIFT ${K[y]}; sleep 1
DEF2=$(wait_log 'op=typedef result=empty' 25); W2=$?
shot pnctl-after
texts pnctl-after >/dev/null 2>&1
SAID2=$(last_status_text pnctl-after)
OK2=0
[ "$W2" = 0 ] && printf '%s' "$SAID2" | grep -qi 'No type definition found' && ! printf '%s' "$SAID2" | grep -qi 'does not parse' && OK2=1
WHY=$(first_failure \
  "the app logged no empty type-definition answer on the control either (no 'op=typedef result=empty' line within 25 s), so the control measured nothing" "$([ "$W2" = 0 ] && echo 1 || echo 0)" \
  "the status line does not say No type definition found (it reads '${SAID2:-nothing}') on a file that parses" "$(printf '%s' "$SAID2" | grep -qi 'No type definition found' && echo 1 || echo 0)" \
  "the status line claims the file does not parse (it reads '${SAID2:-nothing}') on a file that does, so the parse sentence is not tied to the diagnostics" "$(! printf '%s' "$SAID2" | grep -qi 'does not parse' && echo 1 || echo 0)")
res PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No type definition found: the app logged '$DEF2' and the status line reads '$SAID2' while the checker reports ${CT:-nothing}" "$OK2" "the op=def result=empty line and the status line's own text on the control${WHY:+; FIRST FAILURE: $WHY}; pnctl-open.png, pnctl-before.png, pnctl-after.png"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
