#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort Arabic rows (kp-arabic-ime). Usage: arabic_ime_rows.sh app-debug.apk outdir
# EVERY row here is labelled NOT THE SOFT-KEYBOARD PATH except AR-SOFTKEY-HAND, which is the MANUAL row for
# the real device hand test. The runner has no Arabic keyboard layout (only Gboard, no Arabic subtype enabled)
# and adb cannot inject non-ASCII, so no device row may claim the soft keyboard produced the text.

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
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
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the shared no-signal writer, for the case where the keys never arrived
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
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
fbox(){ [ -n "$EDRECT" ] || { echo '{"diff":0,"bbox":null,"why":"no editor node in the dump"}'; return; }; python3 "$(dirname "$0")/frame_diff.py" "$OUT/$1.png" "$OUT/$2.png" $EDRECT --json 2>/dev/null || echo '{"diff":0,"bbox":null,"why":"frame_diff failed"}'; }
# land is derived from real state, never assumed: the display size (wm size, which reports the Override line when
# one is set) and the root window bounds from the uiautomator dump. land=1 needs the display to be wider than tall
# and the root window to agree; the tokens are printed into the row evidence so a portrait run cannot pass.
imeup()  { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
curgeom() { adb shell wm size | tr -d '\r' | grep -o '[0-9]\+x[0-9]\+' | tail -1; }
# the dump is one long line, so -m1 would stop only after the whole line: take the first match explicitly.
rootb()  { adb shell uiautomator dump /sdcard/rb.xml >/dev/null 2>&1; adb exec-out cat /sdcard/rb.xml 2>/dev/null | grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' | head -1; }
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
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
skipaf() { texts af | grep -q 'Allow all files access?' && { tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; }; return 0; }  # dismiss the app's all-files prompt once, never tap its Allow

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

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
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5; skipaf
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
# A TAP THAT MISSED IS NOT A DOCUMENT THAT OPENED. tapt returns 1 when no node matches, and its own comment says a caller
# MUST read that as "the thing I meant to tap is not on screen"; called bare, a miss is a no-op - nothing opens, every row
# below measures an empty editor, and AR-FIXTURE still passes because it reads the pushed device file and the status node
# rather than the editor's document. So the tap gets a post-condition, before the bind check and before anything is judged.
if ! tapt t '^ *sp.py$'; then
  _WHY="not run: the tap on sp.py matched no node in the file picker, so no document was opened and this row's subject was not on screen (tapt returned 1, and lib/screen.inc.sh requires a caller to read that)"
  for _r in AR-FIXTURE AR-CARET-LAND AR-BACKSPACE-LAND AR-SAVE-ARABIC AR-LAND-VIS AR-SOFTKEY-HAND; do
    precondition_row "$_r" "the claim this cell makes about the product" "$_WHY"
  done
  exit 0
fi
sleep 4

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
shot arc3b                                                     # the control: no input between these two frames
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
  CARETF=$(fbox arc2 arc3); CTRLF=$(fbox arc3 arc3b)
  IFS='|' read -r DRAW DRAWW <<<"$(python3 - "$CARETF" "$CTRLF" <<'PYD'
import sys, json
c = json.loads(sys.argv[1]); k = json.loads(sys.argv[2])
cb = c.get('bbox') or [0, 0, 0, 0]; kb = k.get('bbox') or [0, 0, 0, 0]
if c['diff'] == 0:
    print("0|the editor rectangle was identical in the two frames either side of a Left press, so the caret was not redrawn even though the status line moved")
elif k['diff'] == 0:
    ok = cb[3] >= 15 and cb[2] <= 80
    print("%d|the frames differ in a %dx%d box at %d,%d %s" % (1 if ok else 0, cb[2], cb[3], cb[0], cb[1],
          "(a bar: tall and narrow)" if ok else "(not a caret: too wide or too short to be a bar)"))
else:
    ok = cb[2] > kb[2] and kb[0] >= cb[0] and kb[0] + kb[2] <= cb[0] + cb[2]
    print("%d|the frame is not static - a no-input control pair differs by %d px in a %dx%d box - and the pair across the press differs by %d px in a %dx%d box, %s" % (
        1 if ok else 0, k['diff'], kb[2], kb[3], c['diff'], cb[2], cb[3],
        "which holds two caret positions" if ok else "which is not two caret positions"))
PYD
)"
  # READING FIRST, EXPECTATION SECOND. The cell opens with what the device said and only then says what was wanted: the
  # earlier wording led with the expected string, and a reader quoted the hope as the observation.
  res AR-CARET-LAND "the goto landed on the line it asked for ('$C0', expected Ln $ARLN - the status field's own initial value is 'Ln 1, Col 1', so a goto that never moved the caret cannot pass as a caret parked there); the device then read '$C1' after Right, '$C2' and '$C3' after two Lefts, then '$C4' after Right, expected Ln $ARLN at Col 1, Col 1, Col 2, Col 3 and Col 2, with the number differing at every press that must move it (at Col 1 the caret sits at the visual right end of right-to-left text, so Right cannot move it and Left advances the logical offset one letter per press); the editor's own text after the typed Latin x was '${ETX:-<the editor node published no text>}' (expected to hold 'مxرحبا', the x at the caret rather than at the end of the line), and the saved file held ${ARX:-0} match(es) of the same; and the caret moved ON THE FRAME: $DRAWW. Geometry was read before the row ($RS1; land=1 required, so a portrait run cannot pass as landscape) and the Col reads are taken with the IME dismissed, because the status line is not drawn while the keyboard squeezes the layout. The four presses' own dispatch lines: ${GLINES:-none}" $(echo "$RS1" | grep -q 'land=1' && [ "$LN0" = "$ARLN" ] && echo "$C0" | grep -q "^Ln $ARLN, Col 1$" && [ "$C1" = "$C0" ] && echo "$C2" | grep -q "^Ln $ARLN, Col 2$" && [ "$C2" != "$C1" ] && echo "$C3" | grep -q "^Ln $ARLN, Col 3$" && [ "$C3" != "$C2" ] && echo "$C4" | grep -q "^Ln $ARLN, Col 2$" && [ "$C4" != "$C3" ] && printf '%s' "$ETX" | grep -q 'مxرحبا' && [ "${ARX:-0}" -ge 1 ] && [ "$DRAW" = 1 ] && echo 1 || echo 0) "arc0.xml, arc1.xml, arc2.xml, arc3.xml and arc4.xml (the editor status bar after each arrow key, IME dismissed), arc2.png/arc3.png/arc3b.png (the editor rectangle either side of a Left press, and a no-input control pair), arx.xml (the editor node's text after the typed x), dev-sp.py (the saved file, pulled off the device and grepped), and the app's own dpad-key lines for codes 22 and 21 (focus=EDITOR edFocus=true required for each)"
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
B1=$(status arb1); BD1=$(dgrep '^مرحب بكم'); ETB1=$(edtext arb1); shot arb1; shot arb1b
adb shell input keyevent 67; sleep 1; ctrl s; sleep 2
B2=$(status arb2); BD2=$(dgrep '^مرح '); ETB2=$(edtext arb2)
adb shell input keycombination $CTRL 54; sleep 1; adb shell input keycombination $CTRL 54; sleep 1; ctrl s; sleep 2
BD3=$(dgrep '^مرحبا بكم')
# THE LINE WAS REDRAWN, AND THAT IS A FRAME QUESTION. The state reads say the column moved and the file says the letter
# went; neither says the editor repainted. A deleted glyph is a WIDE change inside the editor's rectangle - unlike a caret,
# which is a bar - so the box shape is the check, with a no-input control pair beside it.
BADF=$(fbox arb0 arb1); BACF=$(fbox arb1 arb1b)
IFS='|' read -r BDRAW BDRW <<<"$(python3 - "$BADF" "$BACF" <<'PYD'
import sys, json
c = json.loads(sys.argv[1]); k = json.loads(sys.argv[2])
cb = c.get('bbox') or [0, 0, 0, 0]; kb = k.get('bbox') or [0, 0, 0, 0]
if c['diff'] == 0:
    print("0|the editor rectangle did not change across the Backspace, so the deleted letter was never repainted")
elif cb[2] > max(80, kb[2]):
    print("1|the editor rectangle changed across the Backspace in a %dx%d box at %d,%d (wider than a caret bar and wider than the no-input control's %dx%d)" % (
        cb[2], cb[3], cb[0], cb[1], kb[2], kb[3]))
else:
    print("0|the editor rectangle changed only in a %dx%d box at %d,%d, which is caret-sized and not a repainted letter (control %dx%d)" % (
        cb[2], cb[3], cb[0], cb[1], kb[2], kb[3]))
PYD
)"
res AR-BACKSPACE-LAND "NOT THE SOFT-KEYBOARD PATH. Geometry read from the display and the app's own root window before the row ($RS2; land=1 required), Col reads taken with the IME dismissed (the status line is not drawn while the keyboard squeezes the layout): landscape, the goto landed on Ln $ARLN ('$B0'), caret after the last letter -> one Backspace drops Col by exactly one ('$B1') and the editor's own text then read '${ETB1:-<no editor text>}' with the saved line starting 'مرحب' ($BD1 expect >=1) -> a second leaves the editor text '${ETB2:-<no editor text>}' and the saved line 'مرح' ($BD2 expect >=1) -> two undos restore 'مرحبا بكم' ($BD3 expect >=1). The editor also has to have repainted: $BDRW. The document itself is the one the bind line named before this row ('${BIND:-none}'), so a doc-less editor emptied by the app cannot be read as a caret position. A jump of two columns, or a half-deleted letter, fails the row" $(echo "$RS2" | grep -q 'land=1' && [ "$LN2" = "$ARLN" ] && echo "$B0" | grep -q "^Ln $ARLN, Col 6$" && echo "$B1" | grep -q "^Ln $ARLN, Col 5$" && [ "$B1" != "$B0" ] && echo "$B2" | grep -q "^Ln $ARLN, Col 4$" && [ "$B2" != "$B1" ] && printf '%s' "$ETB1" | grep -q '^مرحب بكم' && printf '%s' "$ETB2" | grep -q '^مرح ' && [ "${BD1:-0}" -ge 1 ] && [ "${BD2:-0}" -ge 1 ] && [ "${BD3:-0}" -ge 1 ] && [ -n "$BIND" ] && [ "$BDRAW" = 1 ] && echo 1 || echo 0) "arb0.xml, arb1.xml and arb2.xml (the editor status bar and the editor node's own text, IME dismissed), arb0.png/arb1.png/arb1b.png (the editor rectangle across the Backspace and a no-input control pair), dev-sp.py (the saved file, pulled off the device and grepped), and the app's log bind line for sp.py"

# ---- the Arabic line survives a save byte for byte --------------------------------------------------------
ctrl s; sleep 3
ARS=$(dgrep '^مرحبا بكم في كيبورت')
arun=$(grep -c '^مرحبا بكم في كيبورت' /tmp/sp.py)
res AR-SAVE-ARABIC "NOT THE SOFT-KEYBOARD PATH: after Ctrl+S the device file still holds the Arabic line exactly as the fixture wrote it (device matches $ARS, fixture $arun, expect equal and >=1); a line that lost a letter or came back reordered is a FAIL" $([ "${ARS:-0}" -ge 1 ] && [ "$ARS" = "$arun" ] && echo 1 || echo 0) "dev-sp.py (the device file pulled to the host) grepped against the pushed fixture"

shot ar-land
resm AR-LAND-VIS "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret after the last letter, nothing clipped at the keyboard edge, the status bar readable" 1 "ar-land.png (REQUIRED)"
resm AR-SOFTKEY-HAND "THE SOFT-KEYBOARD PATH, HIS HAND TEST: Arabic typed on his own device's soft keyboard in landscape and in portrait - the letters land, the caret follows them, one Backspace removes one letter. This row cannot be asserted on the runner: it has only Gboard with no Arabic subtype enabled and adb cannot inject non-ASCII, so the row records his verdict and is the only row that claims the soft keyboard" 1 "his hand test on his own device, no artifact kept: this verdict is a judgment taken off-runner and cannot be checked from this archive, so it is a dated allowance (2026-12-17) and not a measurement"
restorewm; echo "geometry restored: $(adb shell wm size | tr -d '\r' | tr '\n' ' ') $(adb shell wm density | tr -d '\r' | tr '\n' ' ')"
