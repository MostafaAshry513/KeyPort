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
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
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
# DRAWN, NOT MERELY LISTED. items=N says the adapter had rows; it does not say the window was drawn. Run 50899229527's
# python arm read "items=1" with "h=0 childY=-1 childH=-1" - a list counted and nothing on screen - and a control in that
# state proves nothing. So the predicate everywhere below is h>0 with a child, and the wait is a poll rather than one read,
# because the placement line is written when the placement lands (sora says posSrc=anchor-unsettled until it does).
popup_drawn_since() { # $1 = log mark, $2 = seconds to wait -> the last line with h>0 and childH>0, else nothing
  local i line h ch
  for i in $(seq 1 $(( ${2:-8} * 2 ))); do
    line=$(popup_line_since "$1")
    if [ -n "$line" ]; then
      h=$(echo "$line" | grep -o ' h=[0-9]*' | tail -1 | cut -d= -f2)
      ch=$(echo "$line" | grep -o ' childH=[0-9-]*' | tail -1 | cut -d= -f2)
      if [ "${h:-0}" -gt 0 ] 2>/dev/null && [ "${ch:-0}" -gt 0 ] 2>/dev/null; then echo "$line"; return 0; fi
    fi
    sleep 0.5
  done
  return 1
}
# AN ARTIFACT FIELD, NOT A SENTENCE IN THE CELL. A row that cites an image the run did not write is a harness fault, and it
# has to be legible as one without a reader noticing prose. artifact=present means every named file is on disk with bytes.
artifact_state() { local miss="" f; for f in "$@"; do [ -s "$OUT/$f" ] || miss="$miss${miss:+,}$f"; done
  [ -z "$miss" ] && echo "artifact=present" || echo "artifact-missing=$miss"; }

# WHICH FILE THIS IS, from the same dump the popup is read from. The status line is composed as "<language>  Ln x, Col y"
# (MainActivity:1743-1744, StatusLine.text(Syntax.languageName(...), cursorText, ...)), so the language is everything before
# "Ln". Run 50904563399 typed into probe.py while its cell said probe.kt - a row that does not check which file came up
# measures whichever tab won.
status_node() { texts "$1" | grep -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
editor_lang() { status_node "$1" | sed -E 's/[[:space:]]*Ln [0-9]+, Col.*$//'; }

# THE SECOND CARRIER. sora writes "popup-hide n=<counter> reason=<why> selection=<n>" only when the window WAS showing at
# dismissal (EditorAutoCompletion:662) and "popup-hide-notshowing" otherwise. Run 50899229527's python arm read h=0 from the
# placement line while its own screenshot showed a drawn popup with one row, so "was it on screen" cannot rest on the
# placement fields alone: either carrier counts, and the cell says which answered.
popup_was_showing_since() { tail -n +"$(( $1 + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'popup-hide n=[0-9]* reason=[a-z-]*[^ ]*' | tail -1; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # crashed(): row_cells calls it on every cell, and without it every
# row prints "crashed: command not found" and the crash clause silently stops judging (run 51053153126).
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ed_end.inc.sh"   # ed_end_read/ed_end_ok: did the editor node carry the end of the document
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"   # resn(): NO-SIGNAL with its cause named

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

# THE BODY IS A LINE OF THE BUFFER, NOT THE START OF A NODE. The editor exposes its whole buffer as one text node, and these
# rows press Enter before typing, so that node begins with `&#10;`: a pattern anchored at `text="` can never see a body on
# the second line. Run 51754119846 read BODY='' that way while the body was in the buffer. A line match also cannot be
# satisfied by the typed prefix - "funfun name(args)..." is not a line that starts `fun name(args)`.
buffer_line() { # $1 = dump, $2 = ERE the line must match -> the first buffer line that matches, or nothing
  python3 - "$1" "$2" <<'PYB'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
pat = re.compile(sys.argv[2])
for m in re.findall(r' text="([^"]*)"', x):
    for line in html.unescape(m).split('\n'):
        if pat.match(line):
            print(line); raise SystemExit
PYB
}

# Two fixtures, identical in shape: one the app has a grammar and a pack for, one it has neither for. The only
# difference between the rows is that.
# THREE LINES, NOT ONE, BECAUSE THE LAST LINE IS THE PROOF THE EDITOR RENDERED THE END. A one-line fixture makes an
# end-of-document guard vacuous - there is nothing after the only line for a short render to cut. The two rows below type
# at the top of this file, so the body they look for is the first thing any render carries; the guard is what says the
# render also reached the bottom, and with a tail in the file it can say that.
printf 'class Probe\n\nfun tail(): Int = 0\n' > "$OUT/probe.kt"
printf 'class Ctrl\n' > "$OUT/ctrl.zzz"
# A language whose popup is known to open: the jedi path has called completionRows since before this work, so a
# python file is the positive control for the READER - if no popup-pos line appears there either, the row is blind.
printf 'alpha = 1\nalphabet = 2\nalpine = 3\n' > "$OUT/probe.py"
echo "== fixtures on the host:"; ls -l "$OUT/probe.kt" "$OUT/ctrl.zzz" "$OUT/probe.py" 2>&1
if [ ! -s "$OUT/probe.kt" ] || [ ! -s "$OUT/ctrl.zzz" ] || [ ! -s "$OUT/probe.py" ]; then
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

# The device copy's size, read the same way: an adb call that returns nothing is a device that did not answer, not a
# file of zero bytes, and the comparison below is between two sizes.
DEV=$(adb shell "wc -c < /sdcard/Documents/kpproj/probe.kt 2>/dev/null" | tr -dc '0-9'); [ -n "$DEV" ] || DEV="unread"
# THE FIXTURE IS CHECKED AS A DOCUMENT, NOT AS "MORE THAN ZERO BYTES". The tail line is not decoration: MD-SNIPPET-EDITOR-TEXT
# reads the editor node's last line and compares it to this file's last line, so a fixture that lost its tail would make
# the guard compare against the wrong line and pass or fail for a reason that is not the product. The host byte count is
# read, the tail line is looked for, and the device copy has to match the host's size.
# THE STATUS IS KEPT, NOT SWALLOWED. This row wrote probe.kt into its own $OUT minutes earlier, so a read that fails
# here does not mean "the fixture lost its tail line" - it means the write did not land, or something removed the file
# between the two. That is an anomaly about the row's own setup, never a zero, and a zero would report the app's
# silence when the app was never given the chance to speak. Both reads say "unread" when they cannot be read.
if [ -r "$OUT/probe.kt" ]; then
  PK_HOST=$(wc -c < "$OUT/probe.kt" | tr -dc '0-9'); [ -n "$PK_HOST" ] || PK_HOST="unread"
  TAIL_LINE=$(grep -c '^fun tail(): Int = 0$' "$OUT/probe.kt"); _tlrc=$?
  [ "$_tlrc" -le 1 ] || TAIL_LINE="unread"
else
  PK_HOST="unread"; TAIL_LINE="unread"
fi
# NO FILE ON THE DEVICE IS THIS BOX'S STATE, NOT THE PRODUCT'S. This row now carries the host-side comparison the markdown
# batch added, and that comparison stays a FAIL - a fixture that lost a line is a fixture defect. What it could not say is
# the case below it: the file was never pushed at all, and then every clause is a fact about a file that does not exist.
if [ "${DEV:-0}" -gt 0 ] 2>/dev/null; then
res MD-SNIPPET-FIXTURE "precondition, read from the device: probe.kt is $DEV bytes there against $PK_HOST written on the host, it carries the tail line the end guard compares against ($TAIL_LINE), and ctrl.zzz was pushed beside it" $([ "$DEV" = "$PK_HOST" ] && [ "$TAIL_LINE" != unread ] && [ "$TAIL_LINE" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"
else
  precondition_row "MD-SNIPPET-FIXTURE" "precondition, read from the device: the fixture is on the device with the bytes this run pushed" "probe.kt reads ${DEV:-nothing} on the device, so the push never landed. This is a harness fact, not a product finding"
fi

# THE PICKER IS CHECKED BEFORE THE FOLDER IS GRANTED, not inferred afterwards from the arms. Run 51053153126 pressed
# "USE THIS FOLDER" while the picker was still at the root of storage, where Android refuses the grant ("Can't use this
# folder - To protect your privacy, choose another folder"), and the Files app then hung on an ANR dialog over it. The
# route never reached kpproj, so the fixture was never on screen and all six arms came back NO-SIGNAL while the job was
# green. A route that grants the wrong folder is a route that failed, and it has to say so here rather than leave it to
# be guessed from what the arms did not measure.
PICK_STATE=none
for try in 1 2 3; do
  cshift o; sleep 12
  for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  dump picker >/dev/null 2>&1
  IN_PICK=$(grep -o 'text="kpproj"' "$OUT/picker.xml" 2>/dev/null | wc -l)
  REFUSED=$(grep -o 'Can.t use this folder' "$OUT/picker.xml" 2>/dev/null | wc -l)
  if [ "$IN_PICK" -ge 1 ] && [ "$REFUSED" = 0 ]; then
    PICK_STATE=inside
    tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  elif [ "$REFUSED" -ge 1 ]; then
    PICK_STATE=refused
  fi
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
res MD-SNIPPET-PICKER "the folder grant is taken inside kpproj, not at the root of storage: the picker dump carries 'kpproj' and does not carry Android's 'Can't use this folder' refusal, read before 'USE THIS FOLDER' is pressed. Run 51053153126 pressed it at the root, was refused, and the Files app then hung, so every arm below reported nothing on a screen the fixture never reached" $([ "$PICK_STATE" = inside ] && echo 1 || echo 0) "picker state: $PICK_STATE (kpproj nodes: ${IN_PICK:-0}, refusal: ${REFUSED:-0}); see $OUT/picker.xml"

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

# THE EXPECTATIONS ARE SET BEFORE THE ROW THAT COMPARES THEM. They used to be assigned 25 lines below this one, so
# MD-SNIPPET-OPEN printed "expect ''" and compared the status line against an empty string: had the language been
# unreadable while the fixture was up, that clause would have passed with nothing to compare to. A precondition row
# that can only fail for the wrong reason is worse than none, because it reads as the check that worked.
KOTLIN_EXPECT="Kotlin"; PYTHON_EXPECT="Python"; PLAIN_EXPECT="Plain text"

OPENED=0; open_fixture 'probe\.kt' 'class Probe' && OPENED=1
shot md-snippet-editor
LANG_OPEN=$(editor_lang md-snippet-editor)
res MD-SNIPPET-OPEN "the fixture is on screen in the editor before any row below reads anything: the editor dump carries 'class Probe' and the status line reads '$LANG_OPEN' (expect '$KOTLIN_EXPECT', so the .kt file is the one that came up). Run 50672212786 reported on a screen the fixture never reached, and run 50904563399 measured probe.py while its cell said probe.kt" $([ "$OPENED" = 1 ] && [ "$LANG_OPEN" = "$KOTLIN_EXPECT" ] && echo 1 || echo 0) "see md-snippet-editor.png; file: ${LANG_OPEN:-none}"

# A ZERO FROM THE EDITOR NODE IS A READING ONLY WHEN THE EDITOR RENDERED THE END OF THE DOCUMENT: lib/ed_end.inc.sh
# reads the node and decides, and its self-test shows it refusing a prefix cut. These rows type at the top of the file,
# so the body they look for is the first thing a render carries - and the guard is the other end: the node's text has
# to END with the fixture's last line before a missing body line means anything.
ED_LAST=$(tail -1 "$OUT/probe.kt" 2>/dev/null)
ED_READ=$(ed_end_read "$OUT/ed.xml")
ED_LEN=0; ED_TAIL=''
IFS=$'\t' read -r ED_LEN ED_TAIL <<< "$ED_READ"
ED_OK=0; ed_end_ok "$OUT/ed.xml" "$ED_LAST" && ED_OK=1
res MD-SNIPPET-EDITOR-TEXT "the editor node in this dump carries the end of the fixture, so a body line that is missing from it is missing rather than unrendered: its text ends with the fixture's last line ('$ED_LAST'), and it carried $ED_LEN characters whose last line is '$ED_TAIL'. A dump whose editor node stops short cannot tell the two apart, and the snippet rows below would read a missing body for a reason that is not the product" $ED_OK "editor node: $ED_LEN chars, last line '$ED_TAIL'; fixture last line: '$ED_LAST'; see md-snippet-editor.png"

# THE FILE THE ROW IS IN IS PART OF THE MEASUREMENT. Run 50904563399 measured probe.py while its cell said probe.kt: the
# python arm had opened probe.py and WORD typed into whatever was on screen, so its popup was python's builtins and the
# cell named the wrong subject. Every reading below opens its own fixture, reads the status line's LANGUAGE out of the same
# dump it reads the popup from, and fails when that is not the file the row meant - a row that does not check which file
# came up will happily measure whichever tab won.

# THE FEATURE: a kotlin file, the "fun" prefix, Ctrl+Space, Enter. The kotlin pack's plain body for "fun" is
# "fun name(args): Unit {" over three lines, so the committed text is not something the identifier completer can
# produce - a word row would have inserted "fun" and nothing else.
K1=0; open_fixture 'probe\.kt' 'class Probe' && K1=1
if [ "$K1" = 1 ]; then
  key enter; txt "fun"; sleep 1; shot md-snippet-before; texts md-snippet-before >/dev/null
  LANG_KT=$(editor_lang md-snippet-before); TYPED_FUN=$(grep -o 'text="[^"]*fun[^"]*"' "$OUT/md-snippet-before.xml" | head -1)
  if [ "$LANG_KT" != "$KOTLIN_EXPECT" ]; then
    res MD-SNIPPET-KT "the popup offers the language's snippets: in probe.kt the prefix 'fun' plus Ctrl+Space plus Enter commits the EXPANDED BODY, not the word" 0 "WRONG FILE: the status line reads '$LANG_KT' where this row means '$KOTLIN_EXPECT', so anything read from this screen is about another file. Run 50904563399 measured probe.py this way and named probe.kt in its cell"
  else
    MK=$(log_mark); ctrl space; sleep 2; shot md-snippet-popup
    ITEMS_FUN=$(popup_items_since "$MK"); LINE_FUN=$(popup_line_since "$MK")
    key enter; sleep 1; shot md-snippet-after; texts md-snippet-after >/dev/null
    BODY=$(buffer_line "$OUT/md-snippet-after.xml" 'fun name\(args\)')
    # THE CELL NAMES THE MECHANISM, NOT JUST THE SYMPTOM, AND THE FILE IT NAMED. Run 50840493511's cell read "the expanded
    # body did not arrive", which sends the next reader to look at insertion while the app had already said items=0.
    res MD-SNIPPET-KT "the popup offers the language's snippets: in probe.kt (status line '$LANG_KT', prefix '$TYPED_FUN' in the dump) the prefix 'fun' plus Ctrl+Space plus Enter commits the EXPANDED BODY, not the word - the editor carries '$BODY' (expect fun name(args): Unit {). The app's own log at that keystroke says items=${ITEMS_FUN:-none} ('${LINE_FUN:-no popup-pos line}')" $([ -n "$BODY" ] && echo 1 || echo 0) "see md-snippet-before.png md-snippet-popup.png md-snippet-after.png; file: $LANG_KT; items at 'fun': ${ITEMS_FUN:-none}"
  fi
else
  resn MD-SNIPPET-KT "the popup offers the language's snippets in a TextMate language" "probe.kt could not be opened (the tree route did not reach it), so nothing was typed into a .kt file and nothing was measured. Not a product finding"
fi

# THE CONTROL: the same keystrokes where the language has no pack and no grammar. Nothing may be committed: the caret
# must be on a fresh line at column 1. Without this the row above would pass on a build that commits the same text
# everywhere, which is exactly what a hardcoded list would do. It asserts its file too, for the reason every reading here
# does - a control in the wrong file is not a control.
SC=0; open_fixture 'ctrl\.zzz' 'class Ctrl' && SC=1
if [ "$SC" = 1 ]; then
  key enter; txt "fun"; sleep 1; texts md-snippet-ctrl-before >/dev/null
  LANG_S=$(editor_lang md-snippet-ctrl-before)
  if ! echo "$LANG_S" | grep -q "^$PLAIN_EXPECT"; then
    res MD-SNIPPET-CONTROL "the same keystrokes where the language has no pack commit nothing" 0 "WRONG FILE: the status line reads '$LANG_S' where this row means a file with no grammar ('$PLAIN_EXPECT'), so this is not the control it claims to be"
  else
    ctrl space; sleep 2
    key enter; sleep 1; shot md-snippet-ctrl; texts md-snippet-ctrl >/dev/null
    CBODY=$(buffer_line "$OUT/md-snippet-ctrl.xml" 'fun name\(args\)' | wc -l)
    CST=$(status md-snippet-ctrl)
    res MD-SNIPPET-CONTROL "control: the same keystrokes in ctrl.zzz (status line '$LANG_S'), where the language has no grammar and no pack, commit nothing - the editor carries no expanded body ($CBODY, expect 0) and the caret is on a fresh line ('$CST', expect Col 1). A build that expanded the snippet here too would be inserting text it was never asked for" $([ "$CBODY" = 0 ] && echo "$CST" | grep -qE 'Col 1([^0-9]|$)' && echo 1 || echo 0) "see md-snippet-ctrl.png; file: $LANG_S"
  fi
else
  resn MD-SNIPPET-CONTROL "the same keystrokes where the language has no pack commit nothing" "ctrl.zzz could not be opened (the tree route did not reach it), so the control was not run. Not a product finding"
fi

# THE PLACEHOLDERS ARE LIVE, NOT FLATTENED TEXT. Before this feature the popup inserted the body with every placeholder
# replaced by its default, so the user got "fun name(args): Unit {" and had to delete each default by hand. Now the first
# stop is SELECTED when the body lands, so typing replaces it. That is the whole difference and it is measurable without
# reading the popup: type "x" straight after the commit and the editor must read "fun x(args)..." - a build that inserted
# flattened text has no selection, so the same keystroke appends and the line reads "fun name(args)x...".
T1=0; open_fixture 'probe\.kt' 'class Probe' && T1=1
if [ "$T1" = 1 ]; then
  key enter; txt "fun"; sleep 1; texts md-tab-before >/dev/null
  LANG_T=$(editor_lang md-tab-before)
  if [ "$LANG_T" != "$KOTLIN_EXPECT" ]; then
    res MD-SNIPPET-TABSTOP "a snippet picked from the popup leaves its placeholders live, so typing replaces the first default" 0 "WRONG FILE: the status line reads '$LANG_T' where this row means '$KOTLIN_EXPECT', so nothing is claimed about the popup here"
  else
    ctrl space; sleep 2
    key enter; sleep 1
    txt "x"; sleep 1; shot md-tab-after; texts md-tab-after >/dev/null
    REPLACED=$(grep -o 'text="[^"]*fun x(args)[^"]*"' "$OUT/md-tab-after.xml" | head -1)
    APPENDED=$(grep -o 'text="[^"]*fun name(args)[^"]*x[^"]*"' "$OUT/md-tab-after.xml" | head -1)
    res MD-SNIPPET-TABSTOP "a snippet picked from the popup leaves its placeholders live: after 'fun' plus Ctrl+Space plus Enter in probe.kt (status line '$LANG_T'), typing 'x' replaces the first default - the editor carries '$REPLACED' (expect fun x(args)...). A build that inserted flattened text has no selection, so the same keystroke appends and the line reads '${APPENDED:-fun name(args)...x}'" $([ -n "$REPLACED" ] && [ -z "$APPENDED" ] && echo 1 || echo 0) "see md-tab-before.png md-tab-after.png; file: $LANG_T"
  fi
else
  resn MD-SNIPPET-TABSTOP "a snippet picked from the popup leaves its placeholders live" "probe.kt could not be opened (the tree route did not reach it), so nothing was typed into a .kt file and nothing was measured. Not a product finding"
fi

# THE READER'S OWN POSITIVE CONTROL, BEFORE ANY READING OF .kt. Run 50895300957 came back "log line: none" for WORD and for
# WORD-CTRL with two byte-identical screenshots, so the control passed for the wrong reason; run 50899229527 then gave the
# python arm items=1 with h=0 and no child, while its own screenshot showed a drawn popup with one row ("all", "def all").
# Two carriers disagree about the same moment, so this arm accepts EITHER: a placement line with h>0 and a child, or a
# popup-hide line with a counter, which sora writes only when the window was showing when it was dismissed. Polling cannot
# fix a field that popup never populates, so the second carrier is the answer rather than a longer wait.
PY_OK=0; PY_ITEMS=""; PY_LINE=""; PY_DRAWN=""; PY_HIDE=""
P2=0; open_fixture 'probe\.py' 'alpha' && P2=1
if [ "$P2" = 1 ]; then
  # THE PYTHON RUNTIME WARMS UP IN THE BACKGROUND (PythonRuntime.start), so the first request in a session can return a
  # short list or none at all. Three identifiers and a pause give the arm its best chance of drawing one.
  sleep 4
  key enter; txt "al"; sleep 2; shot md-py-before; texts md-py-before >/dev/null
  LANG_PY=$(editor_lang md-py-before); TYPED_PY=$(grep -o 'text="[^"]*al[^"]*"' "$OUT/md-py-before.xml" | head -1)
  if [ "$LANG_PY" != "$PYTHON_EXPECT" ]; then
    res MD-SNIPPET-WORD-PY "the reader can see a DRAWN popup at all, measured in a python file" 0 "WRONG FILE: the status line reads '$LANG_PY' where this arm means '$PYTHON_EXPECT', so this is not the python editor and nothing here is a control for anything"
  else
    MKP=$(log_mark); ctrl space; sleep 1
    PY_DRAWN=$(popup_drawn_since "$MKP" 8) || true
    shot md-py-popup
    PY_ITEMS=$(popup_items_since "$MKP"); PY_LINE=$(popup_line_since "$MKP")
    key esc; sleep 1; shot md-py-after
    PY_HIDE=$(popup_was_showing_since "$MKP")
    ART_PY=$(artifact_state md-py-before.png md-py-popup.png md-py-after.png)
    [ -n "$PY_DRAWN" ] || [ -n "$PY_HIDE" ] && PY_OK=1
    if [ "$PY_OK" = 1 ]; then
      res MD-SNIPPET-WORD-PY "the reader can see a DRAWN popup at all: in probe.py (status line '$LANG_PY', prefix '$TYPED_PY' in the dump), where completion has had a caller all along, Ctrl+Space produces a window on screen - ${PY_DRAWN:-no placement line with a height}${PY_HIDE:+ / '$PY_HIDE'}. The second carrier is what run 50899229527 needed: its placement line said h=0 while its own screenshot showed a drawn popup" 1 "see md-py-before.png md-py-popup.png md-py-after.png; $ART_PY; file: $LANG_PY; drawn: ${PY_DRAWN:-none}; hide: ${PY_HIDE:-none}"
    elif [ -n "${PY_ITEMS:-}" ] && [ "${PY_ITEMS:-0}" -gt 0 ] 2>/dev/null; then
      res MD-SNIPPET-WORD-PY "the reader can see a DRAWN popup at all, measured in a python file" 0 "the list was counted and neither carrier saw a window: items=$PY_ITEMS with '${PY_LINE:-no line}', and no popup-hide line either. This arm is not a usable control in this state. $ART_PY"
    else
      res MD-SNIPPET-WORD-PY "the reader can see a DRAWN popup at all, measured in a python file" 0 "no placement line at all after the prefix was confirmed in the dump ('${PY_LINE:-none}') and no popup-hide line, so this arm cannot show the reader a popup and is not a usable control. $ART_PY"
    fi
  fi
else
  resn MD-SNIPPET-WORD-PY "the reader can see a DRAWN popup at all, measured in a python file" "probe.py could not be opened (the tree route did not reach it), so the positive control was not run. Not a product finding"
fi

# WHICH OF THE TWO IT WAS, IN THE FILE IT MEANS. MD-SNIPPET-KT's empty list cannot say whether identifier completion works
# in a .kt file: the only identifier in the buffer is "Probe" and the prefix typed was "fun", so a healthy prefix-matching
# completer returns nothing there too. This row asks the question that separates them - and it re-opens probe.kt itself,
# because run 50904563399's WORD typed into probe.py, which the python arm above had left on screen.
W1=0; open_fixture 'probe\.kt' 'class Probe' && W1=1
if [ "$W1" != 1 ]; then
  resn MD-SNIPPET-WORD "identifier completion in a .kt file, asked with a prefix the buffer holds" "probe.kt could not be opened (the tree route did not reach it), so no prefix was typed into a .kt file and nothing was measured. Not a product finding"
else
  key enter; txt "Pro"; sleep 1; shot md-word-before; texts md-word-before >/dev/null
  LANG_W=$(editor_lang md-word-before); TYPED_PRO=$(grep -o 'text="[^"]*Pro[^"]*"' "$OUT/md-word-before.xml" | head -1)
  if [ "$LANG_W" != "$KOTLIN_EXPECT" ]; then
    res MD-SNIPPET-WORD "identifier completion in a .kt file, asked the way a user asks it" 0 "WRONG FILE: the status line reads '$LANG_W' where this row means '$KOTLIN_EXPECT'. That is exactly what run 50904563399 did - it typed 'Pro' into probe.py and read python's builtins as if they were Kotlin's - so nothing is claimed about identifier completion here"
  else
    MK2=$(log_mark); ctrl space; sleep 1
    WORD_DRAWN=$(popup_drawn_since "$MK2" 8) || true
    shot md-word-popup
    ITEMS_PRO=$(popup_items_since "$MK2"); LINE_PRO=$(popup_line_since "$MK2")
    key esc; sleep 1; shot md-word-after
    WORD_HIDE=$(popup_was_showing_since "$MK2")
    ART_W=$(artifact_state md-word-before.png md-word-popup.png md-word-after.png)
    W_DRAWN=0; { [ -n "$WORD_DRAWN" ] || [ -n "$WORD_HIDE" ]; } && W_DRAWN=1
    if [ "$PY_OK" = 1 ]; then
      res MD-SNIPPET-WORD "identifier completion in a .kt file, asked the way a user asks it: probe.kt (status line '$LANG_W', prefix '$TYPED_PRO' in the dump) holds 'Probe', the prefix 'Pro' is typed and Ctrl+Space is pressed - a window must appear (${WORD_DRAWN:-no placement line}${WORD_HIDE:+ / '$WORD_HIDE'}). The reader is known to see one because the python arm did. A window whose items are not the pack's is the finding; no window at all would make identifier completion itself the defect" $W_DRAWN "see md-word-before.png md-word-popup.png md-word-after.png; $ART_W; file: $LANG_W; drawn: ${WORD_DRAWN:-none}; hide: ${WORD_HIDE:-none}"
    else
      resm MD-SNIPPET-WORD "identifier completion in a .kt file, measured with its control unavailable" 1 "UNCONTROLLED READING, not an absence: in probe.kt (status line '$LANG_W', prefix '$TYPED_PRO' in the dump) Ctrl+Space gave '${WORD_DRAWN:-no placement line}'${WORD_HIDE:+ / '$WORD_HIDE'} (items=${ITEMS_PRO:-none}). The python arm drew nothing, so this is an observation with no working control beside it - not the same as having seen nothing. $ART_W"
    fi
  fi
fi

# THE CONTROL for that reading: the same keystrokes where there is no grammar and no completer at all, so a window there
# would mean the reader is reading someone else's popup.
C3=0; open_fixture 'ctrl\.zzz' 'class Ctrl' && C3=1
if [ "$C3" != 1 ]; then
  resn MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer" "ctrl.zzz could not be opened (the tree route did not reach it), so the control was not run. Not a product finding"
else
  key enter; txt "Pro"; sleep 1; shot md-word-ctrl-before; texts md-word-ctrl-before >/dev/null
  LANG_C=$(editor_lang md-word-ctrl-before)
  if ! echo "$LANG_C" | grep -q "^$PLAIN_EXPECT"; then
    res MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer" 0 "WRONG FILE: the status line reads '$LANG_C' where this row means a file with no grammar ('$PLAIN_EXPECT'), so this is not the control it claims to be"
  else
    MK3=$(log_mark); ctrl space; sleep 1
    CTRL_DRAWN=$(popup_drawn_since "$MK3" 6) || true
    shot md-word-ctrl
    ITEMS_Z=$(popup_items_since "$MK3"); LINE_Z=$(popup_line_since "$MK3")
    key esc; sleep 1
    CTRL_HIDE=$(popup_was_showing_since "$MK3")
    ART_C=$(artifact_state md-word-ctrl-before.png md-word-ctrl.png)
    C_DRAWN=0; { [ -n "$CTRL_DRAWN" ] || [ -n "$CTRL_HIDE" ]; } && C_DRAWN=1
    if [ "$PY_OK" = 1 ]; then
      res MD-SNIPPET-WORD-CTRL "control: the same prefix and Ctrl+Space in ctrl.zzz (status line '$LANG_C'), where the language has no completer, must not open a window - '${CTRL_DRAWN:-nothing}${CTRL_HIDE:+ / '$CTRL_HIDE'}' (items=${ITEMS_Z:-none}). A window here would mean the reading above is not reading this file's popup" $([ "$C_DRAWN" = 0 ] && echo 1 || echo 0) "see md-word-ctrl-before.png md-word-ctrl.png; $ART_C; file: $LANG_C; drawn: ${CTRL_DRAWN:-none}; hide: ${CTRL_HIDE:-none}"
    else
      resm MD-SNIPPET-WORD-CTRL "the same prefix in a file with no completer, measured with its control unavailable" 1 "UNCONTROLLED READING: in ctrl.zzz (status line '$LANG_C') the same keystrokes left '${CTRL_DRAWN:-nothing}${CTRL_HIDE:+ / '$CTRL_HIDE'}' (items=${ITEMS_Z:-none}). With the python arm drawing nothing this is an observation rather than a controlled negative. $ART_C"
    fi
  fi
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
