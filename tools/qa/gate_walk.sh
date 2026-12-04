#!/usr/bin/env bash
# KeyPort gate walk. Gate standard (Mostafa, 2026-12-04): a build is not ready to hand over until a full manual-style
# walk has frames showing each area correct, and every prior feature's rows pass on the SAME build.
# Areas walked: fresh install, first launch, Welcome, tabs, split, settings, theme, scroll/fling, terminal with
# keyboard show/hide, find and clipboard bars, Arabic. Each step writes a frame and a row; a missing frame is a FAIL.
# Step 12 runs gap_rows.sh (the five behaviours he found wrong on his Infinix). Step 13 runs every prior row script
# on the same APK; any FAIL fails the gate.
# Usage: gate_walk.sh app-debug.apk outdir
APK=$1; OUT=${2:-gate-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"; : > "$OUT/frames.txt"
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
trap 'restorewm' EXIT
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; echo "$1.png" >> "$OUT/frames.txt"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
resm() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
frame() { shot "$1"
  if [ -s "$OUT/$1.png" ]; then resm "$2" "$3 (REQUIRED frame $1.png)" 1 "$1.png"
  else res "$2" "$3 (REQUIRED frame $1.png missing)" 0 "no frame captured"; fi; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col|Welcome' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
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

fresh clear
frame W01-first-launch W01 "fresh install opens on the Welcome tab with the editor visible, nothing overlapping, no dialog"
frame W02-welcome W02 "the Welcome panel lists the real shortcuts (open file by name, open folder, palette) and is fully readable"
ctrl n; sleep 2; frame W03-new-tab W03 "Ctrl+N adds a second tab; the strip shows both names and a close button on each"
ctrl w; sleep 2; frame W04-tab-close W04 "closing the second tab returns to the previous tab with the editor and status line intact"
printf 'def gate():\n    return 1\n\n' > /tmp/gate.py; for i in $(seq 1 40); do echo "gate_$i = $i" >> /tmp/gate.py; done
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/gate.py /sdcard/Documents/kpproj/gate.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/gate.py >/dev/null 2>&1
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts o$try >/dev/null 2>&1; grep -q 'gate\.py' "$OUT/o$try.xml" && break
done
tapt t '^ *gate\.py$'; sleep 4
adb shell input tap 1200 400; sleep 1; txt "x"; ctrl s; sleep 2; SG=$(status e1)
frame W05-file-edit W05 "gate.py opens from the tree, a keystroke reaches the editor and Ctrl+S saves it (status '$SG')"
adb shell input keycombination $CTRL 73; sleep 2; frame W06-split W06 "Ctrl+backslash splits into two panes that both draw the file, with a status line in the focused pane"
adb shell input keycombination $CTRL 73; sleep 1
adb shell input keycombination $CTRL 55; sleep 2; frame W07-settings W07 "Settings opens over the window and every section (Appearance, Editor, ...) is readable"
raw th-before
calt t; sleep 2; frame W08-theme W08 "a theme change repaints the editor AND the settings page, not just the editor"
raw th-after; TMOVED=$(diffraw th-before th-after)
res W08-THEME-PIXELS "the theme change must alter pixels on screen ($TMOVED of sampled pixels, expect > 0.02); the frame shows whether the settings page changed with it" $(python3 -c "print(1 if float('$TMOVED')>0.02 else 0)") "th-before.raw th-after.raw W08-theme.png"
key esc; sleep 1
ctrl w; sleep 2; adb shell input tap 1200 400; sleep 1; SJ=$(texts w9a | grep -c 'settings.json'); GP=$(texts w9b | grep -c 'gate.py')
res W09-ACTIVE-GATEPY "the fling runs on gate.py: the settings.json tab is closed (nodes $SJ, expect 0) and gate.py is open (nodes $GP, expect 1+); W07 opens settings.json as a tab, Esc leaves it open by design" $([ "$SJ" = 0 ] && [ "$GP" -ge 1 ] && echo 1 || echo 0) "w9a.xml w9b.xml"
raw fl-before
adb shell input swipe 1200 800 1200 200 80; sleep 0.3; raw fl-just; sleep 3; raw fl-settled
MOVED=$(diffraw fl-before fl-just); BACK=$(diffraw fl-just fl-settled)
frame W09-fling W09 "after a fast fling the view stays where it landed, no rebound and no overscroll snap-back"
res W09-FLING-NOREBOARD "a fast fling moves the view ($MOVED, expect > 0.02) and 3 s later it has not moved back ($BACK, expect <= 0.002)" $(python3 -c "print(1 if float('$MOVED')>0.02 and float('$BACK')<=0.002 else 0)") "fl-before.raw fl-just.raw fl-settled.raw W09-fling.png"
printf 'PS1=%s\n' "'\$(echo T >> /sdcard/Documents/kpproj/ticks)\$ '" > /tmp/ps1.sh
adb push /tmp/ps1.sh /sdcard/Documents/kpproj/ps1.sh >/dev/null; adb shell rm -f /sdcard/Documents/kpproj/ticks
ctrl j; sleep 6; line ". /sdcard/Documents/kpproj/ps1.sh"; sleep 2; line "echo READY > /sdcard/Documents/kpproj/ready"; sleep 3
T0=$(adb shell cat /sdcard/Documents/kpproj/ticks 2>/dev/null | wc -l)
adb shell input tap 1200 700; sleep 2; U1=$(imeup && echo up || echo down)
frame W10-terminal-ime W10 "the terminal with the keyboard up: prompt and output readable, nothing clipped by the keyboard"
adb shell input keyevent 4; sleep 2; U2=$(imeup && echo up || echo down); sleep 2
T1=$(adb shell cat /sdcard/Documents/kpproj/ticks 2>/dev/null | wc -l)
res W10-PTY-NONEWLINE "keyboard shows ($U1) and hides ($U2) and the shell receives no newline: prompt ticks $T0 -> $T1, expect equal" $([ "$U1" = up ] && [ "$U2" = down ] && [ "$T0" = "$T1" ] && echo 1 || echo 0) "W10-terminal-ime.png ticks"
tapt cterm '^Close terminal$'; sleep 1; adb shell input tap 1200 400; sleep 1; TM=$(texts w11a | grep -c 'Terminal 1/1')
res W11-TERMINAL-CLOSED "the terminal panel is closed and focus is in the editor before the find bar is opened (terminal header nodes $TM, expect 0); with the terminal focused Ctrl+F belongs to the shell" $([ "$TM" = 0 ] && echo 1 || echo 0) "w11a.xml"
ctrl f; sleep 2; txt "gate"; sleep 1; texts f1 >/dev/null; FQ=$(grep -c 'gate' "$OUT/f1.xml"); frame W11-find W11 "the find bar takes 'gate', highlights the match and the match count is right (field nodes $FQ)"
key esc; sleep 1
adb shell input tap 1200 400; sleep 1; ST=$(status w12a); TM2=$(texts w12b | grep -c 'Terminal 1/1')
res W12-EDITOR-FOCUS "the Arabic line goes to the gate.py editor: status '$ST' present, terminal header nodes $TM2 (expect 0)" $([ -n "$ST" ] && [ "$TM2" = 0 ] && echo 1 || echo 0) "w12a.xml w12b.xml"
# Arabic goes into the file opened in W05: an untitled tab would need a SAF save dialog, so the saved file is the signal.
adb shell input keycombination $CTRL 123; sleep 1; key enter; txt "مرحبا"; sleep 1; SA=$(status a2)
frame W12-arabic W12 "an Arabic line renders right to left, joined and unclipped, with the caret after the last letter (status '$SA')"
ctrl s; sleep 3; adb exec-out cat /sdcard/Documents/kpproj/gate.py > "$OUT/dev-gate.py" 2>/dev/null
AR=$(grep -c 'مرحبا' "$OUT/dev-gate.py" 2>/dev/null)
res W12-ARABIC-SAVED "the Arabic line typed in the editor is saved intact (device copy of gate.py holds the Arabic word: $AR match, expect 1)" $([ "${AR:-0}" -ge 1 ] && echo 1 || echo 0) "dev-gate.py W12-arabic.png"

if [ -z "$GATE_WALK_ONLY" ]; then
if [ -f "$(dirname "$0")/gap_rows.sh" ]; then
  bash "$(dirname "$0")/gap_rows.sh" "$APK" "$OUT/gap" > "$OUT/gap.log" 2>&1; GRC=$?
  GF=$(grep -c '| FAIL |' "$OUT/gap/results.md" 2>/dev/null); GP=$(grep -c '| PASS |' "$OUT/gap/results.md" 2>/dev/null); GM=$(grep -c '| MANUAL |' "$OUT/gap/results.md" 2>/dev/null)
  res W13-GAP-ROWS "the five real-device findings (Welcome close, settings full screen, theme app-wide, fling rebound, terminal IME newline, split on a non-text tab) all pass: gap_rows exit $GRC, $GP PASS / $GM MANUAL / $GF FAIL" $([ "${GF:-1}" = 0 ] && echo 1 || echo 0) "gap/results.md gap.log"
else
  res W13-GAP-ROWS "gap_rows.sh must sit beside gate_walk.sh; it was not found" 0 "missing gap_rows.sh"
fi

SCRIPTS=${GATE_SCRIPTS:-"qa_touch.sh bracket_rows.sh bar_clipboard_rows.sh pal_rail_rows.sh merged_flip_rows.sh pty_rows.sh arabic_ime_rows.sh tablet_rows.sh"}
REGRC=0; REGSUM=""
for s in $SCRIPTS; do
  [ -f "$(dirname "$0")/$s" ] || { REGSUM="$REGSUM $s:MISSING"; REGRC=1; continue; }
  bash "$(dirname "$0")/$s" "$APK" "$OUT/reg-${s%.sh}" > "$OUT/reg-${s%.sh}.log" 2>&1; rc=$?
  P=$(grep -c '| PASS |' "$OUT/reg-${s%.sh}/results.md" 2>/dev/null); F=$(grep -c '| FAIL |' "$OUT/reg-${s%.sh}/results.md" 2>/dev/null)
  REGSUM="$REGSUM ${s%.sh}:${P:-0}/${F:-0}"
  [ "$rc" = 0 ] || REGRC=1
done
res W14-REGRESSION "every prior feature's row script runs on this same build and none reports a FAIL (PASS/FAIL per script:$REGSUM)" $([ "$REGRC" = 0 ] && echo 1 || echo 0) "reg-*/results.md reg-*.log"
else
  echo "gate_walk: GATE_WALK_ONLY set, gap_rows (W13) and the regression scripts (W14) run as separate parallel jobs; the aggregator job computes W13/W14" >> "$OUT/frames.txt.note"
fi

P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
FR=$(wc -l < "$OUT/frames.txt" | tr -d ' ')
echo "gate_walk: $((P+M+F)) rows, $P PASS / $M MANUAL / $F FAIL, $FR frames" | tee -a "$OUT/results.md"
echo "gate_walk: frames are in $OUT (listed in frames.txt); the MANUAL rows are the walk steps his eye confirms"
kill $LCPID 2>/dev/null
[ "$F" -eq 0 ]
