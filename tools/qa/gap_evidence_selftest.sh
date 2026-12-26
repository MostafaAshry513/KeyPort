#!/usr/bin/env bash
# gap_evidence_selftest.sh - the arm gap_rows.sh now sources, held on two files: a PNG cut off mid-write and a complete one.
#
# WHY. gap_rows.sh wrote fifteen cells naming a .png and never sourced lib/row_evidence.inc.sh, so row_evidence_missing
# never ran on a GAP row and a screencap cut off mid-write passed as evidence. Sourcing the file is not the fix; the fix
# is that the arm FIRES on a truncated PNG and leaves a complete one alone, and that the script routes its cells through
# it. Both are asserted here, from the tree, with no device.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUT=$(mktemp -d); export OUT
trap 'rm -rf "$OUT"' EXIT
. "$HERE/lib/row_evidence.inc.sh"
# SABOTAGE=1 PUTS THE PRE-PATCH ARM BACK: before this patch gap_rows.sh sourced nothing and the PNG arm never ran, so a
# truncated PNG was not a missing token. Shadowing row_cell_png_ok reproduces exactly that, and case 2 below must then
# go red - which is what proves the cases can fail at all. A self-test whose every case passes whatever happens is not
# a proof, it is reassurance.
[ "${SABOTAGE:-0}" = 1 ] && row_cell_png_ok() { return 0; }
fail=0

# PAYLOAD kind=synthetic assumption="PNG completeness is the signature, the IHDR chunk and a trailing IEND, so a 1x1 RGBA image built here is complete and its first 40 bytes are truncated (lib/row_evidence.inc.sh:99 row_cell_png_ok)"
python3 - "$OUT/ok.png" <<'PY'
import struct, sys, zlib
def chunk(t, d):
    return struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)
png = (b'\x89PNG\r\n\x1a\n'
       + chunk(b'IHDR', struct.pack('>IIBBBBB', 1, 1, 8, 6, 0, 0, 0))
       + chunk(b'IDAT', zlib.compress(b'\x00\x00\x00\x00\x00'))
       + chunk(b'IEND', b''))
open(sys.argv[1], 'wb').write(png)
PY
head -c 40 "$OUT/ok.png" > "$OUT/cut.png"      # signature and part of IHDR, no trailing IEND
printf '<root/>\n' > "$OUT/d.xml"   # only has to EXIST: the token check is about files the cell names, not its bytes

# 1. a complete PNG is not a missing token
row_evidence_missing "d.xml ok.png"
[ -z "$ROW_EVIDENCE_MISSING" ] || { echo "FAIL: a complete PNG was reported as missing evidence: $ROW_EVIDENCE_MISSING"; fail=1; }

# 2. a PNG cut off mid-write is, and the reason names the PNG arm (RED under SABOTAGE=1, by design)
row_evidence_missing "d.xml cut.png"
case "$ROW_EVIDENCE_MISSING" in
  *cut.png*"not a complete PNG"*) ;;
  *) echo "FAIL: a truncated PNG was not reported by the PNG arm: '${ROW_EVIDENCE_MISSING}'"; fail=1 ;;
esac

# 3. THE SCRIPT ROUTES ITS CELLS THROUGH IT. A source line alone changes nothing: the wrapper has to exist, sit after the
#    library's res is defined, and hand a PASS with a missing token to the NO-SIGNAL emitter instead.
grep -q 'lib/row_evidence.inc.sh' "$HERE/gap_rows.sh" || { echo "FAIL: gap_rows.sh does not source lib/row_evidence.inc.sh"; fail=1; }
grep -q '^resg() {' "$HERE/gap_rows.sh" || { echo "FAIL: gap_rows.sh has no resg() - the emitter that carries the arm"; fail=1; }
grep -q 'row_evidence_missing "\$4"' "$HERE/gap_rows.sh" || { echo "FAIL: gap_rows.sh never calls row_evidence_missing on a row's evidence"; fail=1; }
# THE ROWS HAVE TO CALL IT. A resg() nobody calls is the same defect one line up, and the first version of this patch had
# exactly that shape: the wrapper shadowed the library's res, so the library's evidence gate never ran in this script.
[ "$(grep -c '^resg GAP-' "$HERE/gap_rows.sh")" -ge 15 ] || { echo "FAIL: fewer than fifteen GAP rows go through resg - the arm is defined and not used"; fail=1; }
grep -q '^res() {' "$HERE/gap_rows.sh" && { echo "FAIL: gap_rows.sh defines its own res() after sourcing the library's - the local one wins and the library's evidence gate stops running"; fail=1; }

if [ "$fail" = 0 ]; then echo "gap evidence: the arm fires on a truncated PNG, passes a complete one, and gap_rows routes its cells through it"; fi
exit $fail
