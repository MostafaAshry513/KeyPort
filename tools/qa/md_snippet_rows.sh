#!/usr/bin/env bash
# KeyPort snippet-in-the-popup rows (adb on an emulator). Usage: md_snippet_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THE SIGNAL IS THE COMMITTED TEXT
#   The ten snippet packs reached a popup from two places only - the jedi path (PythonCompletion) and the tsserver path
#   (RemoteCompletion) - so a kotlin, javascript, shell, sql, go, rust, java, c or dockerfile file got a popup that
#   offered the identifiers the buffer holds and never a snippet. IDENT-COMPLETE measured that the identifier half is
#   live on a device, which is what makes the popup worth feeding. This row measures the half that was missing: in a
#   .kt file, typing a snippet's prefix, Ctrl+Space and Enter must COMMIT THE EXPANDED BODY - "fun name(args): Unit {"
#   is the plain text of the kotlin "fun" snippet - and in a file with no grammar and no pack the same keystrokes must
#   commit nothing at all.
#
#   The popup's own list is not readable from a dump (it is a PopupWindow; the rows that judge it use screenshots), so
#   the signal is what landed in the buffer, which is the only thing a user sees anyway.
#
#   THE DUPLICATE IS NOT A ROW, AND THAT IS DELIBERATE. The defect fixed with this feature - both callers published
#   every server word twice, once with its kind and once as a plain-text row detailed "snippet: " - cannot be counted
#   from a dump, because the popup's rows are not in one. It is covered by SnippetPublishTest in JVM, which was written
#   red first: on the tree before the fix it failed with the word rows in the list. A clause here that cannot see the
#   popup would be a clause that cannot fail, which is worse than an honest gap.
#
#   AND THE FIXTURE MUST BE ON SCREEN BEFORE ANYTHING IS READ. MD-TASK learned it the hard way on run 50672212786: a
#   row that reads a screen the fixture never reached reports on nothing, and a FAIL then says the product is broken.
#   MD-SNIPPET-OPEN asserts the precondition, and the two rows below are NO-SIGNAL with that cause when it fails.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"
stamp_provenance || true
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [tab]=61 [enter]=66 [esc]=111 [space]=62)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE GUARD'S OWN HELPER: row_cells.inc.sh's row_guard_fail() calls alive(), and a driver without it makes bash answer 127.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }
# THE POPUP'S OWN COUNT, from the app's log rather than from the buffer. sora writes "popup-pos ... items=N" when it
# places the window (EditorAutoCompletion:411), including when the list is empty, and that line is the only way to tell
# "the list was empty" from "the row did not pick anything". $1 is the line number the log had before the keystrokes, so
# the reading is scoped to this attempt and cannot pick up an earlier popup.
log_mark() { wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0; }
popup_line_since() { tail -n +"$(( $1 + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'popup-pos .*items=[0-9]*' | tail -1; }
popup_items_since() { local l; l=$(popup_line_since "$1"); echo "$l" | grep -o 'items=[0-9]*' | tail -1 | cut -d= -f2; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"   # resn(): NO-SIGNAL with its cause named

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

# Two fixtures, identical in shape: one the app has a grammar and a pack for, one it has neither for. The only
# difference between the rows is that.
printf 'class Probe\n' > "$OUT/probe.kt"
printf 'class Ctrl\n' > "$OUT/ctrl.zzz"
# A language whose popup is known to open: the jedi path has called completionRows since before this work, so a
# python file is the positive control for the READER - if no popup-pos line appears there either, the row is blind.
printf 'alpha = 1\n' > "$OUT/probe.py"
echo "== fixtures on the host:"; ls -l "$OUT/probe.kt" "$OUT/ctrl.zzz" 2>&1
if [ ! -s "$OUT/probe.kt" ] || [ ! -s "$OUT/ctrl.zzz" ]; then
  echo "| MD-SNIPPET-FIXTURE | both fixtures exist on the runner | FAIL | the generator wrote no probe.kt/ctrl.zzz; no row below it can mean anything |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 1
fi

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell mkdir -p /sdcard/Documents/kpproj
adb push "$OUT/probe.kt" /sdcard/Documents/kpproj/probe.kt >/dev/null
adb push "$OUT/ctrl.zzz" /sdcard/Documents/kpproj/ctrl.zzz >/dev/null
adb push "$OUT/probe.py" /sdcard/Documents/kpproj/probe.py >/dev/null
adb shell am force-stop com.google.android.documentsui; fresh clear

DEV=$(adb shell "wc -c < /sdcard/Documents/kpproj/probe.kt 2>/dev/null" | tr -dc '0-9'); DEV=${DEV:-0}
res MD-SNIPPET-FIXTURE "precondition, read from the device: probe.kt is $DEV bytes there and ctrl.zzz was pushed beside it" $([ "$DEV" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"

for try in 1 2 3; do
  cshift o; sleep 12
  for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done

# The folder is a TOGGLE: tapping it while it is already expanded collapses it and the file row disappears (run
# 50672212786). Tap it only when the file row is not on screen, then wait for the fixture's own text.
open_fixture() { # $1 = file name as the tree shows it, $2 = text that must appear in the editor
  local i k
  for i in 1 2 3; do
    want_open; dump tree >/dev/null 2>&1
    if grep -q "text=\"$1\"" "$OUT/tree.xml"; then tapt tree "^$1\$" >/dev/null 2>&1
    else tapt tree '^kpproj$' >/dev/null 2>&1; fi
    for k in 1 2 3 4 5 6; do
      texts ed >/dev/null 2>&1
      grep -q "text=\"[^\"]*$2" "$OUT/ed.xml" && return 0
      sleep 1
    done
  done
  return 1
}

OPENED=0; open_fixture 'probe\.kt' 'class Probe' && OPENED=1
shot md-snippet-editor
res MD-SNIPPET-OPEN "the fixture is on screen in the editor before either row below reads anything: the editor dump carries 'class Probe'. Run 50672212786 reported on a screen the fixture never reached" $OPENED "see md-snippet-editor.png"

# THE FEATURE: a kotlin file, the "fun" prefix, Ctrl+Space, Enter. The kotlin pack's plain body for "fun" is
# "fun name(args): Unit {" over three lines, so the committed text is not something the identifier completer can
# produce - a word row would have inserted "fun" and nothing else.
if [ "$OPENED" = 1 ]; then
  key enter; txt "fun"; sleep 1; shot md-snippet-before
  MK=$(log_mark); ctrl space; sleep 2; shot md-snippet-popup
  ITEMS_FUN=$(popup_items_since "$MK"); LINE_FUN=$(popup_line_since "$MK")
  key enter; sleep 1; shot md-snippet-after; texts md-snippet-after >/dev/null
  BODY=$(grep -o 'text="fun name(args)[^"]*"' "$OUT/md-snippet-after.xml" | head -1)
  # THE CELL NAMES THE MECHANISM, NOT JUST THE SYMPTOM. Run 50840493511's cell read "the expanded body did not arrive",
  # which sends the next reader to look at insertion - while the app had already said the list was empty ("items=0").
  res MD-SNIPPET-KT "the popup offers the language's snippets: in probe.kt the prefix 'fun' plus Ctrl+Space plus Enter commits the EXPANDED BODY, not the word - the editor carries '$BODY' (expect fun name(args): Unit {). The app's own log at that keystroke says items=${ITEMS_FUN:-none} ('$LINE_FUN'), so an empty list is reported as an empty list rather than as a missing body" $([ -n "$BODY" ] && echo 1 || echo 0) "see md-snippet-before.png md-snippet-popup.png md-snippet-after.png"
else
  resn MD-SNIPPET-KT "the popup offers the language's snippets in a TextMate language" "the fixture was not on screen (MD-SNIPPET-OPEN failed), so nothing was typed into a .kt file and nothing was measured. Not a product finding"
fi

# THE CONTROL: the same keystrokes where the language has no pack and no grammar. Nothing may be committed: the caret
# must be on a fresh line at column 1. Without this the row above would pass on a build that commits the same text
# everywhere, which is exactly what a hardcoded list would do.
if [ "$OPENED" = 1 ]; then
  C2=0; open_fixture 'ctrl\.zzz' 'class Ctrl' && C2=1
  if [ "$C2" = 1 ]; then
    key enter; txt "fun"; sleep 1
    ctrl space; sleep 2
    key enter; sleep 1; shot md-snippet-ctrl; texts md-snippet-ctrl >/dev/null
    CBODY=$(grep -o 'text="fun name(args)[^"]*"' "$OUT/md-snippet-ctrl.xml" | wc -l)
    CST=$(status md-snippet-ctrl)
    res MD-SNIPPET-CONTROL "control: the same keystrokes in ctrl.zzz, where the language has no grammar and no pack, commit nothing - the editor carries no expanded body ($CBODY, expect 0) and the caret is on a fresh line ('$CST', expect Col 1). A build that expanded the snippet here too would be inserting text it was never asked for" $([ "$CBODY" = 0 ] && echo "$CST" | grep -q 'Col 1' && echo 1 || echo 0) "see md-snippet-ctrl.png"
  else
    resn MD-SNIPPET-CONTROL "the same keystrokes where the language has no pack commit nothing" "ctrl.zzz could not be opened (the tree route did not reach it), so the control was not run. Not a product finding"
  fi
else
  resn MD-SNIPPET-CONTROL "the same keystrokes where the language has no pack commit nothing" "the .kt fixture was not on screen, so the control's comparison had no positive half either; nothing was measured. Not a product finding"
fi

# THE READER'S OWN POSITIVE CONTROL, BEFORE ANY READING OF .kt. Run 50895300957 came back "log line: none" for WORD and for
# WORD-CTRL, and the two screenshots were byte-identical - so the control passed for the wrong reason and nothing about .kt
# could be concluded. A python file is where the popup is known to open: the jedi path has published completionRows since
# before this work. If no popup-pos line appears there either, the row cannot see a popup at all and says so instead of
# reporting on the language it was aimed at. The typed prefix is checked in the editor dump first, so "no line" cannot be
# a keystroke that never landed - the shape of PANEL-ROUTE, where the dump was taken between the open and the key.
PY_OK=0; PY_ITEMS=""; PY_LINE=""
if [ "$OPENED" = 1 ]; then
  P2=0; open_fixture 'probe\.py' 'alpha' && P2=1
  if [ "$P2" = 1 ]; then
    key enter; txt "al"; sleep 1; texts md-py-before >/dev/null
    TYPED=$(grep -o 'text="[^"]*al[^"]*"' "$OUT/md-py-before.xml" | head -1)
    MKP=$(log_mark); ctrl space; sleep 3; shot md-py-popup
    PY_ITEMS=$(popup_items_since "$MKP"); PY_LINE=$(popup_line_since "$MKP")
    key esc; sleep 1
    [ -n "$PY_ITEMS" ] && [ "${PY_ITEMS:-0}" -gt 0 ] 2>/dev/null && PY_OK=1
    res MD-SNIPPET-WORD-PY "the reader can see a popup at all: in probe.py, where completion has had a caller all along, the prefix 'al' is typed ($TYPED in the editor dump), Ctrl+Space is pressed and the app's own log must report a non-empty list ('${PY_LINE:-no popup-pos line}', items=${PY_ITEMS:-none}). This is the positive control for the two .kt readings below - without it a 'no line' there cannot be told from a row that is blind" $PY_OK "see md-py-before.png md-py-popup.png; log line: ${PY_LINE:-none}"
  else
    resn MD-SNIPPET-WORD-PY "the reader can see a popup at all, measured in a python file" "probe.py could not be opened (the tree route did not reach it), so the positive control was not run. Not a product finding"
  fi
else
  resn MD-SNIPPET-WORD-PY "the reader can see a popup at all, measured in a python file" "the .kt fixture was not on screen, so the run had already lost its route and the control was not attempted. Not a product finding"
fi

# WHICH OF THE TWO IT WAS. MD-SNIPPET-KT's empty list cannot say whether identifier completion works in a .kt file: the
# only identifier in the buffer is "Probe" and the prefix typed was "fun", so a healthy prefix-matching completer returns
# nothing there too. This row asks the question that separates them - type a prefix the buffer DOES hold and read the
# popup's own count. Non-zero means identifiers are offered and the empty list at "fun" was filtering, which leaves the
# finding as "the pack does not reach the popup"; zero again means identifier completion is broken in this language too,
# which is a bigger and separate defect. Its verdict is conditional on the python arm: a reader that has not been shown to
# see a popup anywhere has no grounds to say one did not open here.
if [ "$OPENED" != 1 ]; then
  resn MD-SNIPPET-WORD "identifier completion in a .kt file, asked with a prefix the buffer holds" "the fixture was not on screen (MD-SNIPPET-OPEN failed), so no prefix was typed into a .kt file and nothing was measured. Not a product finding"
elif [ "$PY_OK" != 1 ]; then
  resn MD-SNIPPET-WORD "identifier completion in a .kt file, asked with a prefix the buffer holds" "the reader was not shown to see a popup anywhere: the python arm returned items=${PY_ITEMS:-none} ('${PY_LINE:-no popup-pos line}'), so a missing line here cannot be told from a blind row. Not a product finding - fix the reader first"
else
  key enter; txt "Pro"; sleep 1; shot md-word-before; texts md-word-before >/dev/null
  TYPED_PRO=$(grep -o 'text="[^"]*Pro[^"]*"' "$OUT/md-word-before.xml" | head -1)
  MK2=$(log_mark); ctrl space; sleep 3; shot md-word-popup
  ITEMS_PRO=$(popup_items_since "$MK2"); LINE_PRO=$(popup_line_since "$MK2")
  key esc; sleep 1
  res MD-SNIPPET-WORD "identifier completion in a .kt file, asked the way a user asks it: the buffer holds 'Probe', the prefix 'Pro' is typed ($TYPED_PRO in the editor dump) and Ctrl+Space pressed - the popup's own log line must report a non-empty list ('${LINE_PRO:-no popup-pos line}', items=${ITEMS_PRO:-none}). The reader is known to work here because the python arm saw items=$PY_ITEMS. A non-zero count means the empty list MD-SNIPPET-KT saw at 'fun' was prefix filtering and the finding stays 'the pack never reaches the popup'; a zero would make identifier completion itself the defect, which is separate and bigger" $([ -n "${ITEMS_PRO:-}" ] && [ "${ITEMS_PRO:-0}" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see md-word-before.png md-word-popup.png; log line: ${LINE_PRO:-none}; python arm: ${PY_LINE:-none}"
fi

# THE CONTROL for that reading: the same keystrokes where there is no grammar and no completer at all, so a count above
# zero there would mean the reader is reading someone else's popup. Like WORD it is only a measurement once the python arm
# has shown the reader can see one - otherwise "no line" here is the same blindness and not a control.
if [ "$OPENED" != 1 ]; then
  resn MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer" "the .kt fixture was not on screen, so the control's comparison had no positive half; nothing was measured. Not a product finding"
elif [ "$PY_OK" != 1 ]; then
  resn MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer" "the python arm returned items=${PY_ITEMS:-none}, so this control cannot tell 'the completer offered nothing' from 'the row cannot see a popup' - the same reason WORD is not measured. Not a product finding"
else
  W2=0; open_fixture 'ctrl\.zzz' 'class Ctrl' && W2=1
  if [ "$W2" = 1 ]; then
    key enter; txt "Pro"; sleep 1
    MK3=$(log_mark); ctrl space; sleep 3; shot md-word-ctrl
    ITEMS_Z=$(popup_items_since "$MK3"); LINE_Z=$(popup_line_since "$MK3")
    key esc; sleep 1
    res MD-SNIPPET-WORD-CTRL "control: the same prefix and Ctrl+Space in ctrl.zzz, where the language has no completer, must not report a non-empty popup - the log says items=${ITEMS_Z:-none} ('${LINE_Z:-no popup-pos line}'). A count above zero here would mean the reading above is not reading this file's popup, and the python arm (items=$PY_ITEMS) is what makes 'no line' here mean something" $([ -z "${ITEMS_Z:-}" ] || [ "${ITEMS_Z:-1}" = 0 ] && echo 1 || echo 0) "see md-word-ctrl.png; log line: ${LINE_Z:-none}"
  else
    resn MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer" "ctrl.zzz could not be opened (the tree route did not reach it), so the control was not run. Not a product finding"
  fi
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
