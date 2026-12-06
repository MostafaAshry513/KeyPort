#!/usr/bin/env python3
"""Did a rectangle of the editor change between two frames? The completion popup is drawn by the editor's
canvas (KpCompletionWindow extends Sora's CompletionWindow), so it has no accessibility node and no log
line. What it does have is area: opening it repaints a block of rows below the caret line, while typing one
character repaints only the caret line itself. The popup's surface is a few steps off the editor
background (Pal.panel over Pal.bg), not a high-contrast box, so the per-channel delta defaults low: 6 on a
lossless screencap. The self-test carries a block painted in the exact background colour as the case this
instrument cannot see. Counting changed pixels in a band that starts below the caret
line therefore separates "a popup opened" from "a character was typed".

Usage: popup_band.py BEFORE.png AFTER.png X Y W H [--delta N] [--min-pixels N]
Prints: changed=<pixels> total=<pixels> verdict=<1|0>
Exit code is 0 whenever the frames were readable; read verdict, do not read the exit code as the verdict.
Pure Python (zlib/struct), same decoder as band_colors.py: no PIL, no ImageMagick on the runner.
"""
import sys, zlib, struct


def decode(path):
    d = open(path, 'rb').read()
    pos = 8; idat = b''; w = h = 0; ct = 2
    while pos < len(d):
        ln, = struct.unpack('>I', d[pos:pos + 4]); t = d[pos + 4:pos + 8]; b = d[pos + 8:pos + 8 + ln]
        if t == b'IHDR': w, h, bd, ct = struct.unpack('>IIBB', b[:10])
        if t == b'IDAT': idat += b
        pos += 12 + ln
    raw = zlib.decompress(idat); bpp = 4 if ct == 6 else 3; stride = w * bpp
    prev = bytearray(stride); rows = []
    for y in range(h):
        f = raw[y * (stride + 1)]; line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        if f == 1:
            for i in range(bpp, stride): line[i] = (line[i] + line[i - bpp]) & 255
        elif f == 2:
            for i in range(stride): line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride): line[i] = (line[i] + (((line[i - bpp] if i >= bpp else 0) + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0; b2 = prev[i]; c = prev[i - bpp] if i >= bpp else 0
                p = a + b2 - c; pa = abs(p - a); pb = abs(p - b2); pc = abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else (b2 if pb <= pc else c))) & 255
        prev = line
        rows.append(bytes(line))
    return w, h, bpp, rows


def main():
    a = sys.argv[1:]
    if len(a) < 6:
        print('usage: popup_band.py BEFORE.png AFTER.png X Y W H [--delta N] [--min-pixels N]')
        return 2
    before, after = a[0], a[1]
    x, y, w, h = map(int, a[2:6])
    delta, minpx = 6, 4000
    i = 6
    while i < len(a) - 1:
        if a[i] == '--delta': delta = int(a[i + 1]); i += 2
        elif a[i] == '--min-pixels': minpx = int(a[i + 1]); i += 2
        else: i += 1
    w1, h1, b1, r1 = decode(before)
    w2, h2, b2, r2 = decode(after)
    if (w1, h1) != (w2, h2):
        print('changed=0 total=0 verdict=0 note="frame sizes differ: %dx%d vs %dx%d"' % (w1, h1, w2, h2))
        return 0
    x2, y2 = min(w1, x + w), min(h1, y + h)
    changed = total = 0
    for yy in range(max(0, y), y2):
        row1, row2 = r1[yy], r2[yy]
        for xx in range(max(0, x), x2):
            total += 1
            o = xx * b1
            if (abs(row1[o] - row2[o]) > delta or abs(row1[o + 1] - row2[o + 1]) > delta
                    or abs(row1[o + 2] - row2[o + 2]) > delta):
                changed += 1
    print('changed=%d total=%d verdict=%d' % (changed, total, 1 if changed >= minpx else 0))
    return 0


if __name__ == '__main__':
    sys.exit(main())
