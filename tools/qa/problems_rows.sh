#!/usr/bin/env bash
# KeyPort problems-step rows: Alt+F8 walks to the next problem in the open file, Alt+Shift+F8 back.
# Usage: problems_rows.sh app-debug.apk outdir
#
# WHY THIS SCRIPT EXISTS. The app paints a squiggle for every problem and counts them in the status line, and
# Ctrl+Shift+M lists them - but a list is the wrong shape for the loop that fixing a file is: open it, read a row,
# jump, come back, open it again. The step is the missing half: one key from wherever the caret is to the next
# problem, one key back. The list is the Problems list; this is the same list walked with a key.
#
# WHAT THE ROW MEASURES, AND WHAT IT REFUSES TO MEASURE. The product of the key is the caret: where it went, and
# whether it stayed where it was when there was nothing to go to. Both are read from the app's own status bar
# ('Ln N, Col M'), the same field F04-GOTO reads, and from the app's own log line ('problems step=next result=at
# at=L:C n=i/total'), which is written by the same function that moves the caret. A keypress that reached no
# command therefore cannot read as a pass: there is no line and no movement, and the row says NO-SIGNAL.
#
# THE PRECONDITION IS THE APP'S OWN WORD FOR "THIS FILE HAS BEEN CHECKED". Diagnostics are asynchronous: opening a
# file schedules a check 800 ms later, and until it lands the step answers 'result=pending' and asks for the check.
# So the row presses the key until the app answers something other than pending, and reports how many presses that
# took. A file that never got checked reads as NO-SIGNAL with the pending count, not as a failure of the step.
#
# THE FIXTURE'S PROBLEMS ARE REAL ONES. pyflakes reports an undefined name where the name is, so 'print(undefined_one)'
# on line 2 and 'print(undefined_two)' on line 4 are two problems at two known positions, in reading order, with a
# clean line between them. The control is a second file with no problems at all: the same key must leave the caret
# alone and say so, which a build that always jumps somewhere cannot do.
#
# VERDICTS. PASS, FAIL, MANUAL - the shapes tools/qa/lib writes. A row whose precondition was never reached is MANUAL
# with 'NO-SIGNAL:' in front of its evidence, never a PASS.

ROWS="PROBLEM-NEXT PROBLEM-NEXT-WRAP PROBLEM-NONE LSP-BEHIND LSP-BEHIND-SYNC"

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-problems-out}; PKG=app.keyport.ide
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
ROW_OUTPUTS="results.md logcat-full.txt openchk.xml pstep-open.png pstep-caret.png pstep-1.png pstep-2.png pstep-3.png pclean-open.png pclean-before.png pclean-after.png pbehind.png"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
. "$(dirname "$0")/lib/ready.inc.sh"       # fresh(): the cold start, in the one place that owns it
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
# wait_log PATTERN SECONDS: the last matching logcat line, or non-zero after SECONDS.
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
# last_step: the newest 'problems step=' line in the log, or empty. The rows judge the newest one, because a step
# that answered 'pending' and then answered 'at' has one line each and only the second one is the answer.
last_step() { grep -o 'problems step=.*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# ksend <sleep> <input-kind> <codes and names...>: the inline sender. A numeric argument is a keycode and
# passes through; anything else is resolved through keycode_checked, which exits 2 naming a key it cannot
# resolve instead of letting the word vanish and pressing a different chord.
ksend() { local slp=$1 kind=$2; shift 2; local out=() a c; for a in "$@"; do case "$a" in [0-9]*) out+=("$a");; *) c=$(keycode_checked "$a") || exit 2; out+=("$c");; esac; done; $ADB shell input "$kind" "${out[@]}"; sleep "$slp"; }

# step_next: press Alt+F8 and return the app's answer line. The app writes one line per press, so the newest line
# after the press is this press's answer.
step_next() { local k; k=$(keycode_checked f8) || exit 2; $ADB shell input keycombination $ALT "$k"; sleep 1.2; last_step; }
step_prev() { local k; k=$(keycode_checked f8) || exit 2; $ADB shell input keycombination $ALT $SHIFT "$k"; sleep 1.2; last_step; }
# checked: press until the app stops saying 'pending', which is the app's own word for 'this file is not checked
# yet'. Prints "<line>|<presses>"; a non-zero press count means the row waited on the checker, not on a sleep.
checked() { local i=1 l
  while [ "$i" -le 10 ]; do
    l=$(step_next); printf '%s' "$l" | grep -q 'result=pending' || { printf '%s|%s' "$l" "$i"; return 0; }
    sleep 1; i=$((i + 1))
  done
  printf '%s|%s' "$(last_step)" 10; return 1; }
# caret_is: $1 dump tag, $2 expected 'Ln N, Col M'; prints what the status bar read, 1 on mismatch.
caret_is() { local tag=$1 caret
  texts "$tag" >/dev/null 2>&1
  caret=$(grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$tag.xml" 2>/dev/null | head -1)
  [ "$caret" = "$2" ] && return 0
  printf 'status bar read %s' "${caret:-nothing}"; return 1
}
# landed_on LOGLINE: the 'Ln N, Col M' the log line says the caret was sent to.
landed_on() { printf '%s' "$1" | grep -o 'at=[0-9]*:[0-9]*' | head -1 | sed 's/at=\([0-9]*\):\([0-9]*\)/Ln \1, Col \2/'; }

DIR=/sdcard/Documents/kpproj
# line 2 and line 4 carry the two problems; line 3 is clean, so a step that only moves one line down cannot pass.
printf 'a = 1\nprint(undefined_one)\nb = 2\nprint(undefined_two)\n' > "$OUT/pstep-orig.py"
printf 'x = 1\ny = x + 1\nprint(y)\n' > "$OUT/pclean-orig.py"
$ADB shell mkdir -p $DIR
$ADB push "$OUT/pstep-orig.py" $DIR/pstep.py >/dev/null
$ADB push "$OUT/pclean-orig.py" $DIR/pclean.py >/dev/null
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pstep.py >/dev/null 2>&1
$ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$DIR/pclean.py >/dev/null 2>&1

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
  resn PROBLEM-NEXT "Alt+F8 moves the caret to the next problem in the open file" "$WHY"
  resn PROBLEM-NEXT-WRAP "the step wraps: after the last problem the next press goes back to the first" "$WHY"
  resn PROBLEM-NONE "a file with no problems is left alone and the status line says so" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

# ===== FIXTURE: pstep.py, caret at 1:1, file checked =====
TABFO=$(logcount 'file.open name=' "$OUT/logcat-full.txt"); TABFO_RC=$?
TP1=""; tree_pick pstep.py 8 || TP1="$TREE_WHY"; sleep 6; shot pstep-open
if [ "$TABFO_RC" = 2 ]; then
  TABWHY="logcat-full.txt could not be read by the tab count this row compares (logcount status 2), so whether pstep.py opened is not measured"
else
  TABWHY=$(tab_is tabchk-pstep pstep.py 'undefined_two' 15 "${TABFO:-0}")
fi
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pstep.py: ${TABWHY} - so nothing below was measured${TP1:+; $TP1}"
  resn PROBLEM-NEXT "Alt+F8 moves the caret to the next problem in the open file" "$WHY"
  resn PROBLEM-NEXT-WRAP "the step wraps: after the last problem the next press goes back to the first" "$WHY"
  resn PROBLEM-NONE "a file with no problems is left alone and the status line says so" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "1"; key enter; sleep 2
ksend 1 keyevent home
shot pstep-caret
PREWHY=$(caret_is pstep-caret "Ln 1, Col 1")
if [ -n "$PREWHY" ]; then
  WHY="the caret is not at 1:1 before the first step: ${PREWHY} - the walk needs Ln 1, Col 1, so nothing was stepped and nothing below was measured"
  resn PROBLEM-NEXT "Alt+F8 moves the caret to the next problem in the open file" "$WHY"
  resn PROBLEM-NEXT-WRAP "the step wraps: after the last problem the next press goes back to the first" "$WHY"
  resn PROBLEM-NONE "a file with no problems is left alone and the status line says so" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi

CHECKED=$(checked); CHK=$?
L1=${CHECKED%|*}; PRESSES=${CHECKED#*|}
shot pstep-1
texts pstep-1 >/dev/null 2>&1
S1=$(status pstep-1)
OK1=0
if [ "$CHK" = 0 ] && printf '%s' "$L1" | grep -q 'result=at' && printf '%s' "$L1" | grep -q 'at=2:' && printf '%s' "$L1" | grep -q 'n=1/2'; then
  WANT1=$(landed_on "$L1")
  [ "$S1" = "$WANT1" ] && OK1=1
fi
WHY=$(first_failure \
  "the file was still not checked after 10 presses (newest line: '${L1:-none}'), so the step was never reached - NO-SIGNAL, not a failure of the step" "$([ "$CHK" = 0 ] && echo 1 || echo 0)" \
  "the app logged no step to a problem (newest line: '${L1:-none}'), so the key reached no command or the file has no problems to step to" "$(printf '%s' "$L1" | grep -q 'result=at' && echo 1 || echo 0)" \
  "the first step did not land on the problem on line 2 (line: '${L1:-none}') - pyflakes reports 'undefined_one' on line 2 and the walk starts at 1:1" "$(printf '%s' "$L1" | grep -q 'at=2:' && echo 1 || echo 0)" \
  "the step was not the first of two (line: '${L1:-none}') - the fixture has exactly two problems, so a different count means the file was not the one the row pushed" "$(printf '%s' "$L1" | grep -q 'n=1/2' && echo 1 || echo 0)" \
  "the caret is not where the log says it was sent (status bar: '${S1:-nothing}', log: '${WANT1:-nothing}'), so the line was written and the caret was not moved" "$([ "$S1" = "$WANT1" ] && echo 1 || echo 0)")
res PROBLEM-NEXT "Alt+F8 moves the caret to the next problem: from 1:1 in a file whose line 2 holds an undefined name, the app logged the step ($L1) and the status bar reads '${S1:-nothing}' afterwards (expected the line's own at= target), after ${PRESSES:-?} press(es) waiting for the checker" "$OK1" "the problems step line with its target and its ordinal, and the status bar after the step${WHY:+; FIRST FAILURE: $WHY}; pstep-open.png, pstep-caret.png, pstep-1.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== LSP-BEHIND =====
# THE MARKER ON THE PROBLEMS COUNT. The server states the version of the document its diagnostics are about and this app
# counts its own on every sync; when the published version is below the sent one, the squiggles and the count describe
# text the user has already changed. The product marks that in two channels - the bar reads "2 problems (server behind)"
# and the log writes op=diags result=behind published=.. sent=.. - and this row reads both, because the bar is what the
# reader sees and the log is where the app says which versions it compared.
# THE STATE IS PRODUCED, NOT WAITED FOR: mutations/lsp-behind-version.patch records a version one ahead of the one it
# sends, so every push is behind by construction. A run without that mutation never sees the server behind, and the row
# then abstains saying the marker was not exercised - it does not pass on the absence of the state.
BEHCLAIM="when the problems on screen describe an older buffer than the one in the editor the count says so: the app logs op=diags result=behind with published below sent, and the bar reads '<n> problems (server behind)'"
CAPWHY=$(logcap_why)
if [ -n "$CAPWHY" ]; then
  resn LSP-BEHIND "$BEHCLAIM" "$CAPWHY"
else
  # grep EXIT 2 IS NOT "NO MATCH": a capture that is there and cannot be read would otherwise read as "the server
  # was never behind", which is the same false abstention the logcap_why guard above exists to prevent - the file has
  # lines, so logcap_why is silent, and only the read's own exit says the read failed.
  BEHRC=0
  BEHLINE=$(grep -m1 'op=diags result=' "$OUT/logcat-full.txt" 2>/dev/null) || BEHRC=$?
  BEHCRC=0
  BEHCOUNT=$(grep -c 'op=diags result=behind' "$OUT/logcat-full.txt" 2>/dev/null) || BEHCRC=$?
  shot pbehind
  BARTEXT=$(texts pbehind 2>/dev/null | grep -m1 -E 'problems|server behind' || true)
  if [ "${BEHRC:-0}" -ge 2 ] || [ "${BEHCRC:-0}" -ge 2 ]; then
    resn LSP-BEHIND "$BEHCLAIM" "logcat-full.txt is there and the read failed (grep exit ${BEHRC}/${BEHCRC}), so this run cannot say whether the server was behind; the capture being readable is the precondition, not the app's answer"
  elif [ -z "$BEHLINE" ]; then
  resn LSP-BEHIND "$BEHCLAIM" "the capture holds no op=diags line at all, so the server published nothing in this run and the marker was never exercised; this is not a verdict on the marker"
elif [ "${BEHCOUNT:-0}" = 0 ]; then
  resn LSP-BEHIND "$BEHCLAIM" "the server was never behind in this run - every push was about the current buffer ('$BEHLINE') - so the marker had nothing to say. The state is produced by mutations/lsp-behind-version.patch; a run without it measures the absence of the state, not the marker"
else
  OKB=0; printf '%s' "$BARTEXT" | grep -q 'server behind' && OKB=1
  WHYB=$(first_failure \
    "the app logged the server behind ('$BEHLINE') and the bar does not say so (bar text: '${BARTEXT:-nothing}'), so the product knows the list is old and does not tell the reader" "$OKB")
  res LSP-BEHIND "$BEHCLAIM: the app logged '$BEHLINE' and the bar reads '${BARTEXT:-nothing}'" "$OKB" "the op=diags result=behind line with its published and sent versions, and the bar's own text beside it${WHYB:+; FIRST FAILURE: $WHYB}; pbehind.png"
fi
fi

# ===== LSP-BEHIND-SYNC =====
# THE SAME SENTENCE, FROM THE OTHER CAUSE. A sync that throws leaves the server on the text it last received, and no push
# follows it - so the version it published still looks level with the one that was sent, and the comparison behind
# LSP-BEHIND cannot see it at all. The bar must still say the server is behind, and this row reads the two channels that
# carry that: the app's own lsp.sync failed line naming server-holds-older-copy, and the bar's text beside it.
# THE STATE IS PRODUCED, NOT WAITED FOR: mutations/lsp-sync-throws.patch makes didChangeFull throw, so the first change to
# an open document leaves the server behind by construction. A run without that mutation never reaches this subject.
# AND IT CANNOT PASS ON THE OTHER CAUSE: if the capture also holds op=diags result=behind, the sentence on screen could be
# the push marker's, so this row abstains instead of claiming it.
SYNCCLAIM="when a sync throws the bar says the server is behind with no push behind it: the app logs lsp.sync failed with state=server-holds-older-copy and the bar reads 'server behind' or '<n> problems (server behind)', while the capture holds no op=diags result=behind, so the sentence cannot be the push marker's own"
SYNCWHY=$(logcap_why)
if [ -n "$SYNCWHY" ]; then
  resn LSP-BEHIND-SYNC "$SYNCCLAIM" "$SYNCWHY"
else
  sync_line() { grep -m1 'lsp.sync failed .*state=server-holds-older-copy' "$OUT/logcat-full.txt" 2>/dev/null; }
  SYNCRC=0; SYNCLINE=$(sync_line) || SYNCRC=$?
  if [ "${SYNCRC:-0}" -ge 2 ]; then
    resn LSP-BEHIND-SYNC "$SYNCCLAIM" "logcat-full.txt is there and the read failed (grep exit ${SYNCRC}), so this run cannot say whether a sync threw. The capture being readable is the precondition for reading it, not a verdict"
  elif [ -z "$SYNCLINE" ]; then
    # THE TRIGGER IS A CHANGE TO AN OPEN DOCUMENT, so the row makes one rather than assuming the run already typed.
    ksend 1 text x; sleep 3
    SYNCRC=0; SYNCLINE=$(sync_line) || SYNCRC=$?
    if [ "${SYNCRC:-0}" -ge 2 ]; then
      resn LSP-BEHIND-SYNC "$SYNCCLAIM" "logcat-full.txt is there and the read failed after the keystroke (grep exit ${SYNCRC}), so this run cannot say whether a sync threw"
    elif [ -z "$SYNCLINE" ]; then
      resn LSP-BEHIND-SYNC "$SYNCCLAIM" "no 'lsp.sync failed ... state=server-holds-older-copy' line in the capture, even after a keystroke in the open file. The state is produced by mutations/lsp-sync-throws.patch, so a run without it never reaches this row's subject, and a keystroke that never reached the buffer looks exactly the same - this is not a verdict on the bar"
    fi
  fi
  if [ -n "$SYNCLINE" ]; then
    # THE PUSH-BEHIND COUNT IS FOR THIS FILE, NOT FOR THE CAPTURE. A push that stated an older version for ANOTHER
    # document says nothing about which cause put the sentence on screen for this one - and counting the whole capture
    # made the row abstain on any run where a second file happened to be behind, which is the abstention that never ends.
    # The uri comes from the failure line itself, so the row attributes the sentence to the file it is about.
    SYNCURI=$(printf '%s' "$SYNCLINE" | sed -n 's/.*uri=\([^ ]*\).*/\1/p')
    PUSHCRC=0
    if [ -z "$SYNCURI" ]; then
      PUSHB=0; PUSHCRC=3
    else
      PUSHB=$(awk -v u="uri=$SYNCURI" '$0 ~ /op=diags result=behind/ && $0 ~ (" " u "$")' "$OUT/logcat-full.txt" 2>/dev/null | wc -l | tr -d ' ') || PUSHCRC=$?
    fi
    shot pbehindsync
    BAR2=$(texts pbehindsync 2>/dev/null | grep -m1 -E 'problems|server behind' || true)
    if [ "${PUSHCRC:-0}" -ge 2 ]; then
      resn LSP-BEHIND-SYNC "$SYNCCLAIM" "the capture holds a failed sync ('$SYNCLINE') but the push-behind read for that file failed (exit ${PUSHCRC}), so this run cannot tell which cause the bar's sentence belongs to"
    elif [ "${PUSHB:-0}" != 0 ]; then
      resn LSP-BEHIND-SYNC "$SYNCCLAIM" "the capture holds both causes for this file - a failed sync ('$SYNCLINE') and ${PUSHB} op=diags result=behind push(es) for the same uri - so the sentence on screen cannot be attributed to the sync failure. Run this row under mutations/lsp-sync-throws.patch alone"
    else
      OKS=0; printf '%s' "$BAR2" | grep -q 'server behind' && OKS=1
      WHYS=$(first_failure \
        "the app logged a failed sync ('$SYNCLINE') and the bar does not say the server is behind (bar text: '${BAR2:-nothing}'), so the list describes older text and the reader is not told" "$OKS")
      res LSP-BEHIND-SYNC "$SYNCCLAIM: the app logged '$SYNCLINE' and the bar reads '${BAR2:-nothing}', with no op=diags result=behind for that uri" "$OKS" "the lsp.sync failed line naming server-holds-older-copy, the absence of any push-behind line, and the bar's own text beside them${WHYS:+; FIRST FAILURE: $WHYS}; pbehindsync.png; mutations/lsp-sync-throws.patch"
    fi
  fi
fi

# ===== PROBLEM-NEXT-WRAP =====
# Second press: line 4. Third press: back to line 2, the first problem. A step that stops at the last problem, or
# that walks the list by index without wrapping, cannot answer both.
L2=$(step_next); shot pstep-2
texts pstep-2 >/dev/null 2>&1
S2=$(status pstep-2)
L3=$(step_next); shot pstep-3
texts pstep-3 >/dev/null 2>&1
S3=$(status pstep-3)
OK2=0
if printf '%s' "$L2" | grep -q 'at=4:' && printf '%s' "$L2" | grep -q 'n=2/2' && printf '%s' "$L3" | grep -q 'at=2:' && printf '%s' "$L3" | grep -q 'n=1/2'; then
  WANT2=$(landed_on "$L2"); WANT3=$(landed_on "$L3")
  [ "$S2" = "$WANT2" ] && [ "$S3" = "$WANT3" ] && OK2=1
fi
WHY=$(first_failure \
  "the second press did not land on the second problem on line 4 (line: '${L2:-none}') - the fixture's second problem is 'undefined_two'" "$(printf '%s' "$L2" | grep -q 'at=4:' && echo 1 || echo 0)" \
  "the second press was not the second of two (line: '${L2:-none}')" "$(printf '%s' "$L2" | grep -q 'n=2/2' && echo 1 || echo 0)" \
  "the press after the last problem did not wrap to the first (line: '${L3:-none}'), so the walk stops at the end of the file instead of continuing" "$(printf '%s' "$L3" | grep -q 'at=2:' && echo 1 || echo 0)" \
  "the wrap did not report itself as the first of two (line: '${L3:-none}')" "$(printf '%s' "$L3" | grep -q 'n=1/2' && echo 1 || echo 0)" \
  "a caret does not match its own log line (after the second press: '${S2:-nothing}' vs '${WANT2:-nothing}'; after the third: '${S3:-nothing}' vs '${WANT3:-nothing}')" "$([ "$S2" = "$WANT2" ] && [ "$S3" = "$WANT3" ] && echo 1 || echo 0)")
res PROBLEM-NEXT-WRAP "the step wraps: the second press lands on the second problem ($L2, status bar '${S2:-nothing}') and the press after the last one goes back to the first ($L3, status bar '${S3:-nothing}')" "$OK2" "two step lines with their targets and ordinals, and the status bar after each${WHY:+; FIRST FAILURE: $WHY}; pstep-2.png, pstep-3.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

# ===== PROBLEM-NONE (control) =====
# pclean.py has no problems. The same key must leave the caret exactly where it was and say so: a build that jumps
# to line 1 on every press, or that keeps a stale list from the previous file, fails here while the rows above pass.
TABFO=$(logcount 'file.open name=' "$OUT/logcat-full.txt"); TABFO_RC=$?
TP2=""; tree_pick pclean.py 8 || TP2="$TREE_WHY"; sleep 6; shot pclean-open
if [ "$TABFO_RC" = 2 ]; then
  TABWHY="logcat-full.txt could not be read by the tab count this row compares (logcount status 2), so whether pclean.py opened is not measured"
else
  TABWHY=$(tab_is tabchk-pclean pclean.py 'y = x + 1' 15 "${TABFO:-0}")
fi
if [ -n "$TABWHY" ]; then
  WHY="the app never opened pclean.py: ${TABWHY} - so nothing below was measured${TP2:+; $TP2}"
  resn PROBLEM-NONE "a file with no problems is left alone and the status line says so" "$WHY"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
ctrl g; sleep 1
txt "2"; key enter; sleep 2
ksend 1 keyevent home
shot pclean-before
BW=$(caret_is pclean-before "Ln 2, Col 1")
if [ -n "$BW" ]; then
  resn PROBLEM-NONE "a file with no problems is left alone and the status line says so" "the caret is not at 2:1 in the clean file before the key: ${BW} - nothing was stepped, so this control measured nothing"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
fi
CHECKED2=$(checked); CHK2=$?
LN=${CHECKED2%|*}; PRESSES2=${CHECKED2#*|}
shot pclean-after
AW=$(caret_is pclean-after "Ln 2, Col 1")
OK3=0
if [ "$CHK2" = 0 ] && printf '%s' "$LN" | grep -q 'result=none' && [ -z "$AW" ]; then OK3=1; fi
WHY=$(first_failure \
  "the clean file was still not checked after 10 presses (newest line: '${LN:-none}') - NO-SIGNAL, not a pass" "$([ "$CHK2" = 0 ] && echo 1 || echo 0)" \
  "the app did not say the file has no problems (newest line: '${LN:-none}'), so this control cannot say what the key does when there is nothing to step to" "$(printf '%s' "$LN" | grep -q 'result=none' && echo 1 || echo 0)" \
  "the caret moved in a file with no problems (${AW:-the status bar did not read Ln 2, Col 1 afterwards}), so the step is not tied to a problem existing" "$([ -z "$AW" ] && echo 1 || echo 0)")
res PROBLEM-NONE "a file with no problems is left alone and the status line says so: on a clean file the app answered '$LN' and the status bar still reads Ln 2, Col 1, after ${PRESSES2:-?} press(es)" "$OK3" "the problems step line for a file with no problems and the status bar before and after${WHY:+; FIRST FAILURE: $WHY}; pclean-open.png, pclean-before.png, pclean-after.png; tab identity: $(tabsig) in $(tabdumps) dump(s)"

printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
