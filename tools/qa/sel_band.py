#!/usr/bin/env python3
"""How much of a frame is a selection, and on how many lines.

The editor draws its selection on Sora's canvas: no accessibility node, no log line, so uiautomator and
logcat are both blind to it. What it has is area in a screencap, in one colour, on one row per selected line.

Two questions, because a selection is a colour you have to find before you can count it:
  diff  A.png B.png        : pixels that changed from A to B, and the colour most of them took (rgb=).
  probe F.png --rgb RRGGBB : pixels of that colour in F, counted, with the rows they sit on.

Rows are what separate "one caret's selection" from "two carets' selections" when the two lines are
vertically adjacent and their blocks merge into one rectangle: a selection covers one line height per line
it touches, so two carets on lines n and n+1 cover about twice the rows of one caret, while the two areas
can be identical (2 carets x 3 glyphs == 1 caret x 6 glyphs). The rows of a single-caret selection are the
control, captured in the same run, so the comparison carries no assumption about font size or line height.

Prints: count=<pixels> area=<pixels looked at> rows=<rows with a match> bands=<row groups> ys=<first,last> rgb=#RRGGBB
Exit code is 0 whenever the frame was readable; read the printed fields, never the exit code as the verdict.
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


def bands(rowhit, gap):
    """Group the rows that carry a match into bands: a run of empty rows longer than `gap` ends a band."""
    out = []; start = None; empty = 0
    for y, hit in enumerate(rowhit):
        if hit:
            if start is None: start = y
            empty = 0
        elif start is not None:
            empty += 1
            if empty > gap:
                out.append((start, y - empty)); start = None; empty = 0
    if start is not None: out.append((start, len(rowhit) - 1))
    return out


def region(args, w, h):
    if len(args) >= 4:
        x, y, rw, rh = map(int, args[:4])
        return x, y, min(w, x + rw), min(h, y + rh)
    return 0, 0, w, h


def report(count, area, rowhit, gap):
    bs = bands(rowhit, gap)
    ys = ','.join('%d-%d' % (a, b) for a, b in bs) if bs else '-'
    return 'count=%d area=%d rows=%d bands=%d ys=%s' % (count, area, sum(1 for r in rowhit if r), len(bs), ys)


def main():
    a = sys.argv[1:]
    if not a:
        print(__doc__.strip().splitlines()[-3]); return 2
    gap = 2; tol = 10; delta = 6
    rest = []
    i = 0
    while i < len(a):
        if a[i] == '--gap': gap = int(a[i + 1]); i += 2
        elif a[i] == '--tol': tol = int(a[i + 1]); i += 2
        elif a[i] == '--delta': delta = int(a[i + 1]); i += 2
        else: rest.append(a[i]); i += 1

    mode = rest[0]
    if mode == 'diff' and len(rest) >= 3:
        w1, h1, b1, r1 = decode(rest[1])
        w2, h2, b2, r2 = decode(rest[2])
        x0, y0, x1, y1 = region(rest[3:], min(w1, w2), min(h1, h2))
        rowmiss = []; hist = {}
        for y in range(y0, y1):
            A, B = r1[y], r2[y]; hit = False
            for x in range(x0, x1):
                i0 = x * b1; i1 = x * b2
                if (abs(A[i0] - B[i1]) > delta or abs(A[i0 + 1] - B[i1 + 1]) > delta
                        or abs(A[i0 + 2] - B[i1 + 2]) > delta):
                    hit = True
                    k = B[i1:i1 + 3]
                    hist[k] = hist.get(k, 0) + 1
            rowmiss.append(hit)
        count = sum(hist.values()); area = (x1 - x0) * (y1 - y0)
        rgb = '#000000'
        if hist:
            k = max(hist.items(), key=lambda kv: kv[1])[0]; rgb = '#%02X%02X%02X' % (k[0], k[1], k[2])
        print(report(count, area, rowmiss, gap), 'rgb=' + rgb)
        return 0

    if mode == 'probe' and len(rest) >= 2:
        target = None
        for j, v in enumerate(rest):
            if v == '--rgb' and j + 1 < len(rest): target = rest[j + 1]
        if target is None:
            print('probe needs --rgb RRGGBB'); return 2
        t = target.lstrip('#')
        tr, tg, tb = int(t[0:2], 16), int(t[2:4], 16), int(t[4:6], 16)
        w, h, bpp, r = decode(rest[1])
        x0, y0, x1, y1 = region([v for v in rest[2:] if not v.startswith('#') and v != '--rgb'], w, h)
        rowmiss = []; count = 0
        for y in range(y0, y1):
            R = r[y]; hit = False
            for x in range(x0, x1):
                i0 = x * bpp
                if abs(R[i0] - tr) <= tol and abs(R[i0 + 1] - tg) <= tol and abs(R[i0 + 2] - tb) <= tol:
                    hit = True; count += 1
            rowmiss.append(hit)
        print(report(count, (x1 - x0) * (y1 - y0), rowmiss, gap), 'rgb=#' + t.upper())
        return 0

    print('usage: sel_band.py diff A.png B.png [X Y W H] | probe F.png --rgb RRGGBB [X Y W H] [--gap N] [--tol N]')
    return 2


if __name__ == '__main__':
    sys.exit(main())
