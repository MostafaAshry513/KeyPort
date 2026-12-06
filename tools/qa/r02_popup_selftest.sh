#!/usr/bin/env bash
# Self-test for R02-POPUP-LIFE's measuring instrument, without a device.
# Usage: r02_popup_selftest.sh [outdir]
#
# r02_popup_rows.sh decides "did the popup open" from two frames and a band below the caret line. That
# decision is the part that can be wrong, and it is the part a device run cannot prove: a green run only
# shows the frames it happened to get. So the decision is exercised here against frames whose answer is known
# by construction - a popup block, no change at all, a sliver of repaint, a block painted in the background
# colour - and against a sabotaged instrument that answers 1 to everything, which must turn this self-test red.
#
# Every case is a fixture this script draws itself (pure Python PNG writer, no PIL). What this cannot prove:
# that the real popup repaints more than MINPX pixels on a real device. That number is a judgement; the first
# device run has to print the counts for a human to compare (the row's evidence line carries them).
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-/tmp/r02-selftest}; mkdir -p "$OUT"
FIX=$OUT/fix; mkdir -p "$FIX"
PASS=0; FAIL=0
ck() { # name want got
  if [ "$2" = "$3" ]; then echo "  ok   $1 (verdict=$3)"; PASS=$((PASS+1));
  else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi
}

python3 - "$FIX" <<'PYX'
import sys, zlib, struct
out = sys.argv[1]; W, H = 1080, 600
BG = (30, 30, 30); INK = (200, 200, 200)
def blank(): return [[BG] * W for _ in range(H)]
def ink_line(px, y):                     # one line of editor text, above the band
    for x in range(40, 400): px[y][x] = INK
def block(px, y0, y1, col):              # the popup: a filled block of rows
    for y in range(y0, y1):
        for x in range(60, 700): px[y][x] = col
def write(path, px):
    raw = b''.join(b'\x00' + b''.join(bytes(p) for p in row) for row in px)
    def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0)) \
          + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b'')
    open(path, 'wb').write(png)
before = blank(); ink_line(before, 50); write(out + '/before.png', before)
a = blank(); ink_line(a, 50); block(a, 110, 320, (37, 37, 38)); write(out + '/after-popup.png', a)
b = blank(); ink_line(b, 50)
for x in range(40, 70): b[50][x] = (255, 255, 255)          # the typed character, on the caret line only
write(out + '/after-nopopup.png', b)
c = blank(); ink_line(c, 50); block(c, 110, 115, (37, 37, 38)); write(out + '/after-sliver.png', c)
d = blank(); ink_line(d, 50); block(d, 110, 320, (32, 32, 32)); write(out + '/after-samecolour.png', d)
e = blank(); ink_line(e, 50)
for x in range(40, 70): e[50][x] = (255, 255, 255)          # the popup-off build: a character, no popup
write(out + '/after-popupoff.png', e)
f = blank(); ink_line(f, 50); block(f, 110, 320, (37, 37, 38))
for x in range(40, 100): f[50][x] = (255, 255, 255)         # the always-popup build: 'zzz.' typed, popup anyway
write(out + '/after-alwayspopup.png', f)
print('fixtures written to ' + out)
PYX

echo "instrument: $HERE/popup_band.py"
if [ "${SABOTAGE:-0}" = 1 ]; then
  printf 'print("changed=999999 total=999999 verdict=1")\n' > "$OUT/stub.py"
  INSTRUMENT="$OUT/stub.py"; echo "SABOTAGE=1: instrument replaced by a stub that answers 1 to everything"
else
  INSTRUMENT="$HERE/popup_band.py"
fi
# same band the device row cuts: two line heights below line 1
run() { python3 "$INSTRUMENT" "$FIX/before.png" "$FIX/$1" 0 110 1080 400 --min-pixels 4000 | sed -n 's/.*verdict=\([0-9]\).*/\1/p'; }

ck "a popup block below the caret line is seen"            1 "$(run after-popup.png)"
ck "typing a character on the caret line is not a popup"   0 "$(run after-nopopup.png)"
ck "a five-row sliver of repaint is not a popup"           0 "$(run after-sliver.png)"
ck "a block in the exact background colour is not seen (the limit)" 0 "$(run after-samecolour.png)"
ck "popup-off build: a typed character leaves the band empty"  0 "$(run after-popupoff.png)"
ck "always-popup build: the control sees a popup it must not"  1 "$(run after-alwayspopup.png)"

# the row's own decision, over the three builds. S1/S2/S3 = a popup opened where it should; C1 = no popup
# where there must be none. This is what has to separate a working build from both broken ones.
rowok() { [ "$1" = 1 ] && [ "$2" = 1 ] && [ "$3" = 1 ] && [ "$4" = 1 ] && echo 1 || echo 0; }
ck "row decision: working build (S1,S2,S3 open, C1 clean)"   1 "$(rowok 1 1 1 1)"
ck "row decision: popup-off build (nothing opens)"           0 "$(rowok 0 0 0 1)"
ck "row decision: always-popup build (C1 sees a popup)"      0 "$(rowok 1 1 1 0)"

echo
echo "selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ] || exit 1
