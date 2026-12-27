#!/usr/bin/env bash
# KeyPort markdown task-list rows (adb on an emulator). Usage: md_task_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THE SIGNAL IS THE PANE'S OWN TEXT NODES
#   A task item - `- [ ] thing` / `- [x] thing` - used to preview as the literal string "[ ] thing" / "[x] thing":
#   the parser recorded the state and the flattener turned it into a bullet whose MARKER was that string, so a
#   README's checklist arrived in the pane as punctuation. The feature is a box, so the row reads the box: the pane
#   draws the glyph as its own text node, and a dump of a correct build carries text="☐" for an open item and
#   text="☑" for a done one and carries no node whose text holds "[ ]" or "[x]" any more.
#
#   THE CONTROL IS IN THE SAME RUN, and it is the one this row would be worthless without. A grep for the absence of
#   "[ ]" passes on a build with no preview code in it at all, and passes on a dump taken of the wrong screen. So the
#   row dumps the EDITOR first, where the raw markdown is on screen: those literals have to be there. If the reader
#   cannot see them where they certainly are, its silence about the preview means nothing, and the row fails on the
#   control clause rather than passing on the main one.
#
#   THE SECOND ROW IS A DIFFERENTIAL, because a checkbox item that changes where a nested list hangs is a regression
#   in something that already worked, and a row written for the box would not look for it. The fixture carries the
#   same child list under a bullet and under a checkbox. The bullet pair has to show the reader can see indentation at
#   all (child right of its parent); the checkbox pair then has to hang at the same x as the bullet pair.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# lib_closure_check NAMED THIS MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS: the lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time.
. "$(dirname "$0")/lib/screen.inc.sh"   # status/txt: ready.inc.sh's cold start calls both
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE GUARD'S OWN HELPER. row_cells.inc.sh's row_guard_fail() calls alive() to tell a dead app from a missing helper, and
# a driver that does not define it makes bash answer 127, which the guard correctly reports as a harness fault - all four
# rows of this file came back NO-SIGNAL for exactly that on run 50644709821. The retry is caret_rows.sh's: one failed pidof
# is not a death certificate, because adb drops calls under load, and this row must not read that as a crash.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"   # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_tap()/text_attrs_bounds(): the node readers
. "$(cd "$(dirname "$0")" && pwd)/lib/ed_end.inc.sh"   # ed_end_read/ed_end_ok: did the editor node carry the end of the document
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"   # resn(): NO-SIGNAL with its cause named, for a row that measured nothing

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }
# left edge of the node whose attribute text is exactly this: the indent measure the nesting row compares
left_of() { text_attrs_bounds "$OUT/$1.xml" "text=\"$2\"" 2>/dev/null | cut -d' ' -f1; }

# The fixture. One checkbox open, one done, then the same child list under a checkbox and under a bullet - the two
# pairs the nesting row compares. Nothing binary, nothing generated: the markdown is the whole fixture.
printf '# Tasks\n\n- [ ] todo item\n- [x] done item\n\n- [ ] boxed parent\n    - child of box\n- bullet parent\n    - child of bullet\n' > "$OUT/tasks.md"
echo "== fixture on the host:"; ls -l "$OUT/tasks.md" 2>&1
if [ ! -s "$OUT/tasks.md" ]; then
  echo "| MD-TASK-FIXTURE | the fixture markdown exists on the runner | FAIL | the generator wrote no tasks.md; no row below it can mean anything |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 1
fi

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell mkdir -p /sdcard/Documents/kpproj
adb push "$OUT/tasks.md" /sdcard/Documents/kpproj/tasks.md >/dev/null
adb shell am force-stop com.google.android.documentsui; fresh clear

# The device copy's size, read the same way: an adb call that returns nothing is a device that did not answer, not a
# file of zero bytes, and the comparison below is between two sizes.
DEV_MD=$(adb shell "wc -c < /sdcard/Documents/kpproj/tasks.md 2>/dev/null" | tr -dc '0-9'); [ -n "$DEV_MD" ] || DEV_MD="unread"
# THE FIXTURE IS CHECKED AS A DOCUMENT, NOT AS "MORE THAN ZERO BYTES". A generator that stops early leaves a file that
# "> 0" calls a fixture, and then every row below reports on a document that is not the one it describes - the md_image
# leg spent a day on exactly that, where a printf ate "%20" and the fixture lost its third image. So the host byte count
# is read, the line the rows below depend on is looked for, and the device copy has to match the host's size.
# THE STATUS IS KEPT, NOT SWALLOWED. This row wrote tasks.md into its own $OUT minutes earlier, so a failed read is the
# write not landing or the file being removed - an anomaly about the row's own setup, not a tasks.md without its checked
# item, and never a zero. Both reads say "unread" when they cannot be read.
if [ -r "$OUT/tasks.md" ]; then
  MD_HOST=$(wc -c < "$OUT/tasks.md" | tr -dc '0-9'); [ -n "$MD_HOST" ] || MD_HOST="unread"
  BOX_LINE=$(grep -c '^- \[x\] done item$' "$OUT/tasks.md"); _blrc=$?
  [ "$_blrc" -le 1 ] || BOX_LINE="unread"
else
  MD_HOST="unread"; BOX_LINE="unread"
fi
# NO FILE ON THE DEVICE IS THIS BOX'S STATE, NOT THE PRODUCT'S. This row now carries the host-side comparison the markdown
# batch added, and that comparison stays a FAIL - a fixture that lost a line is a fixture defect. What it could not say is
# the case below it: the file was never pushed at all, and then every clause is a fact about a file that does not exist.
if [ "${DEV_MD:-0}" -gt 0 ] 2>/dev/null; then
res MD-TASK-FIXTURE "precondition, read from the device: tasks.md is $DEV_MD bytes there against $MD_HOST written on the host, and it carries the checked item the box rows read ($BOX_LINE). Every row below is conditional on it" $([ "$DEV_MD" = "$MD_HOST" ] && [ "$BOX_LINE" != unread ] && [ "$BOX_LINE" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"
else
  precondition_row "MD-TASK-FIXTURE" "precondition, read from the device: the fixture is on the device with the bytes this run pushed" "tasks.md reads ${DEV_MD:-nothing} on the device, so the push never landed. This is a harness fact, not a product finding"
fi

for try in 1 2 3; do
  cshift o; sleep 12
  for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# OPENING THE FIXTURE IS A MEASUREMENT, NOT A HOPE. Run 50672212786 read a screen the fixture was never on: the editor dump
# carried zero literal markers, which is MD-TASK-BOX's own control, so BOX and NEST had nothing to measure - and the route
# was the cause. It tapped the folder and then the file, and the tree is a TOGGLE: tapping an already-expanded folder
# collapses it and the file row goes away. The folder is now tapped only when the file row is not on screen, and the open
# is verified by waiting for the fixture's own text before anything is read.
open_fixture() {
  local i k
  for i in 1 2 3; do
    dump tree >/dev/null 2>&1
    if grep -q 'text="tasks\.md"' "$OUT/tree.xml"; then tapt tree '^tasks\.md$' >/dev/null 2>&1
    else tapt tree '^kpproj$' >/dev/null 2>&1; fi
    for k in 1 2 3 4 5 6; do
      texts ed >/dev/null 2>&1
      grep -q 'text="[^"]*todo item' "$OUT/ed.xml" && return 0
      sleep 1
    done
  done
  return 1
}

want_open
OPENED=0; open_fixture && OPENED=1
shot md-task-editor

# A ZERO FROM THE EDITOR NODE IS A READING ONLY WHEN THE EDITOR RENDERED THE END OF THE DOCUMENT: lib/ed_end.inc.sh
# reads the node and decides, and its self-test shows it refusing a prefix cut, so this is an instrument and not a
# promise. This fixture is nine lines, the longest of the four markdown scripts, which makes it the one where a short
# render would silently shorten the marker count below.
ED_LAST=$(tail -1 "$OUT/tasks.md" 2>/dev/null)
ED_READ=$(ed_end_read "$OUT/ed.xml")
ED_LEN=0; ED_TAIL=''
IFS=$'\t' read -r ED_LEN ED_TAIL <<< "$ED_READ"
ED_OK=0; ed_end_ok "$OUT/ed.xml" "$ED_LAST" && ED_OK=1
if [ "$ED_OK" = 1 ]; then
  res MD-TASK-EDITOR-TEXT "the editor node in this dump carries the end of the fixture, so a marker count taken from it is a reading: its text ends with the fixture's last line ('$ED_LAST'), and it carried $ED_LEN characters whose last line is '$ED_TAIL'. A dump whose editor node stops short cannot tell a marker that is absent from a line that was never rendered, and the count below would be short for a reason that is not the product" 1 "editor node: $ED_LEN chars, last line '$ED_TAIL'; fixture last line: '$ED_LAST'; see md-task-editor.png"
else
  # A READING THAT DID NOT REACH THE END OF THE DOCUMENT IS NOT A PRODUCT VERDICT. Report 2026-12-27 13:13 (out-b5-md_task_rows)
  # published this row FAIL "editor node: 0 chars, last line ''" over a screen the fixture never reached - a harness reading,
  # and the four rows under it already said "Not a product finding". It is NO-SIGNAL naming the numbers instead.
  precondition_row MD-TASK-EDITOR-TEXT "the editor node in this dump carries the end of the fixture, so a marker count taken from it is a reading" "the editor node read $ED_LEN characters and ended '$ED_TAIL' where the fixture's last line is '$ED_LAST' - the dump does not reach the end of the document, so a zero below cannot tell a marker that is absent from a line that was never rendered (ed.xml, md-task-editor.png)"
fi
# THE CONTROL: the editor is showing the raw markdown, so the literals ARE there. Counted as occurrences, because a
# uiautomator dump is one line and `grep -c` on it can only ever say 0 or 1.
# AND WHERE IT IS, NOT WHERE ITS NODE IS. The editor exposes its whole buffer as one text node, so
# `grep -o 'text="[^"]*\[[ xX]\]'` matched that node ONCE however many markers the buffer carried: this row demanded two
# and could never see them. Run 51754119846 redded it at 1 on a screen that carried the fixture, and the four rows under
# it went NO-SIGNAL on a build whose preview dump in the same run drew both boxes.
LIT_ED=$(python3 - "$OUT/ed.xml" <<'PYL'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
print(sum(len(re.findall(r'\[[ xX]\]', html.unescape(m))) for m in re.findall(r' text="([^"]*)"', x)))
PYL
)
if [ "$OPENED" = 1 ] && [ "$LIT_ED" -ge 2 ] 2>/dev/null; then
  res MD-TASK-OPEN "the fixture is on screen in the editor before either row below reads anything: after the tree route the editor dump carries its text ($LIT_ED literal markers, expect 2 or more; the editor node read $ED_LEN characters and ended '$ED_TAIL', see MD-TASK-EDITOR-TEXT). This is the precondition run 50672212786 was missing - without it BOX and NEST report on a screen the fixture was never on" 1 "see md-task-editor.png"
else
  # THE FIXTURE NOT BEING ON SCREEN IS THE HARNESS'S ROUTE, NOT A PRODUCT CLAIM. Same report as the row above: this row
  # FAILed "the editor dump carried 0 literal markers" while the rows it guards were already NO-SIGNAL for that reason.
  precondition_row MD-TASK-OPEN "the fixture is on screen in the editor before either row below reads anything" "after the tree route the editor dump carried $LIT_ED literal markers (expect 2 or more) and the editor node read $ED_LEN characters ending '$ED_TAIL' - the fixture was not on screen, so BOX and NEST would report on a screen the fixture was never on (md-task-editor.png)"
fi

cshift v; sleep 5; shot md-task; texts md-task >/dev/null
BOX=$(grep -o 'text="☐' "$OUT/md-task.xml" | wc -l)
CHK=$(grep -o 'text="☑' "$OUT/md-task.xml" | wc -l)
# THE PREVIEW DUMP CARRIES THE EDITOR UNDER THE PANE. The pane is composed over the editor in the same window, so the
# dump holds the Sora CodeEditor node with the whole buffer in its text - in run 51754119846's md-task.xml the ONLY node
# matching a literal marker is class=io.github.rosemoe.sora.widget.CodeEditor at [121,294][1080,2249], content-desc
# "Code editor", while the pane's own nodes are the box glyphs "☐ " and "☑ " beside their item text. Counting literals
# over the whole dump therefore measured the document behind the pane and could never reach 0 while the pane was up.
# The count is now over the pane's nodes: every node except the editor's.
LIT_PREV=$(python3 - "$OUT/md-task.xml" <<'PYL'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
n = 0
for node in re.findall(r'<node[^>]*>', x):
    if 'rosemoe.sora.widget.CodeEditor' in node or 'content-desc="Code editor"' in node:
        continue                       # the document the pane is drawn over, not something the pane drew
    t = re.search(r' text="([^"]*)"', node)
    if t:
        n += len(re.findall(r'\[[ xX]\]', html.unescape(t.group(1))))
print(n)
PYL
)
if [ "$LIT_ED" -lt 2 ] 2>/dev/null; then
  # AN UNMEASURED QUANTITY IS NOT A PRODUCT VERDICT. The control is empty, so the preview's zeros are not evidence that the
  # product is broken - they are evidence that nothing was on screen. NO-SIGNAL with the cause, and MD-TASK-OPEN above says why.
  resn MD-TASK-BOX "a task item previews as a box, not as punctuation" "the editor dump carried $LIT_ED literal markers, which is this row's control, so the fixture was not on screen; the preview's $BOX box(es) and $LIT_PREV literal(s) are not evidence of anything. Not a product finding - see MD-TASK-OPEN"
else
  res MD-TASK-BOX "a task item previews as a box, not as punctuation: two open items (☐ x$BOX), one done (☑ x$CHK), and no node in the pane carrying a literal '[ ]' or '[x]' any more ($LIT_PREV). The control is the editor dump taken first: it carried $LIT_ED of those literals, so the reader can see them where they certainly are" $([ "$BOX" = 2 ] && [ "$CHK" = 1 ] && [ "$LIT_PREV" = 0 ] && [ "$LIT_ED" -ge 2 ] 2>/dev/null && echo 1 || echo 0) "editor: md-task-editor.png ($LIT_ED literal markers); preview: md-task.png (☐ x$BOX, ☑ x$CHK, $LIT_PREV literal)"
fi

# THE NESTING, as a differential: the bullet pair proves the reader sees indentation at all, then the checkbox pair
# has to land on the same x. Comparing the two CHILDREN rather than each child to its own parent keeps the measure
# independent of how wide a bullet marker or a box glyph happens to be.
LB=$(left_of md-task 'bullet parent'); CB=$(left_of md-task 'child of bullet'); CX=$(left_of md-task 'child of box')
if [ "$LIT_ED" -lt 2 ] 2>/dev/null; then
  resn MD-TASK-NEST "the child of a checkbox item hangs where the child of a bullet hangs - a checkbox item must not change how a nested list sits" "the fixture was not on screen (the editor dump carried $LIT_ED literal markers), so there were no node bounds to compare: bullet parent '${LB:-none}', child of bullet '${CB:-none}', child of box '${CX:-none}'. Not a product finding - see MD-TASK-OPEN"
elif [ -z "$LB" ] || [ -z "$CB" ] || [ -z "$CX" ]; then
  # THE FIXTURE WAS ON SCREEN AND THE PREVIEW DUMP STILL CARRIED NONE OF ITS ITEMS. That is the preview not drawing, so it is
  # a product finding rather than an instrument one, and the cell says which bounds were missing.
  res MD-TASK-NEST "the child of a checkbox item hangs where the child of a bullet hangs - a checkbox item must not change how a nested list sits" 0 "the editor showed the fixture ($LIT_ED literal markers) and the preview dump carried none of its items: bullet parent '${LB:-none}', child of bullet '${CB:-none}', child of box '${CX:-none}'"
else
  D_CTRL=$((CB - LB)); D_BOX=$((CX - CB)); [ "$D_BOX" -lt 0 ] && D_BOX=$((-D_BOX))
  res MD-TASK-NEST "the child of a checkbox item hangs where the child of a bullet hangs - a checkbox item must not change how a nested list sits. Control: the bullet's child sits $D_CTRL px right of its parent, so the reader can see indentation; the checkbox's child is $D_BOX px off the bullet's child (allowed 4)" $([ "$D_CTRL" -gt 0 ] && [ "$D_BOX" -le 4 ] && echo 1 || echo 0) "left edges in md-task.xml: bullet parent $LB, child of bullet $CB, child of box $CX; see md-task.png"
fi

# TICKING A BOX FROM THE PANE. The pane draws the box; this taps it and then reads the EDITOR, because the edit has to
# land in the open buffer - undoable, and saved by the normal path - and not on disk behind the editor's back. The
# control is the editor dump taken BEFORE the tap: it carries "[ ] todo item", so a "[x] todo item" afterwards is this
# row's own change and not a fixture that was written ticked. A row that only re-read the pane would pass on a build
# whose box redraws itself and writes nothing.
ED_OPEN=$(grep -o 'text="[^"]*\[ \] todo item' "$OUT/ed.xml" | wc -l)
TAPPED=0
if [ "$LIT_ED" -ge 2 ] 2>/dev/null; then tap_text md-task '^\u2610' >/dev/null 2>&1 && TAPPED=1; fi
sleep 2; shot md-task-ticked; texts md-task-ticked >/dev/null 2>&1
# THE PANE HAS TO AGREE WITH THE BUFFER, and this is a row of its own because MD-TASK-TICK cannot see it: that row reads
# the editor after Esc and passes on a pane that is showing the state from before the tap. A preview that disagrees with
# the document it is previewing is a defect even when the edit landed, and a green TICK over a stale pane is exactly the
# pass-over-a-visible-defect this file exists to avoid. The control is MD-TASK-BOX's own count from the dump taken before
# the tap (two open boxes, one done): if the reader could not see those, this row says so instead of reading the silence.
BOX_AFTER=$(grep -o 'text="\u2610' "$OUT/md-task-ticked.xml" | wc -l)
CHK_AFTER=$(grep -o 'text="\u2611' "$OUT/md-task-ticked.xml" | wc -l)
if [ "$LIT_ED" -lt 2 ] 2>/dev/null || [ "$TAPPED" != 1 ]; then
  resn MD-TASK-TICK-PANE "the pane redraws after a tick, so the preview and the buffer never disagree" "no box was tapped in this run (editor literals $LIT_ED, tapped $TAPPED), so there is no after-state to read. Not a product finding - see MD-TASK-OPEN and MD-TASK-BOX"
else
  res MD-TASK-TICK-PANE "the pane redraws after a tick, so the preview and the buffer never disagree: the dump taken after the tap carries $BOX_AFTER open box(es) and $CHK_AFTER done one(s), against $BOX and $CHK in the dump before it - the box that was tapped is drawn ticked. Control: the before-dump's own counts, so a reader that could not see a box at all says so in MD-TASK-BOX rather than passing here" $([ "$BOX_AFTER" = 1 ] && [ "$CHK_AFTER" = 2 ] 2>/dev/null && echo 1 || echo 0) "before: md-task.png ($BOX open, $CHK done); after the tap: md-task-ticked.png ($BOX_AFTER open, $CHK_AFTER done). A red here with a green MD-TASK-TICK is a stale pane: the edit landed and the preview did not redraw"
fi
cshift v; sleep 3; shot md-task-ticked-editor; texts ed3 >/dev/null 2>&1
ED_TICK=$(grep -o 'text="[^"]*\[[xX]\] todo item' "$OUT/ed3.xml" | wc -l)
ED_STILL=$(grep -o 'text="[^"]*\[ \] todo item' "$OUT/ed3.xml" | wc -l)
if [ "$LIT_ED" -lt 2 ] 2>/dev/null; then
  resn MD-TASK-TICK "tapping a task item's box in the preview ticks it in the open document - the edit lands in the buffer, not on disk" "the fixture was not on screen (the editor dump carried $LIT_ED literal markers), so no box was tapped. Not a product finding - see MD-TASK-OPEN"
elif [ "$TAPPED" != 1 ]; then
  resn MD-TASK-TICK "tapping a task item's box in the preview ticks it in the open document - the edit lands in the buffer, not on disk" "the pane carried no node whose text starts with the open box glyph, so there was nothing to tap; the editor still reads $ED_OPEN unticked line(s). Not a product finding - see md-task.png"
else
  res MD-TASK-TICK "tapping a task item's box in the preview ticks it in the open document: after the tap and Esc, the editor's own dump carries the line ticked ($ED_TICK) and no longer carries it open ($ED_STILL). The control is the dump taken before the tap, which carried $ED_OPEN unticked line(s)" $([ "$ED_OPEN" -ge 1 ] && [ "$ED_TICK" -ge 1 ] && [ "$ED_STILL" = 0 ] 2>/dev/null && echo 1 || echo 0) "before: ed.xml ($ED_OPEN unticked); after: md-task-ticked.png, then the editor in md-task-ticked-editor.png ($ED_TICK ticked, $ED_STILL open)"
fi

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
