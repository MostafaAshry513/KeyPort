#!/usr/bin/env bash
# KeyPort Arabic rows (kp-arabic-ime). Usage: arabic_ime_rows.sh app-debug.apk outdir
# EVERY row here is labelled NOT THE SOFT-KEYBOARD PATH except AR-SOFTKEY-HAND, which is the MANUAL row for
# the real device hand test. The runner has no Arabic keyboard layout (only Gboard, no Arabic subtype enabled)
# and adb cannot inject non-ASCII, so no device row may claim the soft keyboard produced the text.

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# QA: leave the runner's geometry as we found it, on exit as well as at the end of the run, so a later script
# never inherits 2400x1080. If the runner already carried an override we put that exact value back; we reset only
# when it carried none, so a harness that pins its own geometry keeps it.
ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r')
ORIGSIZE_OVR=$(echo "$ORIGSIZE" | sed -n 's/^Override size: *//p' | tr -d ' ')
ORIGDENS_OVR=$(echo "$ORIGDENS" | sed -n 's/^Override density: *//p' | tr -d ' ')
restorewm() {
  if [ -n "$ORIGSIZE_OVR" ]; then adb shell wm size "$ORIGSIZE_OVR" >/dev/null 2>&1; else adb shell wm size reset >/dev/null 2>&1; fi
  if [ -n "$ORIGDENS_OVR" ]; then adb shell wm density "$ORIGDENS_OVR" >/dev/null 2>&1; else adb shell wm density reset >/dev/null 2>&1; fi
}
trap 'restorewm' EXIT
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/focus_gate.inc.sh"   # focus_gate(): did each key this row sent reach the editor, and which of three ways it did not
. "$(dirname "$0")/lib/rows.inc.sh"
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): scroll a list by its own bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen   # resn(): the shared no-signal writer, for the case where the keys never arrived
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
# THE EDITOR'S OWN TEXT, NOT THE SAVED FILE. A row that only greps the file after Ctrl+S is judging the save path and the
# buffer at once, and a buffer that lost a letter while the file kept it (or the reverse) reads as one answer. The editor
# node publishes its visible text in the dump; bigfile_rows.sh reads it the same way.
edtext(){ python3 - "$OUT/$1.xml" <<'PYE'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    t = re.search(' text="([^"]*)"', n)
    print(html.unescape(t.group(1)) if t else ''); raise SystemExit(0)
PYE
}
# THE CARET IS DRAWN, AND A FRAME IS THE ONLY THING THAT SAYS SO. The status line is app state: it moves when the buffer's
# caret moves even if nothing repaints. The editor node's own bounds are the rectangle the frame comparison is taken in,
# so the status line (which sits outside it and whose text changes on every arrow) cannot stand in for the drawing.
edrect(){ python3 - "$OUT/$1.xml" <<'PYR'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>', x):
    n = m.group(0)
    if 'CodeEditor' not in n:
        continue
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: break
    x0, y0, x1, y1 = map(int, b.groups()); print(x0, y0, x1 - x0, y1 - y0); raise SystemExit(0)
PYR
}
# frame_diff.py over that rectangle, as JSON; empty when the dump carried no editor node (nothing to compare inside).
# land is derived from real state, never assumed: the display size (wm size, which reports the Override line when
# one is set) and the root window bounds from the uiautomator dump. land=1 needs the display to be wider than tall
# and the root window to agree; the tokens are printed into the row evidence so a portrait run cannot pass.
imeup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
curgeom() { adb shell wm size | tr -d '\r' | grep -o '[0-9]\+x[0-9]\+' | tail -1; }
# the dump is one long line, so -m1 would stop only after the whole line: take the first match explicitly.
# THE READ IS THE LIBRARY'S. dump_to deletes the device file before the dump, so a failed dump cannot hand this function
# the previous screen's root bounds - which landof() below would then compare against the display size and use to decide
# the device is in landscape. A refusal prints nothing, and landof's own `[ -n "$rb" ]` already reads that as "no root
# bounds" rather than as a geometry, so no caller changes what it does.
rootb()  { dump_to rb || return 1; grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/rb.xml" 2>/dev/null | head -1; }
landof() {
  local g w h rb rw rh wmland=0 rootland=none land=0
  g=$(curgeom); w=${g%x*}; h=${g#*x}
  [ -n "$w" ] && [ "${w:-0}" -gt "${h:-0}" ] && wmland=1
  rb=$(rootb)
  if [ -n "$rb" ]; then
    rw=$(echo "$rb" | sed -E 's/.*\[[0-9]+,([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\2/')
    rh=$(echo "$rb" | sed -E 's/.*\[[0-9]+,([0-9]+)\]\[([0-9]+),([0-9]+)\].*/\3/')
    # a bounds read that is not a plain number tells us nothing: say so instead of failing a real landscape run.
    if ! [ "$rw" -ge 0 ] 2>/dev/null || ! [ "$rh" -ge 0 ] 2>/dev/null; then rootland=none
    elif [ "$rw" -gt "$rh" ]; then rootland=1; else rootland=0; fi
  fi
  if [ "$wmland" = 1 ] && { [ "$rootland" = none ] || [ "$rootland" = 1 ]; }; then land=1; fi
  echo "land=$land wmland=$wmland rootland=$rootland wm=${g:-?} root=${rb:-none}"
}
rotstate() { echo "$(landof) dens=$(adb shell wm density | tr -d '\r' | tr '\n' ' ') rotation=$(adb shell settings get system user_rotation | tr -d '\r') ime=$(imeup && echo up || echo down)"; }
alive() { adb shell pidof $PKG >/dev/null; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  dump_to "$1" || return 1
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; dismiss_anr anr0; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"; skipaf
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# THE OPEN'S OWN FAILURE, IN THE OPEN'S OWN WORDS. Three attempts that leave the app's tree without the project folder
# have a cause, and on 2026-12-26 it was the picker returning a different tree (result=path:primary:Download/kp_saf_split)
# while the taps aimed at kpproj. The rows below then abstained naming the tree - "sp.py not found" - which is the symptom
# and points the next reader at the wrong thing. The app logs the path it granted, so the reason names that path.
OPEN_RET=$(adb logcat -d -s KeyPort 2>/dev/null | grep 'folder.picker return result=path:' | tail -1)
OPEN_OK=0
grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" 2>/dev/null && grep -q 'kpproj' "$OUT/openchk.xml" 2>/dev/null && OPEN_OK=1
OPEN_WHY=""
if [ "$OPEN_OK" != 1 ]; then
  case "$OPEN_RET" in
    "") OPEN_WHY="the picker logged no 'folder.picker return result=path:' in three attempts, so no folder was granted and no document was opened" ;;
    *"/kpproj") OPEN_WHY="the picker returned '$OPEN_RET' but the app's own tree never showed kpproj (openchk.xml), so the open did not land" ;;
    *) OPEN_WHY="the picker returned '$OPEN_RET' and not a path ending in /kpproj, so the app opened a different folder and every row below would measure that instead" ;;
  esac
fi
# A TAP THAT MISSED IS NOT A DOCUMENT THAT OPENED. tapt returns 1 when no node matches, and its own comment says a caller
# MUST read that as "the thing I meant to tap is not on screen"; called bare, a miss is a no-op - nothing opens, every row
# below measures an empty editor, and AR-FIXTURE still passes because it reads the pushed device file and the status node
# rather than the editor's document. So the tap gets a post-condition, before the bind check and before anything is judged.
# THE FILE IS FOUND BY SCROLLING, NOT BY HOPING IT IS ABOVE THE FOLD. tree_pick() (lib/tree_pick.inc.sh) dumps, looks for
# the node, and swipes the tree's own list between attempts, up to eight; it reports the swipe count when it finds it and a
# named reason when it does not. A bare tapt here measured whether sp.py happened to be above the fold: on 2026-12-25 the
# dump stopped at nopct.md, sp.py sorts after it, and six rows abstained while the file was on the device the whole time.
SPTAP=0
if tree_pick sp.py 8; then SPTAP=1; SPWHY=""; else SPWHY="$TREE_WHY"; fi
if [ "$SPTAP" != 1 ]; then
  _WHY="not run: ${OPEN_WHY:-$SPWHY}${OPEN_WHY:+; the tree said: $SPWHY} - no document was opened, so this row's subject was not on screen"
  for _r in AR-FIXTURE AR-CARET-LAND AR-BACKSPACE-LAND AR-SAVE-ARABIC AR-LAND-VIS AR-SOFTKEY-HAND AR-ARROW-OFFSET AR-ARROW-OFFSET-MC; do
    precondition_row "$_r" "the claim this cell makes about the product" "$_WHY"
  done
  exit 0
fi
sleep 2

# ---- Arabic, NOT THE SOFT-KEYBOARD PATH -------------------------------------------------------------------
# Two runner facts shape these rows:
#  * the status line is only drawn when the IME is not squeezing the layout (MainActivity.kt:1308 draws it under
#    !squeezed), so in short landscape with the keyboard up there is no Ln/Col node at all. Every Col read here
#    happens with the IME dismissed, and the row prints the IME state beside it.
#  * adb shell joins its arguments without re-quoting them, so an Arabic pattern that contains spaces reaches the
#    device split into several arguments and can never match. The device file is read with exec-out and grepped on
#    the host instead.
ARLN=$(grep -n 'مرحبا' /tmp/sp.py | head -1 | cut -d: -f1)
devfile()  { adb exec-out cat /sdcard/Documents/kpproj/sp.py > "$OUT/dev-sp.py" 2>/dev/null; }
dgrep()    { devfile; grep -c -e "$1" "$OUT/dev-sp.py" 2>/dev/null; }
imehide()  { local i; for i in 1 2 3; do imeup || return 0; adb shell input keyevent 4; sleep 1; done; return 0; }
ARDEV=$(dgrep 'مرحبا')
# the status line is not drawn while the IME squeezes the layout, so read it with the keyboard dismissed here too.
imehide; sleep 1
ARST=$(status ar0); ARC=$(texts ar0 | wc -l); ARIME0=$(imeup && echo up || echo down)
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that the document is open here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
res AR-FIXTURE "NOT THE SOFT-KEYBOARD PATH: the fixture is open (editor status '$ARST', nodes $ARC, IME $ARIME0), the device copy of sp.py carries the Arabic line ($ARDEV matches, expect >=1) and the line sits at $ARLN in the pushed file; a missing status line or a device grep of 0 is a FAIL" $([ -n "$ARST" ] && [ "${ARC:-0}" -ge 1 ] && [ "${ARDEV:-0}" -ge 1 ] && [ -n "$ARLN" ] && echo 1 || echo 0) "ar0.xml (the editor status bar and the node count) and dev-sp.py (the device copy of sp.py, pulled to the host and grepped)"

# A FIXTURE THAT FAILED ENDS THE SCRIPT. The fixture is the whole subject here: it proves the editor is open on the
# Arabic line and that the device copy of sp.py carries it, and every row below reads that same line. When it fails the
# rows behind it were still run and judged on a screen the fixture had just said was not there - the shape this tree has
# been removing all night. The fixture row stays above as its own FAIL; the block under it says what that cost.
ARFIX=$( [ -n "$ARST" ] && [ "${ARC:-0}" -ge 1 ] && [ "${ARDEV:-0}" -ge 1 ] && [ -n "$ARLN" ] && echo 1 || echo 0 )
if [ "$ARFIX" != 1 ]; then
  _WHY="not run: AR-FIXTURE failed - the editor was not open on the Arabic line, or the device copy of sp.py did not carry it, so this row's subject was not on screen"
  precondition_row "AR-CARET-LAND" "NOT THE SOFT-KEYBOARD PATH (the Arabic comes from the fixture, not from a keyboard). Geometry read from the display and ..." "$_WHY"
  precondition_row "AR-BACKSPACE-LAND" "NOT THE SOFT-KEYBOARD PATH. Geometry read from the display and the app's own root window before the row (; land=1 ..." "$_WHY"
  precondition_row "AR-SAVE-ARABIC" "NOT THE SOFT-KEYBOARD PATH: after Ctrl+S the device file still holds the Arabic line exactly as the fixture wrote it ..." "$_WHY"
  precondition_row "AR-LAND-VIS" "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret ..." "$_WHY"
  precondition_row "AR-SOFTKEY-HAND" "THE SOFT-KEYBOARD PATH, HIS HAND TEST: Arabic typed on his own device's soft keyboard in landscape and in portrait ..." "$_WHY"
  exit 0
fi

# ---- landscape geometry -----------------------------------------------------------------------------------
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
goto $ARLN; sleep 1; imehide; sleep 1
shot ar-caret-before; C0=$(status arc0); RS1=$(rotstate)
# THE GOTO HAS TO HAVE LANDED BEFORE ANYTHING BELOW IS READ. 'Ln 1, Col 1' is cursorText's initial value and is also a
# real position, so a goto that never moved the caret is indistinguishable from a caret parked on line 1 - and the row
# used to accept Col 1 at the start without ever asking which line it was on. The line number the status bar reports
# after the goto has to be the line the goto asked for.
LN0=$(printf '%s' "$C0" | sed -n 's/^Ln \([0-9]*\),.*/\1/p')
EDRECT=$(edrect arc0)
adb shell input keyevent 22; sleep 0.8; C1=$(status arc1)      # Right, at the visual right edge of an RTL line
adb shell input keyevent 21; sleep 0.8; C2=$(status arc2); shot arc2   # Left = the next logical offset
adb shell input keyevent 21; sleep 0.8; C3=$(status arc3); shot arc3   # Left again
shot arc3b; sleep 0.5; shot arc3c; sleep 0.5; shot arc3d       # the control: no input across ~1.5 s, more than one blink cycle
adb shell input keyevent 22; sleep 0.8; C4=$(status arc4)      # Right = back one offset
# DID THE FOUR PRESSES REACH THE EDITOR AT ALL? Read before the typed x, so the answer is about the arrows this row judges
# and not about the character it types afterwards. focus_gate names the cause from the app's own dispatch line: the palette,
# the go-to bar, an unfocused editor, or a key that never reached the dispatcher.
GATE=1; focus_gate "$(cat "$OUT/logcat-full.txt" 2>/dev/null)" 22 21 21 22 || GATE=0
# AND THE TAB ITSELF HAS TO HAVE REACHED THE EDITOR. The focus gate says the key arrived at a focused editor; it cannot say
# the editor has a document. On 2026-12-25 the tab never bound (doc == null), so the app cleared the buffer, set the editor
# non-editable and left cursorText at its initial "Ln 1, Col 1" - and a row reading only the status line would have judged
# that default as a caret position. The app names every bind at MainActivity.kt:4646:
#   lang name=<file> scope=... remote=<bool> light=<bool> ro=<bool> -> <LangClass>
# so the precondition is that line, for the file this row opened, before the presses.
# THE READ IS GUARDED, SO ITS ABSENCE CANNOT LOOK LIKE AN EMPTY ANSWER. A tolerant read of a capture that was never written
# returns nothing, and this row would then report "no bind line" when the truth is "no log to read": the same confusion the
# suite has removed from the op= legs. logcap_why is the tree's own predicate for it and answers for this exact file.
CAPWHY=$(logcap_why)
if [ -z "$CAPWHY" ]; then
  BIND=$(sed -n 's/.*\(lang name=sp\.py .*\)$/\1/p' "$OUT/logcat-full.txt" | tail -1)
  BINDANY=$(sed -n 's/.*\(lang name=[^ ]* .*\)$/\1/p' "$OUT/logcat-full.txt" | tail -1)
else
  BIND=''; BINDANY=''
fi
GLINES=$(printf '%s' "$FOCUS_GATE_LINES" | tr '\n' '|')
adb shell input text "x" >/dev/null 2>&1; sleep 1; ctrl s; sleep 2
ARX=$(dgrep 'مxرحبا')
texts arx >/dev/null 2>&1; ETX=$(edtext arx)   # the editor's own text after the x, before the file is believed
if [ -z "$BIND" ]; then
  # NO BIND, NO CARET VERDICT. Without the line there is no evidence the tab reached the editor, and the status line's own
  # default is indistinguishable from a reading.
  if [ -n "$CAPWHY" ]; then
    _BINDWHY="$CAPWHY"
  else
    _BINDWHY="the app logged no bind line for sp.py before these presses, so nothing says the tab reached the editor and the status line cannot be read as a caret position (its initial value is 'Ln 1, Col 1', which is what a never-updated field shows). The last bind line in this window named: ${BINDANY:-none}"
  fi
  resn AR-CARET-LAND "the tab this row opened is bound into the editor before its caret is judged" "" "${_BINDWHY}. The keys' own dispatch lines were: ${GLINES:-none}"
elif [ "$GATE" = 0 ]; then
  # A ROW THAT CANNOT PROVE ITS KEYS ARRIVED HAS NO READING, and tonight it wrote a FAIL instead: the presses produced no
  # caret movement, and the cell reported a product verdict while the keys may never have reached the editor. The cause is
  # the app's own line, quoted, and the lines it did carry are printed so a reader can see what was there.
  resn AR-CARET-LAND "the four arrow presses reach the editor before this row judges where the caret went" "" "the keys this row sent did not arrive at a focused editor, so there is nothing to judge: ${FOCUS_GATE_CAUSE}. The dispatch lines read were: ${GLINES:-none}. Status reads taken anyway: '$C0' / '$C1' / '$C2' / '$C3' / '$C4'"
else
  # THE DRAWING, FROM THE FRAME AND NOT FROM THE STATUS LINE. A caret that moves in the buffer and does not move on the
  # screen reads identically in every state read this row takes, so the two frames either side of one Left press are
  # compared inside the editor node's own rectangle, with a no-input control pair beside them. See the box shape: a caret
  # is tall and narrow, a reflowed line is wide.
  if [ -z "$EDRECT" ]; then
    DRAW=0; DRAWW="no editor node was in the dump, so there is no rectangle to compare and the caret's drawing is unproven"
  else
    DRAWOUT=$(python3 "$(dirname "$0")/frame_diff.py" "$OUT/arc2.png" "$OUT/arc3.png" $EDRECT --judge caret-bar \
      --control "$OUT/arc3.png" "$OUT/arc3d.png")
    IFS='|' read -r DRAW DRAWW <<<"$DRAWOUT"
  fi
  # READING FIRST, EXPECTATION SECOND. The cell opens with what the device said and only then says what was wanted: the
  # earlier wording led with the expected string, and a reader quoted the hope as the observation.
  if [ "$DRAW" != 1 ]; then
    # THE FRAME PAIR PROVES A MOVEMENT: THE CARET WAS DRAWN AT ONE POSITION AND DRAWN AT ANOTHER. It cannot prove a
    # caret was never drawn, and this lane has no instrument that can - so the negative is an abstention naming the tool. screencap costs 0.44-0.59 s and the blink cycle is
    # ~1.0 s, so a pair that shows no change cannot separate "not redrawn" from "redrawn while the shutter was in the off
    # half". Absence needs screenrecord; presence is what these frames are for.
    resn AR-CARET-LAND "the four arrow presses move the caret and the editor redraws it where the status line says" 0 "the pair did not show the caret at two positions, and the negative cannot be claimed here: needs a frame source faster than the emulator's 2 fps screenrecord (scrcpy or gRPC capture); screencap at 0.49s cannot resolve a 1.0s blink. The bytes this reading came from are arc2.png and arc3.png (the pair compared inside the editor rectangle) and arc3b.png, arc3c.png, arc3d.png (the no-input control spanning ~1.5 s); the pair said: $DRAWW"
  else
  res AR-CARET-LAND "the goto landed on the line it asked for ('$C0', expected Ln $ARLN - the status field's own initial value is 'Ln 1, Col 1', so a goto that never moved the caret cannot pass as a caret parked there); the device then read '$C1' after Right, '$C2' and '$C3' after two Lefts, then '$C4' after Right, expected Ln $ARLN at Col 1, Col 1, Col 2, Col 3 and Col 2, with the number differing at every press that must move it (at Col 1 the caret sits at the visual right end of right-to-left text, so Right cannot move it and Left advances the logical offset one letter per press); the editor's own text after the typed Latin x was '${ETX:-<the editor node published no text>}' (expected to hold 'مxرحبا', the x at the caret rather than at the end of the line), and the saved file held ${ARX:-0} match(es) of the same; and the caret moved ON THE FRAME: $DRAWW. Geometry was read before the row ($RS1; land=1 required, so a portrait run cannot pass as landscape) and the Col reads are taken with the IME dismissed, because the status line is not drawn while the keyboard squeezes the layout. The four presses' own dispatch lines: ${GLINES:-none}" $(echo "$RS1" | grep -q 'land=1' && [ "$LN0" = "$ARLN" ] && echo "$C0" | grep -q "^Ln $ARLN, Col 1$" && [ "$C1" = "$C0" ] && echo "$C2" | grep -q "^Ln $ARLN, Col 2$" && [ "$C2" != "$C1" ] && echo "$C3" | grep -q "^Ln $ARLN, Col 3$" && [ "$C3" != "$C2" ] && echo "$C4" | grep -q "^Ln $ARLN, Col 2$" && [ "$C4" != "$C3" ] && printf '%s' "$ETX" | grep -q 'مxرحبا' && [ "${ARX:-0}" -ge 1 ] && [ "$DRAW" = 1 ] && echo 1 || echo 0) "arc0.xml, arc1.xml, arc2.xml, arc3.xml and arc4.xml (the editor status bar after each arrow key, IME dismissed), arc2.png/arc3.png/arc3b.png/arc3c.png/arc3d.png (the editor rectangle either side of a Left press, and a no-input control spanning ~1.5 s), arx.xml (the editor node's text after the typed x), dev-sp.py (the saved file, pulled off the device and grepped), and the app's own dpad-key lines for codes 22 and 21 (focus=EDITOR edFocus=true required for each)"
  fi
fi
adb shell input keycombination $CTRL 54; sleep 1                            # undo the typed x
ctrl s; sleep 2

# ---- one Backspace removes exactly one Arabic letter ------------------------------------------------------
goto $ARLN; sleep 1; imehide; sleep 1
# THE GOTO HAS TO HAVE LANDED HERE TOO, and for the same reason: without the line check a caret still sitting on line 1
# could read a plausible Col and the row would judge a backspace somewhere else in the file.
for i in 1 2 3 4 5; do adb shell input keyevent 21; sleep 0.4; done        # Left five times: visual left walks the five letters, so the caret ends after the last one
B0=$(status arb0); RS2=$(rotstate); LN2=$(printf '%s' "$B0" | sed -n 's/^Ln \([0-9]*\),.*/\1/p')
[ -n "$EDRECT" ] || EDRECT=$(edrect arb0)
shot arb0
adb shell input keyevent 67; sleep 1; ctrl s; sleep 2
B1=$(status arb1); BD1=$(dgrep '^مرحب بكم'); ETB1=$(edtext arb1); shot arb1; sleep 0.5; shot arb1b; sleep 0.5; shot arb1c; sleep 0.5; shot arb1d
adb shell input keyevent 67; sleep 1; ctrl s; sleep 2
B2=$(status arb2); BD2=$(dgrep '^مرح '); ETB2=$(edtext arb2)
adb shell input keycombination $CTRL 54; sleep 1; adb shell input keycombination $CTRL 54; sleep 1; ctrl s; sleep 2
BD3=$(dgrep '^مرحبا بكم')
# THE LINE WAS REDRAWN, AND THAT IS A FRAME QUESTION. The state reads say the column moved and the file says the letter
# went; neither says the editor repainted. A deleted glyph is a WIDE change inside the editor's rectangle - unlike a caret,
# which is a bar - so the box shape is the check, with a no-input control pair beside it.
if [ -z "$EDRECT" ]; then
  BDRAW=0; BDRW="no editor node was in the dump, so there is no rectangle to compare and the repaint is unproven"
else
  BDOUT=$(python3 "$(dirname "$0")/frame_diff.py" "$OUT/arb0.png" "$OUT/arb1.png" $EDRECT --judge repaint-text \
    --control "$OUT/arb1.png" "$OUT/arb1d.png")
  IFS='|' read -r BDRAW BDRW <<<"$BDOUT"
fi
if [ "$BDRAW" != 1 ]; then
  resn AR-BACKSPACE-LAND "a Backspace removes exactly one Arabic letter and the editor repaints the line" 0 "the pair did not show the repainted line, and the negative cannot be claimed here: needs a frame source faster than the emulator's 2 fps screenrecord (scrcpy or gRPC capture); screencap at 0.49s cannot resolve a 1.0s blink (the pair said: $BDRW)"
else
res AR-BACKSPACE-LAND "NOT THE SOFT-KEYBOARD PATH. Geometry read from the display and the app's own root window before the row ($RS2; land=1 required), Col reads taken with the IME dismissed (the status line is not drawn while the keyboard squeezes the layout): landscape, the goto landed on Ln $ARLN ('$B0'), caret after the last letter -> one Backspace drops Col by exactly one ('$B1') and the editor's own text then read '${ETB1:-<no editor text>}' with the saved line starting 'مرحب' ($BD1 expect >=1) -> a second leaves the editor text '${ETB2:-<no editor text>}' and the saved line 'مرح' ($BD2 expect >=1) -> two undos restore 'مرحبا بكم' ($BD3 expect >=1). The editor also has to have repainted: $BDRW. The document itself is the one the bind line named before this row ('${BIND:-none}'), so a doc-less editor emptied by the app cannot be read as a caret position. A jump of two columns, or a half-deleted letter, fails the row" $(echo "$RS2" | grep -q 'land=1' && [ "$LN2" = "$ARLN" ] && echo "$B0" | grep -q "^Ln $ARLN, Col 6$" && echo "$B1" | grep -q "^Ln $ARLN, Col 5$" && [ "$B1" != "$B0" ] && echo "$B2" | grep -q "^Ln $ARLN, Col 4$" && [ "$B2" != "$B1" ] && printf '%s' "$ETB1" | grep -q '^مرحب بكم' && printf '%s' "$ETB2" | grep -q '^مرح ' && [ "${BD1:-0}" -ge 1 ] && [ "${BD2:-0}" -ge 1 ] && [ "${BD3:-0}" -ge 1 ] && [ -n "$BIND" ] && [ "$BDRAW" = 1 ] && echo 1 || echo 0) "arb0.xml, arb1.xml and arb2.xml (the editor status bar and the editor node's own text, IME dismissed), arb0.png/arb1.png/arb1b.png/arb1c.png/arb1d.png (the editor rectangle across the Backspace and a no-input control spanning ~1.5 s), dev-sp.py (the saved file, pulled off the device and grepped), and the app's log bind line for sp.py"
fi

# ---- the Arabic line survives a save byte for byte --------------------------------------------------------
ctrl s; sleep 3
ARS=$(dgrep '^مرحبا بكم في كيبورت')
arun=$(grep -c '^مرحبا بكم في كيبورت' /tmp/sp.py)
# ---- the four arrow offsets, from a letter that lands where the offset says ------------------------------------------
# THE REFERENCE, MEASURED ON AN Android EditText (tap, arrow, type x): Arabic "مرحبا" tapped at offset 4 - Right -> 3,
# Left -> 5; English "hello" tapped at 3 - Right -> 4. The rule behind it: in right-to-left text Right walks BACK toward
# the start of the line and Left walks forward, which is the opposite of what the same key does in left-to-right text.
# Each offset is read from the status line AND proved by a letter: the caret is parked at the offset, an x is typed, and
# the editor's own text has to carry the x at that index. A status read alone cannot say the number means the place.
ARH=$(goto $ARLN; key home; sleep 1; texts aro1 >/dev/null; status aro1)
for i in 1 2 3; do key left; done; sleep 1; texts aro4 >/dev/null; AR4=$(status aro4)
txt x; sleep 1; texts arox >/dev/null; ARX2=$(edtext arox); ctrl z; sleep 1
adb shell input keyevent 22; sleep 0.8; texts aro3 >/dev/null; AR3=$(status aro3)          # Right from 4 -> 3
adb shell input keyevent 21; sleep 0.8; adb shell input keyevent 21; sleep 0.8; texts aro5 >/dev/null; AR5=$(status aro5)  # back to 4, then Left -> 5
ENH=$(goto 1; key home; sleep 1; texts eno1 >/dev/null; status eno1)
key right; key right; sleep 1; texts eno3 >/dev/null; EN3=$(status eno3)
txt x; sleep 1; texts enox >/dev/null; ENX2=$(edtext enox); ctrl z; sleep 1
adb shell input keyevent 22; sleep 0.8; texts eno4 >/dev/null; EN4=$(status eno4)           # Right from 3 -> 4
adb shell input keyevent 21; sleep 0.8; adb shell input keyevent 21; sleep 0.8; texts eno2 >/dev/null; EN2=$(status eno2)  # back to 3, then Left -> 2
# ---- and the same four readings with TWO carets, on adjacent lines ------------------------------------------------------
# THE MULTI-CARET IN THIS PRODUCT IS LINE-BASED: the only commands that add a caret are Edit: Add Cursor Below/Above
# (MainActivity.kt:591-592, KpEditor.addCaretLine), so two carets on ONE line are not reachable by any available command -
# that is a product gap, named here, not a missing case in this row. Two carets on adjacent lines are reachable, and the
# batch under measurement changed that path, so the arrow semantics are read on it too.
goto $ARLN; key home; sleep 0.5; for i in 1 2 3; do key left; done
adb shell input keycombination $CTRL $ALT ${K[up]}; sleep 1; texts arm4 >/dev/null; ARM4=$(status arm4)
adb shell input keyevent 22; sleep 0.8; texts arm3 >/dev/null; ARM3=$(status arm3)
txt x; sleep 1; texts armx >/dev/null; ARMX=$(edtext armx); ctrl z; sleep 1
goto 1; key home; sleep 0.5; key right; key right
adb shell input keycombination $CTRL $ALT ${K[down]}; sleep 1; texts enm3 >/dev/null; ENM3=$(status enm3)
adb shell input keyevent 22; sleep 0.8; texts enm4 >/dev/null; ENM4=$(status enm4)
txt x; sleep 1; texts enmx >/dev/null; ENMX=$(edtext enmx); ctrl z; sleep 1
# ONE CARET IS THE SUBJECT, SO THE ROW HAS TO SHOW IT HAS ONE. The status line reports ed.cursor, and a caret left
# over from an earlier row would be read here as if the row had parked it. [2 carets] in any of the six reads says the
# subject was not the single caret this row placed, so the row abstains instead of scoring someone else's caret.
# A COUNT FROM A READ THAT MAY HAVE FAILED IS NOT A COUNT. These six are text this row already holds, and a read that
# produced nothing is a failed read, not an absence of carets: without the check below both land in the same arithmetic,
# the count comes back 0, and the row would report "one caret" about a screen it never read. The check sits between the
# read and the count, which is the only place it can sit and still mean anything.
ARMISSING=""
for _v in AR4 AR3 AR5 EN3 EN4 EN2; do [ -n "${!_v:-}" ] || ARMISSING="$ARMISSING $_v"; done
if [ -n "$ARMISSING" ]; then
  resn AR-ARROW-OFFSET "the arrow that walks the caret follows the text's own direction, measured against the platform" 0 "the status line was not read at${ARMISSING} (aro4.xml aro3.xml aro5.xml eno3.xml eno4.xml eno2.xml), so there is no count to judge: a read that failed and a caret that is not there are not the same fact, and the count below would read 0 either way"
else
ARPRE=$(printf '%s\n' "$AR4" "$AR3" "$AR5" "$EN3" "$EN4" "$EN2" | grep -c '\[2 carets\]')
ARPRE_RC=$?
# grep -c ANSWERS 1 WHEN IT COUNTED ZERO, AND THAT IS A COUNT, NOT A FAILURE. Anything above 1 is the count itself
# failing, and then there is no number to judge - which is the difference this row kept losing between a screen it could
# not read and a screen with no second caret on it.
if [ "$ARPRE_RC" -gt 1 ]; then
  resn AR-ARROW-OFFSET "the arrow that walks the caret follows the text's own direction, measured against the platform" 0 "counting [2 carets] across the six status reads failed (grep exit $ARPRE_RC), so there is no number to judge: the reads were there - aro4.xml aro3.xml aro5.xml eno3.xml eno4.xml eno2.xml - and the count is what could not be taken"
elif [ "${ARPRE:-0}" -gt 0 ]; then
  resn AR-ARROW-OFFSET "the arrow that walks the caret follows the text's own direction, measured against the platform" 0 "a second caret was live during these reads: [2 carets] appears in ${ARPRE} of the six status reads (aro4 aro3 aro5 eno3 eno4 eno2), so the caret the status line reports may not be the one this row parked - the two-caret half is AR-ARROW-OFFSET-MC. Reads taken: Arabic '$AR4' / '$AR3' / '$AR5', English '$EN3' / '$EN4' / '$EN2'"
else
res AR-ARROW-OFFSET "the arrow that walks the caret follows the text's own direction, measured against the platform: the Arabic line read '$AR4' after Home and three Lefts, then '$AR3' after Right and '$AR5' after Left (expected Col 4, Col 3, Col 5); the English line read '$EN3' after Home and two Rights, then '$EN4' after Right and '$EN2' after Left (expected Col 3, Col 4, Col 2). Each offset is proved by a letter and not by the number alone: the x typed at Arabic Col 4 left the editor holding '${ARX2:-<no editor text>}' (expected 'مرحxبا'), and the x typed at English Col 3 left '${ENX2:-<no editor text>}' (expected 'imxport os') - a status line that moved while the letter landed somewhere else fails this row." $(echo "$AR4" | grep -q 'Col 4$' && echo "$AR3" | grep -q 'Col 3$' && echo "$AR5" | grep -q 'Col 5$' && echo "$EN3" | grep -q 'Col 3$' && echo "$EN4" | grep -q 'Col 4$' && echo "$EN2" | grep -q 'Col 2$' && printf '%s' "$ARX2" | grep -q 'مرحxبا' && printf '%s' "$ENX2" | grep -q 'imxport os' && echo 1 || echo 0) "aro1.xml aro4.xml arox.xml aro3.xml aro5.xml eno1.xml eno3.xml enox.xml eno4.xml eno2.xml (the status line and the editor's own text at each offset)"
fi
fi
# THE TWO-CARET HALF IS ITS OWN ROW, BECAUSE IT CAN BE UNMEASURABLE. It needs Add Cursor Above/Below to have put a
# second caret on the adjacent line, and the app says so itself: MainActivity.kt:92 appends " [N carets]" to the
# status line when ed.extras is not empty. A run where no status read carries [2 carets] measured one caret, so it
# abstains here instead of failing a row about arrow direction - which is what it did until 2026-12-26.
MCPRE=$(printf '%s\n' "$ARM4" "$ARM3" "$ENM3" "$ENM4" | grep -c '\[2 carets\]')
MCPRE_RC=$?   # 0 or 1 is a count; above 1 is the count failing, checked before the number is judged
# THE STATUS LINE REPORTS THE CARET Add Cursor MADE PRIMARY, NOT THE ONE THE ROW PARKED. KpEditor.addCaretLine calls
# setPrimary on the new caret (MainActivity.kt:591-592, 720-721) and statusText reads ed.cursor (MainActivity.kt:92), so
# after Ctrl+Alt+Up/Down the Ln/Col in the status line is the NEW caret's - on the adjacent line. The box's run on
# 32402453 shows it plainly: the Arabic caret was parked on the Arabic line at Col 4, the status read 'Ln 31, Col 4'
# (the '# long line' comment above it), and after one Right and a typed x it read 'Ln 31, Col 6' with the letters at
# '# loxng line' and 'مرxحبا'. The English pair read 'Ln 3, Col 1' and 'Ln 3, Col 2' for the same reason: the new caret
# landed on the blank line below and Right wrapped it to the next line. So this row does NOT expect the parked caret's
# line and column; it expects the reported caret to be the new one and to step by exactly one.
mc_ln()  { printf '%s' "$1" | sed -n 's/.*Ln \([0-9]\{1,\}\), *Col \([0-9]\{1,\}\).*/\1/p'; }
mc_col() { printf '%s' "$1" | sed -n 's/.*Ln \([0-9]\{1,\}\), *Col \([0-9]\{1,\}\).*/\2/p'; }
A4L=$(mc_ln "$ARM4"); A4C=$(mc_col "$ARM4"); A3L=$(mc_ln "$ARM3"); A3C=$(mc_col "$ARM3")
E3L=$(mc_ln "$ENM3"); E3C=$(mc_col "$ENM3"); E4L=$(mc_ln "$ENM4"); E4C=$(mc_col "$ENM4")
# HOW MANY CARETS TOOK THE LETTER IS COUNTED, NOT MATCHED. A letter that landed at the wrong column is still a letter
# that landed, so a string comparison cannot tell "one caret" from "two carets, one of them elsewhere".
# THE SAME RULE ON THE EDITOR'S OWN TEXT: a count of x in a text that was never read is not a count of carets. The guard
# comes first, so a failed read abstains instead of scoring a letter that never arrived.
MCMISSING=""
[ -n "$ARMX" ] || MCMISSING="$MCMISSING armx"
[ -n "$ENMX" ] || MCMISSING="$MCMISSING enmx"
if [ -z "$MCMISSING" ]; then
MC_ARX=$(printf '%s' "$ARMX" | grep -o 'x' | wc -l | tr -d " ")
MC_ENX=$(printf '%s' "$ENMX" | grep -o 'x' | wc -l | tr -d " ")
MC_ARBYTES=$(printf '%s' "$ARMX" | wc -c | tr -d " ")
MC_ENBYTES=$(printf '%s' "$ENMX" | wc -c | tr -d " ")
fi
# the reported caret is the NEW one when it is not on the line the row parked its caret on
MC_NEW=$([ -n "$A4L" ] && [ "$A4L" != "$ARLN" ] && [ -n "$E3L" ] && [ "$E3L" != "1" ] && echo 1 || echo 0)
# one Right moves the reported caret one column, or wraps it to the next line's Col 1 (the blank line below the English
# caret, where Right at the end of an empty line goes to the start of the next one)
mc_step() { # ln-before col-before ln-after col-after -> 1 when the caret stepped exactly once
  [ -n "$2" ] && [ -n "$4" ] || { echo 0; return; }
  if [ "$1" = "$3" ] && [ $(( $4 - $2 )) -eq 1 ]; then echo 1
  elif [ $(( $3 - $1 )) -eq 1 ] && [ "$4" = 1 ]; then echo 1
  else echo 0; fi
}
MC_ASTEP=$(mc_step "$A4L" "$A4C" "$A3L" "$A3C")
MC_ESTEP=$(mc_step "$E3L" "$E3C" "$E4L" "$E4C")
if [ -n "$MCMISSING" ]; then
  resn AR-ARROW-OFFSET-MC "THE SAME TWO READINGS WITH TWO CARETS on adjacent lines: the letter must land at both carets" 0 "the editor node published no text at${MCMISSING} (armx.xml enmx.xml), so the letters were never counted: a missing read and a letter that did not land are different facts, and the count below would read 0 either way"
elif [ "$MCPRE_RC" -gt 1 ]; then
  resn AR-ARROW-OFFSET-MC "THE SAME TWO READINGS WITH TWO CARETS on adjacent lines: the letter must land at both carets" 0 "counting [2 carets] across the four status reads failed (grep exit $MCPRE_RC), so there is no number to judge: the reads were there - arm4.xml arm3.xml enm3.xml enm4.xml - and the count is what could not be taken"
elif [ "${MCPRE:-0}" -lt 2 ]; then
  resn AR-ARROW-OFFSET-MC "THE SAME TWO READINGS WITH TWO CARETS on adjacent lines (the only multi-caret this product has: Add Cursor Below/Above, so one line cannot carry two carets and that gap is named, not tested): Arabic read '$ARM4' then '$ARM3' with the editor holding '${ARMX:-<no editor text>}', English read '$ENM3' then '$ENM4' with the editor holding '${ENMX:-<no editor text>}' - the letter must land at both carets and both status reads must still say [2 carets]" 0 "the second caret was never established: [2 carets] appears in ${MCPRE:-0} of the four status reads (arm4.xml arm3.xml enm3.xml enm4.xml), so these are one caret's readings, not two - the single-caret half is AR-ARROW-OFFSET"
elif [ "${MC_ARX:-0}" -lt 2 ] || [ "${MC_ENX:-0}" -lt 2 ]; then
  res AR-ARROW-OFFSET-MC "THE SAME TWO READINGS WITH TWO CARETS on adjacent lines: the letter must land at both carets and both status reads must still say [2 carets]" 0 "THE LETTER LANDED AT ONE CARET, NOT BOTH: the Arabic editor text is '$ARMX' ($MC_ARBYTES bytes, $MC_ARX x) and the English is '$ENMX' ($MC_ENBYTES bytes, $MC_ENX x) - two carets take the letter twice, so a single x is a caret that never received it. The status reads ($ARM4 then $ARM3, $ENM3 then $ENM4) are reported and NOT judged: a letter that reached one caret cannot say what the other caret did"
elif [ -z "$A4L" ] || [ -z "$A3L" ] || [ -z "$E3L" ] || [ -z "$E4L" ]; then
  resn AR-ARROW-OFFSET-MC "the status line is readable as Ln and Col before this row judges a step" 0 "one of the four status reads did not carry an 'Ln N, Col M' the row could parse, so there is no place to compare: Arabic '$ARM4' then '$ARM3', English '$ENM3' then '$ENM4' - the four dumps are the evidence and the row abstains rather than scoring a string it could not read"
elif [ "$MC_NEW" != 1 ]; then
  res AR-ARROW-OFFSET-MC "the status line reports the caret Add Cursor made primary, so this row can say which caret it is reading" 0 "the status line reported the line this row parked its own caret on, not the newly added one: Arabic '$ARM4' against the Arabic line $ARLN, English '$ENM3' against line 1. addCaretLine sets the new caret primary and statusText reads ed.cursor, so the reported caret should be the new one - either that changed, or the second caret was never added and [2 carets] is coming from somewhere else"
else
  res AR-ARROW-OFFSET-MC "THE SAME TWO READINGS WITH TWO CARETS on adjacent lines: the letter lands at both carets, the status line reports the caret Add Cursor made primary (the adjacent line, not the one the row parked), and one Right moves that caret exactly one place" $([ "$MC_ASTEP" = 1 ] && [ "$MC_ESTEP" = 1 ] && echo 1 || echo 0) "the letter landed at BOTH carets (Arabic '$ARMX', $MC_ARX x; English '$ENMX', $MC_ENX x). The status line reports the NEW caret, not the parked one - addCaretLine sets it primary and statusText reads ed.cursor - so the Arabic half reads '$ARM4' then '$ARM3' (parked on Ln $ARLN, reported on Ln ${A4L:-?} -> ${A3L:-?}, Col ${A4C:-?} -> ${A3C:-?}, stepped $MC_ASTEP) and the English half '$ENM3' then '$ENM4' (reported Ln ${E3L:-?} -> ${E4L:-?}, Col ${E3C:-?} -> ${E4C:-?}, stepped $MC_ESTEP; a step from the blank line below wraps to the next line's Col 1, which counts as one place). WHAT THIS ROW DOES NOT JUDGE: which way Right walks the RTL caret while two carets are live, because the reported caret is the LTR or blank-line one and the RTL caret's own step shows only in the letters' places in the editor text ('$ARMX' against the Arabic line). The direction rule itself is scored on the single caret by AR-ARROW-OFFSET"
fi
res AR-SAVE-ARABIC "NOT THE SOFT-KEYBOARD PATH: after Ctrl+S the device file still holds the Arabic line exactly as the fixture wrote it (device matches $ARS, fixture $arun, expect equal and >=1); a line that lost a letter or came back reordered is a FAIL" $([ "${ARS:-0}" -ge 1 ] && [ "$ARS" = "$arun" ] && echo 1 || echo 0) "dev-sp.py (the device file pulled to the host) grepped against the pushed fixture"

# THE FRAME HAS TO CARRY THE LINE IT ASKS A PERSON TO JUDGE. On cbdf32f0 the landscape frame came back showing the English
# fixture - 'import os', 'class A:' - while this row asks a reader how the Arabic line renders and where the caret sits on
# it. A frame of a different line cannot answer that question however carefully it is judged, and the row was REQUIRED.
#
# SO THE CARET IS PUT ON THE ARABIC LINE FIRST, and the status read is the proof it is there: the editor keeps the caret's
# line in view, so 'Ln $ARLN' at the moment of the capture is what makes the line part of the frame. The line itself is not
# shortened to fit - a shorter word would render just as well and prove less - the view scrolls to it.
goto "$ARLN"; sleep 2; imehide; sleep 1
ALSTAT=$(status arland)
shot ar-land
if ! printf '%s' "$ALSTAT" | grep -q "^Ln $ARLN,"; then
  resn AR-LAND-VIS "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret after the last letter, nothing clipped at the keyboard edge, the status bar readable" "the caret was not on the Arabic line when the frame was taken (status read '${ALSTAT:-nothing}' against line $ARLN), so the frame does not carry the line this row asks a reader to judge and no judgement of it can be made from ar-land.png"
else
resm AR-LAND-VIS "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret after the last letter, nothing clipped at the keyboard edge, the status bar readable" 1 "ar-land.png (REQUIRED) - taken with the caret on line $ARLN ('$ALSTAT'), which is the Arabic line, so the frame carries the line this row asks a reader to judge"
fi
resm AR-SOFTKEY-HAND "THE SOFT-KEYBOARD PATH, HIS HAND TEST: Arabic typed on his own device's soft keyboard in landscape and in portrait - the letters land, the caret follows them, one Backspace removes one letter. This row cannot be asserted on the runner: it has only Gboard with no Arabic subtype enabled and adb cannot inject non-ASCII, so the row records his verdict and is the only row that claims the soft keyboard" 1 "his hand test on his own device, no artifact kept: this verdict is a judgment taken off-runner and cannot be checked from this archive, so it is a dated allowance (2026-12-17) and not a measurement"restorewm; echo "geometry restored: $(adb shell wm size | tr -d '\r' | tr '\n' ' ') $(adb shell wm density | tr -d '\r' | tr '\n' ' ')"
resm AR-LAND-VIS "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret after the last letter, nothing clipped at the keyboard edge, the status bar readable" 1 "ar-land.png (REQUIRED)"
resm AR-SOFTKEY-HAND "THE SOFT-KEYBOARD PATH, HIS HAND TEST: Arabic typed on his own device's soft keyboard in landscape and in portrait - the letters land, the caret follows them, one Backspace removes one letter. This row cannot be asserted on the runner: it has only Gboard with no Arabic subtype enabled and adb cannot inject non-ASCII, so the row records his verdict and is the only row that claims the soft keyboard" 1 "his hand test on his own device, no artifact kept: this verdict is a judgment taken off-runner and cannot be checked from this archive, so it is a dated allowance (2026-12-17) and not a measurement"
# ===== MULTI-RTL-CONTINUATION: the multi-caret continuation bar sits on the side the line ends on (2026-12-26) =====
# The bar is drawn on the canvas, so the row reads the app's own statement of the decision: KpEditor logs
# `rtl-cont side=rtl|ltr line=N len=M` when the side changes. A selection that passes THROUGH an Arabic line draws the bar
# on that line, and the same shape through English lines draws it on theirs - the two readings together are the claim.
#
# THE LOG FIRES ON A CHANGE AND NOT ON A STATE, AND THE STATE OUTLIVES THE TAB. KpEditor.kt:1206 writes the line only when
# the side differs from lastContSide, and lastContSide is a field on the editor, not on the document - so the rows above this
# one, which draw bars on RTL lines, can leave it at rtl, and an Arabic selection made here then changes nothing and logs
# nothing. On 948d3cd9 this row's cell carried two empty strings, which is what both "the selection never formed" and "the
# side never changed" look like. So the row now PRIMES the other side first: an English selection in a scratch tab, which
# logs ltr from whatever the field held, and the Arabic half is then a change back. It also reads the editor's own key line
# to say whether the chords reached it at all, and it reports which of the three states it found instead of one blank.
rcmark() { RCMK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }
rctail() { tail -n +$((RCMK + 1)) "$OUT/logcat-full.txt" 2>/dev/null; }
# THE EDITOR'S OWN STATEMENT THAT THE CHORD ARRIVED: KpEditor.kt:990 logs one of these per key it receives, with its focus
# and the line its primary caret was on. A chord that never reached the editor cannot have made a selection, and that is a
# fact about the harness rather than about the product.
rclastkey() { rctail | grep -o 'ed-key code=[0-9]* hasFocus=[a-z]* line=[0-9]*' | tail -1; }
rcmark
# prime the English side in a scratch tab, then close it: whatever lastContSide held, it holds ltr afterwards
# a new tab, NOT a cold start: fresh() would restart the app and take the fixture tab with it, and this row's Arabic half
# needs the tab the rows above opened. The scratch tab is closed again so the row leaves the screen as it found it.
ctrl n; sleep 1; adb shell input tap 400 600; sleep 2
line "alpha"; line "beta"; line "gamma"
adb shell input keycombination $CTRL $(keycode_of home); sleep 1
calt down; sleep 1; calt down; sleep 1; sleep 1
PRIMED=$(rctail | grep -o 'rtl-cont side=ltr' | tail -1)
ctrl w; sleep 2
rcmark
goto "$ARLN"; sleep 1; key end; key enter; sleep 1      # a line after the Arabic line, so the Arabic line is a middle line
goto $((ARLN - 1)); sleep 1                              # the long English line above it
calt down; sleep 1; calt down; sleep 1                   # three carets: English, Arabic, the new line
sleep 2
RTL=$(rctail | grep -o "rtl-cont side=rtl line=$ARLN[^ ]*" | tail -1)
ARKEY=$(rclastkey)
# and the same shape on English lines: three carets in a fresh tab, the bar on the middle line
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2
line "alpha"; line "beta"; line "gamma"
adb shell input keycombination $CTRL $(keycode_of home); sleep 1
calt down; sleep 1; calt down; sleep 1
sleep 2
LTR=$(rctail | grep -o 'rtl-cont side=ltr' | tail -1)
ENKEY=$(rclastkey)
# HOW MANY SIDE LINES THE WHOLE RUN HAS, so "this window saw none" and "the app never wrote one" stop reading the same.
ALLRC=$(grep -c 'rtl-cont side=' "$OUT/logcat-full.txt" 2>/dev/null); ALLRC=${ALLRC:-0}
if [ -n "$RTL" ] && [ -n "$LTR" ]; then
  res MULTI-RTL-CONTINUATION "the continuation bar sits on the side the line ends on: a selection through the Arabic line logs '$RTL' and the same shape through English lines logs '$LTR'" 1 "logcat-full.txt rtl-cont lines; fixture sp.py line $ARLN; primed with '$PRIMED'; editor key lines: arabic '$ARKEY', english '$ENKEY'"
elif [ "$ALLRC" -eq 0 ]; then
  resn MULTI-RTL-CONTINUATION "the continuation bar sits on the side the line ends on" "NOTHING TO READ: no rtl-cont line anywhere in this run's log ($ALLRC), so the app never wrote a side decision. That is either a selection that never formed or a bar that was never drawn, and the two are told apart by the editor's own key line: arabic '$ARKEY', english '$ENKEY' - hasFocus=false means the chord never reached the editor and this row measured the harness"
elif [ -z "$RTL" ] || [ -z "$LTR" ]; then
  resn MULTI-RTL-CONTINUATION "the continuation bar sits on the side the line ends on" "READ NOTHING IN THIS WINDOW: the run has $ALLRC rtl-cont line(s) in all, but this row's own tail carried rtl='$RTL' ltr='$LTR'. A line written before the mark is a window this row cannot see into, not a side the app got wrong; the primed read was '$PRIMED' and the editor key lines were arabic '$ARKEY', english '$ENKEY'"
else
  res MULTI-RTL-CONTINUATION "the continuation bar sits on the side the line ends on: a selection through the Arabic line logs '$RTL' and the same shape through English lines logs '$LTR'" 0 "a side line was written for each half and one of them names the wrong side; logcat-full.txt rtl-cont lines, arabic '$RTL', english '$LTR', primed '$PRIMED'"
fi

# ===== MULTI-BACKSPACE-CLUSTER: two carets remove the same grapheme cluster as one (2026-12-26 feature) =====
# The fixture is two lines of base letter + combining fatha (U+0628 U+064E), pushed as bytes because adb cannot type a
# THE SECOND PASS IS NOT GIVEN THE SAME TREATMENT, DELIBERATELY. After the undo the row expects the two-caret delete to take
# BOTH lines (C2 = 0), so C2 = C1 = 1 is ambiguous: it can be a second caret that was never placed, or one caret acting and
# the other not, which is the product defect this row exists to catch. A zero delta there stays a FAIL, because turning it
# into an abstention would hide the one-caret case behind a harness excuse. The first pass has no such ambiguity - C1 = C0
# means the key changed nothing at all - so that one is a NO-SIGNAL.
# combining mark. One Backspace at the end of a line must take the WHOLE cluster - the base letter goes with the mark,
# so the base's occurrence count drops. Then the same keystroke with two carets must do it on both lines.
printf '\xd8\xa8\xd9\x8e\n\xd8\xa8\xd9\x8e\n' > /tmp/cluster.txt
adb push /tmp/cluster.txt /sdcard/Documents/kpproj/cluster.txt >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/cluster.txt >/dev/null 2>&1; sleep 2
if tree_pick cluster.txt 8; then
  sleep 2
  # A DUMP THAT WAS NEVER WRITTEN IS NOT A COUNT OF ZERO. These three reads were tolerant of a missing file and the
  # counts they produced judged the product: an empty cl0.xml gives 0 base letters, the row expects 2, and a harness
  # failure would have been written as a FAIL about backspace. Each read is now behind a -s on its own file, and a
  # missing dump turns the cell into a NO-SIGNAL that names the file.
  CLWHY=""
  texts cl0 >/dev/null 2>&1
  [ -s "$OUT/cl0.xml" ] || CLWHY="the first dump cl0.xml was not written, so the cluster count has nothing to read"
  [ -n "$CLWHY" ] || C0=$(grep -o 'ب' "$OUT/cl0.xml" | wc -l | tr -d ' ')
  adb shell input keycombination $CTRL $(keycode_of home); sleep 1   # Ctrl+Home
  key end; sleep 1                                    # end of line 1
  key del; sleep 1; texts cl1 >/dev/null 2>&1
  [ -s "$OUT/cl1.xml" ] || CLWHY="${CLWHY:-the second dump cl1.xml was not written}"
  [ -n "$CLWHY" ] || C1=$(grep -o 'ب' "$OUT/cl1.xml" | wc -l | tr -d ' ')
  ctrl z; sleep 2                                     # undo the single-caret delete
  adb shell input keycombination $CTRL $(keycode_of home); sleep 1
  key end; sleep 1; calt down; sleep 1                # a second caret on line 2, same column
  key del; sleep 1; texts cl2 >/dev/null 2>&1
  [ -s "$OUT/cl2.xml" ] || CLWHY="${CLWHY:-the third dump cl2.xml was not written}"
  [ -n "$CLWHY" ] || C2=$(grep -o 'ب' "$OUT/cl2.xml" | wc -l | tr -d ' ')
  if [ -n "$CLWHY" ]; then
    resn MULTI-BACKSPACE-CLUSTER "Backspace removes the whole grapheme cluster with two carets as with one" "$CLWHY - the counts are not a reading of the product"
  elif [ "${C1:-}" = "${C0:-}" ]; then
    # A BACKSPACE THAT CHANGED NOTHING IS NOT A BACKSPACE THAT BEHAVED BADLY. If the base-letter count is the same before and
    # after the keystroke, the key never reached the buffer - the shape a phase whose focus went elsewhere shows, and the same
    # one the bracket rows showed in landscape. The row would otherwise report "the cluster was not removed", which is a
    # sentence about the product built on a key that was never delivered. The counts stay in the cell so a reader can see the
    # zero delta rather than take this row word for it.
  resn MULTI-BACKSPACE-CLUSTER "Backspace removes the whole grapheme cluster with two carets as with one" "not measured: the first Backspace changed nothing - base letters before $C0 and after $C1, a delta of zero, so the keystroke did not reach the buffer and this is not a reading about the cluster; the same three dumps say whether the fixture was on screen (cl0.xml $C0 base letters, cl1.xml $C1)"
  else
  res MULTI-BACKSPACE-CLUSTER "Backspace removes the whole grapheme cluster with two carets as with one: base letters before $C0 (expect 2), after one caret $C1 (expect 1), after two carets $C2 (expect 0)" \
    $([ "$C0" = 2 ] && [ "$C1" = 1 ] && [ "$C2" = 0 ] && echo 1 || echo 0) "cl0.xml cl1.xml cl2.xml; /tmp/cluster.txt"
  fi
else
  resn MULTI-BACKSPACE-CLUSTER "Backspace removes the whole grapheme cluster with two carets as with one" "cluster.txt could not be opened from the tree: $TREE_WHY"
fi

restorewm; echo "geometry restored: $(adb shell wm size | tr -d '\r' | tr '\n' ' ') $(adb shell wm density | tr -d '\r' | tr '\n' ' ')"
