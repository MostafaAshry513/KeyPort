#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# Fling probe: scroll gestures with a build that logs every scroll change (kp-fling-probe). Diagnostic, not a gate.
# Landscape phone, keyboard states as each row needs them. Every row states the DESIRED behaviour, so a row that is
# red today is the reproduction of his report, not a harness fault. Frames are required evidence for each row.
# Usage: gap_rows.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-194). This file's copy was the canonical shape including the 'Welcome' panel as
# a readiness signal, which the library also accepts; what it did not have is a clock bound, so a slow start waited thirty
# dumps and a start that never arrived returned 0. The library returns 1 and the rows after it read NO-SIGNAL instead of
# a verdict about a screen that never appeared. Its storage_grant step is kept by the library - this file sources
# lib/storage.inc.sh, so `command -v storage_grant` succeeds and the grant rides with every fresh() exactly as before. The
# ANR pattern is unchanged. Runtimes either side of this commit are not comparable; no row's verdict should differ.
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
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
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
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
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
# resn: a row that cannot yet tell old code from new. Tallied with MANUAL, never PASS; evidence starts with NO-SIGNAL.
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
. "$(dirname "$0")/lib/rows.inc.sh"   # the NO-SIGNAL emitter, moved out of this file so a script with no copy can call it
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close; }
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
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n') | rotation=$(adb shell settings get system user_rotation | tr -d '\r\n')" >> "$OUT/results.md"; }
# raw pixel sampling: no image library on the runner, so read the RGBA buffer screencap writes without -p
raw() { adb exec-out screencap > "$OUT/$1.raw"; }
px() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
p=sys.argv[1]; x=int(sys.argv[2]); y=int(sys.argv[3])
d=open(p,'rb').read()
w,h,f=struct.unpack('<III', d[:12])
o=12+(y*w+x)*4
print('%02x%02x%02x' % (d[o],d[o+1],d[o+2]))
PYX
}
# differ $1.raw $2.raw -> prints the fraction of sampled pixels that differ (coarse, every 16th pixel)
diffraw() { python3 - "$OUT/$1.raw" "$OUT/$2.raw" <<'PYX'
import struct,sys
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
geo start

U=fl$RANDOM; printf 'def f():\n    return 1\n\n' > /tmp/fl.py
for i in $(seq 1 200); do echo "line_$i = $i" >> /tmp/fl.py; done
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/fl.py /sdcard/Documents/kpproj/fl.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fl.py >/dev/null 2>&1
fresh clear; fresh
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts o$try >/dev/null 2>&1; grep -q 'fl\.py' "$OUT/o$try.xml" && break
done
# THE FILE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING fl.py IS ABOVE THE FOLD: on 2026-12-25 the
# tree's dump stopped before the file the rows needed while it was on the device the whole time.
# This file writes one MANUAL row and no verdict, so there is no abstention path to add: the tap result goes into
# the row's own evidence cell, where a reader deciding whether the gesture meant anything can see it.
FLTAP=""; tree_pick fl.py 8 || FLTAP="; the tree tap never reached fl.py: $TREE_WHY, so nothing below was exercised"
sleep 4
# setup guard: fl.py must be the active tab, shown in the tab strip, with its first lines on screen
texts fl0 >/dev/null; FT=$(grep -c 'text="fl.py"' "$OUT/fl0.xml"); FL=$(grep -c 'line_1 = 1\|def f' "$OUT/fl0.xml")
adb shell input tap 1200 400; sleep 2      # focus the editor (this raises the keyboard)
adb shell input keyevent 4; sleep 2        # keyboard down: with it up the lower half of the screen is the keyboard, not the editor
texts fl0b >/dev/null; TR=$(grep -c 'text="kpproj"' "$OUT/fl0b.xml"); [ "$TR" -ge 1 ] && { ctrl b; sleep 1; }   # file tree closed: it narrows the editor
FI=$(imeup && echo up || echo down)
raw fl-before
mark() { adb shell log -t KeyPort -p i "probe-mark $1"; }
tapxy() { adb shell input tap $1 $2; sleep 0.6; }
# (b) fling to the last line, then to line 1 (overscroll at both ends), keyboard down
raw fl-b0
mark b-down; for i in 1 2 3 4 5 6; do adb shell input swipe 1400 900 1400 200 60; sleep 0.3; done; sleep 4; shot fl-b-end
mark b-up; for i in 1 2 3 4 5 6; do adb shell input swipe 1400 200 1400 900 60; sleep 0.3; done; sleep 4; shot fl-b-top
mark b-rapid; for i in 1 2 3 4; do adb shell input swipe 1400 900 1400 300 50; sleep 0.15; done; sleep 4; shot fl-b-rapid
# plain tap after a fling has come to rest
mark tap-after-fling; adb shell input swipe 1400 900 1400 300 60; sleep 4; mark tap; adb shell input tap 1400 600; sleep 2; shot fl-tap
# (a) scrollbar thumb drag to the end: the thumb sits at the right edge
mark a-thumb; adb shell input swipe 2385 200 2385 1000 400; sleep 3; shot fl-a-thumb
mark a-thumb-back; adb shell input swipe 2385 1000 2385 150 400; sleep 3; shot fl-a-thumb-back
# (c) fling with the keyboard up
adb shell input tap 1200 400; sleep 2; IMEC=$(imeup && echo up || echo down)
mark c-ime; adb shell input swipe 1400 450 1400 150 60; sleep 4; shot fl-c-ime
mark c-ime-down; adb shell input swipe 1400 150 1400 450 60; sleep 4; shot fl-c-ime2
mark done
sleep 1
# reversal analysis: from the per-frame probe lines, direction changes while the scroller is not finished
python3 - "$OUT/logcat-full.txt" > "$OUT/reversals.txt" <<'PYX'
import re,sys
rows=[]
for l in open(sys.argv[1],errors='ignore'):
    m=re.search(r'probe scroll t=(-?\d+) old=(-?\d+) fin=(\w+) finalY=(-?\d+) cur=(-?\d+) max=(-?\d+)',l)
    if m: rows.append((l.rstrip(),)+tuple(m.groups()))
    elif 'probe-mark' in l: rows.append((l.rstrip(),'mark'))
print('scroll lines:',sum(1 for r in rows if len(r)>2))
last=None
for i,r in enumerate(rows):
    if len(r)<3: last=None; continue
    t,old=int(r[1]),int(r[2])
    d=(t>old)-(t<old)
    if last and d and d!=last:
        print('REVERSAL at row',i,'dir',last,'->',d)
        for x in rows[max(0,i-10):i+10]: print('  ',x[0][-140:])
    if d: last=d
PYX
echo "imeup in (c): $IMEC" >> "$OUT/results.md"
echo "| FLING-PROBE | gestures b (end/top overscroll, rapid), a (thumb drag), c (ime up); reversals.txt lists direction changes | MANUAL | reversals.txt, fl-*.png, logcat-full.txt$FLTAP |" >> "$OUT/results.md"; row_window_close
restorewm
cat "$OUT/results.md" "$OUT/reversals.txt" | head -80
kill $LCPID 2>/dev/null
