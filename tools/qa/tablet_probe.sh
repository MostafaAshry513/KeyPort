#!/usr/bin/env bash
# KeyPort bar-field clipboard/selection rows (kp-bar-clipboard). Usage: bar_clipboard_rows.sh app-debug.apk outdir

APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ # v4.6: only the app itself (Process: PKG in FATAL EXCEPTION, ANR in PKG, native crash with Cmdline PKG); child/helper processes are logged as informational
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
fgsnap() { { adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; adb shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; adb exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

# ---------------------------------------------------------------------------------------------
# tablet_probe.sh - evidence pass for R15 (tablet width and split-screen).
# v3 fixes two harness defects found on runs 47274741396 and 47275554544:
#   1. the logcat stream started in the preamble dies when `adb root` restarts adbd, so the app's own
#      "layout" line was never captured (logcat-full.txt was 0 bytes). Root first, then start the stream.
#   2. the VIEW intent landed but the app refused the URI (SecurityException: the sender did not grant
#      read access), so the "tablet" frames showed a "Cannot open file" dialog. The project folder is now
#      opened once through the SAF picker, exactly like the bar rows do, and every geometry reopens the
#      file by tapping it in the tree.
# Geometries, set explicitly so the numbers do not depend on the runner's density:
#   tablet      1600x2560 px @ density 240  -> 1067 x 1707 dp (well past the 600dp breakpoint)
#   split-like  1080x1100 px @ density 420  ->  411 x  403 dp (a phone's top half beside another app)
adb root >/dev/null 2>&1; adb wait-for-device; sleep 3
kill $LCPID 2>/dev/null; sleep 1
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
echo "adb uid: $(adb shell id 2>&1 | head -1)" >> "$OUT/results.md"
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n')" >> "$OUT/results.md"; }
lay() { adb logcat -d -s KeyPort:W 2>/dev/null | grep -o 'layout w=.*' | tail -3 | tr '\n' ' '; }
lastlay() { adb logcat -d -s KeyPort:W 2>/dev/null | grep -o 'layout w=.*' | tail -1; }
layres() { echo "layout line(s) $1: $(lay)" >> "$OUT/results.md"; }
stcount() { texts "$1" >/dev/null 2>&1; grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$1.xml" 2>/dev/null | wc -l; }
opened() { texts "op$RANDOM" >/dev/null 2>&1; grep -q 'lt\.py' "$OUT"/op*.xml 2>/dev/null; }
openf() { # reopen the fixture by tapping it in the tree; the folder grant survives a geometry change
  ctrl b; sleep 1; tapt tt '^ *lt\.py$'; sleep 3
  for i in $(seq 1 6); do texts "op$i" >/dev/null 2>&1; grep -q 'lt\.py' "$OUT/op$i.xml" && return 0; sleep 1; done
  return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'def one():\n    return 1\n\ndef two():\n    return 2\n\nclass A:\n    def m(self):\n        return 3\n' > /tmp/lt.py
for i in $(seq 1 30); do echo "# line $i" >> /tmp/lt.py; done
adb push /tmp/lt.py $D/lt.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/lt.py >/dev/null 2>&1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2
# one SAF open of the fixture folder at the runner's own geometry
GRANT=0
for try in 1 2 3; do
  ctrl b; sleep 1
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts g$try >/dev/null 2>&1; grep -q 'lt\.py' "$OUT/g$try.xml" && { GRANT=1; break; }
done
res R15-FIXTURE "the project folder is granted and lt.py is listed in the tree (SAF open retried up to 3 times)" $GRANT "tree dump g1..g3"

# ---- geometry 1: tablet -------------------------------------------------------------------
adb shell wm size 1600x2560 >/dev/null 2>&1; adb shell wm density 240 >/dev/null 2>&1; sleep 4
adb shell am force-stop $PKG; sleep 1
geo tablet
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; for i in 1 2 3; do tapt anr1 'Wait|Close app|OK' || break; done
openf; sleep 2
shot 400-tablet-editor; C1=$(stcount s400); layres tablet-editor
ctrl b; sleep 2; shot 401-tablet-tree; C2=$(stcount s401); L1=$(lastlay); layres tablet-tree
cshift p; sleep 2; shot 402-tablet-palette; key esc; sleep 1
adb shell input keycombination $CTRL 55; sleep 2; shot 403-tablet-split; C3=$(stcount s403); L2=$(lastlay); layres tablet-split
adb shell input keycombination $CTRL 55; sleep 1
adb shell input keycombination $CTRL 56; sleep 2; shot 404-tablet-settings; key esc; sleep 1
echo "tablet status nodes: editor $C1 / tree $C2 / split $C3" >> "$OUT/results.md"
res R15TAB-DOCK "tablet: the sidebar docks beside the editor (layout line says side=dock) with a panel under 360dp" $(echo "$L1" | grep -q 'side=dock' && echo "$L1" | grep -qE 'panel=(1[0-9][0-9]|2[0-9][0-9]|3[0-5][0-9]) ' && echo 1 || echo 0) "layout line: $L1"
res R15TAB-SPLIT "tablet: Ctrl+backslash splits side by side (layout line says split=side) and both panes draw a status bar (nodes $C3)" $(echo "$L2" | grep -q 'split=side' && [ "$C3" -ge 2 ] && echo 1 || echo 0) "layout line: $L2; 403-tablet-split.png"
res R15TAB-ALIVE "tablet: app alive and the editor status bar is drawn (editor $C1, tree $C2, split $C3)" $([ "$C1" -ge 1 ] && [ "$C2" -ge 1 ] && echo 1 || echo 0) "400..404 png"
resm R15TAB-LAYOUT "tablet width: the editor keeps most of the width beside a docked panel, tab strip and menu bar unclipped, palette and settings readable" 1 "400-tablet-editor, 401-tablet-tree, 402-tablet-palette, 403-tablet-split, 404-tablet-settings (REQUIRED)"

# ---- geometry 2: split-screen-like short window --------------------------------------------
adb shell wm size 1080x1100 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
adb shell am force-stop $PKG; sleep 1
geo split-like
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; for i in 1 2 3; do tapt anr2 'Wait|Close app|OK' || break; done
openf; sleep 2
shot 410-short-editor; C4=$(stcount s410); L3=$(lastlay); layres short-editor
ctrl b; sleep 2; shot 411-short-tree; C5=$(stcount s411); layres short-tree
cshift p; sleep 2; shot 412-short-palette; key esc; sleep 1
adb shell input keycombination $CTRL 55; sleep 2; shot 413-short-split; C6=$(stcount s413); L4=$(lastlay); layres short-split
adb shell input keycombination $CTRL 55; sleep 1
res R15SHORT-LINE "short window: the layout line reports the short window (short=1)" $(echo "$L3" | grep -q 'short=1' && echo 1 || echo 0) "layout line: $L3"
res R15SHORT-ALIVE "short window: app alive, editor status bar drawn (editor $C4, tree $C5, split $C6)" $([ "$C4" -ge 1 ] && [ "$C5" -ge 1 ] && echo 1 || echo 0) "410..413 png"
resm R15SHORT-LAYOUT "short window: menu bar and tab strip readable without eating the editor, status bar present, palette and tree usable, nothing clipped off the bottom" 1 "410-short-editor, 411-short-tree, 412-short-palette, 413-short-split (REQUIRED)"

# ---- back to the runner's own geometry ------------------------------------------------------
adb shell wm size reset >/dev/null 2>&1; adb shell wm density reset >/dev/null 2>&1; sleep 4
geo reset
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
shot 420-reset; C7=$(stcount s420); layres reset
res R15TAB-RESTORE "after wm size/density reset the app still draws the editor (status nodes $C7) and is alive" $([ "$C7" -ge 1 ] && echo 1 || echo 0) "420-reset.png"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
TOT=$(grep -E '^\| [A-Z]' "$OUT/results.md" | grep -vc '^| Step |'); PS=$(grep -c '| PASS |' "$OUT/results.md"); MN=$(grep -c '| MANUAL |' "$OUT/results.md"); FL=$(grep -c '| FAIL |' "$OUT/results.md")
echo "tablet_probe: $TOT rows, $PS PASS / $MN MANUAL / $FL FAIL"
[ "$FL" = 0 ]
