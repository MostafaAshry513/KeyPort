#!/usr/bin/env bash
# KeyPort ime-restore2 stack gate: Settings close restores the IME (editor and terminal), completion popup after Settings, KPINSET-IME, accept guards.
# Usage: stack_restore_rows.sh app-debug.apk outdir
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
tapt t '^ *sp.py$'; sleep 3; want_close
# accept_settings_popup: ACCEPT-SETTINGS-POPUP gate for the Settings-kills-completion fix.
# After a Settings visit the completion popup must still appear AND the keyboard restore must still work.
# Asserted by an actual commit (Enter -> A.mro/A.one line, caret Col 6), frames as secondary evidence.
imeup() { adb shell dumpsys input_method | grep -q 'mInputShown=true'; }
type_dot() { adb shell input keycombination $CTRL 123; sleep 1; key enter; adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }

# stack_restore_rows: the gate that counts for kp-ime-restore2 on the STACK (flip + ime-restore2), QA 2026-12-03.
# ASP warmup; Settings with the IME up -> Esc -> A. popup within 10 s MID-FILE and at EOF (keyboard restored);
# ASP with the IME down (stays down); KPINSET-IME before/(a)/(b)/(c) with restore-on-close ASSERTED;
# the Esc/Tab accept guards once. Commits asserted by caret Col 6; frames are QA's visual proof.
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
is_land() { adb exec-out screencap -p > /tmp/kpwh.png 2>/dev/null; file /tmp/kpwh.png | grep -oE '[0-9]+ x [0-9]+' | awk -F' x ' '{exit !($1>$2)}'; }
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 2
  for i in $(seq 1 5); do is_land && return 0; sleep 2; done
  adb emu rotate; sleep 4; is_land && return 0; adb emu rotate; sleep 5; is_land; }
port() { adb shell settings put system user_rotation 0; sleep 2
  for i in $(seq 1 5); do is_land || return 0; sleep 2; done
  adb emu rotate; sleep 4; is_land && return 1 || return 0; }
adot()  { adb shell input keycombination $SHIFT 29; sleep 0.6; adb shell input keyevent 56; }

imeup_wait() { for i in 1 2 3 4 5 6; do imeup && { echo yes; return; }; sleep 1; done; echo no; }
# ASP-WARMUP: control - EOF popup+commit before any Settings visit
type_dot; sleep 8; shot asp-warmup-before
adb shell input keyevent 66; sleep 1.2; shot asp-warmup-after; LA=$(status awa)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
res ASP-WARMUP "control: A. -> wait -> Enter commits the first member (status '$LA', expect Col 6)" $(echo "$LA" | grep -q 'Col 6' && echo 1 || echo 0) "see asp-warmup-before.png asp-warmup-after.png"

# ACCEPT-SETTINGS-POPUP-IMEUP: keyboard UP -> Settings -> Esc: keyboard RESTORED (the ime-restore2 fix) AND
# the A. popup appears at EOF within 10 s and Enter commits (the flip keeps it alive at EOF with the IME up).
adb shell input tap 400 600; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3; IME1=$(imeup && echo yes || echo no)
type_dot; sleep 8; shot asp-imeup-before
adb shell input keyevent 66; sleep 1.2; shot asp-imeup-after; LA=$(status aia)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
res ACCEPT-SETTINGS-POPUP-IMEUP "IME up ($IME0) -> Settings -> Esc: keyboard restored ($IME1, expect yes) AND A. popup at EOF within 10 s, Enter commits (status '$LA', expect Col 6)" $([ "$IME0" = yes ] && [ "$IME1" = yes ] && echo "$LA" | grep -q 'Col 6' && echo 1 || echo 0) "see asp-imeup-before.png asp-imeup-after.png"

# ACCEPT-SETTINGS-POPUP-IMEUP-MID: keyboard UP -> Settings -> Esc: restored, then MID-FILE (room below):
# the A. popup appears within 10 s and Enter commits a member on the clean inserted line.
adb shell input tap 400 600; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 3; adb shell input keyevent 111; sleep 3; IME1=$(imeup && echo yes || echo no)
goto 15; sleep 1; adb shell input keyevent 123; sleep 0.6; key enter; adot; sleep 8; shot asp-mid-before; LB=$(stlnr amb)
adb shell input keyevent 66; sleep 1.2; shot asp-mid-after; LA=$(status ama)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
res ACCEPT-SETTINGS-POPUP-IMEUP-MID "IME up ($IME0) -> Settings -> Esc: restored ($IME1, expect yes) AND mid-file A. popup within 10 s (asp-mid-before.png), Enter commits on the new line (status '$LA', expect Ln $LB, Col 6)" $([ "$IME0" = yes ] && [ "$IME1" = yes ] && [ -n "$LB" ] && echo "$LA" | grep -q "Ln $LB, Col 6" && echo 1 || echo 0) "see asp-mid-before.png asp-mid-after.png"

# ACCEPT-SETTINGS-POPUP-IMEDOWN: keyboard DOWN -> Settings -> Esc: stays down AND the popup still appears at EOF.
adb shell input keyevent 4; sleep 2; IME0=$(imeup && echo yes || echo no)
palcmd "Settings: Open Settings"; sleep 1; IMEP=$(imeup && echo yes || echo no); sleep 2; adb shell input keyevent 111; sleep 1; IME1=$(imeup_wait)
type_dot; sleep 8; shot asp-imedown-before
adb shell input keyevent 66; sleep 1.2; shot asp-imedown-after; LA=$(status ada)
adb shell input keyevent 111; sleep 1; ctrl s; sleep 3
res ACCEPT-SETTINGS-POPUP-IMEDOWN "IME down ($IME0) -> Settings -> Esc: keyboard stays down ($IME1, expect no; probe while Settings is open: $IMEP, yes would mean the palette path raised it) AND A. popup appears, Enter commits (status '$LA', expect Col 6)" $([ "$IME0" = no ] && [ "$IME1" = no ] && echo "$LA" | grep -q 'Col 6' && echo 1 || echo 0) "see asp-imedown-before.png asp-imedown-after.png"

# KPINSET-IME (batch4 block, restore ASSERTED on the stack): (a) IME up in landscape, Settings from the palette:
# panel full, keyboard hidden by design; (b) Esc closes: caret/focus restored AND the keyboard comes back
# (ime-restore2: it was up when the panel opened); (c) portrait with Settings open: panel still full.
land; sleep 2
adb shell input tap 900 300; sleep 2; adb shell input tap 900 300; sleep 2.5
IME1=$(imeup && echo yes || echo no); shot kpinset-ime-before
palcmd "Settings: Open Settings"; sleep 3
texts kis >/dev/null; SETA=$(grep -c 'Close settings' $OUT/kis.xml); IME2=$(imeup && echo yes || echo no)
is_land && ROTA=landscape || ROTA=portrait; shot kpinset-ime-settings                                                    # (a)
port; sleep 3; texts kisp >/dev/null; SETC=$(grep -c 'Close settings' $OUT/kisp.xml); shot kpinset-ime-port             # (c)
adb shell input keyevent 111; sleep 3                                        # Esc closes Settings while portrait
STP=$(status kb2p); shot kpinset-ime-port-after
IMEC=$(imeup && echo yes || echo no)                                         # restore on close, portrait
land; sleep 3
STB=$(status kb2x); IME3=$(imeup && echo yes || echo no); shot kpinset-ime-after   # (b) STB recorded-only
res KPINSET-IME "(a) IME up in the editor in landscape (rotation $ROTA, before: $IME1, expect yes), Settings from the palette: panel full (Close settings node: $SETA), keyboard hidden by design ($IME2); (b) Esc: caret and editor focus restored (portrait status '$STP'; landscape status '$STB' recorded-only), RESTORE ON CLOSE asserted: IME after close portrait=$IMEC landscape=$IME3 (expect yes - it was up when Settings opened, ime-restore2); (c) portrait with Settings open: panel still full (Close settings node: $SETC)" $([ "$IME1" = yes ] && [ "$SETA" -ge 1 ] && [ -n "$STP" ] && [ "$SETC" -ge 1 ] && { [ "$IMEC" = yes ] || [ "$IME3" = yes ]; } && echo 1 || echo 0) "kis.xml kisp.xml kb2p.xml kb2x.xml (IME probes and panel nodes; the frames are judged in KPINSET-IME-VIS)"
# KPINSET-IME-VIS: the frame half of KPINSET-IME. Split out so the hard row above keeps a PASS that only its
# probes earned and the picture judgement shows up as MANUAL instead of riding inside that PASS.
resm KPINSET-IME-VIS "(a) kpinset-ime-before.png: editor with the IME up in landscape; (b) kpinset-ime-after.png: no stale blank band left where the keyboard was, and kpinset-ime-port-after.png still draws sp.py; (c) kpinset-ime-settings.png / kpinset-ime-port.png: the Settings panel is full and the editor stays visible beside it (judged)" 1 "see kpinset-ime-before.png kpinset-ime-settings.png kpinset-ime-port.png kpinset-ime-port-after.png kpinset-ime-after.png"
port; sleep 2

# ASP-ESC-GUARD: the Esc accept-guard once on the stack: A. -> wait -> Esc closes the popup, the A. line
# untouched, caret unchanged (Col 3); Enter after is a plain newline.
adb shell input tap 400 600; sleep 2
type_dot; sleep 8; shot guardesc-before; LB=$(stlnr geb)
adb shell input keyevent 111; sleep 1; SM=$(status gem)
adb shell input keyevent 66; sleep 1.2; LA=$(status gea)
res ASP-ESC-GUARD "A. -> wait -> Esc: popup closed, A. line untouched, caret unchanged (status '$SM', expect Ln $LB, Col 3) -> Enter: plain newline (status '$LA', expect Ln $((LB+1)), Col 1)" $(echo "$SM" | grep -q "Ln $LB, Col 3" && echo "$LA" | grep -q "Ln $((LB+1)), Col 1" && echo 1 || echo 0) "see guardesc-before.png"

# ASP-TAB-GUARD: the Tab accept-guard once on the stack: A.zz (no matches) -> Tab inserts indent, commits nothing.
type_dot; key z; key z; sleep 4; shot guardtab-before; LB=$(stlnr gtb)
adb shell input keyevent 61; sleep 1.2; shot guardtab-after; LA=$(status gta)
res ASP-TAB-GUARD "A.zz -> wait -> Tab: inserts indent, commits nothing (status '$LA', expect Ln $LB, Col 6-12), the A.zz line keeps its zz" $(echo "$LA" | grep -qE "Ln $LB, Col ([6-9]|1[0-2])" && echo 1 || echo 0) "see guardtab-before.png guardtab-after.png"

# ASP-FILE: the saved file proves the four commits landed (WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)
ctrl s; sleep 3
PYN1=$(adb shell grep -c '^A\.mro$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true); PYN2=$(adb shell grep -c '^A\.one$' /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true); PYN=$(( ${PYN1:-0} + ${PYN2:-0} ))
res ASP-FILE "saved sp.py holds one A.mro|A.one line per commit (lines=$PYN, expect 4: WARMUP + IMEUP-EOF + IMEUP-MID + IMEDOWN)" $([ "$PYN" = 4 ] && echo 1 || echo 0) "tail of sp.py"

# SETTINGS-IME-TERM (QA pre-review of ime-restore2): the TERMINAL owns focus with the IME up -> Settings -> Esc:
# the keyboard is restored to the TERMINAL, so typing lands in it and NOT in the open file.
ST0=$(stlnr tia0)                                                       # editor status BEFORE the terminal opens (the terminal panel hides the status bar)
adb shell input keycombination $CTRL 68; sleep 3                       # Ctrl+` opens/focuses the terminal
adb shell input tap 400 1300; sleep 2; IMT0=$(imeup_wait); shot term-ime-before
adb shell input tap 60 915; sleep 3; texts tis >/dev/null; TSET=$(grep -c 'Close settings' $OUT/tis.xml); shot term-ime-settings   # rail Settings icon: the palette shortcut is swallowed by the terminal (run 47205749504 typed the command into the shell)
adb shell input keyevent 111; sleep 1; IMT1=$(imeup_wait)
txt "zqx"; sleep 1.5; shot term-ime-after
adb shell input keycombination $CTRL 68; sleep 2                       # back to the editor
ST1=$(stlnr tia1)
adb shell input tap 400 600; sleep 1; ctrl s; sleep 3
ZQ=$(adb shell grep -c zqx /sdcard/Documents/kpproj/sp.py 2>/dev/null | tr -d '\r' || true)
res SETTINGS-IME-TERM "terminal focused, IME up ($IMT0, expect yes) -> Settings opened (Close settings nodes: $TSET, expect 1+) -> Esc: keyboard restored ($IMT1, expect yes); typed zqx: editor status unchanged ('$ST0' -> '$ST1', expect equal and non-empty), saved-file zqx lines=${ZQ:-0} (expect 0)" $([ "$IMT0" = yes ] && [ "$IMT1" = yes ] && [ "${TSET:-0}" -ge 1 ] && [ -n "$ST0" ] && [ "$ST0" = "$ST1" ] && [ "${ZQ:-0}" = 0 ] && echo 1 || echo 0) "see term-ime-before.png term-ime-after.png (the frame is judged in SETTINGS-IME-TERM-VIS)"
# SETTINGS-IME-TERM-VIS: the frame half of SETTINGS-IME-TERM (the zqx echo is a picture, not a read).
resm SETTINGS-IME-TERM-VIS "frame term-ime-after.png: the typed zqx is echoed in the TERMINAL and the terminal is the focused pane, the editor is unchanged (judged)" 1 "term-ime-after.png"

# PAL-RAIL-SETTINGS (kp-pal-rail-settings): a palette open -> tap the rail Settings icon -> the Settings panel opens
# AND the palette is gone. A palette left open behind Settings strands itself on the next Esc (Esc closes Settings,
# focus returns to the palette, and the keyboard that belonged to the pane is gone).
adb shell input tap 400 600; sleep 2                                          # editor focus
adb shell input keycombination $CTRL $SHIFT ${K[p]}; sleep 2                  # COMMANDS palette
texts prs0 >/dev/null; PRS0=$(grep -c 'File: Save' $OUT/prs0.xml)             # palette rows present
adb shell input tap 60 915; sleep 3; shot pal-rail-settings                    # rail Settings icon
texts prs1 >/dev/null; SETP=$(grep -c 'Close settings' $OUT/prs1.xml); PALP=$(grep -c 'File: Save' $OUT/prs1.xml)
adb shell input keyevent 111; sleep 2; LA=$(status prsa)
res PAL-RAIL-SETTINGS "COMMANDS palette open (palette rows: $PRS0, expect 1+) -> rail Settings: Settings panel opens (Close settings nodes: $SETP, expect 1+) and the palette is gone (palette rows: $PALP, expect 0) -> Esc: editor responds (status '$LA', expect a Ln/Col read)" $([ "${PRS0:-0}" -ge 1 ] && [ "${SETP:-0}" -ge 1 ] && [ "${PALP:-0}" = 0 ] && echo "$LA" | grep -q 'Ln ' && echo 1 || echo 0) "see pal-rail-settings.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
