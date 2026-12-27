#!/usr/bin/env bash
# KeyPort R06 row: the focused pane is the pane that receives the typing and the save.
# Usage: r06_focus_rows.sh app-debug.apk outdir
#
# R06's acceptance line says "the focused pane has a blue border", which only a picture can judge. What focus
# means is that an edit lands in that pane's document, so that is what this row asserts: two different files in
# the two panes, Ctrl+2 to focus the right one, type, Ctrl+S, and then read both files back from the device.
# The edit must be in the file shown in the right pane and in no other file. A build whose focus never moves
# writes into the other document and fails, and so does a save that writes the wrong pane.
#
# Evidence is the accessibility tree (each pane's text is a node with bounds, so the side is known) plus the
# bytes on disk. No screenshot is used for a verdict.
#
# FOCUS_OFF=1 runs the same steps against a build whose Ctrl+1/Ctrl+2 do not move the focus
# (tools/qa/mutations/split-focus-off.patch). The row must FAIL there and FOCUSCTL passes only when it does.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r06-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one quote-aware node reader: text_attrs_tap, text_attrs_nodes
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v time > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# THE NODES ARE THE LIBRARY'S, THE NEEDLE IS THIS ROW'S. Both readers here carried `<node [^>]*>`, which stops at the first
# '>' inside an attribute: the needle was searched for in a node that could have been cut before its own text, and the
# answer was -1 for a label that was on the screen.
nodex() { # id needle -> x centre of the first text node containing the needle, or -1
  dump "$1" >/dev/null
  text_attrs_nodes "$OUT/$1.xml" "$OUT/$1.nodes.txt"
  python3 - "$OUT/$1.nodes.txt" "$2" <<'PYX'
import re,sys
for n in open(sys.argv[1],errors='ignore'):
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if t and b and sys.argv[2] in t.group(1):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2); sys.exit(0)
print(-1)
PYX
}
nodexy() { # id needle -> "x y" centre of the first text node containing the needle, or "-1 -1"
  dump "$1" >/dev/null
  text_attrs_nodes "$OUT/$1.xml" "$OUT/$1.nodes.txt"
  python3 - "$OUT/$1.nodes.txt" "$2" <<'PYX'
import re,sys
for n in open(sys.argv[1],errors='ignore'):
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if t and b and sys.argv[2] in t.group(1):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2, (a[1]+a[3])//2); sys.exit(0)
print(-1, -1)
PYX
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : PRECONDITION. The row ran and could not measure; never a pass, never a FAIL.
  local r=MANUAL; if $ADB get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "${3:+$3; }picker $(picker_cell)"
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
tap_text() { dump "$1" >/dev/null; text_attrs_tap "$OUT/$1.xml" "$2"; }   # the library's reader: quote-aware, unescaped compare
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
alive() { $ADB shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif ADB get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  [ "${PICKER_USED:-0}" = 1 ] && set -- "$1" "$2" "$3" "${4:+$4; }picker $(picker_cell)"
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
row() { if [ "${FOCUS_OFF:-0}" = 1 ]; then
    if [ "$3" = 1 ]; then res "$1-CTRL" "$2 [control build: focus does not move]" 0 "$4"; else res "$1-CTRL" "$2 [control build: focus does not move]" 1 "$4"; fi
  else res "$1" "$2" "$3" "$4"; fi; }
ADB=${ADB:-adb}
. "$(dirname "$0")/lib/safpick.inc.sh"   # the picker scroll: the list's own bounds and movement, not a coordinate and a count
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
SAF_WHY=
saf_open() { # name : the file is already in /sdcard/Download
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; ctrl o; sleep 4
# THE SCROLL IS THE LIST'S OWN BOUNDS AND THE LIST'S OWN MOVEMENT, NOT A COORDINATE AND A COUNT.
# `input swipe 400 1300 400 500` up to five times is a point in a 1080x2400 screen and an assumed depth: on a shorter
# screen the list was still showing rows when the loop gave up, and on any other width the swipe started outside the
# list. lib/safpick.inc.sh swipes a distance across the list's own bounds, stops when the row appears or when two
# successive dumps carry the same labels (a list that ended), and keeps the two failures apart: a list that ENDED is a
# NO-SIGNAL naming the rows it last showed, a list still moving when the bound ran out says it was still moving.
# The fallback below is KEPT, and it is why this was not converted blind: the picker can open on Recents or on another
# root, and scrolling that listing to its end never shows a Download file. The taps go back to Downloads and the same
# bounded scroll runs again from the top of that listing.
  SAF_WHY=
  picker_scroll_to "$1" && return 0
  SAF_WHY="$PICKER_WHY"
  tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Download$'; sleep 2
  picker_scroll_to "$1" && { SAF_WHY=; return 0; }
  SAF_WHY="$SAF_WHY; after switching to Downloads: $PICKER_WHY"
  echo "  SAF-PICKER NO-SIGNAL: $SAF_WHY" >&2
  return 1; }
catfile() { $ADB exec-out cat "/sdcard/Download/$1" 2>/dev/null; }
printf 'AAAFILE first line\nshared second line\n' > /tmp/f06a.txt
printf 'BBBFILE first line\nshared second line\n' > /tmp/f06b.txt
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
fixture_push /tmp/f06a.txt f06a.txt
fixture_push /tmp/f06b.txt f06b.txt
SIZE=$($ADB shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); W=${SIZE%x*}; H=${SIZE#*x}; W=${W:-1080}; H=${H:-1920}; HALF=$((W/2)); HALFH=$((H/2))
$ADB shell am start -n $PKG/.MainActivity >/dev/null; sleep 15

# ===== R06-FOCUS: the right pane is focused, the typing and the save land in the document it shows =====
fresh; saf_open f06a.txt; sleep 2
ctrl bsl; sleep 3                                   # Ctrl+\ splits the editor
saf_open f06b.txt; sleep 3                          # the second file opens in the focused pane
read -r XA YA <<< "$(nodexy r06a AAAFILE)"; read -r XB YB <<< "$(nodexy r06a BBBFILE)"
# The two panes are told apart by geometry, not assumed vertical: a horizontal split puts both markers at the
# same x and differs in y. Comparing x alone reported "one pane" for a build that had two.
GEOM=none; TWO=0
if [ "$XA" -ge 0 ] && [ "$XB" -ge 0 ]; then
  if [ "$XA" != "$XB" ]; then GEOM=vertical; TWO=1
  elif [ "$YA" != "$YB" ]; then GEOM=horizontal; TWO=1; fi
fi
ctrl 2; sleep 2                                     # Ctrl+2 moves the focus to the right pane
S0=$(status r06a)
txt "ZQ"; sleep 2
ctrl s; sleep 4
shot r06b
XZ=$(nodex r06b ZQ)
A=$(catfile f06a.txt); B=$(catfile f06b.txt)
echo "$A" > "$OUT/f06a-after.txt"; echo "$B" > "$OUT/f06b-after.txt"
CA=$(echo "$A" | grep -c ZQ); CB=$(echo "$B" | grep -c ZQ)
# Which file the second pane shows, from geometry alone: the pane with the greater x in a vertical split, the
# greater y in a horizontal one. If the two markers sit at the same point there is no second pane to identify,
# and the row says so instead of defaulting to one of them - the default is what let a row claim "that file
# changed: 1" while the saved bytes showed the other file had.
SECOND=none
if [ "$GEOM" = vertical ]; then SECOND=a; [ "$XB" -gt "$XA" ] && SECOND=b
elif [ "$GEOM" = horizontal ]; then SECOND=a; [ "$YB" -gt "$YA" ] && SECOND=b; fi
if [ "$SECOND" = a ]; then FOCUSED_CHANGED=$CA; OTHER_CHANGED=$CB; else FOCUSED_CHANGED=$CB; OTHER_CHANGED=$CA; fi
ONRIGHT=0
if [ "$GEOM" = vertical ]; then [ "$XZ" -gt "$HALF" ] && ONRIGHT=1
elif [ "$GEOM" = horizontal ]; then [ "$XZ" -ge 0 ] && [ "$(nodexy r06b ZQ | cut -d' ' -f2)" -gt "$HALFH" ] && ONRIGHT=1; fi
if [ "$TWO" = 0 ]; then
  resn R06-FOCUS "not reached: the two panes never showed two different files (AAAFILE at $XA,$YA, BBBFILE at $XB,$YB, split $W x $H); nothing was asserted about focus" \
    "r06a.xml r06b.png f06a-after.txt f06b-after.txt"
else
row R06-FOCUS "two files in the two panes ($GEOM split: AAAFILE at $XA,$YA, BBBFILE at $XB,$YB, $W x $H) -> Ctrl+2 focuses the second pane -> typing ZQ and Ctrl+S: the edit is drawn in it (ZQ at $XZ, on the second pane: $ONRIGHT) and saved into the file that pane shows (that file changed: $FOCUSED_CHANGED expect 1; the other file changed: $OTHER_CHANGED expect 0; status before the edit '$S0')" \
  $([ "$ONRIGHT" = 1 ] && [ "$FOCUSED_CHANGED" -ge 1 ] && [ "$OTHER_CHANGED" = 0 ] && echo 1 || echo 0) "r06a.xml r06b.png r06a-after.txt f06b-after.txt"
fi

if [ "${FOCUS_OFF:-0}" = 1 ]; then
  res FOCUSCTL "control build (Ctrl+1/Ctrl+2 do not move the focus): R06-FOCUS must go red" $(grep -q 'R06-FOCUS-CTRL | .*| PASS |' "$OUT/results.md" && echo 1 || echo 0) \
    "a row that still passes on this build cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
