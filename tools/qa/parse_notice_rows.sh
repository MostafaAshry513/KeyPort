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

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-parse-notice-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture: a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/text_attrs.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"
. "$(dirname "$0")/lib/expect.inc.sh"
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml pn-open.png pn-before.png pn-after.png pnctl-open.png pnctl-before.png pnctl-after.png"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"
. "$(dirname "$0")/lib/keycodes.inc.sh"  # keycode_checked(): the checked keycode resolver ctrl() and cshift() send with
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!

CTRL=113; SHIFT=59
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
last_status_text() { texts "$1" | grep -iE 'does not parse|No answer|No definition found|No type definition found' | tail -1; }
problems_count() { texts "$1" | grep -o -m1 -E '[0-9]+ problems?' | head -1; }
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# ksend <sleep> <input-kind> <codes and names...>: the inline sender. A numeric argument is a keycode and
# passes through; anything else is resolved through keycode_checked, which exits 2 naming a key it cannot
# resolve instead of letting the word vanish and pressing a different chord.
ksend() { local slp=$1 kind=$2; shift 2; local out=() a c; for a in "$@"; do case "$a" in [0-9]*) out+=("$a");; *) c=$(keycode_checked "$a") || exit 2; out+=("$c");; esac; done; $ADB shell input "$kind" "${out[@]}"; sleep "$slp"; }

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
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== PARSE-NOTICE: pnbad.py, caret on the blank line 3, Ctrl+Shift+Y =====
# THE COUNT AND THE READ ARE TWO ANSWERS. logcount returns 2 when logcat-full.txt cannot be read, and a count of 0 is
# a reading rather than a failure, so a capture nobody could read does not arrive here as a zero the tab check accepts.
TABFO=$(logcount 'file.open name=' "$OUT/logcat-full.txt"); TABFO_RC=$?
TP1=""; tree_pick pnbad.py 8 || TP1="$TREE_WHY"; sleep 6; shot pn-open
if [ "$TABFO_RC" = 2 ]; then
  TABWHY="logcat-full.txt could not be read by the tab count this row compares (logcount status 2), so whether pnbad.py opened is not measured"
else
  TABWHY=$(tab_is tabchk-pnbad pnbad.py 'x = (' 15 "${TABFO:-0}")
fi
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pnbad.py: ${TABWHY} - so nothing below was measured${TP1:+; $TP1}"
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "3"; key enter; sleep 2
ksend 1 keyevent home
shot pn-before
texts pn-before >/dev/null 2>&1
PN=$(problems_count pn-before)
if [ -z "$PN" ]; then
  WHY="the checker never reported a problem for a file that does not parse (no problem count in the status bar, dump: pn-before.xml), so the app had no diagnostic to choose the parse sentence from and this row measured nothing"
  resn PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line instead of claiming the symbol does not exist" "$WHY"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ksend 1 keycombination $CTRL $SHIFT y   #Ctrl+Shift+Y: type definition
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
res PARSE-NOTICE "an empty type-definition answer on a file that does not parse names the parse error and its line: the app logged '$DEF' and the status line reads '$SAID' while the checker reports $PN" "$OK1" "the op=def result=empty line and the status line's own text${WHY:+; FIRST FAILURE: $WHY}; pn-open.png, pn-before.png, pn-after.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== PARSE-NOTICE-CTRL: pnctl.py parses, has one ordinary problem, caret on its blank line 3 =====
TABFO=$(logcount 'file.open name=' "$OUT/logcat-full.txt"); TABFO_RC=$?
TP2=""; tree_pick pnctl.py 8 || TP2="$TREE_WHY"; sleep 6; shot pnctl-open
if [ "$TABFO_RC" = 2 ]; then
  TABWHY="logcat-full.txt could not be read by the tab count this row compares (logcount status 2), so whether pnctl.py opened is not measured"
else
  TABWHY=$(tab_is tabchk-pnctl pnctl.py 'print(missing_thing)' 15 "${TABFO:-0}")
fi
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pnctl.py: ${TABWHY} - so nothing below was measured${TP2:+; $TP2}"
  resn PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No definition found" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "3"; key enter; sleep 2
ksend 1 keyevent home
shot pnctl-before
texts pnctl-before >/dev/null 2>&1
CT=$(problems_count pnctl-before)
ksend 1 keycombination $CTRL $SHIFT y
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
res PARSE-NOTICE-CTRL "an empty type-definition answer on a file that parses and carries an ordinary problem still says No type definition found: the app logged '$DEF2' and the status line reads '$SAID2' while the checker reports ${CT:-nothing}" "$OK2" "the op=def result=empty line and the status line's own text on the control${WHY:+; FIRST FAILURE: $WHY}; pnctl-open.png, pnctl-before.png, pnctl-after.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
