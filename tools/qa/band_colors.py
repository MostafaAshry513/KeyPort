#!/usr/bin/env python3
"""Count unique colours in a pixel band of a PNG screenshot (pure Python, no ImageMagick).
Usage: band_colors.py FILE X Y W H
       band_colors.py FILE --dominant X Y W H   the most frequent colour in the band, as "r,g,b"

--dominant exists for rows that need to know which colour the band is mostly made of: an editor's background
dominates its band, so a theme cycle changes it while a caret blink, a clock tick or a redraw of the same theme
does not. A count of unique colours cannot tell those apart, and a screenshot hash cannot either."""
import sys, zlib, struct
dominant = len(sys.argv) > 2 and sys.argv[2] == '--dominant'
if dominant:
    d = open(sys.argv[1], 'rb').read(); X, Y, W, H = map(int, sys.argv[3:7])
else:
    d = open(sys.argv[1], 'rb').read(); X, Y, W, H = map(int, sys.argv[2:6])
freq = {}
pos = 8; idat = b''; w = h = 0; ct = 2
while pos < len(d):
    ln, = struct.unpack('>I', d[pos:pos+4]); t = d[pos+4:pos+8]; b = d[pos+8:pos+8+ln]
    if t == b'IHDR': w, h, bd, ct = struct.unpack('>IIBB', b[:10])
    if t == b'IDAT': idat += b
    pos += 12 + ln
raw = zlib.decompress(idat); bpp = 4 if ct == 6 else 3; stride = w * bpp; prev = bytearray(stride); cols = set()
for y in range(min(h, Y + H)):
    f = raw[y*(stride+1)]; line = bytearray(raw[y*(stride+1)+1:(y+1)*(stride+1)])
    if f == 1:
        for i in range(bpp, stride): line[i] = (line[i] + line[i-bpp]) & 255
    elif f == 2:
        for i in range(stride): line[i] = (line[i] + prev[i]) & 255
    elif f == 3:
        for i in range(stride): line[i] = (line[i] + (((line[i-bpp] if i >= bpp else 0) + prev[i]) >> 1)) & 255
    elif f == 4:
        for i in range(stride):
            a = line[i-bpp] if i >= bpp else 0; b2 = prev[i]; c = prev[i-bpp] if i >= bpp else 0
            p = a + b2 - c; pa = abs(p-a); pb = abs(p-b2); pc = abs(p-c)
            line[i] = (line[i] + (a if pa <= pb and pa <= pc else (b2 if pb <= pc else c))) & 255
    prev = line
    if y >= Y:
        for x in range(X, min(w, X + W)):
            px = bytes(line[x*bpp:x*bpp+3])
            cols.add(px)
            if dominant: freq[px] = freq.get(px, 0) + 1
if dominant:
    if not freq: print(''); raise SystemExit(0)
    top = max(freq.items(), key=lambda kv: kv[1])[0]
    print('%d,%d,%d' % (top[0], top[1], top[2]))
else:
    print(len(cols))
