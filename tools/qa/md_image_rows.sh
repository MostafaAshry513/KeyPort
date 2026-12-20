#!/usr/bin/env bash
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
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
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
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"   # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_tap(): the node reader, quote-aware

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
printf '# Images\n\n![shot](shot.png)\n\n![gone](missing.png)\n' > "$OUT/notes.md"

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
FIX_WHY=""
{ [ "$IMG_B" -gt 0 ] 2>/dev/null; } || FIX_WHY="$FIX_WHY shot.png is absent or empty ($IMG_B bytes);"
{ [ "$MD_B" -gt 0 ] 2>/dev/null; } || FIX_WHY="$FIX_WHY notes.md is absent or empty ($MD_B bytes);"
res MD-IMG-FIXTURE "precondition, read from the device: shot.png is $IMG_B bytes and notes.md is $MD_B bytes (ls: '$DEV_IMG' / '$DEV_MD'). Every row below is conditional on this one - MD-IMG-MISSING in particular would otherwise pass on a device where nothing was pushed, which is what happened in run 50598571587${FIX_WHY:+ | WHY: $FIX_WHY}" $([ -z "$FIX_WHY" ] && echo 1 || echo 0) "see the ls output in this run's log"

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
# THE TREE IS ASKED WHAT IT HOLDS BEFORE ANYTHING IS TAPPED. CONTROL failed twice on "notes.md was never
# opened" and the cell could not say whether the file was missing from the tree, whether the tap missed it, or
# whether the editor refused it - three different defects that all read the same. So the tree's own text nodes
# go into the cell, and the tap's outcome is recorded rather than assumed.
texts tree_before >/dev/null 2>&1
TREE_LISTED=$(grep -c 'notes\.md' "$OUT/tree_before.xml")
TREE_SAMPLE=$(texts tree_before 2>/dev/null | head -12 | tr '\n' '|')
tapt tree '^kpproj$' >/dev/null 2>&1; sleep 1        # a collapsed folder node has to be opened first
texts tree_after >/dev/null 2>&1
TREE_LISTED2=$(grep -c 'notes\.md' "$OUT/tree_after.xml")
TAP_OK=0; { tapt tree '^notes\.md$' || tapt tree 'notes'; } && TAP_OK=1; sleep 3
shot mdi-before; texts mdi-before >/dev/null; descs mdi-before >/dev/null
RAW=$(grep -c 'text="!\[shot\](shot.png)"' "$OUT/mdi-before.xml")
ST=$(status mdi-before)
res MD-IMG-CONTROL "control: notes.md is open in the editor (tree listed it: before=$TREE_LISTED after=$TREE_LISTED2, tap returned $TAP_OK, tree held '$TREE_SAMPLE') and the raw text '![shot](shot.png)' is in the dump ($RAW), status '$ST' - so the rows below are measured after a real open, not on an empty pane" $([ "$RAW" -ge 1 ] && [ -n "$ST" ] && echo 1 || echo 0) "see mdi-before.png"

cshift v; sleep 5; shot mdi-preview; texts mdi-preview >/dev/null; descs mdi-preview >/dev/null
DRAWN=$(grep -c 'content-desc="shot"' "$OUT/mdi-preview.xml")
res MD-IMG-DRAWN "the pane draws the image: a node carrying the author's alt text as its description is in the dump (content-desc=shot, count $DRAWN). A build with no image code has no such node, so this cannot pass on 'no crash'" $([ "$DRAWN" -ge 1 ] && echo 1 || echo 0) "see mdi-preview.png"

MISS=$(grep -c 'cannot read' "$OUT/mdi-preview.xml")
PATHC=$(grep -c 'kpproj/missing.png' "$OUT/mdi-preview.xml")
res MD-IMG-MISSING "conditional on MD-IMG-FIXTURE: a missing image is named rather than silently blank: the pane carries 'cannot read' ($MISS) and the path it looked at ($PATHC, expect the missing.png path)" $([ "$MISS" -ge 1 ] && [ "$PATHC" -ge 1 ] && echo 1 || echo 0) "see mdi-preview.png"

key esc; sleep 2; shot mdi-after-esc; texts mdi-after-esc >/dev/null
BACK=$(grep -c 'text="!\[shot\](shot.png)"' "$OUT/mdi-after-esc.xml")
BACK_ST=$(status mdi-after-esc)
res MD-IMG-ESC "Esc returns to the editor with the markdown text back ($BACK) and the status bar with it ('$BACK_ST')" $([ "$BACK" -ge 1 ] && [ -n "$BACK_ST" ] && echo 1 || echo 0) "see mdi-after-esc.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
