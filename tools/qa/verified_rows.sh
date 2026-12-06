#!/usr/bin/env bash
# KeyPort tightened rows for the audited verified steps (adb on an emulator).
# Usage: verified_rows.sh app-debug.apk outdir
#
# These replace five rows in run_f01_f22.sh that could pass on a build where the feature was dead. Each
# row here is paired with the evidence a broken build produces, and tools/qa/verified_rows.py --self-test
# proves every one of them separates the two. The script runs that self-test first and records it.
#
# What each row could not previously distinguish:
#   F05  :330  the popup rendering the candidate   from  Enter inserting it        (dump was taken before Enter)
#   F19  :415  the fixture's original e9 byte      from  the file being saved      (no assertion that the edit reached disk)
#   F15  :365  the characters the user typed       from  the snippet body inserted (the ':' and pass line were not asserted)
#   R09  :457  a replace that did nothing          from  a replace plus its undo  (before == undo passed)
#   F15  :228  snippets                            from  markdown preview          (mislabel: it is an F16 row)
#
# REPLACE LIST for run_f01_f22.sh, for whoever owns that file. When this script is adopted, delete the
# rows at :330, :415, :365, :368, :228 and :457; keep :413 (CRLF) and :455 (replace), which hold. :368 is
# marked harness-only below and should stop counting either way.
#
#   F05C  control: Esc instead of Enter, os.getcwd must be absent and the caret must not move
#   F05   Enter after Ctrl+Space: the buffer holds os.getcwd and the caret moved off Col 7
#   F19W  windows-1252 file: e9 kept, 0x78 written, no c3 a9, file one byte longer
#   F15C  control: the same keys against a prefix with no snippet produce no snippet text
#   F15S  for<Tab> n<Tab> xs gives 'for n in xs:' and the pass line
#   F16MD markdown preview renders 'Title Heading' as its own node (repointed from F15 to F16)
#   R09PRE precondition: the folder is open and f.py is in the tree, so R09U is about replace, not the picker
#   R09U  replace changes the file on disk and one undo restores it byte for byte
APK=$1; OUT=${2:-vr-out}; PKG=app.keyport.ide
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [tab]=61 [enter]=66 [esc]=111 [del]=67 [right]=22 [home]=122 [end]=123)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
line()  { txt "$1"; key enter; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 0.3
  adb shell am start -n $PKG/.MainActivity >/dev/null
  local i; for i in $(seq 1 60); do texts boot | grep -qE 'Ln [0-9]+, Col' && return 0; sleep 0.5; done; return 0; }
tap_text() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
tapt() { local xy i w; for i in $(seq 1 20); do xy=$(tap_text "$1" "$2")
    if grep -q "isn't responding\|has stopped" "$OUT/$1.xml" 2>/dev/null; then w=$(tap_text "$1w" '^Wait$') && adb shell input tap $w; sleep 1; continue; fi
    [ -n "$xy" ] && { adb shell input tap $xy; return 0; }; sleep 0.3; done; return 1; }
saf_open() { adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  local n=0 ok=0
  while [ $n -lt 5 ]; do tapt "saf_${1}_$n" "^$1\$" && { ok=1; break; }; adb shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  if [ $ok = 0 ]; then tapt "saf_$1_b" 'Show roots|Open drawer|Navigate up'; tapt "saf_$1_c" '^Downloads$'; n=0
    while [ $n -lt 5 ]; do tapt "saf_${1}_d$n" "^$1\$" && break; adb shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done; fi
  sleep ${2:-4}; }
judge() { python3 "$HERE/verified_rows.py" --row "$1" "${@:2}"; }
vres() { local step="$1" feature="$2"; shift 2; local out rc r
  out=$(judge "$@"); rc=$?
  r=PASS; [ $rc = 0 ] || r=FAIL
  alive || { r=FAIL; out="$out; app not running"; }
  crashed && { r=FAIL; out="$out; crash in logcat"; }
  echo "| $step | $feature | $r | $out |" >> "$OUT/results.md"; echo "$step $r $out"; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }

python3 "$HERE/verified_rows.py" --self-test > "$OUT/self-test.txt" 2>&1
echo "self-test exit $? (0 = every row separates its own result from the degenerate one); see self-test.txt"

# ---- F05: completion insert, with an Esc control. The old row dumped before Enter and grepped a string
# the popup itself renders, so it proved the popup opened and nothing more.
dl() { printf "$2" > /tmp/$1; adb push /tmp/$1 /sdcard/Download/$1 >/dev/null; }
dl p5.py 'import os\n'
saf_open p5.py 4; adb shell input tap 400 700; sleep 1; ctrl end; txt "os.getc"; adb shell input keycombination $CTRL 62; sleep 12; shot 80-popup
key esc; sleep 2; shot 80c-esc; texts 80c >/dev/null
vres F05C "control: Esc after Ctrl+Space leaves os.getc in the buffer and the caret on Col 7" --dump "$OUT/80c.xml"
saf_open p5.py 4; adb shell input tap 400 700; sleep 1; ctrl end; txt "os.getc"; adb shell input keycombination $CTRL 62; sleep 12; key enter; sleep 2; shot 80-complete; texts 80 >/dev/null
vres F05 "Ctrl+Space after os.getc then Enter inserts os.getcwd into the buffer (caret leaves Col 7)" --dump "$OUT/80.xml"

# ---- F19: windows-1252 byte-exact save. The old row compared against a fixture whose original bytes
# already contain e9, so a save that never happened passed.
printf 'caf\xe9\n' > /tmp/cp.txt; adb push /tmp/cp.txt /sdcard/Download/cp.txt >/dev/null
saf_open cp.txt 4; adb shell input tap 400 700; sleep 1; ctrl end; txt "x"; ctrl s; sleep 4
adb exec-out cat /sdcard/Download/cp.txt > "$OUT/cp-after.bin"
adb exec-out cat /sdcard/Download/cp.txt | od -An -tx1 | tr -s ' ' | tr '\n' ' ' > "$OUT/cp-hex.txt"
cp /tmp/cp.txt "$OUT/cp-before.bin"
vres F19W "windows-1252 file saved back with e9 kept, the typed x written, no c3 a9, one byte longer" --hex "$OUT/cp-hex.txt" --before "$OUT/cp-before.bin" --after "$OUT/cp-after.bin"

# ---- F15: snippet body. The old row asserted only the characters the user typed.
dl snp.py '\n'
saf_open snp.py 4; adb shell input tap 400 700; sleep 1; ctrl end; txt "for"; key tab; sleep 1; txt "n"; key tab; sleep 1; txt "xs"; sleep 1; shot 85-snippet; texts 85 >/dev/null
vres F15S "for<Tab> n<Tab> xs inserts the snippet body: 'for n in xs:' and the pass line" --dump "$OUT/85.xml"
dl snp2.py '\n'
saf_open snp2.py 4; adb shell input tap 400 700; sleep 1; ctrl end; txt "qq"; key tab; sleep 1; txt "n"; key tab; sleep 1; txt "xs"; sleep 1; shot 86-nosnippet; texts 86 >/dev/null
vres F15C "control: the same keys against a prefix with no snippet produce no snippet text" --dump "$OUT/86.xml"

# ---- F16: markdown preview, repointed from F15. The assertion is unchanged; the label is the fix.
printf '# Title Heading\n\n- item one\n- item two\n\n**bold** text\n' > /tmp/t.md; adb push /tmp/t.md /sdcard/Download/t.md >/dev/null
saf_open t.md 4; cshift v; sleep 3; shot 55-md; texts 55 >/dev/null
vres F16MD "markdown preview renders the heading as its own node, without the #" --dump "$OUT/55.xml"

# ---- R09: replace in files on disk, then undo. The old undo row passed when the replace did nothing.
printf 'def hello(a):\n    return a\nhello(1)\n' > /tmp/f.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/f.py /sdcard/Documents/kpproj/f.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/f.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh; cshift o; sleep 4
tapt fo_a '^Documents$'; tapt fo_b '^kpproj$'; tapt fo_c 'USE THIS FOLDER|Use this folder'; tapt fo_d '^ALLOW$|^Allow$'; sleep 5; shot 93-folder
F=/sdcard/Documents/kpproj/f.py
adb shell cat $F > "$OUT/f-before.txt"
PRE=$(texts 93-folder | grep -c 'f.py')
res R09PRE "folder is open and f.py is in the tree, so the rows below are about replace, not the picker" $([ "$PRE" -gt 0 ] && echo 1 || echo 0) "f.py nodes: $PRE; see 93-folder.png"
key esc; sleep 1; cshift h; sleep 2; txt "hello"; key enter; sleep 2; txt "HOLA"; key enter; sleep 5; shot 102-repl-plan
key enter; sleep 5; shot 103-repl-applied; adb shell cat $F > "$OUT/f-after.txt"
cshift p; sleep 1; txt "Undo%sLast%sReplace"; sleep 1; key enter; sleep 4; shot 104-repl-undone; adb shell cat $F > "$OUT/f-undo.txt"
vres R09U "Ctrl+Shift+H replace changes f.py on disk and one undo restores it byte for byte" --before "$OUT/f-before.txt" --after "$OUT/f-after.txt" --undo "$OUT/f-undo.txt"

echo "results in $OUT/results.md; failures: $(grep -c '| FAIL |' "$OUT/results.md")"
