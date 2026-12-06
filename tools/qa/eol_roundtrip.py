#!/usr/bin/env python3
"""Measure a file before and after a save, and say whether the save kept its bytes.

F19's promise is a byte-exact round trip: the encoding, the BOM and the line endings the file arrived with are
the ones it leaves with. That is a property of bytes, so the instrument is bytes: sha256, and counts of CRLF,
bare LF, bare CR and a leading BOM. No pixels, no coordinates, nothing to guess.

Usage: eol_roundtrip.py BEFORE AFTER STATE
  STATE = crlf | lf | bom | nobom | mixed
Prints: sha_same=<> crlf=<> lf=<> cr=<> bom=<> uniform=<> verdict=<1|0>

What each state promises (EncodingTools.kt:129-140 is the one place that re-encodes, and its comment says the
text is LF-normalised in memory and re-expanded to the file's dominant ending on the way out):
  crlf  no-edit save: bytes identical, still CRLF only
  lf    no-edit save: bytes identical, still LF only
  bom   no-edit save: bytes identical, BOM still first
  nobom no-edit save: bytes identical, no BOM invented
  mixed the documented exception: a mixed file comes back uniform on its dominant ending, so this state does
        NOT promise identical bytes. It promises the write happened (uniform, dominant kept), and that is what
        stops the other four from passing on a build whose Ctrl+S writes nothing.
"""
import sys, hashlib


def counts(b):
    crlf = b.count(b'\r\n')
    rest = b.replace(b'\r\n', b'')
    lf = rest.count(b'\n')
    cr = rest.count(b'\r')
    bom = b.startswith(b'\xef\xbb\xbf')
    kinds = sum(1 for n in (crlf, lf, cr) if n > 0)
    return crlf, lf, cr, bom, kinds


def dominant(crlf, lf, cr):
    if crlf >= lf and crlf >= cr and crlf > 0: return 'crlf'
    if cr > lf: return 'cr'
    return 'lf'


def main():
    if len(sys.argv) != 4:
        print('usage: eol_roundtrip.py BEFORE AFTER STATE'); return 2
    before = open(sys.argv[1], 'rb').read(); after = open(sys.argv[2], 'rb').read()
    state = sys.argv[3]
    b_crlf, b_lf, b_cr, b_bom, _ = counts(before)
    a_crlf, a_lf, a_cr, a_bom, a_kinds = counts(after)
    sha_same = int(hashlib.sha256(before).hexdigest() == hashlib.sha256(after).hexdigest())
    uniform = int(a_kinds == 1)
    if state == 'crlf':   verdict = 1 if (sha_same == 1 and a_crlf >= 1 and a_lf == 0 and a_bom == 0) else 0
    elif state == 'lf':   verdict = 1 if (sha_same == 1 and a_crlf == 0 and a_cr == 0 and a_lf >= 1) else 0
    elif state == 'bom':  verdict = 1 if (sha_same == 1 and a_bom == 1) else 0
    elif state == 'nobom':verdict = 1 if (sha_same == 1 and a_bom == 0) else 0
    elif state == 'mixed':
        verdict = 1 if (uniform == 1 and dominant(a_crlf, a_lf, a_cr) == dominant(b_crlf, b_lf, b_cr)) else 0
    else:
        print('unknown state ' + state); return 2
    print('sha_same=%d crlf=%d lf=%d cr=%d bom=%d uniform=%d before_dominant=%s verdict=%d'
          % (sha_same, a_crlf, a_lf, a_cr, a_bom, uniform, dominant(b_crlf, b_lf, b_cr), verdict))
    return 0


if __name__ == '__main__':
    sys.exit(main())
