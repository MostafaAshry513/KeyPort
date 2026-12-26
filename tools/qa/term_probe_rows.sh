#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal investigation rows (shell file access, stray newline). Based on gate_walk.sh helpers.
# KeyPort gate walk (header kept from the base script). Gate standard (Mostafa, 2026-12-04): a build is not ready to hand over until a full manual-style
# walk has frames showing each area correct, and every prior feature's rows pass on the SAME build.
# Areas walked: fresh install, first launch, Welcome, tabs, split, settings, theme, scroll/fling, terminal with
# keyboard show/hide, find and clipboard bars, Arabic. Each step writes a frame and a row; a missing frame is a FAIL.
# Step 12 runs gap_rows.sh (the five behaviours he found wrong on his Infinix). Step 13 runs every prior row script
# on the same APK; any FAIL fails the gate.
# Usage: gate_walk.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-gate-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"; : > "$OUT/frames.txt"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r')
ORIGSIZE_OVR=$(echo "$ORIGSIZE" | sed -n 's/^Override size: *//p' | tr -d ' ')
ORIGDENS_OVR=$(echo "$ORIGDENS" | sed -n 's/^Override density: *//p' | tr -d ' ')
restorewm() {
  if [ -n "$ORIGSIZE_OVR" ]; then adb shell wm size "$ORIGSIZE_OVR" >/dev/null 2>&1; else adb shell wm size reset >/dev/null 2>&1; fi
  if [ -n "$ORIGDENS_OVR" ]; then adb shell wm density "$ORIGDENS_OVR" >/dev/null 2>&1; else adb shell wm density reset >/dev/null 2>&1; fi
}
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; echo "$1.png" >> "$OUT/frames.txt"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES. This script's evidence cell is read by the same person for the same
  # reason, and a cell naming an artifact the run never wrote is a promise about a file nothing opened. Where this
  # instrument's cells cite nothing the guard is inert; where they do, it is the whole of the rule.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # AN INSTRUMENT OWES THE SAME STATEMENT A ROW DOES, and for a MANUAL cell the measurement is kept in the evidence so a
  # reader can see what the instrument would have said.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
frame() { shot "$1"
  if [ -s "$OUT/$1.png" ]; then resm "$2" "$3 (REQUIRED frame $1.png)" 1 "$1.png"
  else res "$2" "$3 (REQUIRED frame $1.png missing)" 0 "no frame captured"; fi; }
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
skipaf() { texts af | grep -q 'Allow all files access?' && { tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; }; return 0; }  # dismiss the app's all-files prompt once, never tap its Allow
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
raw() { adb exec-out screencap > "$OUT/$1.raw"; }
diffraw() { python3 - "$OUT/$1.raw" "$OUT/$2.raw" <<'PYX'
import sys
a=open(sys.argv[1],'rb').read(); b=open(sys.argv[2],'rb').read()
if len(a)!=len(b): print('1.0'); raise SystemExit
n=0; d=0
for i in range(12, len(a)-4, 4*16):
    n+=1
    if abs(a[i]-b[i])>6: d+=1
print('%.4f' % (d/max(n,1)))
PYX
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 3
echo "geometry: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n')" >> "$OUT/results.md"

# ---- node helpers (uiautomator text/content-desc, bounds) and the px sampler used by the node rows ----------
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
px() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
d=open(sys.argv[1],'rb').read(); x=int(sys.argv[2]); y=int(sys.argv[3])
w,h,f=struct.unpack('<III', d[:12]); o=12+(y*w+x)*4
print('%02x%02x%02x' % (d[o],d[o+1],d[o+2]))
PYX
}
nodes() { grep -c "$2" "$OUT/$1.xml" 2>/dev/null; }   # nodes <dump> <regex>: count of matching lines in the uiautomator dump (one node per line group)
offscreen() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); n=0
for m in re.finditer(r'<node [^>]*>',x):
    t=m.group(0)
    if not re.search(r' text="[^"]+"',t): continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if b and (int(b.group(3))>2400 or int(b.group(4))>1080): n+=1
print(n)
PYX
}
CLOSEB='content-desc="Close tab '

PF=/data/data/$PKG/files
adb shell "run-as $PKG rm -f files/fs.out files/kp_ctrlf" 2>/dev/null
printf 'def gate():\n    return 1\n' > /tmp/gate.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/gate.py /sdcard/Documents/kpproj/gate.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/gate.py >/dev/null 2>&1
fresh clear; fresh
# open the project folder through the picker (the user's real path), edit and save gate.py THROUGH THE APP so one file is app-written
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5; skipaf
  texts o$try >/dev/null 2>&1; grep -q 'gate\.py' "$OUT/o$try.xml" && break
done
tree_pick gate.py 8; sleep 4; adb shell input tap 1200 400; sleep 1; txt "z"; ctrl s; sleep 2
ctrl j; sleep 6
cat > /tmp/fs.sh <<'FSEOF'
echo whoami; id
echo pwd; pwd
echo HOME=$HOME
echo ls-dir; ls -ld /sdcard/Documents/kpproj
echo ls; ls /sdcard/Documents/kpproj
echo cat-adb-pushed; cat /sdcard/Documents/kpproj/gate.py; echo cat-rc=$?
echo write; echo hi > /sdcard/Documents/kpproj/w.txt; echo write-rc=$?
echo ls-sdcard; ls /sdcard
echo ls-Documents; ls /sdcard/Documents
echo storage-ls; ls /storage/emulated/0/Documents/kpproj
FSEOF
adb push /tmp/fs.sh /data/local/tmp/fs.sh >/dev/null; adb shell "run-as $PKG sh -c 'cat /data/local/tmp/fs.sh > files/fs.sh'"
typec() { local s="$1" i; for ((i=0;i<${#s};i+=4)); do txt "${s:i:4}"; done; }
sleep 3; typec "cd; sh fs.sh > fs.out 2>&1"; key enter; sleep 5
adb shell "run-as $PKG cat files/fs.out" 2>/dev/null | tr -d '\r' > "$OUT/fs-out.txt"; shot term-fs
LSRC=$(grep -c '^gate.py$' "$OUT/fs-out.txt"); CATOK=$(grep -c 'return 1' "$OUT/fs-out.txt"); WRC=$(grep -o 'write-rc=[0-9]*' "$OUT/fs-out.txt" | head -1)
res TERM-FS-READ "from the terminal shell (the app's own process) in the picked project folder /sdcard/Documents/kpproj: ls shows gate.py ($LSRC, expect 1), cat reads its content ($CATOK, expect 1), writing a file gives $WRC (expect write-rc=0). See fs-out.txt for the exact errors (id, pwd, HOME, ls -ld). A FAIL means the shell cannot reach the user's project files" $([ "$LSRC" = 1 ] && [ "$CATOK" = 1 ] && [ "$WRC" = "write-rc=0" ] && echo 1 || echo 0) "fs-out.txt term-fs.png"
# typing integrity: `input text` of a 26-char command must reach the PTY unchanged (no newline in the middle)
INTXT="cd; sh fs.sh > fs.out 2>&1"
adb shell "run-as $PKG rm -f files/kp_t1 files/kp_t2" 2>/dev/null
line "cat > $PF/kp_t1"; sleep 2; txt "$INTXT"; adb shell input keycombination 113 32; sleep 1; adb shell input keycombination 113 32; sleep 1.5
T1=$(adb shell "run-as $PKG cat files/kp_t1" 2>/dev/null | tr -d '\r'); printf '%s' "$T1" | od -c > "$OUT/type-ime-up.txt"
T1N=$(printf '%s\n' "$T1" | grep -c .); T1OK=$([ "$T1" = "$INTXT" ] && echo 1 || echo 0)
if [ "$(printf '%s' "$T1" | wc -c)" -lt 3 ]; then resn TERM-TYPE-INTEGRITY "nothing reached cat (positive control failed)" 0 "type-ime-up.txt"
else res TERM-TYPE-INTEGRITY "typed '$INTXT' with the keyboard up: the PTY received $T1N line(s), identical to the typed text: $T1OK (expect 1 line, identical). A second line means a newline appeared mid-text" "$T1OK" "type-ime-up.txt"; fi
# (b) bytes the PTY receives for Ctrl+F then typing: through cat so nothing but delivered bytes is recorded
line "cat > $PF/kp_ctrlf"; sleep 2
adb shell input keycombination $CTRL ${K[f]}; sleep 1; txt "gate"; sleep 1
adb shell input keycombination 113 32; sleep 1; adb shell input keycombination 113 32; sleep 1.5
CF=$(adb shell "run-as $PKG cat files/kp_ctrlf" 2>/dev/null | tr -d '\r'); printf '%s' "$CF" | od -c > "$OUT/ctrlf-bytes.txt"
CFN=$(printf '%s' "$CF" | grep -c '^$'); CFG=$(printf '%s' "$CF" | grep -c 'gate')
if [ "$CFG" -lt 1 ]; then
  resn TERM-CTRLF-BYTES "positive control failed: the typed 'gate' never reached cat ($CFG, expect 1+); nothing to say about a stray newline" 0 "ctrlf-bytes.txt"
else
  res TERM-CTRLF-BYTES "Ctrl+F then typing 'gate' in the focused terminal: the PTY got 'gate' ($CFG) and no empty line ($CFN empty lines, expect 0). An empty line would be a newline the app sent; none means the empty prompt line in the W11 frame came from the walk" $([ "$CFN" = 0 ] && echo 1 || echo 0) "ctrlf-bytes.txt"
fi
P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "term_probe: $((P+M+F)) rows, $P PASS / $M MANUAL / $F FAIL" | tee -a "$OUT/results.md"
kill $LCPID 2>/dev/null
# A FAIL ROW IS A RESULT, NOT THIS SCRIPT'S EXIT. The ledger carries it and the workflow's own row gate reds the job on it;
# a script that exits 1 on its own FAIL cannot serve a mutation leg, because control_assert asks for a red row and reads the
# ledger, and a member that kills its job before the assert runs rules on nothing. One of seven scripts that carried their
# own FAIL test; the rule is lib/exit_tail.inc.sh's.
exit 0
