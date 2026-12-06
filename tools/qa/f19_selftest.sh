#!/usr/bin/env bash
# Self-test for the F19 round-trip row, without a device.
# Usage: f19_selftest.sh [outdir]
#
# f19_rows.sh decides "did the save keep the bytes" from a before/after pair. This feeds that decision the
# bytes four different builds would produce and checks that it separates them:
#   working build      every state as promised, mixed comes back uniform on its dominant ending -> 1
#   eol-normalise      encode() always writes LF: the CRLF state and the mixed state lose their endings -> 0
#   bom-add            encode() always writes a BOM: the no-BOM state gains one -> 0
#   no-op save         Ctrl+S writes nothing: the four identical states pass, the mixed state stays mixed
#                      and fails. That is the case that proves S5 is load-bearing rather than decorative.
# The expected decision is printed as 1,0,0,0. A sabotaged instrument that answers 1 to everything must turn
# this self-test red, or the self-test is itself a comment.
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-/tmp/f19-selftest}; FIX=$OUT/fix; mkdir -p "$FIX"
PASS=0; FAIL=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1 ($3)"; PASS=$((PASS+1)); else echo "  FAIL $1 (want $2, got $3)"; FAIL=$((FAIL+1)); fi; }

python3 - "$FIX" <<'PYX'
import sys
d = sys.argv[1]
B = {
 'crlf':  b'alpha\r\nbeta\r\ngamma\r\n',
 'lf':    b'alpha\nbeta\ngamma\n',
 'bom':   b'\xef\xbb\xbfalpha\nbeta\ngamma\n',
 'nobom': b'alpha\nbeta\ngamma\n',
 'mixed': b'alpha\r\nbeta\ngamma\r\n',
}
for k, v in B.items(): open('%s/before-%s.bin' % (d, k), 'wb').write(v)
builds = {
 # the working build: identical bytes, mixed normalised onto its dominant ending (CRLF)
 'correct': dict(B, mixed=b'alpha\r\nbeta\r\ngamma\r\n'),
 # encode() always writes LF
 'eol':     dict(B, crlf=b'alpha\nbeta\ngamma\n', mixed=b'alpha\nbeta\ngamma\n'),
 # encode() always writes a BOM
 'bom':     dict(B, nobom=b'\xef\xbb\xbfalpha\nbeta\ngamma\n'),
 # Ctrl+S writes nothing
 'noop':    dict(B),
}
for name, m in builds.items():
    for k, v in m.items(): open('%s/after-%s-%s.bin' % (d, name, k), 'wb').write(v)
print('fixtures in ' + d)
PYX

if [ "${SABOTAGE:-0}" = 1 ]; then
  printf 'print("sha_same=1 crlf=1 lf=0 cr=0 bom=0 uniform=1 before_dominant=crlf verdict=1")\n' > "$OUT/stub.py"
  INSTRUMENT="$OUT/stub.py"; echo "SABOTAGE=1: instrument replaced by a stub that answers 1 to everything"
else
  INSTRUMENT="$HERE/eol_roundtrip.py"
fi
v() { python3 "$INSTRUMENT" "$FIX/before-$2.bin" "$FIX/after-$1-$2.bin" "$2" | sed -n 's/.*verdict=\([0-9]\).*/\1/p'; }
decision() { # build -> the row's decision: every state must pass
  local b=$1 ok=1
  for s in crlf lf bom nobom mixed; do [ "$(v "$b" "$s")" = 1 ] || ok=0; done
  echo $ok
}
ck "state: CRLF file keeps its bytes"        1 "$(v correct crlf)"
ck "state: LF file keeps its bytes"          1 "$(v correct lf)"
ck "state: BOM file keeps its BOM"           1 "$(v correct bom)"
ck "state: no-BOM file gains no BOM"         1 "$(v correct nobom)"
ck "state: mixed file comes back uniform"    1 "$(v correct mixed)"
ck "eol-normalise build: the CRLF state goes red"   0 "$(v eol crlf)"
ck "eol-normalise build: the mixed state goes red"  0 "$(v eol mixed)"
ck "bom-add build: the no-BOM state goes red"       0 "$(v bom nobom)"
ck "no-op save build: the mixed state goes red"     0 "$(v noop mixed)"

echo
echo "row decision (working,eol-normalise,bom-add,no-op save): $(decision correct),$(decision eol),$(decision bom),$(decision noop)"
ck "row decision: working build"        1 "$(decision correct)"
ck "row decision: eol-normalise build"  0 "$(decision eol)"
ck "row decision: bom-add build"        0 "$(decision bom)"
ck "row decision: no-op save build"     0 "$(decision noop)"

echo
echo "selftest: $PASS passed, $FAIL failed"
[ "$FAIL" = 0 ] || exit 1
