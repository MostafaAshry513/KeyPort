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
. "$(dirname "$0")/lib/screen.inc.sh"   # tapt_effect(): the tap, and the screen read that proves it landed
TXT_WAIT=0.7   # this driver waited 0.7 before the lib existed; the number is kept here
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_pick_root(): a picker row, read on both sides
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_finish_grant(): the grant's last steps, with the read-back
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

install_or_stop "$APK"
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
  PICK_SINCE=$(saf_since)   # taken BEFORE the chord: an earlier open in this run must not answer for this grant
  cshift o; sleep 12
  dismiss_anr anrw 4
  picker_pick_root pk '^Documents$'; picker_pick_root pk '^kpproj$'; sleep 2   # both rows read the picker on either side
  dump picker >/dev/null 2>&1
  IN_PICK=$(grep -o 'text="kpproj"' "$OUT/picker.xml" 2>/dev/null | wc -l)
  REFUSED=$(grep -o 'Can.t use this folder' "$OUT/picker.xml" 2>/dev/null | wc -l)
  if [ "$IN_PICK" -ge 1 ] && [ "$REFUSED" = 0 ]; then
    PICK_STATE=inside
    saf_finish_grant kpproj "${PICK_SINCE:-0}" safopen || SAF_OPEN_WHY="$SAF_WHY"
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
    if grep -q "text=\"$1\"" "$OUT/tree.xml"; then tapt_effect tree "^$1\$" >/dev/null 2>&1
    else tapt_effect tree '^kpproj$' >/dev/null 2>&1; fi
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

# THE TAB WALK: a snippet with more than one stop is a SESSION, and the session ENDING is the part no caret read can
# prove. Tab moves to the next stop, Shift+Tab back to the previous one, and after the last stop the session is dropped
# (MainActivity.kt:7003-7005, `if (r.index == 0) snippetSession = null`). A caret that lands somewhere plausible looks the
# same whether the session moved it or the editor did, so the ending is read the only way it can be: after the last stop a
# Tab must INSERT AN INDENT, which a live session would have swallowed. The editor's own character count is the witness,
# and it is read from the same dump the status line comes from.
W1=0; open_fixture 'probe\.kt' 'class Probe' && W1=1
if [ "$W1" = 1 ]; then
  key enter; txt "fun"; sleep 1; texts md-walk-before >/dev/null
  LANG_WALK=$(editor_lang md-walk-before)
  if [ "$LANG_WALK" != "$KOTLIN_EXPECT" ]; then
    res MD-SNIPPET-TABWALK "Tab walks a snippet's stops, Shift+Tab walks back, and the session ends after the last one" 0 "WRONG FILE: the status line reads '$LANG_WALK' where this row means '$KOTLIN_EXPECT', so nothing here is claimed about the tab walk"
  else
    ctrl space; sleep 2; key enter; sleep 1
    S1=$(status md-walk-1); texts md-walk-1 >/dev/null 2>&1
    read -r N1 _ <<< "$(ed_end_read "$OUT/md-walk-1.xml")"
    key tab; sleep 1
    S2=$(status md-walk-2); texts md-walk-2 >/dev/null 2>&1
    read -r N2 _ <<< "$(ed_end_read "$OUT/md-walk-2.xml")"
    adb shell input keycombination $SHIFT $(keycode_checked tab); sleep 1
    S3=$(status md-walk-3)
    # past the last stop: Tab reaches the final (index 0) stop, which drops the session; the next Tab must indent
    key tab; sleep 1; key tab; sleep 1
    texts md-walk-4 >/dev/null 2>&1
    read -r N4 _ <<< "$(ed_end_read "$OUT/md-walk-4.xml")"
    key tab; sleep 1
    texts md-walk-5 >/dev/null 2>&1
    read -r N5 _ <<< "$(ed_end_read "$OUT/md-walk-5.xml")"
    N1=${N1:-0}; N2=${N2:-0}; N4=${N4:-0}; N5=${N5:-0}
    # THE THREE CLAIMS, EACH ITS OWN CONDITION: a stop move changes no text, the way back returns to the same place, and the
    # Tab after the last stop adds characters. A session that never ended swallows that Tab and N5 stays equal to N4.
    WALK_MOVED=0; [ -n "$S1" ] && [ -n "$S2" ] && [ "$S1" != "$S2" ] && WALK_MOVED=1
    WALK_BACK=0; [ -n "$S1" ] && [ "$S3" = "$S1" ] && WALK_BACK=1
    WALK_ENDED=0; [ "$N5" -gt "$N4" ] 2>/dev/null && WALK_ENDED=1
    res MD-SNIPPET-TABWALK "Tab walks a snippet's stops, Shift+Tab walks back, and the session ends after the last one: the caret reads '$S1' at the first stop, '$S2' after Tab, and '$S3' after Shift+Tab (equal to the first means it walked back). Past the last stop a Tab adds $((N5 - N4)) character(s) to the editor ($N4 -> $N5), which a live session would have swallowed - that is the session ending, read rather than assumed" $([ "$WALK_MOVED" = 1 ] && [ "$WALK_BACK" = 1 ] && [ "$WALK_ENDED" = 1 ] && echo 1 || echo 0) "status reads: stop1 '$S1', after Tab '$S2', after Shift+Tab '$S3'; editor chars at the last stop $N4, after one more Tab $N5; file $LANG_WALK; see md-walk-1..5 dumps"
  fi
else
  resn MD-SNIPPET-TABWALK "Tab walks a snippet's stops, Shift+Tab walks back, and the session ends after the last one" "probe.kt could not be opened (the tree route did not reach it), so no snippet was inserted and nothing was measured. Not a product finding"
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
    res MD-SNIPPET-WORD-PY "the python arm runs in a python file: the status line reads the python language before a keystroke goes in" 0 "WRONG FILE: the status line reads '$LANG_PY' where this arm means '$PYTHON_EXPECT', so this is not the python editor and nothing here is a control for anything"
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
      res MD-SNIPPET-WORD-PY "a completion list that was counted is also a window on screen (the item count and a placement line agree)" 0 "the list was counted and neither carrier saw a window: items=$PY_ITEMS with '${PY_LINE:-no line}', and no popup-hide line either. This arm is not a usable control in this state. $ART_PY"
    else
      res MD-SNIPPET-WORD-PY "a prefix confirmed in the dump is followed by a placement line for the window" 0 "no placement line at all after the prefix was confirmed in the dump ('${PY_LINE:-none}') and no popup-hide line, so this arm cannot show the reader a popup and is not a usable control. $ART_PY"
    fi
  fi
else
  resn MD-SNIPPET-WORD-PY "the python control runs through the tree route, so probe.py must be open in it first" "probe.py could not be opened (the tree route did not reach it), so the positive control was not run. Not a product finding"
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

# --- MD-SNIPPET-PACKS, MD-SNIPPET-EXT and MD-SNIPPET-PACKS-POPUP: WHICH LANGUAGES HAVE A PACK AT ALL ---------------
# THE DEFECT THESE MEASURE IS SILENCE. canonicalLanguage passed any alias it did not recognise straight through, so an
# extension the editor colours resolved to a language with no pack, the popup opened with nothing in it, and nothing in
# the app said so. Four languages had no pack at all (ruby, html, css, xml) and seventeen extensions resolved to none
# (.pyi .pxd .pyx .mts .cts .c++ .hh .hxx .h++ .ino .htm .svg .ini .cfg .conf .service .env). The JVM test asserts a copy
# of Syntax.kt's extension map, because Syntax.kt imports sora and android and cannot compile in that harness - so a new
# extension there is INVISIBLE to it, and these rows are the only thing that sees the editor's real table.
#
# WHICH LANGUAGE NAMES ARE OBSERVED AND WHICH ARE THE MAP'S. None of them were seen by the author of this script: it was
# written off the tree, not run. The expected name in each table comes from Syntax.languageName's map, and it is NOT
# asserted - a mismatch is recorded in the cell as "said 'X' (map says 'Y')" rather than reding, because an expectation
# taken from a map that is then read as the app's fault is a row defect wearing a product defect's clothes. What IS
# asserted is the body that lands in the buffer: a snippet only commits if a pack fired, and a pack only fires for a
# language, so the commit is the claim and the name is the record.
#
# EVERY ROW NAMES THE LANGUAGE IT ACTUALLY GOT, NOT THE ONE IT ASKED FOR. The status line is read from the dump before any
# key is pressed, and a language that is not the expected one is reported as WRONG FILE by name - the shape MD-SNIPPET-WORD
# already uses. A popup that appeared for another language would otherwise make these rows green while measuring something
# else.
#
# MD-SNIPPET-CONTROL (ctrl.zzz, no grammar and no pack) is what gives all three meaning and it still holds: no extension
# maps to .zzz, so its language has no pack whether or not these four exist.
PACK_DIR=/sdcard/Documents/kpproj
# file<TAB>the language the status line must read<TAB>prefix to type<TAB>the text that must land in the buffer
PACK_TABLE='probe.rb	Ruby	def	def name()
probe.html	HTML	html5	<!DOCTYPE html>
probe.css	CSS	rule	selector {
probe.xml	XML	decl	<?xml version="1.0"'
# ONE ID FOR ALL FOUR BY DESIGN (MD-SNIPPET-PACKS): it is one table and one measurement shape, and the clause names the
# four languages so a missing one is visible in the cell rather than inferred from a count.
PACK_TOTAL=0; PACK_GOOD=0; PACK_BAD=""; PACK_EV=""
while IFS=$'\t' read -r pf pl pp pfr; do
  [ -n "$pf" ] || continue
  PACK_TOTAL=$((PACK_TOTAL+1))
  printf 'probe\n' > "$OUT/$pf"
  adb push "$OUT/$pf" "$PACK_DIR/$pf" >/dev/null 2>&1
  if ! open_fixture "^$pf\$" 'probe'; then
    PACK_BAD="$PACK_BAD $pf(never opened)"
    PACK_EV="$PACK_EV $pf:not-open;"
    continue
  fi
  key enter; txt "$pp"; sleep 1; shot "pack-$pf-before"
  # A DUMP THAT WAS NOT TAKEN IS NOT A PRODUCT FINDING. grep on a file that was never written answers "no match", which
  # would read as the app not committing; the read's own status is what separates the two.
  if ! dump "pack-$pf-before" >/dev/null; then
    PACK_BAD="$PACK_BAD $pf(no read: $(dump_reason))"; PACK_EV="$PACK_EV $pf:no-read;"; continue
  fi
  LANG_P=$(editor_lang "pack-$pf-before")
  case "$LANG_P" in
    ""|Plain*|plain*)
      PACK_BAD="$PACK_BAD $pf(status line reads '$LANG_P': no grammar resolved, so this is not a $pl file)"
      PACK_EV="$PACK_EV $pf:lang='$LANG_P';"; continue ;;
  esac
  ctrl space; sleep 1; key enter; sleep 1
  shot "pack-$pf"
  if ! dump "pack-$pf" >/dev/null; then
    PACK_BAD="$PACK_BAD $pf(no read after the press: $(dump_reason))"; PACK_EV="$PACK_EV $pf:no-read-after;"; continue
  fi
  if grep -qF -- "$pfr" "$OUT/pack-$pf.xml"; then
    PACK_GOOD=$((PACK_GOOD+1)); PACK_EV="$PACK_EV $pf:said '$LANG_P' (map: '$pl') committed;"
  else
    PACK_BAD="$PACK_BAD $pf(no '$pfr' in the buffer)"
    PACK_EV="$PACK_EV $pf:said '$LANG_P' no-commit;"
  fi
done <<PACKS
$PACK_TABLE
PACKS
if [ "$PACK_GOOD" = "$PACK_TOTAL" ] && [ "$PACK_TOTAL" -gt 0 ]; then
  res MD-SNIPPET-PACKS "a file in each of the four languages that had no pack commits that language's snippet: ruby, html, css and xml, each read back from the editor's own text after prefix, Ctrl+Space and Enter, with the status line's language checked first ($PACK_GOOD of $PACK_TOTAL)" 1 "each language named:${PACK_EV} see pack-probe.rb.png pack-probe.html.png pack-probe.css.png pack-probe.xml.png"
elif [ -z "$PACK_BAD" ]; then
  resn MD-SNIPPET-PACKS "a file in each of the four languages that had no pack commits that language's snippet" "the table ran no cases, so nothing was measured"
else
  res MD-SNIPPET-PACKS "a file in each of the four languages that had no pack commits that language's snippet: ruby, html, css and xml" 0 "failed:$PACK_BAD - each name says whether the file never opened, the status line named another language, or the body did not land.${PACK_EV}"
fi

# THE SEVENTEEN EXTENSIONS THAT RESOLVED TO A LANGUAGE WITH NO PACK. The claim is narrower than the row above: the
# extension resolves to a language that HAS a pack, so this reads the status line's language and then the committed body.
# The language the editor names is not always the pack's name - .mts is "TypeScript" and takes the JavaScript pack, .ino is
# "C++" and takes the C one - and that is the point of asserting both.
EXT_TABLE='pyi	Python	def	def name(
pxd	Python	def	def name(
pyx	Python	def	def name(
mts	TypeScript	fn	function name(
cts	TypeScript	fn	function name(
c++	C++	inc	#include <stdio.h>
hh	C++	inc	#include <stdio.h>
hxx	C++	inc	#include <stdio.h>
h++	C++	inc	#include <stdio.h>
ino	C++	inc	#include <stdio.h>
htm	HTML	html5	<!DOCTYPE html>
svg	XML	decl	<?xml version="1.0"
ini	TOML	table	[table]
cfg	TOML	table	[table]
conf	TOML	table	[table]
service	TOML	table	[table]
env	Shell	sh	#!/bin/sh'
EXT_TOTAL=0; EXT_GOOD=0; EXT_BAD=""; EXT_EV=""
while IFS=$'\t' read -r xe xl xp xfr; do
  [ -n "$xe" ] || continue
  EXT_TOTAL=$((EXT_TOTAL+1))
  xf="probe.$xe"
  printf 'probe\n' > "$OUT/$xf"
  adb push "$OUT/$xf" "$PACK_DIR/$xf" >/dev/null 2>&1
  if ! open_fixture "^probe\\.$xe\$" 'probe'; then
    EXT_BAD="$EXT_BAD .$xe(never opened)"; EXT_EV="$EXT_EV .$xe:not-open;"; continue
  fi
  key enter; txt "$xp"; sleep 1; shot "ext-$xe-before"
  if ! dump "ext-$xe-before" >/dev/null; then
    EXT_BAD="$EXT_BAD .$xe(no read: $(dump_reason))"; EXT_EV="$EXT_EV .$xe:no-read;"; continue
  fi
  LANG_X=$(editor_lang "ext-$xe-before")
  case "$LANG_X" in
    ""|Plain*|plain*)
      EXT_BAD="$EXT_BAD .$xe(status line reads '$LANG_X': the extension resolved to no grammar at all)"
      EXT_EV="$EXT_EV .$xe:lang='$LANG_X';"; continue ;;
  esac
  ctrl space; sleep 1; key enter; sleep 1
  shot "ext-$xe"
  if ! dump "ext-$xe" >/dev/null; then
    EXT_BAD="$EXT_BAD .$xe(no read after the press: $(dump_reason))"; EXT_EV="$EXT_EV .$xe:no-read-after;"; continue
  fi
  if grep -qF -- "$xfr" "$OUT/ext-$xe.xml"; then
    EXT_GOOD=$((EXT_GOOD+1)); EXT_EV="$EXT_EV .$xe:said '$LANG_X' (map: '$xl') committed;"
  else
    EXT_BAD="$EXT_BAD .$xe(no '$xfr' in the buffer)"; EXT_EV="$EXT_EV .$xe:said '$LANG_X' no-commit;"
  fi
done <<EXTS
$EXT_TABLE
EXTS
if [ "$EXT_GOOD" = "$EXT_TOTAL" ] && [ "$EXT_TOTAL" -gt 0 ]; then
  res MD-SNIPPET-EXT "an extension that had no pack resolves to a language that HAS one: .pyi .pxd .pyx .mts .cts .c++ .hh .hxx .h++ .ino .htm .svg .ini .cfg .conf .service .env, each file opened, its status line read, and that language's snippet committed ($EXT_GOOD of $EXT_TOTAL)" 1 "each extension named:${EXT_EV}"
elif [ -z "$EXT_BAD" ]; then
  resn MD-SNIPPET-EXT "an extension that had no pack resolves to a language that has one" "the table ran no cases, so nothing was measured"
else
  res MD-SNIPPET-EXT "an extension that had no pack resolves to a language that has one: .pyi .pxd .pyx .mts .cts .c++ .hh .hxx .h++ .ino .htm .svg .ini .cfg .conf .service .env" 0 "failed:$EXT_BAD - each name says whether the file never opened, the status line named another language, or the body did not land.${EXT_EV}"
fi

# --- MD-SNIPPET-PACKS-POPUP: the popup itself, in a .rb file ---------------------------------------------------------
# A DIFFERENT MEASUREMENT FROM THE ROW ABOVE, and it exists for a reason the JVM test cannot cover: that test asserts a copy
# of Syntax.kt's extension map, so an extension added to the real table is invisible to it. This row opens a .rb, reads the
# status line first (a popup that appeared for another language would otherwise be green while measuring something else),
# types the pack's prefix, presses Ctrl+Space, and requires a DRAWN window with a member count above zero.
printf 'probe\n' > "$OUT/probe.rb"
adb push "$OUT/probe.rb" "$PACK_DIR/probe.rb" >/dev/null 2>&1
if ! open_fixture '^probe\.rb$' 'probe'; then
  resn MD-SNIPPET-PACKS-POPUP "a .rb file resolves to Ruby and its popup offers the pack's members" "probe.rb could not be opened, so the popup was never asked for. Not a product finding"
else
  key enter; txt "def"; sleep 1; shot md-rb-before; texts md-rb-before >/dev/null
  LANG_RB=$(editor_lang md-rb-before)
  if [ "$LANG_RB" != "Ruby" ]; then
    # THE CLAUSE CARRIES BOTH HALVES IT CAN REFUTE, so a red here says which one failed: that a .rb file resolves to
    # Ruby, or that its popup offers the pack. A plain-text status line is the strongest form of the first finding - it
    # means the grammar table lost .rb - and it is named as that rather than as "another language".
    case "$LANG_RB" in
      ""|Plain*|plain*) RB_WHY="the status line reads '$LANG_RB': .rb resolved to NO grammar, which is the strongest form of this finding - the editor's own extension table has lost it" ;;
      *) RB_WHY="the status line reads '$LANG_RB' where the claim is Ruby, so the popup below would not be ruby's" ;;
    esac
    res MD-SNIPPET-PACKS-POPUP "a .rb file resolves to Ruby and its popup offers the pack's members" 0 "WRONG FILE: $RB_WHY"
  else
    MKR=$(log_mark); ctrl space; sleep 1
    RB_DRAWN=$(popup_drawn_since "$MKR" 8) || true
    shot md-rb-popup
    RB_ITEMS=$(popup_items_since "$MKR"); RB_LINE=$(popup_line_since "$MKR")
    key esc; sleep 1; shot md-rb-after
    RB_HIDE=$(popup_was_showing_since "$MKR")
    ART_RB=$(artifact_state md-rb-before.png md-rb-popup.png md-rb-after.png)
    RB_OK=0; { [ -n "$RB_DRAWN" ] || [ -n "$RB_HIDE" ]; } && RB_OK=1
    if [ -z "$RB_ITEMS" ]; then
      # AN UNREAD COUNT IS NOT AN EMPTY POPUP. The item count comes from the app's own placement line; if that line was
      # not there the row has nothing to judge, and reporting it as "offered nothing" would accuse the product of the
      # instrument's silence.
      resn MD-SNIPPET-PACKS-POPUP "a .rb file resolves to Ruby and its popup offers the pack's members" "the item count could not be read from the app's own placement line ('${RB_LINE:-no line}'), so an empty popup and an unread count cannot be told apart. The drawn window was '${RB_DRAWN:-nothing}'. Not a product finding"
    elif [ "$RB_OK" = 1 ] && [ "$RB_ITEMS" -gt 0 ]; then
      res MD-SNIPPET-PACKS-POPUP "a .rb file resolves to Ruby and its popup offers the pack's members: in probe.rb (status line '$LANG_RB') the prefix 'def' plus Ctrl+Space gives a window on screen (${RB_DRAWN:-no placement line}${RB_HIDE:+ / '$RB_HIDE'}) carrying ${RB_ITEMS} item(s)" 1 "see md-rb-before.png md-rb-popup.png md-rb-after.png; $ART_RB; file: $LANG_RB; items: ${RB_ITEMS:-none}; line: ${RB_LINE:-none}"
    else
      res MD-SNIPPET-PACKS-POPUP "a .rb file resolves to Ruby and its popup offers the pack's members: in probe.rb (status line '$LANG_RB') the prefix 'def' plus Ctrl+Space" 0 "no drawn window with items: '${RB_DRAWN:-no placement line}${RB_HIDE:+ / '$RB_HIDE'}' (items=${RB_ITEMS:-none}, '${RB_LINE:-no line}'). The pack exists in the buffer path (MD-SNIPPET-PACKS), so a popup that does not offer it is the finding. $ART_RB"
    fi
  fi
fi

# ===== SNIPPET-YAML-TOML-JSON: the three packs that landed on 2026-12-26 (report 2026-12-26-584e5f3.md) =====
# One row, three files: each pack's prefix plus Ctrl+Space plus Enter must commit the EXPANDED BODY, not the word. The
# bodies are SnippetEngine's own plain text - "key: value" for yaml's kv, "[table]" for toml's table, "\"key\": value"
# for json's kv - and none of them is something the identifier completer can produce, which is what makes the row a
# test of the pack rather than of the popup.
printf 'marker: yaml\n' > "$OUT/probe.yaml"
printf 'marker = "toml"\n' > "$OUT/probe.toml"
printf '{"marker": "json"}\n' > "$OUT/probe.json"
adb push "$OUT/probe.yaml" /sdcard/Documents/kpproj/probe.yaml >/dev/null
adb push "$OUT/probe.toml" /sdcard/Documents/kpproj/probe.toml >/dev/null
adb push "$OUT/probe.json" /sdcard/Documents/kpproj/probe.json >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/probe.yaml >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/probe.toml >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/probe.json >/dev/null 2>&1
sleep 2
YOK=0; TOK=0; JOK=0; YB=''; TB=''; JB=''
if open_fixture 'probe\.yaml' 'marker: yaml'; then
  key enter; txt "kv"; sleep 1; ctrl space; sleep 2; key enter; sleep 1; texts snip-yaml >/dev/null
  YB=$(grep -o 'text="[^"]*key: value[^"]*"' "$OUT/snip-yaml.xml" | head -1); [ -n "$YB" ] && YOK=1
fi
if open_fixture 'probe\.toml' 'marker = "toml"'; then
  key enter; txt "table"; sleep 1; ctrl space; sleep 2; key enter; sleep 1; texts snip-toml >/dev/null
  TB=$(grep -o 'text="[^"]*\[table\][^"]*"' "$OUT/snip-toml.xml" | head -1); [ -n "$TB" ] && TOK=1
fi
if open_fixture 'probe\.json' '"marker": "json"'; then
  key enter; txt "kv"; sleep 1; ctrl space; sleep 2; key enter; sleep 1; texts snip-json >/dev/null
  JB=$(grep -o 'text="[^"]*key\\": value[^"]*"' "$OUT/snip-json.xml" | head -1); [ -n "$JB" ] && JOK=1
fi
res SNIPPET-YAML-TOML-JSON "the yaml, toml and json packs expand in the editor: yaml kv -> 'key: value' ($YOK), toml table -> '[table]' ($TOK), json kv -> '\"key\": value' ($JOK)" \
  $([ "$YOK" = 1 ] && [ "$TOK" = 1 ] && [ "$JOK" = 1 ] && echo 1 || echo 0) "snip-yaml.xml snip-toml.xml snip-json.xml; probe.yaml probe.toml probe.json"

# ===== SNIP-WORD: ${TM_CURRENT_WORD}, the one variable no shipped pack uses =====
# WHY THIS ROW NEEDS A FIXTURE PACK. SnippetEngine expands ${TM_CURRENT_WORD} from the word the caret is in, and it is
# JVM-tested, but no snippet in any of the ten built-in packs uses a TM_ variable at all: `grep TM_CURRENT_WORD` across the
# packs is zero. So there is nothing in the product to type into, and a row that types a prefix anyway measures completion,
# which is exactly what MD-SNIPPET-WORD, -CTRL and -PY already do - ROW_RENAMES.md says so in as many words.
#
# The project's own pack is what makes the row possible: .keyport/snippets.json beside the fixture, read by
# SnippetPackLoad and passed to SnippetEngine.expandAll's `extra` parameter. That parameter existed and checked `extra`
# FIRST since it was written, with no call site ever passing it; this row is the first thing to feed it on a device.
#
# TWO ARMS, IN THIS ORDER, BECAUSE THE FAILURE MODES DIFFER:
#   A. prefix `lit` -> body `LITBODY` proves the PROJECT PACK LOADED. Without it, an arm that shows no expansion cannot
#      tell "the loader never read the file" from "the variable expanded to nothing", and those are different findings
#      with different owners.
#   B. prefix `tmword` -> body log.info("${TM_CURRENT_WORD}") proves the variable carries the word the caret was in. The
#      word at expansion time is the prefix itself, which is what the variable means when a snippet is triggered by its
#      own prefix: a build where the context was never filled prints log.info("") and this row reds on arm B alone.
#
# NEVER RUN: this row has no device result behind it. It landed with the loader it depends on.
mkdir -p "$PACK_DIR/.keyport" 2>/dev/null
printf '%s\n' '{"Literal": {"prefix": "lit", "body": ["LITBODY"]}, "Word": {"prefix": "tmword", "body": ["log.info(\"${TM_CURRENT_WORD}\")"]}}' > "$OUT/snippets.json"
adb push "$OUT/snippets.json" "$PACK_DIR/.keyport/snippets.json" >/dev/null 2>&1
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d "file://$PACK_DIR/.keyport/snippets.json" >/dev/null 2>&1
sleep 2
if open_fixture 'probe\.kt' 'class Probe'; then
  key enter; txt "lit"; sleep 1; key tab; sleep 1; texts snip-word-a >/dev/null
  A_LIT=$(grep -o 'text="[^"]*LITBODY[^"]*"' "$OUT/snip-word-a.xml" | head -1)
  if [ -z "$A_LIT" ]; then
    resn MD-SNIP-WORD-PACK "the project's .keyport/snippets.json reaches the editor: a snippet in it expands" "the fixture pack was pushed to $PACK_DIR/.keyport/snippets.json and the prefix 'lit' did not expand to LITBODY in probe.kt, so the project pack never reached the engine and nothing is claimed about \${TM_CURRENT_WORD}. Either the loader did not read the file or the build predates it - not a product finding until the pack is known to load"
    resn MD-SNIP-WORD "\${TM_CURRENT_WORD} expands to the word the caret was in" "the project pack did not load (see MD-SNIP-WORD-PACK), so there was no snippet using \${TM_CURRENT_WORD} to trigger and nothing was measured"
  else
    res MD-SNIP-WORD-PACK "the project's .keyport/snippets.json reaches the editor: a snippet in it expands" 1 "the prefix 'lit' committed LITBODY in probe.kt; see snip-word-a.xml"
    key enter; txt "tmword"; sleep 1; key tab; sleep 1; shot snip-word-b; texts snip-word-b >/dev/null
    B_WORD=$(grep -o 'text="[^"]*log\.info([^"]*tmword[^"]*"' "$OUT/snip-word-b.xml" | head -1)
    B_EMPTY=$(grep -o 'text="[^"]*log\.info(&quot;&quot;)[^"]*"' "$OUT/snip-word-b.xml" | head -1)
    res MD-SNIP-WORD "\${TM_CURRENT_WORD} expands to the word the caret was in: with the project pack loaded (arm A committed LITBODY), the snippet whose body is log.info(\"\${TM_CURRENT_WORD}\") is triggered by typing 'tmword' and lands as log.info(\"tmword\")" \
      $([ -n "$B_WORD" ] && echo 1 || echo 0) "arm A: LITBODY committed; arm B: editor carries '${B_WORD:-nothing matching}', and the empty-expansion shape '${B_EMPTY:-none}' is what a build without the context prints. NEVER RUN: no device result behind this row. See snip-word-a.xml snip-word-b.png; file: probe.kt"
  fi
else
  resn MD-SNIP-WORD-PACK "the project's .keyport/snippets.json reaches the editor: a snippet in it expands" "probe.kt could not be opened (the tree route did not reach it), so the pack was never exercised. Not a product finding"
  resn MD-SNIP-WORD "\${TM_CURRENT_WORD} expands to the word the caret was in" "probe.kt could not be opened, so no snippet was triggered and nothing was measured"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
