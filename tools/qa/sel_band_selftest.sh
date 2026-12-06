#!/usr/bin/env bash
# Self-test for RT-MC's decision, without a device.
# Usage: sel_band_selftest.sh [outdir]
#
# rt_mc_decide.sh answers one question - is the multi-caret selection really drawn on both lines, grown by
# one, and gone after Esc - from five frames. A device run only shows the frames it happened to get; the
# decision is the part that can be wrong, so it is exercised here against frames whose answer is known by
# construction. The frames include the two ways this row would otherwise lie: a build where Esc keeps the
# selection (the row must go red on those frames, or the row is not measuring the selection), and a build
# that draws one caret's block for both carets (equal area, half the rows - the case an area-only row passes).
# SABOTAGE=1 replaces the instrument with a stub that reports a selection in every frame: every "must be 0"
# case has to turn red, which is the check that this self-test is not vacuous.
#
# What this cannot prove: that a real device paints the selection in one flat colour wide enough to count.
# The row prints count/rows for every frame so the first device run can be read by a human.
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-/tmp/selband-selftest}; rm -rf "$OUT"; mkdir -p "$OUT/fix"
PASS=0; FAIL=0
ck() { # name want got
  if [ "$2" = "$3" ]; then echo "  ok   $1 (ok=$3)"; PASS=$((PASS+1));
  else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi
}
why() { sed -n 's/.*reason: *//p' <<< "$1"; }
cause() { why "$1" | grep -qw "$2"; }

python3 - "$OUT/fix" <<'PYX'
import sys, zlib, struct
out = sys.argv[1]; W, H = 1080, 900
BG = (30, 31, 34); INK = (200, 200, 200); SEL = (46, 67, 110)
LH = 44; TXT0 = 100
def blank(): return [[BG] * W for _ in range(H)]
def text(px, y):                       # a line of glyphs: a broken run of ink so it is not a solid bar
    for x in range(60, 520, 3): px[y][x] = INK
def lines(px, n):
    for i in range(n): text(px, TXT0 + i * LH)
def selblock(px, y, glyphs):           # a selection covers the full line height behind its glyphs
    for yy in range(y, y + LH):
        for x in range(300, 300 + 20 * glyphs): px[yy][x] = SEL
def write(path, px):
    raw = b''.join(b'\x00' + b''.join(bytes(p) for p in row) for row in px)
    def chunk(t, d): return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 2, 0, 0, 0)) \
          + chunk(b'IDAT', zlib.compress(raw, 6)) + chunk(b'IEND', b'')
    open(path, 'wb').write(png)

L1, L2 = TXT0 + 2 * LH, TXT0 + 3 * LH        # two adjacent lines, as lines 32/33 are

p = blank(); lines(p, 12); write(out + '/pre.png', p)
p = blank(); lines(p, 12); selblock(p, L1, 3); selblock(p, L2, 3); write(out + '/sel3.png', p)
p = blank(); lines(p, 12); selblock(p, L1, 4); selblock(p, L2, 4); write(out + '/sel4.png', p)
p = blank(); lines(p, 12); write(out + '/esc.png', p)                        # good build: Esc cleared
p = blank(); lines(p, 12); selblock(p, L1, 3); selblock(p, L2, 3)            # broken build: Esc kept it
write(out + '/esc-keeps.png', p)
p = blank(); lines(p, 12); selblock(p, L1, 3)                                # one caret only: half the rows
write(out + '/sel3-onecaret.png', p)
p = blank(); lines(p, 12); selblock(p, L1, 3); selblock(p, L2, 3)            # Shift+Left did nothing
write(out + '/sel4-nogrow.png', p)
p = blank(); lines(p, 12)                                                    # control frame empty too
write(out + '/one-empty.png', p)
p = blank(); lines(p, 12); selblock(p, L1, 3); selblock(p, L2, 3)            # status bar "Col 5" -> "Col 2"
for x in range(900, 990, 3):
    for yy in range(860, 880): p[yy][x] = INK
write(out + '/sel3-statusbar.png', p)
print('fixtures in ' + out)
PYX

if [ "${SABOTAGE:-0}" = 1 ]; then
  mkdir -p "$OUT/stub"
  printf '#!/usr/bin/env python3\nprint("count=1000 area=999 rows=88 bands=2 ys=188-275 rgb=#2E436E")\n' > "$OUT/stub/sel_band.py"
  cp "$HERE/rt_mc_decide.sh" "$OUT/stub/rt_mc_decide.sh"
  DECIDE="$OUT/stub/rt_mc_decide.sh"; echo "SABOTAGE=1: instrument replaced by a stub that sees a selection everywhere"
else
  DECIDE="$HERE/rt_mc_decide.sh"
fi
F=$OUT/fix
run() { bash "$DECIDE" "$F/pre.png" "$F/$1" "$F/$2" "$F/$3" "$F/$4"; }
okof() { sed -n 's/^ok=\([0-9]\).*/\1/p' <<< "$1"; }

r=$(run sel3.png sel4.png esc.png sel3-onecaret.png); ck "good build: two carets, grown, Esc cleared" 1 "$(okof "$r")"
r=$(run sel3.png sel4.png esc-keeps.png sel3-onecaret.png); ck "Esc keeps the selection: row must go red"  0 "$(okof "$r")"; echo "       reason: $(why "$r")"
cause "$r" esc-keeps-selection && { echo "  ok   the red names the right cause"; PASS=$((PASS+1)); } || { echo "  FAIL cause was '$(why "$r")'"; FAIL=$((FAIL+1)); }
r=$(run sel3-onecaret.png sel4.png esc.png sel3-onecaret.png); ck "one block for both carets: row must go red"  0 "$(okof "$r")"; echo "       reason: $(why "$r")"
cause "$r" one-line-only && { echo "  ok   the red names the right cause"; PASS=$((PASS+1)); } || { echo "  FAIL cause was '$(why "$r")'"; FAIL=$((FAIL+1)); }
r=$(run sel3.png sel4-nogrow.png esc.png sel3-onecaret.png); ck "Shift+Left does nothing: row must go red"   0 "$(okof "$r")"
cause "$r" no-growth && { echo "  ok   the red names the right cause"; PASS=$((PASS+1)); } || { echo "  FAIL cause was '$(why "$r")'"; FAIL=$((FAIL+1)); }
r=$(run sel3.png sel4.png esc.png one-empty.png);       ck "control frame has no selection: red"         0 "$(okof "$r")"
r=$(run sel3-statusbar.png sel4.png esc.png sel3-onecaret.png); ck "status bar repaint does not move the colour" 1 "$(okof "$r")"
echo "       $(sed -n 's/.*rgb=\(#[0-9A-F]*\).*/rgb=\1/p' <<< "$r") (want #2E436E)"
r=$(run pre.png pre.png pre.png pre.png);               ck "nothing drawn at all: red"                   0 "$(okof "$r")"

echo "sel_band_selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ]
