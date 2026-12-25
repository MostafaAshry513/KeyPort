#!/usr/bin/env python3
"""Compare a rectangle of two PNG screenshots and say where they differ (pure Python, no PIL).

WHY A CROP AND NOT A WHOLE FRAME. Two things change when a caret moves in this app: the caret's drawn position, and the
status line's own text ("Ln 12, Col 3" -> "Ln 12, Col 4"). A whole-frame comparison cannot tell those apart, so a row
that used one would pass on a caret that never moved as long as the status line did - which is the confusion the row
exists to remove. The rectangle is the editor node's own bounds, read from the dump, and the status line sits outside it.

WHAT IT REPORTS. The number of differing pixels and the bounding box of the difference inside the rectangle. A caret that
moved is a tall, narrow box (a bar, or two bars when both the old and the new position are visible); text that reflowed
or a scrolled line is a wide one. The row reads the box, not just the count.

Usage:
  frame_diff.py A.png B.png X Y W H          -> "diff <pixels> bbox <x>,<y> <w>x<h>"  (or "diff 0 bbox -")
  frame_diff.py A.png B.png X Y W H --json   -> {"diff": n, "bbox": [x, y, w, h] | null}
  frame_diff.py --self-test
"""
import sys, zlib, struct, json


def pixels(path, X, Y, W, H):
    d = open(path, 'rb').read()
    pos = 8; idat = b''; w = h = 0; ct = 2
    while pos < len(d):
        ln, = struct.unpack('>I', d[pos:pos + 4]); t = d[pos + 4:pos + 8]; b = d[pos + 8:pos + 8 + ln]
        if t == b'IHDR':
            w, h, _bd, ct = struct.unpack('>IIBB', b[:10])
        if t == b'IDAT':
            idat += b
        pos += 12 + ln
    raw = zlib.decompress(idat); bpp = 4 if ct == 6 else 3; stride = w * bpp; prev = bytearray(stride)
    out = {}
    for y in range(min(h, Y + H)):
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
        if y >= Y:
            for x in range(X, min(w, X + W)):
                out[(x - X, y - Y)] = bytes(line[x * bpp:x * bpp + 3])
    return out


def diff(a, b, X, Y, W, H):
    pa = pixels(a, X, Y, W, H); pb = pixels(b, X, Y, W, H)
    n = 0; x0 = y0 = 10 ** 9; x1 = y1 = -1
    for k, v in pa.items():
        if pb.get(k) != v:
            n += 1
            x, y = k
            x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
    if n == 0:
        return {'diff': 0, 'bbox': None}
    return {'diff': n, 'bbox': [x0, y0, x1 - x0 + 1, y1 - y0 + 1]}


def write_png(path, w, h, rows):
    raw = b''.join(b'\x00' + bytes(r) for r in rows)
    def chunk(t, b):
        return struct.pack('>I', len(b)) + t + b + struct.pack('>I', zlib.crc32(t + b) & 0xffffffff)
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                           + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))


# ---- JUDGING MODE -------------------------------------------------------------------------------------------
# THE TOOL DECIDES, SO THE TOOL CAN RED. wf_lint's question is the right one: a helper that only prints can never stop a
# push, and a row whose verdict reads its numbers is a row judged by a tool that cannot fail. These two modes are the two
# decisions the Arabic rows make, moved here so the exit status carries them:
#   --judge caret-bar     the pair differs inside the editor rectangle, and the box is a caret: tall and narrow. When a
#                         no-input control pair is given and it is not static (a blinking caret), the pair across the press
#                         must instead hold TWO caret positions - wider than the control's box, which sits inside it.
#   --judge repaint-text  the pair differs, and the box is wider than a caret bar and wider than the control's: a deleted
#                         letter was repainted, not a caret moving.
def judge(a, b, rect, mode, control=None):
    c = diff(a, b, *rect)
    k = diff(control[0], control[1], *rect) if control else {'diff': 0, 'bbox': None}
    cb = c['bbox'] or [0, 0, 0, 0]
    kb = k['bbox'] or [0, 0, 0, 0]
    if mode == 'caret-bar':
        if c['diff'] == 0:
            return 0, ('the editor rectangle was identical in the two frames either side of a press, so the caret was not '
                       'redrawn even though the status line moved')
        if k['diff'] == 0:
            ok = cb[3] >= 15 and cb[2] <= 80
            return (1 if ok else 0), ('the frames differ in a %dx%d box at %d,%d %s'
                                      % (cb[2], cb[3], cb[0], cb[1],
                                         '(a bar: tall and narrow)' if ok else '(not a caret: too wide or too short to be a bar)'))
        ok = cb[2] > kb[2] and kb[0] >= cb[0] and kb[0] + kb[2] <= cb[0] + cb[2]
        return (1 if ok else 0), ('the frame is not static - a no-input control pair differs by %d px in a %dx%d box - and '
                                  'the pair across the press differs by %d px in a %dx%d box, %s'
                                  % (k['diff'], kb[2], kb[3], c['diff'], cb[2], cb[3],
                                     'which holds two caret positions' if ok else 'which is not two caret positions'))
    if c['diff'] == 0:
        return 0, ('the editor rectangle did not change across the edit, so the change was never repainted')
    ok = cb[2] > max(80, kb[2])
    return (1 if ok else 0), ('the editor rectangle changed in a %dx%d box at %d,%d, %s'
                              % (cb[2], cb[3], cb[0], cb[1],
                                 'wider than a caret bar and wider than the control (a repainted glyph)'
                                 if ok else 'which is caret-sized and not a repainted glyph'))


def self_test():
    import tempfile, os
    d = tempfile.mkdtemp()
    a = os.path.join(d, 'a.png'); b = os.path.join(d, 'b.png'); c = os.path.join(d, 'c.png')
    # A CARET IS TALL: 16 rows of a 24-row line box, 3 px wide - the shape the judging mode calls a bar.
    base = [[200] * 24 for _ in range(24)]
    write_png(a, 8, 24, base)
    moved = [list(r) for r in base]
    for y in range(4, 20):
        for x in (5, 6, 7):                     # a 3-wide bar: 3 bytes per pixel, 8 px per row
            for k in range(3):
                moved[y][x * 3 + k] = 10
    write_png(b, 8, 24, moved)
    write_png(c, 8, 24, base)
    r1 = diff(a, b, 0, 0, 8, 24)
    r2 = diff(a, c, 0, 0, 8, 24)
    ok_cb, why_cb = judge(a, b, (0, 0, 8, 24), 'caret-bar')
    ok_tx, why_tx = judge(a, b, (0, 0, 8, 24), 'repaint-text')
    cases = [
        ('the judging mode passes a caret-shaped box', ok_cb == 1),
        ('the judging mode refuses a caret-shaped box as a repainted glyph', ok_tx == 0),
        ('a moved caret is counted', r1['diff'] == 48),
        ('its box is tall and narrow', r1['bbox'] == [5, 4, 3, 16]),
        ('an unchanged frame is 0', r2['diff'] == 0 and r2['bbox'] is None),
    ]
    for name, ok in cases:
        print(('ok   ' if ok else 'FAIL ') + name)
    return 0 if all(ok for _, ok in cases) else 1


def main():
    if '--self-test' in sys.argv:
        return self_test()
    a, b = sys.argv[1], sys.argv[2]
    X, Y, W, H = map(int, sys.argv[3:7])
    if '--judge' in sys.argv:
        mode = sys.argv[sys.argv.index('--judge') + 1]
        control = None
        if '--control' in sys.argv:
            i = sys.argv.index('--control')
            control = (sys.argv[i + 1], sys.argv[i + 2])
        ok, why = judge(a, b, (X, Y, W, H), mode, control)
        print('%d|%s' % (ok, why))
        return 0 if ok else 1
    r = diff(a, b, X, Y, W, H)
    if '--json' in sys.argv:
        print(json.dumps(r))
    elif r['diff'] == 0:
        print('diff 0 bbox -')
    else:
        x, y, w, h = r['bbox']
        print('diff %d bbox %d,%d %dx%d' % (r['diff'], x, y, w, h))
    return 0


if __name__ == '__main__':
    sys.exit(main())
