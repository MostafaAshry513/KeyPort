#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort bar-field clipboard/selection rows (kp-bar-clipboard). Usage: bar_clipboard_rows.sh app-debug.apk outdir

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
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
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
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/rows.inc.sh"   # resn(): a row that could not reach its subject says so, and never as a FAIL
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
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

# A SETUP FAILURE IS NOT A PRODUCT VERDICT, AND AN ID NO READER DECLARES IS NOT A ROW. This path used to write
# `| install | ... | FAIL |` - an id the population reader cannot see, so the ledger carried a FAIL nobody declared and
# the eleven declared rows were never written - and then exit 1, which qa-multi.yml annotates as a product failure. Run
# 51444792330's ledger is why this exists: it read as a red row job for a script whose fixture was never installed.
# stop_nosig writes every declared row as NO-SIGNAL with the reason and exits 2, which means "measured nothing" (the
# same reading land_keyboard_flow.sh:93-95 records for its own five rows).
stop_nosig() { # $1 the reason, in the ledger's own words
  resn BAR-FIXTURE "sp.py open in the editor" "$1"
  resn BAR-SEL-CTRL-A-TYPE "palette field: Ctrl+A then typing replaces the selection" "$1"
  resn BAR-SEL-CTRL-A-BACKSPACE "palette field: Ctrl+A then Backspace clears the selection" "$1"
  resn BAR-SEL-DRAWN "the palette selection is drawn: a highlight behind the query and the caret outside it" "$1"
  resn BAR-CLIP-COPY "Ctrl+A Ctrl+C in the palette then Ctrl+V in the editor pastes the query" "$1"
  resn BAR-CLIP-PASTE "Ctrl+A Ctrl+V in the palette replaces the selection" "$1"
  resn BAR-FIND-SEL "find field: Ctrl+A then typing replaces the selection" "$1"
  resn BAR-FIND-CTRL-A-BACKSPACE "find field: Ctrl+A then Backspace clears it" "$1"
  resn BAR-GOTO-SEL "go-to field: Ctrl+A then typing replaces the line number" "$1"
  resn BAR-EDITOR-SEL-UNTOUCHED "the palette and find bars never write to the editor's selection" "$1"
  resn BAR-IME-LAND-SEL "landscape with the soft keyboard: the palette selection honours the tap" "$1"
  kill ${LCPID:-} 2>/dev/null; cat "$OUT/results.md" >&2; exit 2
}
adb install -r -t "$APK" >/dev/null 2>"$OUT/install.err" || stop_nosig "adb install -r -t $APK failed, so nothing below this line ran: $(tail -3 "$OUT/install.err" 2>/dev/null | tr '\n' ' ')"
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
# THE OPEN IS FOUND BY SCROLLING, NOT BY HOPING IT IS ABOVE THE FOLD (lib/tree_pick.inc.sh): a bare tapt measured
# whether sp.py happened to be above the fold, and on 2026-12-25 the tree's dump stopped before the file while the file
# was on the device the whole time. TPWHY carries the swipe count or the named miss into the fixture row below.
TPWHY=""; TPICKS=0; if tree_pick sp.py 8; then TPICKS=$TREE_PICKS; else TPWHY="$TREE_WHY"; fi
sleep 4
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
tapup() { adb shell input tap 400 600; sleep 2; }
# bar_clipboard_rows.sh: the bar-field clipboard and selection set (kp-bar-clipboard).
# What changed: the palette header, the find bar and the go-to bar draw their field as text + a selection
# highlight, and the three bars take Ctrl+A / Ctrl+C / Ctrl+X / Ctrl+V on their fields. Before this branch the
# palette header was one string (no place to draw a selection) and a Ctrl+A in a bar did nothing, so a typed
# character appended to a query the user had just "selected".
# Every row drives the app through the hardware keyboard path (adb key combinations) except BAR-IME-LAND-SEL,
# which taps the soft keyboard so the text arrives through ImeBridge.commitText -> imeText - the path an Arabic
# Gboard user takes and the one the hardware rows never reach.
# Assertions read the app's own UI tree (uiautomator text nodes) and the editor status bar, never a pixel count;
# the one MANUAL row is the drawn highlight itself, which only a frame can show.
# The bars' selection is drawn by Chrome.kt (BarSel) from its own flags (querySelected / findFresh / gotoSelected
# / replSel). It never touches sora's selection: BAR-EDITOR-SEL-UNTOUCHED is the control for that.
# Two harness traps this script now handles, both found on run 47261631987 and its re-run 47262845587:
#   1. The palette keeps its query across openings, so every row clears it first (palreset); a stale query is
#      what made the copy row read "qzxqjkv" instead of "zxqjkv".
#   2. Opening the project again through SAF (the retry in BAR-FIXTURE) leaves a blank untitled tab behind, and
#      the app can activate it later - the editor then reads Ln 1 while sp.py sits in another tab (run
#      47264878116: every go-to field assertion green, status Ln 2). So no row gates on the fixture any more:
#      BAR-CLIP-COPY only needs a clean line, and BAR-GOTO-SEL makes its own seven-line document first.
# The palette's own header node is matched as '&gt; ' because uiautomator escapes '>' in the dump.
TX()   { texts "tx-${1:-$RANDOM}"; }           # text nodes of a fresh dump, one per line; $1 names the dump when the row will cite it
# FIELD-SCOPED CHECKS. On 16686e4 the palette field is not exposed as its own node: the text node reads
# "> zxqjkv" plus a block-caret glyph, so an exact-match check over the whole tree can be satisfied by some other
# node (measured: the editor's own text node read exactly "zxqjkv" with the palette closed). These two helpers
# resolve the field by position instead: the topmost text node that contains the string gives the field's row, and
# every later read looks at that same row and left edge (the palette header is prefix, field and caret in one row, so x
# separates them), so the editor can never answer for the field.
# palreset closes any open bar first: Ctrl+Shift+P toggles, so opening it while a row left it open would close it and send
# the next chords to the editor (seen in 47296103712: the editor text node read 'zxqjkv' with the palette closed).
# NOTE: on 16686e4 the two SEL rows go red because the field node differs there (one node with prompt and caret), which
# makes them a BUILD DISCRIMINATOR only; they are not proof that the Ctrl+A assertion itself discriminates.
fldy() { # $1 = a string the field holds; prints the top y of the topmost text node containing it (the header row
         # sits above the editor, so while the palette is open the editor cannot answer), or nothing
  local f="fld-${2:-$RANDOM}"; dump "$f" >/dev/null 2>&1
  python3 - "$OUT/$f.xml" "$1" <<'PYF'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); want=sys.argv[2]; best=None
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not (t and b): continue
    s=t.group(1).replace('&gt;','>').replace('&lt;','<').replace('&amp;','&')
    if want in s:
        y=int(b.group(2))
        if best is None or y<best: best=y
print(best if best is not None else '')
PYF
}
fldat() { # $1 = header-row y from fldy, $2 = the string the field should hold now. On that row (rows are matched by
          # overlap, no pixel constants beyond the row itself) prints the text of the node that contains $2, whole and
          # decoded, or NONODE. The prompt and the caret block are separate nodes, so a field that is its own node
          # reads exactly $2; a header that is one node reads '> ' + $2 + caret and differs.
  local f="fld-${3:-$RANDOM}"; dump "$f" >/dev/null 2>&1
  [ -n "$1" ] || { echo NONODE; return; }
  python3 - "$OUT/$f.xml" "$1" "$2" <<'PYF'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); want=sys.argv[3]
try: wy=int(sys.argv[2])
except Exception: print('NONODE'); sys.exit(0)
best=None
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not (t and b): continue
    y1=int(b.group(2)); y2=int(b.group(4))
    if not (y1 <= wy < y2): continue            # the node spans the header row
    s=t.group(1).replace('&gt;','>').replace('&lt;','<').replace('&amp;','&')
    if want in s: best=s; break
print(best if best is not None else 'NONODE')
PYF
}
hasc() { TX "$2" | grep -cF -- "$1"; }             # count of text nodes containing a literal string
hasex() { TX "$2" | grep -cxF -- "$1"; }           # count of text nodes exactly equal to a literal string
hasexE() { TX | grep -cxE -- "$1"; }          # same, for an ERE
PALHDR() { TX | grep -cxE -- '(&gt;|>) '; }   # the palette's header prefix node, present only while it is open
palopen() { cshift p; sleep 2; }
barclose() { adb shell input keyevent 111; sleep 1; }
palreset() { barclose; palopen; sleep 1; ctrl a; sleep 0.5; adb shell input keyevent 67; sleep 0.5; }   # Ctrl+A then Backspace

tapup; sleep 1
# Fixture check. The preamble's project open is the flaky part of this harness: when the SAF picker or the tree
# tap misses, the editor is a blank document and every editor row reads a line that does not exist. Open the
# tree, tap sp.py, and require the last line of the opened document to be the fixture's; retry the SAF open
# twice before giving up.
WANT=$(wc -l < /tmp/sp.py)
FIX=0; FL=""
for try in 1 2 3; do
  want_open; sleep 1
  TPWHY=""; TPICKS=0; if tree_pick sp.py 8; then TPICKS=$TREE_PICKS; else TPWHY="$TREE_WHY"; fi; sleep 3
  adb shell input keycombination $CTRL 123; sleep 1               # Ctrl+End
  FL=$(stlnr fix$try)
  [ -n "$FL" ] && [ "$FL" -ge $((WANT - 3)) ] && { FIX=1; break; }
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5; skipaf
done
res BAR-FIXTURE "sp.py open in the editor: the last line after Ctrl+End is '$FL' (the fixture is $WANT lines, so the last line is $WANT or $WANT+1; a blank document reads Ln 1) - every editor row below needs this" $FIX "setup: tree tap on sp.py, SAF open retried up to 3 times (fix$try.xml: the dump of the last open attempt, the one whose last line is above. An attempt that was not needed wrote nothing, so the cell names one file and it is the file this row read)"
[ "$FIX" = 1 ] || stop_nosig "sp.py never opened in the editor (tree tap: $([ -n "$TPWHY" ] && echo "$TPWHY" || echo "found after $TPICKS swipe(s)")), so every row below would have judged a blank document: $(tail -2 "$OUT/fix"*.xml 2>/dev/null | tr '\n' ' ')"
# Park on a clean last line, then make sure the ACTIVE tab is still sp.py: an extra SAF open in the retry loop
# can leave a blank untitled tab that the app later activates.
park() { adb shell input keycombination $CTRL 123; sleep 0.8; key enter; sleep 0.8; }
park

# BAR-SEL-CTRL-A-TYPE: Ctrl+A in the palette selects the query, so the next typed character REPLACES it.
# Before the branch the query became "zxqjkvb" (the character appended to a query that looked selected).
palreset
txt "zxqjkv"; sleep 1
FY=$(fldy zxqjkv sel-a0); Q0=$(fldat "$FY" zxqjkv sel-a1); QH=$(PALHDR)
ctrl a; sleep 1; txt "b"; sleep 1
Q1=$(fldat "$FY" b sel-a2)
res BAR-SEL-CTRL-A-TYPE "palette field cleared first (Ctrl+A, Backspace), query 'zxqjkv' and the field node itself reads '$Q0' (expect exactly 'zxqjkv' - the field is its own node with no prompt and no caret glyph in it) -> Ctrl+A -> typed 'b': the field reads '$Q1' (expect exactly 'b'; an appending app gives 'zxqjkvb' and a field that never took the text reads '> zxqjkv')" $([ "$QH" = 1 ] && [ "$Q0" = zxqjkv ] && [ "$Q1" = b ] && echo 1 || echo 0) "the palette field's own text node, resolved by its row, with the palette header prompt present (so the palette is open) (fld-sel-a0.xml, fld-sel-a1.xml and fld-sel-a2.xml: the field node read before the chord, after it, and after the typing)"

# BAR-SEL-CTRL-A-BACKSPACE: Ctrl+A then Backspace empties the field, and the next character is alone.
palreset
txt "zxqjkv"; sleep 1
FY=$(fldy zxqjkv sel-b0); P0=$(fldat "$FY" zxqjkv sel-b1); PH=$(PALHDR)
ctrl a; sleep 1
adb shell input keyevent 67; sleep 1
B0=$(fldat "$FY" zxqjkv sel-b2)
txt "q"; sleep 1
B1=$(fldat "$FY" q sel-b3)
res BAR-SEL-CTRL-A-BACKSPACE "the palette field's own node reads '$P0' before the chord (expect exactly 'zxqjkv': the field is its own node with no prompt and no block-caret glyph inside it - on 16686e4 the same node read '> zxqjkv' plus the caret glyph) -> Ctrl+A -> Backspace: the field reads '$B0' (expect none of z x q j k v left, so the whole selection went; a one-character Backspace leaving 'zxqjk' fails the row) -> typed 'q': the field reads '$B1' (expect exactly 'q')" $([ "$PH" = 1 ] && [ "$P0" = zxqjkv ] && ! echo "$B0" | grep -q '[zxqjkv]' && [ "$B1" = q ] && echo 1 || echo 0) "the palette field's own text node, resolved by its row, with the palette header prompt present (so the palette is open) (fld-sel-b0.xml, fld-sel-b1.xml, fld-sel-b2.xml and fld-sel-b3.xml: the field node at each step)"

# BAR-SEL-DRAWN (MANUAL): the selection has to be VISIBLE. The palette header is now prefix + field + caret,
# so a selected field draws a highlight behind its glyphs with the block caret after it.
palreset; txt "zxqjkv"; sleep 1; ctrl a; sleep 1; shot bar-sel-drawn
D1=$(hasex zxqjkv); D2=$(PALHDR)
resm BAR-SEL-DRAWN "palette query 'zxqjkv' selected with Ctrl+A (bar-sel-drawn.png, $D1 text node carries the query, palette header nodes=$D2 expect 1): the query glyphs sit on a highlight (Chrome.kt BarSel 0xFF2E436E) and the block caret is drawn AFTER the field, outside the highlight, so a selected field still shows where typing lands; a selected field with no highlight is the defect this row exists for (judged)" 1 "see bar-sel-drawn.png"

# BAR-CLIP-COPY: Ctrl+C in the palette puts the query on the system clipboard. Proven by pasting it into the
# editor, whose Ctrl+V reads the same clipboard, and by reading the editor's own text node afterwards.
# Sentinel first, so a clipboard left over from an earlier run cannot make this row pass. It goes
# on the clipboard through the find field, never through the document: a Ctrl+Z over a typed document line undoes one
# character at a time and would leave "sent" in the fixture. Esc closes the find bar again, so the document is
# untouched and must not carry the sentinel. If the palette copy below does nothing, the paste brings 'sent9' back.
# The palette query is unique per run (QA): a fixed string could still sit on the clipboard from an earlier run of
# this script, which is exactly how this row used to pass on a build where Ctrl+C in the palette does nothing.
CPQ="cp$RANDOM"; CPCOL=$(( ${#CPQ} + 1 ))
barclose; tapup; sleep 1
ctrl f; sleep 2
txt "sent9"; sleep 1
ctrl a; sleep 1; ctrl c; sleep 1
adb shell input keyevent 111; sleep 1
S0=$(hasc sent9 copy-s0)
palreset; txt "$CPQ"; sleep 1
SRC=$(hasex "$CPQ" copy-src)
ctrl a; sleep 1; ctrl c; sleep 1
barclose
park
CC0=$(status cpc0)
adb shell input keycombination $CTRL 50; sleep 2                               # Ctrl+V in the editor
CC1=$(status cpc1); CC2=$(hasc "$CPQ" copy-cpq); CC5=$(hasc sent9 copy-sent9)
res BAR-CLIP-COPY "sentinel 'sent9' put on the clipboard first, then closed out of the way (the document does not carry it, nodes=$S0 expect 0) -> palette query '$CPQ', unique to this run, held as exactly one node (=$SRC expect 1) -> Ctrl+A -> Ctrl+C -> Esc -> parked on a clean line (status before '$CC0', expect Col 1) -> Ctrl+V: the editor holds that query (status after '$CC1', expect Col $CPCOL, nodes carrying '$CPQ'=$CC2 expect >=1) and NOT the sentinel (nodes carrying 'sent9'=$CC5 expect 0). Because the query is new every run, a leftover clipboard cannot satisfy it" $(echo "$CC0" | grep -q 'Col 1$' && [ "$(echo "$CC1" | sed -E 's/.*Col ([0-9]+).*/\1/')" = "$CPCOL" ] && [ "$SRC" = 1 ] && [ "${CC2:-0}" -ge 1 ] && [ "$S0" = 0 ] && [ "${CC5:-1}" = 0 ] && echo 1 || echo 0) "editor status bar and editor text node (cpc0.xml and cpc1.xml, the editor status bar before and after Ctrl+V; tx-copy-s0.xml, tx-copy-src.xml, tx-copy-cpq.xml and tx-copy-sent9.xml, the node counts)"

# BAR-CLIP-PASTE: Ctrl+V in the palette. With the query selected the paste REPLACES it, without a selection it
# appends. The clipboard holds the unique query the row above copied.
palreset; txt "old9"; sleep 1
ctrl a; sleep 1; ctrl v; sleep 1
P1=$(hasex "$CPQ"); P0=$(hasex old9)
ctrl v; sleep 1
P2=$(hasex "$CPQ$CPQ")
res BAR-CLIP-PASTE "palette query 'old9' -> Ctrl+A -> Ctrl+V: the paste replaces the selection (a node is exactly the clipboard query '$CPQ'=$P1 expect 1, and no node is exactly 'old9'=$P0 expect 0) -> Ctrl+V again with no selection appends (a node is exactly '$CPQ$CPQ'=$P2 expect 1); an app that ignored the selection would leave 'old9' followed by the pasted query, 'old9$CPQ'" $([ "$P1" = 1 ] && [ "$P0" = 0 ] && [ "$P2" = 1 ] && echo 1 || echo 0) "uiautomator text nodes"

# BAR-FIND-SEL: the find field takes the same chords. Ctrl+A then a typed character replaces the find text,
# and the search re-runs on the new text instead of the old.
barclose; tapup; sleep 1
ctrl f; sleep 2; txt "item"; sleep 1
ctrl a; sleep 1; txt "b"; sleep 1
F1=$(hasex item); F2=$(hasex b); FI=$(status fin)
res BAR-FIND-SEL "find bar, find text 'item' -> Ctrl+A -> typed 'b': the find field holds 'b' (nodes exactly 'b'=$F2 expect 1) and 'item' is gone (nodes exactly 'item'=$F1 expect 0; an appending app searches 'itemb'); the editor is still alive with a caret read (status '$FI', expect a Ln/Col read)" $([ "$F1" = 0 ] && [ "$F2" = 1 ] && echo "$FI" | grep -q 'Ln ' && echo 1 || echo 0) "uiautomator text nodes, editor status bar"

# BAR-FIND-CTRL-A-BACKSPACE: Ctrl+A then Backspace empties the find field.
# The find bar keeps its text between rows (BAR-FIND-SEL above leaves 'b' in it), so clear it first: typing 'item'
# into a field that still holds 'b' gives 'bitem', and the precondition below would fail for the wrong reason.
ctrl f; sleep 1; ctrl a; sleep 1; adb shell input keyevent 67; sleep 1
txt "item"; sleep 1
G0=$(hasex item)
ctrl a; sleep 1
adb shell input keyevent 67; sleep 1
G1=$(hasex item); G2=$(hasex ite); G3=$(hasex b)
res BAR-FIND-CTRL-A-BACKSPACE "the find field holds 'item' as exactly one node before the chord (=$G0 expect 1, so the row cannot pass on a field that never received the text) -> Ctrl+A -> Backspace: the find field is empty (nodes exactly 'item'=$G1 expect 0, and not 'ite'=$G2 expect 0 - a one-character backspace leaves 'ite'), and the previous row's 'b' is not left behind (=$G3 expect 0)" $([ "$G0" = 1 ] && [ "$G1" = 0 ] && [ "$G2" = 0 ] && [ "$G3" = 0 ] && echo 1 || echo 0) "uiautomator text nodes"
barclose

# BAR-GOTO-SEL: the go-to-line field takes the same chords; Ctrl+A then a digit replaces the line number. Each
# step is asserted separately, because a bar that silently failed to open and a bar that ignored Ctrl+A fail the
# same way at the end. The row also makes its own document: run 47264878116 had every field assertion green and
# still read Ln 2, because the active tab was a blank one and there was no line 5 to go to. Six Enters after
# Ctrl+End give at least seven lines in whatever tab is active, so the row tests the go-to, not the fixture.
adb shell input keycombination $CTRL 123; sleep 0.8
for i in 1 2 3 4 5 6; do adb shell input keyevent 66; sleep 0.2; done; sleep 1
LN0=$(stlnr gl$RANDOM)
ctrl g; sleep 2
GO=$(TX | grep -cxE 'Go to line: ')
txt "12"; sleep 1
GT0=$(hasex 12)
ctrl a; sleep 1; txt "5"; sleep 1
GT1=$(hasex 5); GT2=$(hasex 12); GT3=$(hasex 125)
key enter; sleep 1.5
LG=$(status gts)
res BAR-GOTO-SEL "a document with at least seven lines (last line after Ctrl+End = '$LN0', expect >= 7): go-to bar open (nodes 'Go to line: '=$GO expect 1): '12' -> the field is '12' (=$GT0 expect 1) -> Ctrl+A -> '5': the field is '5' and not '12' or '125' (=$GT1 expect 1, =$GT2 expect 0, =$GT3 expect 0) -> Enter: the editor lands on line 5 (status '$LG', expect Ln 5; an appending app goes to line 125 or nowhere)" $([ -n "$LN0" ] && [ "$LN0" -ge 7 ] && [ "$GO" = 1 ] && [ "$GT0" = 1 ] && [ "$GT1" = 1 ] && [ "$GT2" = 0 ] && [ "$GT3" = 0 ] && echo "$LG" | grep -q '^Ln 5,' && echo 1 || echo 0) "uiautomator text nodes, editor status bar"

# BAR-EDITOR-SEL-UNTOUCHED: the bars' selection must not leak into the editor's own selection code. The caret
# and line of the editor are identical before and after a Ctrl+A in the palette and in the find bar.
adb shell input keycombination $CTRL 123; sleep 1
LB=$(status esu0)
palreset; sleep 1; barclose; sleep 1
LA=$(status esu1)
ctrl f; sleep 1; txt "zzz"; sleep 1; ctrl a; sleep 1; barclose; sleep 1
LC2=$(status esu2)
res BAR-EDITOR-SEL-UNTOUCHED "editor parked at a known line (status before '$LB'): Ctrl+A in the palette and then in the find bar, each closed with Esc -> the editor caret is unchanged ('$LA' after the palette, '$LC2' after the find bar; all three must read the same Ln and Col and be non-empty). The bars draw their own selection from their own flags and never write to the editor's selection" $([ -n "$LB" ] && [ "$LB" = "$LA" ] && [ "$LA" = "$LC2" ] && echo 1 || echo 0) "editor status bar before/after (esu0.xml, esu1.xml and esu2.xml, the editor status bar at each step)"

# BAR-IME-LAND-SEL: the ImeBridge path - landscape, soft keyboard UP, palette open, query selected with Ctrl+A,
# then a tap on the soft keyboard. A keyboard tap can only arrive through commitText -> imeText, which is the
# path the hardware rows above never reach. Two things made the first version of this row unsafe: the probe
# started at y=900, inside the palette's own band, so a tap could land on a row or outside the box, and a hit
# was accepted from any single-letter text node - the find bar's own field counted as a hit. So now every probe
# point is inside the keyboard band (y >= 600; the keyboard's top edge is about 430 px in landscape here), the
# palette's own header node must be present before a hit counts, and the row fails if the palette closed. The
# header is matched as '&gt; ' because uiautomator escapes '>' in the dump.
land; sleep 3
barclose; sleep 1
palreset; sleep 1
IMEL=$(imeup && echo yes || echo no)
shot bar-ime-land
PAL0=$(PALHDR)
txt "zxqjkv"; sleep 1; ctrl a; sleep 1
HIT=0; HITX=0; HITY=0; QC=""; PALEND=0
for y in 600 680 760 840 920; do
  for x in 200 500 800 1100 1400 1700 2000 2300; do
    adb shell input swipe $x $y $x $y 60; sleep 0.8
    if [ "$(hasexE '[a-zA-Z]')" -ge 1 ] && [ "$(PALHDR)" -ge 1 ]; then
      HIT=1; HITX=$x; HITY=$y; QC=$(TX | grep -xE '[a-zA-Z]' | head -1); break 2
    fi
    ctrl a; sleep 0.5
  done
done
PALEND=$(PALHDR)
QOLD=$(hasex zxqjkv)
shot bar-ime-land-typed
barclose; port; sleep 2
res BAR-IME-LAND-SEL "landscape with the soft keyboard up ($IMEL, expect yes), palette open (bar-ime-land.png, palette header nodes=$PAL0 expect 1; field and rows above the keyboard, keyboard keys fully visible): query 'zxqjkv' -> Ctrl+A -> one soft-keyboard tap at ($HITX,$HITY) (found by probing, hit=$HIT): the palette is still open (header nodes=$PALEND expect 1, so the hit is the palette's own field and not another bar's) and the field holds exactly one character ('$QC') with the old query gone (nodes exactly 'zxqjkv'=$QOLD expect 0) - the tap reached imeText through ImeBridge.commitText, and the selection flag was honoured there (bar-ime-land-typed.png). A miss on every probed point, or a palette that closed, is a harness failure and the row stays red until it is fixed" $([ "$IMEL" = yes ] && [ "$PAL0" = 1 ] && [ "$HIT" = 1 ] && [ "${#QC}" = 1 ] && [ "$PALEND" = 1 ] && [ "$QOLD" = 0 ] && echo 1 || echo 0) "see bar-ime-land.png bar-ime-land-typed.png; probe hit=$HIT at $HITX,$HITY"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
# The job has to carry the verdict: a script that always exits 0 turns a red row into a green tick, and then
# nobody knows whether the rows were clean without reading the markdown. Print the tally, then fail on any FAIL.
TOT=$(grep -E '^\| [A-Z]' "$OUT/results.md" | grep -vc '^| Step |'); PS=$(grep -c '| PASS |' "$OUT/results.md"); MN=$(grep -c '| MANUAL |' "$OUT/results.md"); FL=$(grep -c '| FAIL |' "$OUT/results.md")
echo "bar_clipboard_rows: $TOT rows, $PS PASS / $MN MANUAL / $FL FAIL"
[ "$FL" = 0 ]
