#!/usr/bin/env bash
# KeyPort F19 rows: a save keeps the file's bytes, and a save that would change them is caught.
# Usage: f19_rows.sh app-debug.apk outdir
#
# F19's promise is a byte-exact round trip: the encoding, the BOM and the line endings a file arrives with are
# the ones it leaves with. EncodingTools.kt:129-140 is the one place that re-encodes (LF in memory, re-expanded
# to the file's dominant ending on the way out), and MainActivity:4475 writes unconditionally, so Ctrl+S with no
# edit still rewrites the file. SaveVerify.matches compares the file against the bytes the app itself chose, so
# a normalising save is invisible to the app's own check. That is the gap these rows cover.
#
# Six states, measured as bytes on the device (sha256 + CRLF/LF/CR/BOM counts, eol_roundtrip.py). No pixels.
#   F19-ROUNDTRIP  S1 CRLF, S2 LF, S3 UTF-8 BOM, S4 no BOM: Ctrl+S with no edit leaves the bytes identical and
#                  the ending/BOM signature unchanged. S5 mixed endings: comes back uniform on its dominant
#                  ending. S5 is not a defect assertion, it is the row's control: a byte change that happens
#                  WITHOUT telling the user is the product decision EncodingTools:128 records, and the row
#                  fixes it so a later change to that decision goes red here. It is also the only state that
#                  fails on a build whose Ctrl+S writes nothing, which is what stops S1-S4 from passing on a
#                  save that does nothing.
#   F19-EDIT       one character typed into a CRLF file, saved: the character is there and no CRLF was lost.
#
# Controls, each a mutation under tools/qa/mutations:
#   EOL_OFF=1 (eol-normalise.patch: encode() always writes LF)     -> F19-ROUNDTRIP must go red (S1 and S5)
#   BOM_OFF=1 (bom-add.patch: encode() always writes a BOM)        -> F19-ROUNDTRIP must go red (S4)
# Both are exercised by f19_selftest.sh without a device: the row decision must read 1 for a working build and
# 0 for each of the three broken ones (eol-normalise, bom-add, no-op save).
# Any row in this file with no mutation named above it does not belong in this file: it would be a comment.
APK=$1; OUT=${2:-f19-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v time > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [Z]=50)
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
row() { res "$1" "$2" "$3" "$4"; }   # one row per id here; the mutation switches are separate control rows below
fresh() { $ADB shell am force-stop $PKG; sleep 1; $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
tap_text() { dump "$1" >/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt()  { local xy; xy=$(tap_text "$1" "$2") || return 1; $ADB shell input tap $xy; sleep 1.5; return 0; }
saf_open() { # name : the file is already in /sdcard/Download
  $ADB shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  $ADB shell am force-stop com.google.android.documentsui; ctrl o; sleep 4
  local n=0
  while [ $n -lt 5 ]; do tapt "saf_$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  tapt saf_b 'Show roots|Open drawer|Navigate up'; tapt saf_c '^Downloads$'
  n=0; while [ $n -lt 5 ]; do tapt "saf_d$n" "^$1\$" && { sleep 4; return 0; }; $ADB shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  return 1; }
catdev() { $ADB exec-out cat "/sdcard/Download/$1" > "$OUT/$2" 2>/dev/null; }
state() { # file state tag -> verdict in $SV and the measurement line in $SE
  catdev "$1" "$3-before.bin"; ctrl s; sleep 3; catdev "$1" "$3-after.bin"
  SE=$(python3 "$HERE/eol_roundtrip.py" "$OUT/$3-before.bin" "$OUT/$3-after.bin" "$2"); SV=$(echo "$SE" | sed -n 's/.*verdict=\([0-9]\).*/\1/p')
}
python3 - "$OUT" <<'PYX'
import sys
out = sys.argv[1]
def w(n, b): open(out + '/' + n, 'wb').write(b)
w('f19-crlf.txt',  b'alpha\r\nbeta\r\ngamma\r\n')
w('f19-lf.txt',    b'alpha\nbeta\ngamma\n')
w('f19-bom.txt',   b'\xef\xbb\xbfalpha\nbeta\ngamma\n')
w('f19-nobom.txt', b'alpha\nbeta\ngamma\n')
w('f19-mixed.txt', b'alpha\r\nbeta\ngamma\r\n')
PYX
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0
for f in f19-crlf.txt f19-lf.txt f19-bom.txt f19-nobom.txt f19-mixed.txt; do $ADB push "$OUT/$f" /sdcard/Download/$f >/dev/null; done
fresh

V1=0; V2=0; V3=0; V4=0; V5=0; E1=; E2=; E3=; E4=; E5=
saf_open f19-crlf.txt  && { state f19-crlf.txt  crlf  s1; V1=$SV; E1=$SE; }
saf_open f19-lf.txt    && { state f19-lf.txt    lf    s2; V2=$SV; E2=$SE; }
saf_open f19-bom.txt   && { state f19-bom.txt   bom   s3; V3=$SV; E3=$SE; }
saf_open f19-nobom.txt && { state f19-nobom.txt nobom s4; V4=$SV; E4=$SE; }
saf_open f19-mixed.txt && { state f19-mixed.txt mixed s5; V5=$SV; E5=$SE; }

row F19-ROUNDTRIP "no-edit save keeps the bytes: CRLF $V1 ($E1); LF $V2 ($E2); BOM $V3 ($E3); no-BOM $V4 ($E4); mixed $V5 ($E5)" \
  $([ "$V1" = 1 ] && [ "$V2" = 1 ] && [ "$V3" = 1 ] && [ "$V4" = 1 ] && [ "$V5" = 1 ] && echo 1 || echo 0) \
  "s1..s5-before/after.bin; mixed is the control: it can only pass if the save actually wrote"

# F19-EDIT: the same file after a real edit. The character must be there and no ending may be lost.
saf_open f19-crlf.txt; catdev f19-crlf.txt e-before.bin
txt "Z"; sleep 1; ctrl s; sleep 3; catdev f19-crlf.txt e-after.bin
ER=$(python3 "$HERE/eol_roundtrip.py" "$OUT/e-before.bin" "$OUT/e-after.bin" crlf)
HASZ=$(grep -c 'Z' "$OUT/e-after.bin" 2>/dev/null); HASZ=${HASZ:-0}
row F19-EDIT "one character typed into a CRLF file and saved: the character is in the file ($HASZ) and the CRLF signature survives ($ER)" \
  $([ "$HASZ" -ge 1 ] && echo "$ER" | grep -q 'verdict=1' && echo 1 || echo 0) "e-before.bin e-after.bin"

if [ "${EOL_OFF:-0}" = 1 ]; then
  res F19CTL-EOL "control build (encode() always writes LF): F19-ROUNDTRIP must go red" \
    $(grep -q 'F19-ROUNDTRIP | .*| PASS |' "$OUT/results.md" && echo 0 || echo 1) \
    "eol-normalise.patch: a row that still passes cannot go red on the bug it claims to catch"
fi
if [ "${BOM_OFF:-0}" = 1 ]; then
  res F19CTL-BOM "control build (encode() always writes a BOM): F19-ROUNDTRIP must go red" \
    $(grep -q 'F19-ROUNDTRIP | .*| PASS |' "$OUT/results.md" && echo 0 || echo 1) \
    "bom-add.patch: a row that still passes cannot go red on the bug it claims to catch"
fi
kill $LCPID 2>/dev/null
echo; echo "results: $OUT/results.md"
