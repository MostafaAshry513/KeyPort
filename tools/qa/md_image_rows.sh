#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# EVERY COUNT IN THIS FILE IS AN OCCURRENCE COUNT. A uiautomator dump is ONE LINE, so `grep -c` on it returns 1 for a
# screen with one matching node and 1 for a screen with two hundred - a number that can never be anything else, and one
# that decided three of this file's verdicts until run 50608190305. `grep -o ... | wc -l` is the count.
# KeyPort markdown image rows (adb on an emulator). Usage: md_image_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THE SIGNAL IS THE ACCESSIBILITY TREE
#   The preview pane now draws a markdown image and names one it cannot read. Neither half can be proved by a
#   JVM test: MdPreviewView needs Android and Compose, and until a device says otherwise nobody has seen a
#   picture in that pane. So the row asserts on surfaces the app actually produces:
#     - the image composable carries the author's alt text as its contentDescription, so a drawn image is a
#       node with content-desc="shot" and an undrawn one is not;
#     - the missing-file case draws a Text naming the path it looked at, so the dump carries that sentence.
#   A row that only asserted "no crash" would pass on a build with no image code in it at all.
#
#   The fixture is generated on the device's host by this script rather than shipped as a binary: a 64x64 PNG
#   is nine lines of zlib and struct, and a generated file cannot be a stale copy of something else.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/logcount.inc.sh"   # dev_bytes(): a device byte count that can say it was not taken
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
# THE LEDGER SAYS WHICH BUILD IT MEASURED. Run 50611184551 had all five rows PASS and the run still redded in merge:
# "md_image_rows.sh does not say which build it measured - its results.md carries no 'Tested build:' line, so no row in
# it can be tied to an apk or compared to a later build". Five passes that cannot name their apk are not a measurement.
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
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
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"   # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_tap(): the node reader, quote-aware
. "$(cd "$(dirname "$0")" && pwd)/lib/ed_end.inc.sh"   # ed_end_read/ed_end_ok: did the editor node carry the end of the document

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
descs() { dump "$1" | grep -o 'content-desc="[^"]*"' | sed 's/content-desc="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# the tree is a toggle, so pressing Ctrl+B blindly inverts it: read the state first, as the other rows do
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
# THE TAP READER IS THE LIBRARY'S. This file carried its own `<node [^>]*>` parse, which stops at the first '>' -
# and a markdown document's own text holds those, so a node whose text or description carried one parsed as if it
# carried nothing. window_lint refused it, correctly; text_attrs_tap() is the quote-aware reader that replaces it.
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

# The fixture: a real PNG, generated here so it cannot be a stale copy, and a markdown file that references it
# once for real and once with a name that does not exist.
python3 - "$OUT/shot.png" <<'PYX'
import struct, sys, zlib
w = h = 64
row = bytes(v for x in range(w) for v in ((x * 4) % 256, 80, 160))
raw = b''.join(b'\x00' + row for _ in range(h))
def chunk(t, d):
    c = t + d
    return struct.pack('>I', len(d)) + c + struct.pack('>I', zlib.crc32(c) & 0xffffffff)
png = (b'\x89PNG\r\n\x1a\n'
       + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
       + chunk(b'IDAT', zlib.compress(raw))
       + chunk(b'IEND', b''))
open(sys.argv[1], 'wb').write(png)
PYX
# THE GENERATOR CHECKS ITS OWN OUTPUT, because it did not and a broken one looked exactly like a good one: the
# first version raised NameError, wrote nothing, and the script went on to push a file that was not there.
python3 - "$OUT/shot.png" <<'PYX'
import struct, sys, zlib
d = open(sys.argv[1], 'rb').read()
assert d[:8] == b'\x89PNG\r\n\x1a\n', 'not a PNG'
w, h = struct.unpack('>II', d[16:24])
i, idat = 8, b''
while i < len(d):
    ln = struct.unpack('>I', d[i:i + 4])[0]; typ = d[i + 4:i + 8]; data = d[i + 8:i + 8 + ln]; i += 12 + ln
    if typ == b'IDAT': idat += data
assert len(zlib.decompress(idat)) == h * (1 + w * 3), 'pixel payload is the wrong size'
print('fixture png: %dx%d, %d bytes' % (w, h, len(d)))
PYX
# THE THIRD LINE IS A PICTURE WHOSE NAME HAS A SPACE, written the way markdown writes one. `[a](my%20file.md)` is what
# every editor's link autocomplete emits, and the pane used to hand "shot%20two.png" to the filesystem: the picture did
# not draw and the label named a file that is not on disk. The alt is distinct from the other two so a node count
# cannot confuse them.
# A QUOTED HEREDOC, NOT printf, BECAUSE printf EATS THE PERCENT. bash's printf reads "%2" in "shot%20two.png" as a
# format directive, rejects it and stops - and the redirect has already created the file, so what reached the device was
# the 69 bytes before the percent. Every number this leg has produced was then taken on a document that did not contain
# the thing MD-IMG-PERCENT asserts: the editor node's 93 escaped characters were those 69 raw characters, whole, and the
# pane drew three blocks because the file had three. A quoted heredoc has no format to interpret, and MD-IMG-FIXTURE
# below now reads the file it wrote, so a fixture that lost a line can never again pass as a fixture.
cat > "$OUT/notes.md" <<'MDIMG'
# Images

![shot](shot.png)

![gone](missing.png)

![space shot](shot%20two.png)
MDIMG

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell mkdir -p /sdcard/Documents/kpproj
# THE PUSH NAMES ITS OWN FILE BEFORE IT SENDS IT. A fixture that is not there fails the push, and every row
# after it then measures a device where the thing it wanted never existed - which is how MD-IMG-MISSING passed
# on a run where nothing had been pushed. ls -l of the exact path, into the log, before adb sees it.
echo "== fixture on the host:"; ls -l "$OUT/shot.png" "$OUT/notes.md" 2>&1
if [ ! -s "$OUT/shot.png" ] || [ ! -s "$OUT/notes.md" ]; then
  echo "| MD-IMG-FIXTURE | the fixture image and markdown exist on the runner | FAIL | the generator wrote no shot.png or no notes.md (see ls above); no row below it can mean anything |" >> "$OUT/results.md"
  echo "MD-IMG-FIXTURE FAIL the generator wrote no fixture"; kill $LCPID 2>/dev/null; exit 1
fi
adb push "$OUT/shot.png" /sdcard/Documents/kpproj/shot.png
# the same picture under a name with a space, which is the file the escaped link above names
adb push "$OUT/shot.png" "/sdcard/Documents/kpproj/shot two.png" >/dev/null
adb push "$OUT/notes.md" /sdcard/Documents/kpproj/notes.md >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/shot.png >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear

DEV_IMG=$(adb shell ls -l /sdcard/Documents/kpproj/shot.png 2>/dev/null | tr -d '\r')
DEV_MD=$(adb shell ls -l /sdcard/Documents/kpproj/notes.md 2>/dev/null | tr -d '\r')
# THE SIZE IS READ WITH wc -c, NOT PARSED OUT OF ls. Toybox ls prints owner and group, so the size is the fifth
# field on this device and the fourth on one without a group column - the first version read $4, got "media_rw",
# compared that to 0, and wrote FAIL on a device where the file was there and 280 bytes long. The verdict is now
# a function of the two numbers this cell prints, and when it fails the cell says which of them failed and why.
IMG_B=$(adb shell "wc -c < /sdcard/Documents/kpproj/shot.png 2>/dev/null" | tr -dc '0-9')
MD_B=$(adb shell "wc -c < /sdcard/Documents/kpproj/notes.md 2>/dev/null" | tr -dc '0-9')
IMG_B=${IMG_B:-0}; MD_B=${MD_B:-0}
# THE FIXTURE IS CHECKED AS A DOCUMENT, NOT AS "MORE THAN ZERO BYTES". A generator that stops at the first percent
# produced a 69-byte file, and "> 0" called it a fixture while the row it exists for asked a document that never had the
# escaped name in it to not show the escaped name. So the host copy is read for the byte count it must have and for the
# name itself, and the device copy has to match the host byte for byte in size.
MD_HOST=$(wc -c < "$OUT/notes.md" 2>/dev/null | tr -dc '0-9'); MD_HOST=${MD_HOST:-0}
ESC_NAME=$(grep -c 'shot%20two\.png' "$OUT/notes.md" 2>/dev/null); ESC_NAME=${ESC_NAME:-0}
FIX_WHY=""
{ [ "$IMG_B" -gt 0 ] 2>/dev/null; } || FIX_WHY="$FIX_WHY shot.png is absent or empty ($IMG_B bytes);"
{ [ "$MD_B" -gt 0 ] 2>/dev/null; } || FIX_WHY="$FIX_WHY notes.md is absent or empty ($MD_B bytes);"
{ [ "$ESC_NAME" -ge 1 ] 2>/dev/null; } || FIX_WHY="$FIX_WHY the generated notes.md does not contain the escaped name shot%20two.png, which is the target this leg exists for;"
{ [ "$MD_B" = "$MD_HOST" ] 2>/dev/null; } || FIX_WHY="$FIX_WHY the device holds $MD_B bytes where the generator wrote $MD_HOST - the push or the write cut the document;"
# NO FILE ON THE DEVICE IS THIS BOX'S STATE, NOT THE PRODUCT'S. This row now carries the host-side comparison the markdown
# batch added, and that comparison stays a FAIL - a fixture that lost a line is a fixture defect. What it could not say is
# the case below it: the file was never pushed at all, and then every clause is a fact about a file that does not exist.
if [ "${IMG_B:-0}" -gt 0 ] 2>/dev/null && [ "${MD_B:-0}" -gt 0 ] 2>/dev/null; then
res MD-IMG-FIXTURE "precondition, read from the device: shot.png is $IMG_B bytes and notes.md is $MD_B bytes against $MD_HOST written on the host, carrying the escaped name $ESC_NAME time(s) (ls: '$DEV_IMG' / '$DEV_MD'). Every row below is conditional on this one - MD-IMG-MISSING in particular would otherwise pass on a device where nothing was pushed, which is what happened in run 50598571587${FIX_WHY:+ | WHY: $FIX_WHY}" $([ -z "$FIX_WHY" ] && echo 1 || echo 0) "see the ls output in this run's log"
else
  precondition_row "MD-IMG-FIXTURE" "precondition, read from the device: the fixture is on the device with the bytes this run pushed" "shot.png reads ${IMG_B:-nothing} and notes.md reads ${MD_B:-nothing} on the device, so the push never landed. This is a harness fact, not a product finding"
fi

# Open the folder, then the markdown file from the tree. Same picker path the other rows use, because a .md
# has to be a real file for the preview to be allowed at all.
for try in 1 2 3; do
  cshift o; sleep 12
  for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
  tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
want_open
# THE APP THE HARNESS STARTED MUST STILL BE THERE BEFORE A ROW READS IT. On 2026-12-27 13:17 this leg's own cold start on
# a loaded emulator ANR'd - "Input dispatching timed out ... Waited 5015ms for FocusEvent" (logcat-full.txt) - the ANR
# dialog's Close app ended the process, and every row below then read the shared guard's "app not running" as a product
# FAIL over a feature that was never on screen. A dead app at this point is the harness's own start, not a measurement of
# the feature, so the rows that need the app are NO-SIGNAL naming the death instead of FAIL.
if ! alive; then
  DEAD_WHY="the app was not running when the picker sequence ended - it ANR'd or was killed during this run's own cold start (logcat-full.txt carries the ANR), so no row below could see its subject"
  precondition_row MD-IMG-CONTROL "control: the pane is a PREVIEW-capable editor with notes.md open" "$DEAD_WHY"
  precondition_row MD-IMG-DRAWN "the pane draws the image" "$DEAD_WHY"
  precondition_row MD-IMG-EDITOR-TEXT "the editor node in the pane's own dump carries the end of the document" "$DEAD_WHY"
  precondition_row MD-IMG-PERCENT "a picture whose file name has a space draws when the link escapes it" "$DEAD_WHY"
  precondition_row MD-IMG-MISSING "a missing image is named rather than silently blank" "$DEAD_WHY"
  precondition_row MD-IMG-ESC "Esc leaves the preview" "$DEAD_WHY"
  kill $LCPID 2>/dev/null
  cat "$OUT/results.md"
  exit 0
fi
# THE TREE IS ASKED WHAT IT HOLDS BEFORE ANYTHING IS TAPPED. CONTROL failed twice on "notes.md was never
# opened" and the cell could not say whether the file was missing from the tree, whether the tap missed it, or
# whether the editor refused it - three different defects that all read the same. So the tree's own text nodes
# go into the cell, and the tap's outcome is recorded rather than assumed.
texts tree_before >/dev/null 2>&1
TREE_LISTED=$(grep -o 'notes\.md' "$OUT/tree_before.xml" | wc -l)
TREE_SAMPLE=$(texts tree_before 2>/dev/null | head -12 | tr '\n' '|')
NODES_BEFORE=$(grep -o '<node' "$OUT/tree_before.xml" 2>/dev/null | wc -l)
tapt tree '^kpproj$' >/dev/null 2>&1; sleep 1        # a collapsed folder node has to be opened first
texts tree_after >/dev/null 2>&1
TREE_LISTED2=$(grep -o 'notes\.md' "$OUT/tree_after.xml" | wc -l)
NODES_AFTER=$(grep -o '<node' "$OUT/tree_after.xml" 2>/dev/null | wc -l)
# A MISSED TAP AND A REFUSED OPEN READ THE SAME IN A DUMP: no raw text, no status line. Two runs of this row failed on
# exactly that sentence. So the tap is recorded as NUMBERS - the node's own bounds and the point that was tapped - and the
# screen is counted before and after it. A tap outside the node's rect, or a tap that changes nothing at all, is then a
# fact in the cell rather than an inference about the app.
BOUNDS_TAP=$(python3 - "$OUT/tree_after.xml" <<'PYB'
import html, re, sys
NODE = "<node(?:[^>\"'\x27]|\"[^\"]*\"|\x27[^\x27]*\x27)*>"
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(r' text="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not b: continue
    tt = html.unescape(t.group(1)) if t else ''
    if re.match(r'notes\.md$', tt):
        a = list(map(int, b.groups()))
        print('%d,%d..%d,%d center %d,%d' % (a[0], a[1], a[2], a[3], (a[0]+a[2])//2, (a[1]+a[3])//2)); sys.exit(0)
print('no notes.md node with bounds in the dump')
PYB
)
LOGMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
TAP_OK=0; { tapt tree '^notes\.md$' || tapt tree 'notes'; } && TAP_OK=1; sleep 3
shot mdi-before; texts mdi-before >/dev/null; descs mdi-before >/dev/null
NODES_SCREEN=$(grep -o '<node' "$OUT/mdi-before.xml" 2>/dev/null | wc -l)
OPEN_LOG=$(tail -n +$((LOGMARK+1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -iE 'open|preview|markdown|\.md' | grep -v 'KeyPort : ssh' | head -3 | cut -c1-90 | tr '\n' ';')
RAW=$(grep -o 'text="!\[shot\](shot.png)"' "$OUT/mdi-before.xml" | wc -l)
# THE EDITOR STYLES THE MARKDOWN LINE, SO THE SOURCE MAY NOT BE ONE NODE. Run 50602791739's own screenshot shows notes.md
# open with '![shot](shot.png)' on line 3 and 'Markdown Ln 1, Col 1' in the status bar, while this dump counted 0 raw
# nodes and no status line - so the exact-string criterion measured the dump's tokenising, not the open. The open is now
# read from the tab and the document's first line, both of which the screenshot shows, and the raw count stays in the cell
# as the number it is.
TABN=$(grep -o 'text="notes\.md"' "$OUT/mdi-before.xml" | wc -l)
HEADN=$(grep -o 'text="# Images"' "$OUT/mdi-before.xml" | wc -l)
ST=$(status mdi-before)
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that the editor holds a document here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
res MD-IMG-CONTROL "control: the pane is a PREVIEW-capable editor with notes.md open (tree listed it: before=$TREE_LISTED after=$TREE_LISTED2, tap returned $TAP_OK, tree held '$TREE_SAMPLE'); the tab node 'notes.md' is in the dump ($TABN) and either the document's first line '# Images' ($HEADN) or the editor's status line is in it - run 50607087464 read tab=1, '# Images'=0, status='Ln 1, Col 1', so the criterion is the tab AND one of those two, not the first line alone; the styled source line '![shot](shot.png)' counts $RAW and the editor status line reads '$ST' - both are informative, not the criterion, because this dump tokenises the styled line and run 50602791739's screenshot shows that line on screen while this count was 0. Tap arithmetic: notes.md node [$BOUNDS_TAP]; node counts tree before=$NODES_BEFORE after the folder tap=$NODES_AFTER, screen after the file tap=$NODES_SCREEN${OPEN_LOG:+; app log after the tap: '$OPEN_LOG'}" $([ "$TABN" -ge 1 ] && { [ "$HEADN" -ge 1 ] || [ -n "$ST" ]; } && echo 1 || echo 0) "see mdi-before.png"

cshift v; sleep 5; shot mdi-preview; texts mdi-preview >/dev/null; descs mdi-preview >/dev/null
DRAWN=$(grep -o 'content-desc="shot"' "$OUT/mdi-preview.xml" | wc -l)
res MD-IMG-DRAWN "the pane draws the image: a node carrying the author's alt text as its description is in the dump (content-desc=shot, count $DRAWN). A build with no image code has no such node, so this cannot pass on 'no crash'" $([ "$DRAWN" -ge 1 ] && echo 1 || echo 0) "see mdi-preview.png"

# A ZERO FROM THE EDITOR NODE IS A READING ONLY WHEN THE EDITOR RENDERED THE END OF THE DOCUMENT. The reader, the
# escaping rule and the self-test live in lib/ed_end.inc.sh, one implementation for the three markdown rows. The numbers,
# with their basis: notes.md is 81 characters and 109 escaped, because the dump writes each newline as &#10;;
# mdi-preview.xml in run 51751167474 carried 93 of those 109 - a genuine prefix, ending one character before the buffer's
# first '%' - and md-task.xml carried all 118 characters of its own 118-character buffer. So a cut is real and not
# universal, and this row does not decide why. Its cell carries the node's length and last line, and when the node
# stopped short the row is NO-SIGNAL rather than a product verdict.
ED_LAST=$(tail -1 "$OUT/notes.md" 2>/dev/null)
ED_READ=$(ed_end_read "$OUT/mdi-preview.xml")
ED_LEN=0; ED_TAIL=''
IFS=$'\t' read -r ED_LEN ED_TAIL <<< "$ED_READ"
ED_OK=0; ed_end_ok "$OUT/mdi-preview.xml" "$ED_LAST" && ED_OK=1
res MD-IMG-EDITOR-TEXT "the editor node in the pane's own dump carries the end of the document, so a zero read from this dump is a reading: its text ends with the fixture's last line ('$ED_LAST'), and it carried $ED_LEN characters whose last line is '$ED_TAIL'. A dump whose editor node stops short cannot tell a name that was not drawn from a name that was not rendered, and the row below says so instead of counting" $ED_OK "editor node: $ED_LEN chars, last line '$ED_TAIL'; fixture last line: '$ED_LAST'; see mdi-preview.xml"

# A PICTURE WHOSE NAME HAS A SPACE, referenced the way markdown references one. Before the decoder the pane resolved
# "shot%20two.png" literally, so this row fails twice on that build: no node carries the alt as a description (the
# picture was never drawn) and the "[space shot: cannot read .../shot%20two.png]" label carries the escaped name. Both
# halves are read from the same dump the row above uses, so nothing here needs a second open.
if [ ! -s "$OUT/mdi-preview.xml" ]; then
  resn MD-IMG-PERCENT "a picture whose file name has a space draws when the link escapes it" "the pane dump this row reads was not written ($OUT/mdi-preview.xml), so nothing was measured. Not a product finding - see MD-IMG-CONTROL"
elif [ "$ED_OK" != 1 ]; then
  resn MD-IMG-PERCENT "a picture whose file name has a space draws when the link escapes it" "the editor node in this dump does not reach the end of the document - it rendered '$ED_TAIL' where the fixture's last line is '$ED_LAST' - so a zero here cannot tell a name that was not drawn from a name that was not rendered. Not a product finding - see MD-IMG-EDITOR-TEXT"
else
SPACED=$(grep -o 'content-desc="space shot"' "$OUT/mdi-preview.xml" | wc -l)
# THE PREVIEW DUMP CAN CARRY THE EDITOR UNDER THE PANE, AND THIS FIXTURE'S SOURCE CONTAINS THE ESCAPED NAME. The pane is
# composed over the editor in the same window; run 51754119846's md-task.xml holds both surfaces, with the Sora
# CodeEditor node carrying the whole buffer. Here the buffer is notes.md, whose own text carries "shot%20two.png", so a
# whole-dump count would read 1 on a build that decoded the name correctly and this row could never pass. The count is
# over the pane's nodes: every node except the editor's, which changes nothing in a dump that has no editor node in it.
ESCAPED=$(python3 - "$OUT/mdi-preview.xml" <<'PYL'
import html, re, sys
x = open(sys.argv[1], errors='ignore').read()
n = 0
for node in re.findall(r'<node[^>]*>', x):
    if 'rosemoe.sora.widget.CodeEditor' in node or 'content-desc="Code editor"' in node:
        continue                       # the document the pane is drawn over, not something the pane drew
    t = re.search(r' text="([^"]*)"', node)
    if t:
        n += html.unescape(t.group(1)).count('shot%20two.png')
print(n)
PYL
)
if ! dev_bytes '/sdcard/Documents/kpproj/shot two.png'; then SPACE_DEV=0; SPACE_WHY="$LC_WHY"; else SPACE_DEV=$LC_N; SPACE_WHY=""; fi
res MD-IMG-PERCENT "a picture whose file name has a space draws when the link escapes it: a node carries its alt as a description (content-desc='space shot', count $SPACED), no node carries the literal escaped path (shot%20two.png, count $ESCAPED, expect 0), and the file itself is on the device under its real name ($SPACE_DEV bytes at 'shot two.png'). A build that does not decode percent-escapes has neither a drawn node nor a real path to name - it shows a 'cannot read .../shot%20two.png' label, which fails both counts" $([ "$SPACED" -ge 1 ] && [ "$ESCAPED" -eq 0 ] && [ "$SPACE_DEV" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see mdi-preview.png"
fi

MISS=$(grep -o 'cannot read' "$OUT/mdi-preview.xml" | wc -l)
# THE PATH THE APP NAMES IS A CONTENT URI, SO ITS SEPARATORS ARE PERCENT-ENCODED. Run 50608190305 printed
# content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj/document/primary%3ADocuments%2Fkpproj%2Fmissing.png
# and this row grepped the plain 'kpproj/missing.png', counted 0, and redded a correct fix. Both forms are accepted.
PATHC=$(grep -oE 'kpproj(/|%2F)missing\.png' "$OUT/mdi-preview.xml" | wc -l)
# A MISSING FILE AND AN UNREADABLE ONE PRINT THE SAME SENTENCE. On run 50602791739 this row PASSED while the image that IS on
# the device was reported 'cannot read' too - so the phrase proved nothing about missingness, it proved the reader was broken.
# The row now requires the present image to read cleanly: it can only say "a missing image is named" on a pane that can name
# a present one. SHOT_BAD is that count, and it belongs in the cell where it can be read.
SHOT_BAD=$(grep -oE 'cannot read[^]]*shot\.png' "$OUT/mdi-preview.xml" | wc -l)
res MD-IMG-MISSING "conditional on MD-IMG-FIXTURE and on the present image reading: a missing image is named rather than silently blank: the pane carries 'cannot read' ($MISS) and the path it looked at ($PATHC, matching kpproj/missing.png in either its plain or its percent-encoded form); the PRESENT image is reported unreadable in $SHOT_BAD place(s), and this row requires 0 - on run 50602791739 it was 1 and the pass was false" $([ "$MISS" -ge 1 ] && [ "$PATHC" -ge 1 ] && [ "$SHOT_BAD" = 0 ] && echo 1 || echo 0) "see mdi-preview.png"

key esc; sleep 2; shot mdi-after-esc; texts mdi-after-esc >/dev/null
# ESC IS A NAVIGATION CLAIM. Whether the editor's styled source line survives a dump is a property of the dump; whether the
# preview pane is gone is a property of the screen. So the row asks the second question: the preview's own text (the heading
# rendered as 'Images', the 'cannot read' sentences) must be gone and the editor's chrome back - the tab, the status bar.
PREVIEW_LEFT=$(grep -oE 'cannot read' "$OUT/mdi-after-esc.xml" | wc -l)
TAB_BACK=$(grep -o 'text="notes\.md"' "$OUT/mdi-after-esc.xml" | wc -l)
BACK=$(grep -o 'text="!\[shot\](shot.png)"' "$OUT/mdi-after-esc.xml" | wc -l)
BACK_ST=$(status mdi-after-esc)
res MD-IMG-ESC "Esc leaves the preview: the preview's own sentences are gone from the dump ($PREVIEW_LEFT, want 0) and the editor is back - tab 'notes.md' ($TAB_BACK), source line ($BACK), status line ('$BACK_ST')" $([ "$PREVIEW_LEFT" = 0 ] && [ "$TAB_BACK" -ge 1 ] && echo 1 || echo 0) "see mdi-after-esc.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
