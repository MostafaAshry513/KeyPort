#!/usr/bin/env bash
# KeyPort Arabic rows (kp-arabic-ime). Usage: arabic_ime_rows.sh app-debug.apk outdir
# EVERY row here is labelled NOT THE SOFT-KEYBOARD PATH except AR-SOFTKEY-HAND, which is the MANUAL row for
# the real device hand test. The runner has no Arabic keyboard layout (only Gboard, no Arabic subtype enabled)
# and adb cannot inject non-ASCII, so no device row may claim the soft keyboard produced the text.

APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# QA: leave the runner's geometry as we found it, on exit as well as at the end of the run, so a later script
# never inherits 2400x1080.
ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r')
resetwm() { adb shell wm size reset >/dev/null 2>&1; adb shell wm density reset >/dev/null 2>&1; }
trap 'resetwm' EXIT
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
layline() { adb logcat -d -s KeyPort:W 2>/dev/null | grep -o 'layout w=.*' | tail -1; }   # the app's own geometry line
rotstate() { echo "wm=$(adb shell wm size | tr -d '\r') dens=$(adb shell wm density | tr -d '\r') rotation=$(adb shell settings get system user_rotation | tr -d '\r') ime=$(imeup && echo up || echo down) layout=[$(layline)]"; }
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

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear
for try in 1 2 3; do
  cshift o; sleep 5; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'kpproj' "$OUT/openchk.xml" && break
done
tapt t '^ *sp.py$'; sleep 4

# ---- Arabic, NOT THE SOFT-KEYBOARD PATH -------------------------------------------------------------------
# The fixture's Arabic line is written above by the preamble; find its number in the file that was pushed.
ARLN=$(grep -n 'مرحبا' /tmp/sp.py | head -1 | cut -d: -f1)
ARDEV=$(adb shell grep -c 'مرحبا' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
ARST=$(status ar0); ARC=$(texts ar0 | wc -l)
res AR-FIXTURE "NOT THE SOFT-KEYBOARD PATH: the fixture is open (editor status '$ARST', nodes $ARC), the device copy of sp.py carries the Arabic line ($ARDEV matches, expect >=1) and the line sits at $ARLN in the pushed file; a missing status line or a device grep of 0 is a FAIL" $([ -n "$ARST" ] && [ "${ARC:-0}" -ge 1 ] && [ "${ARDEV:-0}" -ge 1 ] && [ -n "$ARLN" ] && echo 1 || echo 0) "editor status bar and a device grep of the pushed file"

# ---- landscape geometry -----------------------------------------------------------------------------------
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
goto $ARLN; sleep 1; shot ar-caret-before; C0=$(status arc0); RS1=$(rotstate)
adb shell input keyevent 22; sleep 0.6; C1=$(status arc1)      # Right
adb shell input keyevent 22; sleep 0.6; C2=$(status arc2)      # Right
adb shell input keyevent 21; sleep 0.6; C3=$(status arc3)      # Left
adb shell input text "x" >/dev/null 2>&1; sleep 1; ctrl s; sleep 2
ARX=$(adb shell grep -c 'مxرحبا' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
res AR-CARET-LAND "NOT THE SOFT-KEYBOARD PATH (the Arabic comes from the fixture, not from a keyboard). Geometry read from the app itself before the row ($RS1; land=1 required, so a portrait run cannot pass as landscape): this row asserts the LOGICAL caret move the app implements - Right takes the next text offset, so Col rises even though the glyphs sit right to left on screen, and a visual move would drop Col instead. Landscape, caret at the start of the Arabic line ('$C0') -> Right then Right move Col by exactly one letter each ('$C1', '$C2') -> Left returns it ('$C3') -> a typed Latin x lands AT the caret, so the saved line reads 'مxرحبا' (device matches $ARX, expect 1; an end-of-line insert leaves the line unchanged)" $(echo "$RS1" | grep -q 'land=1' && echo "$C0" | grep -q 'Col 1$' && echo "$C1" | grep -q 'Col 2$' && echo "$C2" | grep -q 'Col 3$' && echo "$C3" | grep -q 'Col 2$' && [ "${ARX:-0}" -ge 1 ] && echo 1 || echo 0) "editor status bar and a device grep of the saved file"
adb shell input keycombination $CTRL 54; sleep 1                            # undo the typed x
ctrl s; sleep 2

# ---- one Backspace removes exactly one Arabic letter ------------------------------------------------------
goto $ARLN; sleep 1
for i in 1 2 3 4 5; do adb shell input keyevent 22; sleep 0.3; done        # to the end of the five letters
B0=$(status arb0); RS2=$(rotstate)
adb shell input keyevent 67; sleep 1; ctrl s; sleep 2
B1=$(status arb1); BD1=$(adb shell grep -c '^مرحب بكم\|^مرحب ' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
adb shell input keyevent 67; sleep 1; ctrl s; sleep 2
B2=$(status arb2); BD2=$(adb shell grep -c '^مرح ' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
adb shell input keycombination $CTRL 54; sleep 1; adb shell input keycombination $CTRL 54; sleep 1; ctrl s; sleep 2
BD3=$(adb shell grep -c '^مرحبا بكم' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
res AR-BACKSPACE-LAND "NOT THE SOFT-KEYBOARD PATH. Geometry read from the app itself before the row ($RS2; land=1 required): landscape, caret after the last letter ('$B0') -> one Backspace drops Col by exactly one and the saved line starts 'مرحب' ($BD1 expect >=1) -> a second leaves 'مرح' ($BD2 expect >=1) -> two undos restore 'مرحبا بكم' ($BD3 expect >=1). A jump of two columns, or a half-deleted letter, fails the row" $(echo "$RS2" | grep -q 'land=1' && echo "$B0" | grep -q 'Col 6$' && echo "$B1" | grep -q 'Col 5$' && echo "$B2" | grep -q 'Col 4$' && [ "${BD1:-0}" -ge 1 ] && [ "${BD2:-0}" -ge 1 ] && [ "${BD3:-0}" -ge 1 ] && echo 1 || echo 0) "editor status bar and device greps of the saved file"

# ---- the Arabic line survives a save byte for byte --------------------------------------------------------
ctrl s; sleep 3
ARS=$(adb shell grep -c '^مرحبا بكم في كيبورت' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r')
arun=$(grep -c '^مرحبا بكم في كيبورت' /tmp/sp.py)
res AR-SAVE-ARABIC "NOT THE SOFT-KEYBOARD PATH: after Ctrl+S the device file still holds the Arabic line exactly as the fixture wrote it (device matches $ARS, fixture $arun, expect equal and >=1); a line that lost a letter or came back reordered is a FAIL" $([ "${ARS:-0}" -ge 1 ] && [ "$ARS" = "$arun" ] && echo 1 || echo 0) "device grep of the saved file against the pushed fixture"

shot ar-land
resm AR-LAND-VIS "NOT THE SOFT-KEYBOARD PATH (frame only): ar-land.png, judged - the Arabic line renders right to left with the caret after the last letter, nothing clipped at the keyboard edge, the status bar readable" 1 "ar-land.png (REQUIRED)"
resm AR-SOFTKEY-HAND "THE SOFT-KEYBOARD PATH, HIS HAND TEST: Arabic typed on his own device's soft keyboard in landscape and in portrait - the letters land, the caret follows them, one Backspace removes one letter. This row cannot be asserted on the runner: it has only Gboard with no Arabic subtype enabled and adb cannot inject non-ASCII, so the row records his verdict and is the only row that claims the soft keyboard" 1 "hand test, no artifact"
resetwm; echo "geometry reset: $(adb shell wm size | tr -d '\r') $(adb shell wm density | tr -d '\r')"
