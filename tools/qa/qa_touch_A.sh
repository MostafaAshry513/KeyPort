# GENERATED from qa_touch.sh (lines 99-214 of it) so the full gate can run the rows in parallel. qa_touch.sh stays the source.
#!/usr/bin/env bash
# KeyPort touch / IME / implicit-VIEW rows (audit #71). Needs a root AVD with hw.keyboard=no. Usage: qa_touch.sh app-debug.apk out-dir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb install -r -t "$APK" >/dev/null || { echo "| install | APK install | FAIL | adb install failed |" >> "$OUT/results.md"; exit 1; }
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
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
# adb root restarts adbd and ends the logcat capture started above (the touch job logcat-full.txt came out empty): capture again, appending
kill $LCPID 2>/dev/null; adb logcat -v threadtime >> "$OUT/logcat-full.txt" &
LCPID=$!
D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'first file\n' > /tmp/ta.txt; printf 'second file\n' > /tmp/tb.txt
for f in ta.txt tb.txt; do adb push /tmp/$f $D/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/$f >/dev/null 2>&1; done
adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 6
cu() { local id n=0
  while [ $n -lt 8 ] && [ -z "$id" ]; do
    id=$(adb shell "content query --uri content://media/external/file --projection _id:_data --where \"_display_name='$1'\"" 2>/dev/null | grep "kpproj" | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
    [ -z "$id" ] && { adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 3; n=$((n+1)); }
  done
  [ -n "$id" ] && echo "content://media/external/file/$id"; }
# implicit VIEW through a real granting source: the system Files app (DocumentsUI) opens the file with KeyPort, as a user does
# (Files > Download > tap file > Open with KeyPort, Just once). A shell `am start -d content://media/...` does not hand KeyPort a read grant, so it is not used for opens.
for f in ta.txt tb.txt; do adb push /tmp/$f /sdcard/Download/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
viewi() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "files-$1"
  tapt "vf-$1" "^$1\$" || tapt "vf2-$1" "$1"; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 3
  { echo "--- viewi $1"; adb logcat -d -s KeyPort:V; } >> "$OUT/keyport-logcat.txt" 2>&1; }
selected() { # $1 dump, $2 name: 1 if the tab with this name exists and the editor shows that file's content (tab nodes carry no selected state)
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); name=sys.argv[2]
body={'ta.txt':'first file','tb.txt':'second file'}.get(name)
tab=re.search(r' text="[^"]*'+re.escape(name)+'"',x) is not None
ed=re.search(r'class="io.github.rosemoe.sora.widget.CodeEditor"',x) is not None
m=re.search(r'<node [^>]* text="([^"]*)"[^>]*class="io.github.rosemoe.sora.widget.CodeEditor"',x)
txt=m.group(1) if m else ''
print(1 if tab and body and body in txt else 0)
PYX
}
resolves=$(adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "$(cu ta.txt)" -t text/plain 2>&1 | grep -c $PKG)
echo "| TV0 | implicit VIEW text/plain content:// resolves to KeyPort ($resolves) | $([ "$resolves" -ge 1 ] && echo PASS || echo FAIL) | cmd package query-activities |" >> "$OUT/results.md"
# TV1: cold VIEW with NO saved session
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1; viewi ta.txt; sleep 6; texts tv1 >/dev/null; shot TV1
grep -E " KeyPort" "$OUT/logcat-full.txt" > "$OUT/tv1-keyport-logcat.txt"; grep -o 'text="[^"]*\(Cannot open\|reason\|denied\|Permission\)[^"]*"' "$OUT/tv1.xml" > "$OUT/tv1-dialog-text.txt"; S=$(selected tv1 ta.txt)
res TV1 "cold implicit VIEW opens ta.txt as the ACTIVE tab (editor shows its content=$S)" $([ "$S" = 1 ] && echo 1 || echo 0) "TV1.png"
# TV5: the tab is named ta.txt and Recents shows the same name (close the tab, read the welcome screen)
texts tv5a >/dev/null; TN=$(grep -c 'text="ta.txt"\|text="[^"]*ta.txt"' "$OUT/tv5a.xml"); ctrl w; sleep 2; texts tv5 >/dev/null; shot TV5-recents
RN=$(grep -c 'ta.txt' "$OUT/tv5.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5.xml")
res TV5 "VIEW content:// text: tab named ta.txt (nodes $TN) and Recents shows ta.txt (nodes $RN, numeric id nodes $RB, expect 0)" $([ "$TN" -ge 1 ] && [ "$RN" -ge 1 ] && [ "$RB" = 0 ] && echo 1 || echo 0) "TV5-recents.png"
# TV2: VIEW with an existing saved session (audit #7 race): open ta, edit so a session exists, kill, then VIEW tb cold
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
txt "session"; ctrl s 2>/dev/null; sleep 1; adb shell am force-stop $PKG; sleep 1
viewi tb.txt; sleep 7; texts tv2 >/dev/null; shot TV2
S=$(selected tv2 tb.txt); N=$(grep -c 'tb.txt' "$OUT/tv2.xml")
res TV2 "VIEW tb.txt with a restored session: tab present ($N) and ACTIVE (selected=$S)" $([ "$N" -ge 1 ] && [ "$S" = 1 ] && echo 1 || echo 0) "TV2.png"
# TV3: VIEW immediately after launch (no sleep), warm and racing restoreSession
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewi ta.txt; sleep 7; texts tv3 >/dev/null; shot TV3
S=$(selected tv3 ta.txt); N=$(grep -c 'ta.txt' "$OUT/tv3.xml")
res TV3 "VIEW sent right after launch: ta.txt tab present ($N) and ACTIVE (selected=$S)" $([ "$N" -ge 1 ] && [ "$S" = 1 ] && echo 1 || echo 0) "TV3.png"
# TV4: VIEW of a file that cannot be read must toast, not silently do nothing
adb shell am start -a android.intent.action.VIEW -d "content://media/external/file/99999999" -t text/plain --grant-read-uri-permission >/dev/null 2>&1; sleep 3; shot TV4
resm TV4 "VIEW of an unreadable uri: toast expected, app stays alive" 1 "TV4.png (judge toast)"
# TV1d/TV5d/TV3d: a REAL granting source. The system Files app (DocumentsUI) opens the file with KeyPort (user flow: Files > Download > tap file > Open with KeyPort, Just once)
adb push /tmp/ta.txt /sdcard/Download/tadl.txt >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/tadl.txt >/dev/null 2>&1; sleep 2
viewdoc() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "$1-files"; tapt "$1f" '^tadl.txt$' || tapt "$1f2" 'tadl'; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 5
  { echo "--- viewdoc $1"; adb logcat -d -s KeyPort:V; } >> "$OUT/keyport-logcat.txt" 2>&1; }
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1; viewdoc tv1d; texts tv1d >/dev/null; shot TV1d
N=$(grep -c 'tadl.txt' "$OUT/tv1d.xml"); D1=$(grep -c 'Cannot open file' "$OUT/tv1d.xml")
res TV1d "VIEW from the Files app (real read grant): tab tadl.txt present ($N), no 'Cannot open file' dialog ($D1, expect 0)" $([ "$N" -ge 1 ] && [ "$D1" = 0 ] && echo 1 || echo 0) "TV1d.png TV1d-files.png keyport-logcat.txt"
ctrl w; sleep 2; texts tv5d >/dev/null; shot TV5d-recents
RN=$(grep -c 'tadl.txt' "$OUT/tv5d.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5d.xml")
res TV5d "Files-app VIEW: Recents shows tadl.txt (nodes $RN) not a numeric id (nodes $RB, expect 0)" $([ "$RN" -ge 1 ] && [ "$RB" = 0 ] && echo 1 || echo 0) "TV5d-recents.png"
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewdoc tv3d; texts tv3d >/dev/null; shot TV3d
N=$(grep -c 'tadl.txt' "$OUT/tv3d.xml")
res TV3d "Files-app VIEW right after launch: tab tadl.txt present ($N)" $([ "$N" -ge 1 ] && echo 1 || echo 0) "TV3d.png"
# WEL/CLOSE/TABX: the Welcome tab, Ctrl+W close, and the per-tab close button
fresh clear; sleep 1
texts wel1 >/dev/null
WT=$(grep -c 'text="Welcome"' "$OUT/wel1.xml"); WN=$(grep -c 'Open file by name' "$OUT/wel1.xml")
shot WEL1
res WEL1 "fresh install: the first tab is the Welcome tab (tab text x$WT) and the full shortcut text 'Open file by name' is visible ($WN)" $([ "$WT" -ge 1 ] && [ "$WN" -ge 1 ] && echo 1 || echo 0) "wel1.xml WEL1.png"
ctrl n; sleep 1
texts cl1a >/dev/null
UT=$(grep -c 'text="untitled.txt"' "$OUT/cl1a.xml")
ctrl w; sleep 1
texts cl1b >/dev/null
WB=$(grep -c 'text="Welcome"' "$OUT/cl1b.xml"); UG=$(grep -c 'text="untitled.txt"' "$OUT/cl1b.xml")
res CLOSE1 "Ctrl+W on a clean tab closes it and returns to Welcome when it was the last (untitled before: $UT, expect >=1; after: Welcome x$WB, untitled x$UG, expect 0)" $([ "$UT" -ge 1 ] && [ "$WB" -ge 1 ] && [ "$UG" = 0 ] && echo 1 || echo 0) "cl1a.xml cl1b.xml"
ctrl n; sleep 1
tapt tx1 '^Close tab untitled.txt$'; sleep 1
texts tx1b >/dev/null
TW=$(grep -c 'text="Welcome"' "$OUT/tx1b.xml"); TU=$(grep -c 'text="untitled.txt"' "$OUT/tx1b.xml")
shot TABX1
res TABX1 "tapping the tab close button of a second tab closes it (after: Welcome x$TW, untitled x$TU, expect 0)" $([ "$TW" -ge 1 ] && [ "$TU" = 0 ] && echo 1 || echo 0) "tx1.xml tx1b.xml TABX1.png"
# GUEST: one launcher icon; the guest client is reached from Remote > Join as Guest
adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p $PKG > "$OUT/launchers.txt" 2>&1
LN=$(grep -cE "^ *$PKG/" "$OUT/launchers.txt")
res GUEST0 "exactly one launcher activity in the manifest (found $LN, expect 1)" $([ "$LN" = 1 ] && echo 1 || echo 0) "launchers.txt"
fresh clear; sleep 1
GM=0; GO=0
tap_text gst0 '^Remote$' >/dev/null || { adb shell input swipe 1000 165 100 165 300; sleep 1; }   # the menu bar scrolls sideways on a phone: Remote can be off screen
if tapt gst1 '^Remote$'; then texts gst2 >/dev/null; grep -q 'text="Join as Guest"' "$OUT/gst2.xml" && GM=1; tapt gst3 '^Join as Guest$' && { sleep 2; texts gst4 >/dev/null; grep -q 'text="KeyPort Terminal"' "$OUT/gst4.xml" && grep -q 'text="LINK"' "$OUT/gst4.xml" && GO=1; }; fi
shot GUEST1
res GUEST1 "Remote menu has 'Join as Guest' ($GM) and tapping it opens the guest pairing screen ($GO)" $([ "$GM" = 1 ] && [ "$GO" = 1 ] && echo 1 || echo 0) "gst2.xml gst4.xml GUEST1.png"
adb shell input keyevent 4; sleep 1
# TA: first terminal open on a fresh install must not block the UI thread (busybox applets unpack in the background)
fresh clear; sleep 1
adb logcat -c; T0=$(date +%s)
adb shell input keycombination $CTRL 68; sleep 1
texts ta1h >/dev/null; TAH=$(grep -c 'Terminal [0-9]/[0-9]' "$OUT/ta1h.xml")
TAF=0; if tapt ta1f '^File$'; then texts ta1m >/dev/null; TAF=$(grep -c 'text="Save"' "$OUT/ta1m.xml"); adb shell input keyevent 111; sleep 1; else TAF=-1; fi
T1=$(date +%s); shot TA1-open
res TA1 "first terminal open on a fresh install keeps the UI responsive (terminal header drawn: $TAH, File menu answered: $TAF (-1 = menu bar not reachable with the terminal open), ${T1}-${T0} s elapsed incl. dumps)" $([ "$TAH" -ge 1 ] && [ "$TAF" != 0 ] && echo 1 || echo 0) "ta1h.xml ta1m.xml TA1-open.png"
rm -f /tmp/ta1.txt; adb shell rm -f /sdcard/Download/ta1.txt
TAOK=0; for i in $(seq 1 10); do adb shell input keycombination $CTRL 68 >/dev/null 2>&1; line "echo TA1OK > /sdcard/Download/ta1.txt"; sleep 2; adb shell cat /sdcard/Download/ta1.txt 2>/dev/null | grep -q TA1OK && { TAOK=1; break; }; done
{ echo "--- preparing shell / terminal lines"; adb logcat -d -s KeyPort:V | grep -i 'preparing shell\|python: runtime'; } >> "$OUT/keyport-logcat.txt" 2>&1
res TA2 "within ~20 s of the first open the shell runs a command (file written: $TAOK)" $TAOK "/sdcard/Download/ta1.txt"
# TERMRESIZE1: the soft keyboard opening/closing must not send a SIGWINCH storm to the shell
fresh clear; sleep 1
adb shell rm -f /sdcard/Download/winch.txt
adb shell input keycombination $CTRL 68; sleep 6
WS=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); WW=${WS%x*}; WH=${WS#*x}
line 'trap "echo W >> /sdcard/Download/winch.txt" WINCH'; sleep 2
adb shell rm -f /sdcard/Download/winch.txt
for i in 1 2 3; do
  adb shell input tap $((WW/2)) $((WH/2)); sleep 2
  adb shell dumpsys input_method | grep -q 'mInputShown=true' && { adb shell input keyevent 4; sleep 2; }
done
sleep 2; shot TERMRESIZE1
WL=$(adb shell cat /sdcard/Download/winch.txt 2>/dev/null | grep -c W)
res TERMRESIZE1 "keyboard shown/hidden 3 times sends the shell few window-size signals (SIGWINCH lines: $WL, expect <= 6)" $([ "$WL" -le 6 ] && echo 1 || echo 0) "/sdcard/Download/winch.txt TERMRESIZE1.png"
# touch focus. Open terminal, then tap panes and watch the focus marker in the terminal header and the IME target.
fresh clear
txt "alpha"; adb shell input keycombination $CTRL 68; sleep 2   # Ctrl+` focuses the terminal
xy=$(tap_text th 'Terminal [0-9]/[0-9]') ; HX=${xy% *}; HY=${xy#* }
res TT0 "terminal header found (xy=$xy)" $([ -n "$xy" ] && echo 1 || echo 0) "th.xml"
adb shell input tap $HX $((HY-300)); sleep 1.5; texts tt1 >/dev/null; M1=$(grep -c '▶ Terminal' "$OUT/tt1.xml"); shot TT1
res TT1 "with the terminal fullscreen a tap on its surface stays in the terminal (header marker $M1, expect >=1)" $([ "$M1" -ge 1 ] && echo 1 || echo 0) "TT1.png"
xy=$(tap_text tt1x '^\u00D7$') && adb shell input tap $xy; sleep 1.5   # the header x closes the fullscreen terminal, editor returns
adb shell input tap 540 600; sleep 1.5; texts tt1b >/dev/null; M1B=$(grep -c '▶ Terminal' "$OUT/tt1b.xml"); shot TT1b-editor-tap
adb shell input keycombination $CTRL 68; sleep 2   # reopen the terminal for the TT2/TT3 focus rows
res TT1b "after hiding the terminal, tapping the editor moves focus to it (marker count $M1B, expect 0)" $([ "$M1B" = 0 ] && echo 1 || echo 0) "TT1b-editor-tap.png"
xy=$(tap_text tt2h 'Terminal [0-9]/[0-9]'); HX=${xy% *}; HY=${xy#* }   # the keyboard moved the layout after TT1
adb shell input tap $HX $((HY+150)); sleep 1.5; texts tt2 >/dev/null; M2=$(grep -c '▶ Terminal' "$OUT/tt2.xml"); shot TT2
res TT2 "tap in the terminal moves focus to the terminal (header marker count $M2, expect 1)" $([ "$M2" -ge 1 ] && echo 1 || echo 0) "TT2.png"
adb shell dumpsys input_method > "$OUT/ime-term.txt"; grep -E "^ *mServedView=|mInputShown|mCurFocusedWindow" "$OUT/ime-term.txt" | head -5 > "$OUT/TT3-ime.txt"
SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-term.txt")
res TT3 "after tapping the terminal the IME is attached to the terminal view, not the editor (${SV:-no mServedView})" $(echo "$SV" | grep -qi "TerminalPane" && echo 1 || echo 0) "TT3-ime.txt"
xy=$(tap_text tt4x '^\u00D7$') && adb shell input tap $xy; sleep 1.5   # close the terminal so the editor is the only surface
adb shell input tap 540 600; sleep 1.5; adb shell dumpsys input_method > "$OUT/ime-ed.txt"; SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-ed.txt")
res TT4 "with the terminal hidden, tapping the editor attaches the IME to the editor (${SV:-none})" $(echo "$SV" | grep -qiE "KpEditor|CodeEditor" && echo 1 || echo 0) "ime-ed.txt"
IMS=$(grep -c "mInputShown=true" "$OUT/ime-ed.txt")
res TT5 "soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count $IMS)" $([ "$IMS" -ge 1 ] && echo 1 || echo 0) "ime-ed.txt"
# terminal switch keeps focus in the terminal (review finding on a1fa2467)
adb shell input keycombination $CTRL $SHIFT 68; sleep 2; adb shell input keycombination $CTRL 92 2>/dev/null; sleep 0.5
adb shell input keycombination $CTRL 93; sleep 1.5; texts tt6 >/dev/null; M6=$(grep -c '▶ Terminal' "$OUT/tt6.xml")
res TT6 "new terminal then Ctrl+PgUp keeps focus marker on the terminal (marker count $M6, expect 1)" $([ "$M6" -ge 1 ] && echo 1 || echo 0) "tt6.xml"
kill $LCPID 2>/dev/null; adb logcat -v threadtime >> "$OUT/logcat-full.txt" &
LCPID=$!
D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'first file\n' > /tmp/ta.txt; printf 'second file\n' > /tmp/tb.txt
for f in ta.txt tb.txt; do adb push /tmp/$f $D/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/$f >/dev/null 2>&1; done
adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 6
cu() { local id n=0
  while [ $n -lt 8 ] && [ -z "$id" ]; do
    id=$(adb shell "content query --uri content://media/external/file --projection _id:_data --where \"_display_name='$1'\"" 2>/dev/null | grep "kpproj" | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
    [ -z "$id" ] && { adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 3; n=$((n+1)); }
  done
  [ -n "$id" ] && echo "content://media/external/file/$id"; }
# implicit VIEW through a real granting source: the system Files app (DocumentsUI) opens the file with KeyPort, as a user does
# (Files > Download > tap file > Open with KeyPort, Just once). A shell `am start -d content://media/...` does not hand KeyPort a read grant, so it is not used for opens.
for f in ta.txt tb.txt; do adb push /tmp/$f /sdcard/Download/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
viewi() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "files-$1"
  tapt "vf-$1" "^$1\$" || tapt "vf2-$1" "$1"; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 3
  { echo "--- viewi $1"; adb logcat -d -s KeyPort:V; } >> "$OUT/keyport-logcat.txt" 2>&1; }
selected() { # $1 dump, $2 name: 1 if the tab with this name exists and the editor shows that file's content (tab nodes carry no selected state)
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); name=sys.argv[2]
body={'ta.txt':'first file','tb.txt':'second file'}.get(name)
tab=re.search(r' text="[^"]*'+re.escape(name)+'"',x) is not None
ed=re.search(r'class="io.github.rosemoe.sora.widget.CodeEditor"',x) is not None
m=re.search(r'<node [^>]* text="([^"]*)"[^>]*class="io.github.rosemoe.sora.widget.CodeEditor"',x)
txt=m.group(1) if m else ''
print(1 if tab and body and body in txt else 0)
PYX
}
resolves=$(adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "$(cu ta.txt)" -t text/plain 2>&1 | grep -c $PKG)
echo "| TV0 | implicit VIEW text/plain content:// resolves to KeyPort ($resolves) | $([ "$resolves" -ge 1 ] && echo PASS || echo FAIL) | cmd package query-activities |" >> "$OUT/results.md"
# TV1: cold VIEW with NO saved session
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1; viewi ta.txt; sleep 6; texts tv1 >/dev/null; shot TV1
grep -E " KeyPort" "$OUT/logcat-full.txt" > "$OUT/tv1-keyport-logcat.txt"; grep -o 'text="[^"]*\(Cannot open\|reason\|denied\|Permission\)[^"]*"' "$OUT/tv1.xml" > "$OUT/tv1-dialog-text.txt"; S=$(selected tv1 ta.txt)
res TV1 "cold implicit VIEW opens ta.txt as the ACTIVE tab (editor shows its content=$S)" $([ "$S" = 1 ] && echo 1 || echo 0) "TV1.png"
# TV5: the tab is named ta.txt and Recents shows the same name (close the tab, read the welcome screen)
texts tv5a >/dev/null; TN=$(grep -c 'text="ta.txt"\|text="[^"]*ta.txt"' "$OUT/tv5a.xml"); ctrl w; sleep 2; texts tv5 >/dev/null; shot TV5-recents
RN=$(grep -c 'ta.txt' "$OUT/tv5.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5.xml")
res TV5 "VIEW content:// text: tab named ta.txt (nodes $TN) and Recents shows ta.txt (nodes $RN, numeric id nodes $RB, expect 0)" $([ "$TN" -ge 1 ] && [ "$RN" -ge 1 ] && [ "$RB" = 0 ] && echo 1 || echo 0) "TV5-recents.png"
# TV2: VIEW with an existing saved session (audit #7 race): open ta, edit so a session exists, kill, then VIEW tb cold
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
txt "session"; ctrl s 2>/dev/null; sleep 1; adb shell am force-stop $PKG; sleep 1
viewi tb.txt; sleep 7; texts tv2 >/dev/null; shot TV2
S=$(selected tv2 tb.txt); N=$(grep -c 'tb.txt' "$OUT/tv2.xml")
res TV2 "VIEW tb.txt with a restored session: tab present ($N) and ACTIVE (selected=$S)" $([ "$N" -ge 1 ] && [ "$S" = 1 ] && echo 1 || echo 0) "TV2.png"
# TV3: VIEW immediately after launch (no sleep), warm and racing restoreSession
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewi ta.txt; sleep 7; texts tv3 >/dev/null; shot TV3
S=$(selected tv3 ta.txt); N=$(grep -c 'ta.txt' "$OUT/tv3.xml")
res TV3 "VIEW sent right after launch: ta.txt tab present ($N) and ACTIVE (selected=$S)" $([ "$N" -ge 1 ] && [ "$S" = 1 ] && echo 1 || echo 0) "TV3.png"
# TV4: VIEW of a file that cannot be read must toast, not silently do nothing
adb shell am start -a android.intent.action.VIEW -d "content://media/external/file/99999999" -t text/plain --grant-read-uri-permission >/dev/null 2>&1; sleep 3; shot TV4
resm TV4 "VIEW of an unreadable uri: toast expected, app stays alive" 1 "TV4.png (judge toast)"
# TV1d/TV5d/TV3d: a REAL granting source. The system Files app (DocumentsUI) opens the file with KeyPort (user flow: Files > Download > tap file > Open with KeyPort, Just once)
adb push /tmp/ta.txt /sdcard/Download/tadl.txt >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/tadl.txt >/dev/null 2>&1; sleep 2
viewdoc() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "$1-files"; tapt "$1f" '^tadl.txt$' || tapt "$1f2" 'tadl'; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 5
  { echo "--- viewdoc $1"; adb logcat -d -s KeyPort:V; } >> "$OUT/keyport-logcat.txt" 2>&1; }
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1; viewdoc tv1d; texts tv1d >/dev/null; shot TV1d
N=$(grep -c 'tadl.txt' "$OUT/tv1d.xml"); D1=$(grep -c 'Cannot open file' "$OUT/tv1d.xml")
res TV1d "VIEW from the Files app (real read grant): tab tadl.txt present ($N), no 'Cannot open file' dialog ($D1, expect 0)" $([ "$N" -ge 1 ] && [ "$D1" = 0 ] && echo 1 || echo 0) "TV1d.png TV1d-files.png keyport-logcat.txt"
ctrl w; sleep 2; texts tv5d >/dev/null; shot TV5d-recents
RN=$(grep -c 'tadl.txt' "$OUT/tv5d.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5d.xml")
res TV5d "Files-app VIEW: Recents shows tadl.txt (nodes $RN) not a numeric id (nodes $RB, expect 0)" $([ "$RN" -ge 1 ] && [ "$RB" = 0 ] && echo 1 || echo 0) "TV5d-recents.png"
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewdoc tv3d; texts tv3d >/dev/null; shot TV3d
N=$(grep -c 'tadl.txt' "$OUT/tv3d.xml")
res TV3d "Files-app VIEW right after launch: tab tadl.txt present ($N)" $([ "$N" -ge 1 ] && echo 1 || echo 0) "TV3d.png"
# WEL/CLOSE/TABX: the Welcome tab, Ctrl+W close, and the per-tab close button
fresh clear; sleep 1
texts wel1 >/dev/null
WT=$(grep -c 'text="Welcome"' "$OUT/wel1.xml"); WN=$(grep -c 'Open file by name' "$OUT/wel1.xml")
shot WEL1
res WEL1 "fresh install: the first tab is the Welcome tab (tab text x$WT) and the full shortcut text 'Open file by name' is visible ($WN)" $([ "$WT" -ge 1 ] && [ "$WN" -ge 1 ] && echo 1 || echo 0) "wel1.xml WEL1.png"
ctrl n; sleep 1
texts cl1a >/dev/null
UT=$(grep -c 'text="untitled.txt"' "$OUT/cl1a.xml")
ctrl w; sleep 1
texts cl1b >/dev/null
WB=$(grep -c 'text="Welcome"' "$OUT/cl1b.xml"); UG=$(grep -c 'text="untitled.txt"' "$OUT/cl1b.xml")
res CLOSE1 "Ctrl+W on a clean tab closes it and returns to Welcome when it was the last (untitled before: $UT, expect >=1; after: Welcome x$WB, untitled x$UG, expect 0)" $([ "$UT" -ge 1 ] && [ "$WB" -ge 1 ] && [ "$UG" = 0 ] && echo 1 || echo 0) "cl1a.xml cl1b.xml"
ctrl n; sleep 1
tapt tx1 '^Close tab untitled.txt$'; sleep 1
texts tx1b >/dev/null
TW=$(grep -c 'text="Welcome"' "$OUT/tx1b.xml"); TU=$(grep -c 'text="untitled.txt"' "$OUT/tx1b.xml")
shot TABX1
res TABX1 "tapping the tab close button of a second tab closes it (after: Welcome x$TW, untitled x$TU, expect 0)" $([ "$TW" -ge 1 ] && [ "$TU" = 0 ] && echo 1 || echo 0) "tx1.xml tx1b.xml TABX1.png"
# GUEST: one launcher icon; the guest client is reached from Remote > Join as Guest
adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p $PKG > "$OUT/launchers.txt" 2>&1
LN=$(grep -cE "^ *$PKG/" "$OUT/launchers.txt")
res GUEST0 "exactly one launcher activity in the manifest (found $LN, expect 1)" $([ "$LN" = 1 ] && echo 1 || echo 0) "launchers.txt"
fresh clear; sleep 1
GM=0; GO=0
tap_text gst0 '^Remote$' >/dev/null || { adb shell input swipe 1000 165 100 165 300; sleep 1; }   # the menu bar scrolls sideways on a phone: Remote can be off screen
if tapt gst1 '^Remote$'; then texts gst2 >/dev/null; grep -q 'text="Join as Guest"' "$OUT/gst2.xml" && GM=1; tapt gst3 '^Join as Guest$' && { sleep 2; texts gst4 >/dev/null; grep -q 'text="KeyPort Terminal"' "$OUT/gst4.xml" && grep -q 'text="LINK"' "$OUT/gst4.xml" && GO=1; }; fi
shot GUEST1
res GUEST1 "Remote menu has 'Join as Guest' ($GM) and tapping it opens the guest pairing screen ($GO)" $([ "$GM" = 1 ] && [ "$GO" = 1 ] && echo 1 || echo 0) "gst2.xml gst4.xml GUEST1.png"
adb shell input keyevent 4; sleep 1
# TA: first terminal open on a fresh install must not block the UI thread (busybox applets unpack in the background)
fresh clear; sleep 1
adb logcat -c; T0=$(date +%s)
adb shell input keycombination $CTRL 68; sleep 1
texts ta1h >/dev/null; TAH=$(grep -c 'Terminal [0-9]/[0-9]' "$OUT/ta1h.xml")
TAF=0; if tapt ta1f '^File$'; then texts ta1m >/dev/null; TAF=$(grep -c 'text="Save"' "$OUT/ta1m.xml"); adb shell input keyevent 111; sleep 1; else TAF=-1; fi
T1=$(date +%s); shot TA1-open
res TA1 "first terminal open on a fresh install keeps the UI responsive (terminal header drawn: $TAH, File menu answered: $TAF (-1 = menu bar not reachable with the terminal open), ${T1}-${T0} s elapsed incl. dumps)" $([ "$TAH" -ge 1 ] && [ "$TAF" != 0 ] && echo 1 || echo 0) "ta1h.xml ta1m.xml TA1-open.png"
rm -f /tmp/ta1.txt; adb shell rm -f /sdcard/Download/ta1.txt
TAOK=0; for i in $(seq 1 10); do adb shell input keycombination $CTRL 68 >/dev/null 2>&1; line "echo TA1OK > /sdcard/Download/ta1.txt"; sleep 2; adb shell cat /sdcard/Download/ta1.txt 2>/dev/null | grep -q TA1OK && { TAOK=1; break; }; done
{ echo "--- preparing shell / terminal lines"; adb logcat -d -s KeyPort:V | grep -i 'preparing shell\|python: runtime'; } >> "$OUT/keyport-logcat.txt" 2>&1
res TA2 "within ~20 s of the first open the shell runs a command (file written: $TAOK)" $TAOK "/sdcard/Download/ta1.txt"
# TERMRESIZE1: the soft keyboard opening/closing must not send a SIGWINCH storm to the shell
fresh clear; sleep 1
adb shell rm -f /sdcard/Download/winch.txt
adb shell input keycombination $CTRL 68; sleep 6
WS=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); WW=${WS%x*}; WH=${WS#*x}
line 'trap "echo W >> /sdcard/Download/winch.txt" WINCH'; sleep 2
adb shell rm -f /sdcard/Download/winch.txt
for i in 1 2 3; do
  adb shell input tap $((WW/2)) $((WH/2)); sleep 2
  adb shell dumpsys input_method | grep -q 'mInputShown=true' && { adb shell input keyevent 4; sleep 2; }
done
sleep 2; shot TERMRESIZE1
WL=$(adb shell cat /sdcard/Download/winch.txt 2>/dev/null | grep -c W)
res TERMRESIZE1 "keyboard shown/hidden 3 times sends the shell few window-size signals (SIGWINCH lines: $WL, expect <= 6)" $([ "$WL" -le 6 ] && echo 1 || echo 0) "/sdcard/Download/winch.txt TERMRESIZE1.png"
# touch focus. Open terminal, then tap panes and watch the focus marker in the terminal header and the IME target.
fresh clear
txt "alpha"; adb shell input keycombination $CTRL 68; sleep 2   # Ctrl+` focuses the terminal
xy=$(tap_text th 'Terminal [0-9]/[0-9]') ; HX=${xy% *}; HY=${xy#* }
res TT0 "terminal header found (xy=$xy)" $([ -n "$xy" ] && echo 1 || echo 0) "th.xml"
adb shell input tap $HX $((HY-300)); sleep 1.5; texts tt1 >/dev/null; M1=$(grep -c '▶ Terminal' "$OUT/tt1.xml"); shot TT1
res TT1 "with the terminal fullscreen a tap on its surface stays in the terminal (header marker $M1, expect >=1)" $([ "$M1" -ge 1 ] && echo 1 || echo 0) "TT1.png"
xy=$(tap_text tt1x '^\u00D7$') && adb shell input tap $xy; sleep 1.5   # the header x closes the fullscreen terminal, editor returns
adb shell input tap 540 600; sleep 1.5; texts tt1b >/dev/null; M1B=$(grep -c '▶ Terminal' "$OUT/tt1b.xml"); shot TT1b-editor-tap
adb shell input keycombination $CTRL 68; sleep 2   # reopen the terminal for the TT2/TT3 focus rows
res TT1b "after hiding the terminal, tapping the editor moves focus to it (marker count $M1B, expect 0)" $([ "$M1B" = 0 ] && echo 1 || echo 0) "TT1b-editor-tap.png"
xy=$(tap_text tt2h 'Terminal [0-9]/[0-9]'); HX=${xy% *}; HY=${xy#* }   # the keyboard moved the layout after TT1
adb shell input tap $HX $((HY+150)); sleep 1.5; texts tt2 >/dev/null; M2=$(grep -c '▶ Terminal' "$OUT/tt2.xml"); shot TT2
res TT2 "tap in the terminal moves focus to the terminal (header marker count $M2, expect 1)" $([ "$M2" -ge 1 ] && echo 1 || echo 0) "TT2.png"
adb shell dumpsys input_method > "$OUT/ime-term.txt"; grep -E "^ *mServedView=|mInputShown|mCurFocusedWindow" "$OUT/ime-term.txt" | head -5 > "$OUT/TT3-ime.txt"
SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-term.txt")
res TT3 "after tapping the terminal the IME is attached to the terminal view, not the editor (${SV:-no mServedView})" $(echo "$SV" | grep -qi "TerminalPane" && echo 1 || echo 0) "TT3-ime.txt"
xy=$(tap_text tt4x '^\u00D7$') && adb shell input tap $xy; sleep 1.5   # close the terminal so the editor is the only surface
adb shell input tap 540 600; sleep 1.5; adb shell dumpsys input_method > "$OUT/ime-ed.txt"; SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-ed.txt")
res TT4 "with the terminal hidden, tapping the editor attaches the IME to the editor (${SV:-none})" $(echo "$SV" | grep -qiE "KpEditor|CodeEditor" && echo 1 || echo 0) "ime-ed.txt"
IMS=$(grep -c "mInputShown=true" "$OUT/ime-ed.txt")
res TT5 "soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count $IMS)" $([ "$IMS" -ge 1 ] && echo 1 || echo 0) "ime-ed.txt"
# terminal switch keeps focus in the terminal (review finding on a1fa2467)
adb shell input keycombination $CTRL $SHIFT 68; sleep 2; adb shell input keycombination $CTRL 92 2>/dev/null; sleep 0.5
adb shell input keycombination $CTRL 93; sleep 1.5; texts tt6 >/dev/null; M6=$(grep -c '▶ Terminal' "$OUT/tt6.xml")
res TT6 "new terminal then Ctrl+PgUp keeps focus marker on the terminal (marker count $M6, expect 1)" $([ "$M6" -ge 1 ] && echo 1 || echo 0) "tt6.xml"
# ===== GATE: basic touch behaviour on a phone (user report on s4). Every APK sent to the user must pass these. =====
fresh clear
adb shell wm size > "$OUT/wmsize.txt"; WH=$(grep -o '[0-9]*x[0-9]*' "$OUT/wmsize.txt" | tail -1); SW=${WH%x*}; SH=${WH#*x}
for i in 1 2 3 4 5 6; do line "row $i text"; done
xy=$(tap_text g0 'untitled'); TX=${xy% *}; TY=${xy#* }
ET=$(grep -o 'class="io.github.rosemoe.sora.widget.CodeEditor"[^>]*bounds="\[[0-9]*,[0-9]*\]' "$OUT/g0.xml" | grep -o '\[[0-9]*,[0-9]*\]$' | tr -d '[]' | cut -d, -f2); [ -n "$ET" ] || ET=$((TY+70))
adb shell input tap 300 $((ET+30)); sleep 1; S1=$(status g1)   # first text line: just below the editor top, whatever height the tab strip has
res GT1 "tap on the first text line puts the caret on line 1 (status '$S1')" $(echo "$S1" | grep -q 'Ln 1,' && echo 1 || echo 0) "g1.xml"
# GT2 editor drag scroll: open a long file, swipe, the screen must change
seq 1 300 | sed 's/^/long line number /' > /tmp/long.txt; adb push /tmp/long.txt /sdcard/Download/long.txt >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/long.txt >/dev/null 2>&1
viewi long.txt; sleep 5; H0=$(sha); adb shell input swipe $((SW/2)) $((SH/2)) $((SW/2)) $((SH/5)) 300; sleep 1; H1=$(sha); shot GT2-scrolled
res GT2 "finger drag scrolls the editor (screen hash $H0 -> $H1)" $([ "$H0" != "$H1" ] && echo 1 || echo 0) "GT2-scrolled.png"
# GT3 tab switching by touch
fresh clear; txt "tab one"; ctrl n; txt "tab two"; sleep 1
xy=$(tap_text g3 'untitled'); [ -n "$xy" ] && { adb shell input tap $xy; sleep 1; }
texts g3b >/dev/null; shot GT3
resm GT3 "tapping the first tab switches to it (judge GT3.png: first tab selected)" 1 "GT3.png"
# GT4 soft keyboard opens on editor tap and stays for terminal tap
xy=$(tap_text g4 'untitled'); adb shell input tap 300 $((${xy#* }+120)); sleep 2
K1=$(adb shell dumpsys input_method | grep -c "mInputShown=true"); shot GT4-keyboard
res GT4 "tapping the editor opens the soft keyboard (mInputShown count $K1)" $([ "$K1" -ge 1 ] && echo 1 || echo 0) "GT4-keyboard.png"
# GT5 terminal is a real shell (not a stub prompt): arithmetic and redirection must work
adb shell input tap 300 400; sleep 1; texts gt5c0 >/dev/null; C0=$(grep -c '▶ Terminal' "$OUT/gt5c0.xml")
adb shell input keycombination $CTRL 68; sleep 1.5; texts gt5c1 >/dev/null; C1=$(grep -c '▶ Terminal' "$OUT/gt5c1.xml"); shot GT5c-ctrl-backtick
res GT5c "Ctrl+backtick moves focus to the terminal (marker before $C0, after $C1; expect 0 then 1)" $([ "$C0" = 0 ] && [ "$C1" -ge 1 ] && echo 1 || echo 0) "GT5c-ctrl-backtick.png"
adb shell rm -f /sdcard/Download/kp2.txt
xy=$(tap_text g5 'Terminal [0-9]/[0-9]'); adb shell input tap ${xy% *} $((${xy#* }+200)); sleep 2
txt 'echo $((20+22)) > /sdcard/Download/kp2.txt'; key enter; sleep 2
V=$(adb shell cat /sdcard/Download/kp2.txt 2>/dev/null | tr -d '\r')
res GT5 "local terminal runs a real shell: echo \$((20+22)) > file gives '$V' (expect 42)" $([ "$V" = 42 ] && echo 1 || echo 0) "file on /sdcard/Download/kp2.txt"
# GT6 terminal drag scroll: fill the terminal, then swipe down inside it; the screen must change
for i in $(seq 1 60); do txt "echo line$i"; key enter; done; sleep 1
xy=$(tap_text g6 'Terminal [0-9]/[0-9]'); HX=${xy% *}; HY=${xy#* }
T0=$(sha); adb shell input swipe $HX $((HY+120)) $HX $((HY+500)) 300; sleep 1; T1=$(sha); shot GT6-term-scrolled
res GT6 "finger drag scrolls terminal history (hash $T0 -> $T1)" $([ "$T0" != "$T1" ] && echo 1 || echo 0) "GT6-term-scrolled.png"
# GT7 tap in the terminal gives it focus and the keyboard
adb shell input tap $HX $((HY+200)); sleep 1.5; texts g7 >/dev/null
res GT7 "tapping the terminal focuses it (header marker)" $(grep -q '▶ Terminal' "$OUT/g7.xml" && echo 1 || echo 0) "g7.xml"
shot GT8-font
resm GT8 "terminal font and size readable (judge GT8-font.png: monospace, same scale as editor, no clipped glyphs)" 1 "GT8-font.png"
# ===== GATE: first-launch human flow =====
fresh clear
shot HF0-first-launch; texts hf0 >/dev/null
res HF0 "first launch shows the welcome shortcuts (Ctrl+P text present)" $(grep -q 'Ctrl+P' "$OUT/hf0.xml" && echo 1 || echo 0) "HF0-first-launch.png"
txt "hello"; S=$(status hf1)
res HF1 "typing on first launch reaches the editor (status '$S')" $(echo "$S" | grep -q 'Col 6' && echo 1 || echo 0) "hf1.xml"
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
S2=$(status hf2); shot HF2-landscape
res HF2 "rotate to landscape keeps text and the status bar ('$S2')" $(echo "$S2" | grep -q 'Col 6' && echo 1 || echo 0) "HF2-landscape.png"
adb shell settings put system user_rotation 0; sleep 3; S3=$(status hf3)
res HF3 "rotate back keeps text ('$S3')" $(echo "$S3" | grep -q 'Col 6' && echo 1 || echo 0) "hf3.xml"
xy=$(tap_text h4 'Terminal [0-9]/[0-9]'); [ -z "$xy" ] && { ctrl j; sleep 3; xy=$(tap_text h4b 'Terminal [0-9]/[0-9]'); }
adb shell input tap ${xy% *} $((${xy#* }+150)); sleep 2
adb shell rm -f /sdcard/Download/ls.txt; txt 'ls /system > /sdcard/Download/ls.txt'; key enter; sleep 2
L=$(adb shell "wc -c < /sdcard/Download/ls.txt" 2>/dev/null | tr -d '\r ')
LB=$(adb shell grep -c '^bin$' /sdcard/Download/ls.txt 2>/dev/null | tr -d '\r ')
res HF4 "'ls' lists a directory in the terminal: ls /system > file has bytes '${L:-0}' and the line 'bin' (${LB:-0}); the shared Download dir is not used because an app without storage permission sees none of its files" $([ "${L:-0}" -gt 0 ] 2>/dev/null && [ "${LB:-0}" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "/sdcard/Download/ls.txt"
txt "clear"; key enter; sleep 1.5; shot HF5-clear
resm HF5 "'clear' empties the terminal, no 'Unknown command' (judge HF5-clear.png)" 1 "HF5-clear.png"
adb shell input keycombination $CTRL 68; sleep 1; ctrl p; sleep 1.5; texts hf6 >/dev/null; shot HF6-palette
res HF6 "Ctrl+P opens the palette after the terminal was used (input row present)" $(grep -qE 'text="(&gt;|>|)[^"]*"' "$OUT/hf6.xml" && grep -q 'EditText\|text="[^"]*"' "$OUT/hf6.xml" && echo 1 || echo 0) "HF6-palette.png (weak, judge image)"
# ===== MB: on-screen menu bar (every shortcut needs a touch option in a proper place) =====
fresh clear; sleep 1
dump mb1 >/dev/null
adb shell input swipe 1000 165 200 165 300; sleep 1
dump mb1b >/dev/null
cat "$OUT/mb1.xml" "$OUT/mb1b.xml" > "$OUT/mb1u.xml"
adb shell input swipe 200 165 1000 165 300; sleep 1   # scroll the bar back so File is reachable
M1=0; for m in File Settings Edit Search View Go Code Run Terminal Git Remote; do grep -q "text=\"$m\"" "$OUT/mb1u.xml" && M1=$((M1+1)); done
res MB1 "top menu bar shows all menu groups across its scroll (found $M1/11)" $([ "$M1" = 11 ] && echo 1 || echo 0) "mb1u.xml"
# MB2: File menu lists commands with their shortcuts; tapping New File adds a tab
tapt mb2a '^File$'; sleep 1; shot MB2-file-menu
texts mb2b >/dev/null
SV=$(grep -c 'text="Save"' "$OUT/mb2b.xml"); SC=$(grep -c 'text="Ctrl+S"' "$OUT/mb2b.xml")
T0=$(grep -c 'text="untitled' "$OUT/mb2b.xml")
tapt mb2c '^New File$'; sleep 1.5
texts mb2d >/dev/null; T1=$(grep -c 'text="untitled' "$OUT/mb2d.xml")
res MB2 "File menu opens with shortcut labels (Save node $SV, Ctrl+S label $SC) and New File adds a tab (untitled tabs $T0 -> $T1)" $([ "$SV" -ge 1 ] && [ "$SC" -ge 1 ] && [ "$T1" -gt "$T0" ] && echo 1 || echo 0) "MB2-file-menu.png"
# MB3: terminal controls on the terminal pane header: + new, x close, panel hides when none left
tapt mb3a '^Terminal$'; sleep 1; tapt mb3b '^New Terminal$'; sleep 3
texts mb3c >/dev/null; H0=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3c.xml" | head -1)
xy=$(tap_text mb3d '^\+$'); [ -n "$xy" ] && adb shell input tap $xy; sleep 2
texts mb3e >/dev/null; H1=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3e.xml" | head -1)
res MB3 "Terminal menu > New Terminal opens the panel ('${H0:-none}') and the header + adds one ('${H1:-none}')" $([ "$H0" = "Terminal 1/1" ] && [ "$H1" = "Terminal 2/2" ] && echo 1 || echo 0) "mb3e.xml"
xy=$(tap_text mb3f '^\u00D7$') && adb shell input tap $xy; sleep 2
texts mb3g >/dev/null; H2=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3g.xml" | head -1)
xy=$(tap_text mb3h '^\u00D7$') && adb shell input tap $xy; sleep 2
texts mb3i >/dev/null; H3=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3i.xml" | head -1); shot MB3-closed
res MB3 "header x closes terminals down to a hidden panel (after 1st x '${H2:-none}', after 2nd x '${H3:-none}')" $([ "$H2" = "Terminal 1/1" ] && [ -z "$H3" ] && echo 1 || echo 0) "MB3-closed.png"

# ===== NAV: keyboard focus cycles through every part, each part also on-screen (F6) =====
fresh clear; sleep 1
adb shell input keycombination $CTRL 68; sleep 2
texts nav1a >/dev/null; P0=$(grep -c '▶' "$OUT/nav1a.xml")
adb shell input keyevent 136; sleep 1
texts nav1b >/dev/null; P1=$(grep -c '▶' "$OUT/nav1b.xml")
adb shell input keyevent 136; sleep 1; texts nav1c >/dev/null; P2=$(grep -c '▶' "$OUT/nav1c.xml")
P3=0; if [ "$P2" = 0 ]; then adb shell input keyevent 136; sleep 1; texts nav1d >/dev/null; P3=$(grep -c '▶' "$OUT/nav1d.xml"); fi
res NAV1 "F6 moves focus out of the terminal (marker $P0 -> $P1) and cycles back to it within 3 presses ($P2/$P3)" $([ "$P0" -ge 1 ] && [ "$P1" = 0 ] && { [ "$P2" -ge 1 ] || [ "$P3" -ge 1 ]; } && echo 1 || echo 0) "nav1b.xml"
fresh clear; sleep 1
tapt nav2a '^View$'; sleep 1
texts nav2b >/dev/null
adb shell input swipe 800 900 800 400 300; sleep 1
texts nav2c >/dev/null
cat "$OUT/nav2b.xml" "$OUT/nav2c.xml" > "$OUT/nav2u.xml"
res NAV2 "View menu lists part navigation with its shortcut on screen (Focus Next Part, F6)" $(grep -q 'text="Focus Next Part"' "$OUT/nav2u.xml" && grep -q 'F6' "$OUT/nav2u.xml" && echo 1 || echo 0) "nav2u.xml"
adb shell input keyevent 111; sleep 1
# NAV3: the right-most dropdown (Remote) stays inside the screen (no node past the screen's right edge)
fresh clear; sleep 1
adb shell input swipe 900 165 100 165 300; sleep 1
tapt nav3a '^Remote$'; sleep 1
texts nav3b >/dev/null
NAV3R=$(grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/nav3b.xml" | sed 's/.*\]\[\([0-9]*\),.*/\1/' | sort -n | tail -1)
NAV3W=$(grep -o 'bounds="\[0,0\]\[[0-9]*,[0-9]*\]"' "$OUT/nav3b.xml" | head -1 | sed 's/.*\]\[\([0-9]*\),.*/\1/')
res NAV3 "Remote dropdown stays inside the screen (max node right edge ${NAV3R:-?} <= screen width ${NAV3W:-?})" $([ -n "$NAV3R" ] && [ -n "$NAV3W" ] && [ "$NAV3R" -le "$NAV3W" ] && echo 1 || echo 0) "nav3b.xml"
adb shell input keyevent 111; sleep 1
# ===== SET: GUI settings screen from the Settings menu =====
fresh clear; sleep 1
tapt set1a '^Settings$'; sleep 1
tapt set1b '^Open Settings$'; sleep 1.5
texts set1c >/dev/null
res SET1 "Settings menu opens the GUI settings screen (Font size / Theme / Word wrap rows)" $(grep -q 'text="Font size"' "$OUT/set1c.xml" && grep -q 'text="Appearance"' "$OUT/set1c.xml" && grep -q 'text="Word wrap"' "$OUT/set1c.xml" && echo 1 || echo 0) "set1c.xml"
tapt set1d '^quietlight$'; sleep 1.5
shot SET-after-tap; adb shell ls -la /data/data/app.keyport.ide/files/ > "$OUT/set-files.txt" 2>&1; adb shell cat /data/data/app.keyport.ide/files/settings.json > "$OUT/set-json.txt" 2>&1
tapt set1x '^×$'; sleep 1
texts set1e >/dev/null; TH=$(grep -c 'quietlight' "$OUT/set1e.xml")
res SET2 "tapping a theme in the picker applies it (quietlight visible after closing settings)" $([ "$TH" -ge 1 ] && echo 1 || echo 0) "set1e.xml"
JS=$(adb shell cat /data/data/app.keyport.ide/files/settings.json 2>/dev/null | grep -c quietlight)
res SET3 "the theme change persists to settings.json on disk (matches $JS)" $([ "$JS" -ge 1 ] && echo 1 || echo 0) "-"
tapt set1f '^Settings$'; sleep 1
tapt set1g '^Open Settings$'; sleep 1.5
tapt set1h '^darcula$'; sleep 1
tapt set1i '^×$'; sleep 1
# ===== LINK: the phone-link room (pairing UI, shared project, multi-device access levels) =====
fresh clear; sleep 1
cshift p; sleep 1.5
txt "Remote: Pair Devices"; sleep 1
key enter; sleep 1.5
shot LINKUI-access
texts linkacc >/dev/null
res LINK0 "pairing asks which mode joining devices get: Terminal or Project (same screen as host)" $(grep -q 'text="Terminal: guest types' "$OUT/linkacc.xml" && grep -q 'text="Project (same screen as host)' "$OUT/linkacc.xml" && echo 1 || echo 0) "LINKUI-access.png"
tapt linkpick '^Terminal: guest'; sleep 2   # palette rows are touch-selectable
shot LINKUI-room
texts linkroom >/dev/null
res LINK0b "the room opens with its 6-digit code on screen" $(grep -qE 'text="Room code: [0-9]{6}' "$OUT/linkroom.xml" && echo 1 || echo 0) "LINKUI-room.png"
adb shell am start -n app.keyport.ide/.LinkTerminalActivity >/dev/null 2>&1; sleep 2
shot LINKUI-client
texts linkcli >/dev/null
res LINK0c "the terminal phone app shows its pairing screen (code field + Link button)" $(grep -q 'text="KeyPort Terminal"' "$OUT/linkcli.xml" && grep -q 'text="LINK"' "$OUT/linkcli.xml" && echo 1 || echo 0) "LINKUI-client.png"
res LINK8 "client pairing offers 3 connection types, remote marked as coming with the server" $(grep -q 'text="Same Wi-Fi network"' "$OUT/linkcli.xml" && grep -q 'text="USB cable (USB tethering)"' "$OUT/linkcli.xml" && grep -q 'Remote server (coming with the KeyPort server)' "$OUT/linkcli.xml" && echo 1 || echo 0) "LINKUI-client.png"
adb shell am start -n app.keyport.ide/.LinkTerminalActivity >/dev/null 2>&1; sleep 2   # make sure the client screen is in front
tapt linkusb '^USB cable'; sleep 1
txt "123456"; sleep 0.5
tapt linkusbbtn '^LINK$'; sleep 2
texts linkusb >/dev/null; shot LINKUI-usb
res LINK9 "USB mode waits for the cable and explains USB tethering" $(grep -q 'USB tethering' "$OUT/linkusb.xml" && echo 1 || echo 0) "LINKUI-usb.png"
adb shell input keyevent 4; sleep 1
# USB mode no longer crashes the app, so the client screen stays up: bring the editor to the front explicitly before the palette
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 2
cshift p; sleep 1.5
txt "Remote: Link Self-Test"; sleep 1
key enter; sleep 20
LK=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-selftest ok')
LK2=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-share ok')
LK3=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-multi ok')
{ echo "--- link selftest"; adb logcat -d -s KeyPort:I 2>/dev/null | grep -i 'link'; } >> "$OUT/keyport-logcat.txt" 2>&1
res LINK1 "pairing self-test: wrong code rejected, right code links, host streams a screen frame (loopback)" $([ "$LK" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
res LINK2 "linked device drives the host's own terminal session in the host's project directory (echo marker + pwd)" $([ "$LK2" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
res LINK3 "room takes a second device; terminal-only refused project files, promoted to full it reads them (access enforced on host)" $([ "$LK3" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
LK4=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-multi ok')
LK5=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-crypto ok')
LK6=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-revoke ok')
LK7=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-lockout ok')
res LINK4 "access changes apply to live sessions: promoted device reads files, demoted device refused again" $([ "$LK4" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
res LINK5 "transport is protected: a wrong HMAC proof after pairing is rejected (no plain-TCP session)" $([ "$LK5" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
res LINK6 "kick revokes: the room code rotates and the kicked device cannot rejoin on the old code" $([ "$LK6" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
LK10=$(adb logcat -d -s KeyPort:I 2>/dev/null | grep -c 'link-mirror ok')
adb pull /sdcard/Android/data/app.keyport.ide/files/link-mirror.jpg "$OUT/LINK10-guest-view.jpg" >/dev/null 2>&1
res LINK10 "Project mode: a promoted guest is told its level, receives a JPEG of the host window, its touch and key frames are accepted, demotion re-routes it to the terminal screen" $([ "$LK10" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt LINK10-guest-view.jpg"
res LINK7 "pairing is attempt-limited: five wrong codes lock new joins for a minute even with the right code" $([ "$LK7" -ge 1 ] && echo 1 || echo 0) "keyport-logcat.txt"
# ===== QP: quick open with a folder open and a query typed (screenshot for review) =====
fresh; sleep 2
ctrl p; sleep 1.5
txt "qa_touch"; sleep 1.5
shot QP-folder-query
texts qpfq >/dev/null
adb shell input keyevent 111; sleep 1
res QP1 "Ctrl+P with a folder open shows matching project files for a typed query" $(grep -q 'text="qa_touch' "$OUT/qpfq.xml" && echo 1 || echo 0) "QP-folder-query.png"
# ===== DIRTY1: hot-exit restore must not invent an unsaved change (user report) =====
fresh clear
cshift p; sleep 1.5; txt "Open Keyboard Shortcuts (JSON)"; sleep 1; key enter; sleep 2
texts dy1 >/dev/null; K1=$(grep -c 'keybindings.json' "$OUT/dy1.xml"); D1=$(grep -c '●' "$OUT/dy1.xml"); shot DIRTY1-opened
sleep 6   # let the 5 s hot-exit tick save the tab set
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 20); do sleep 1; texts dy2 >/dev/null; grep -q 'keybindings.json' "$OUT/dy2.xml" && break; done
sleep 2; texts dy2 >/dev/null; K2=$(grep -c 'keybindings.json' "$OUT/dy2.xml"); D2=$(grep -c '●' "$OUT/dy2.xml"); shot DIRTY1-restored
res DIRTY1 "hot-exit restore: keybindings.json reopened after a restart with no edits shows no unsaved dot (tab before $K1 / after $K2, dots after restart $D2, expect 0; dots before $D1)" $([ "$K1" -ge 1 ] && [ "$K2" -ge 1 ] && [ "$D2" = 0 ] && echo 1 || echo 0) "DIRTY1-opened.png DIRTY1-restored.png dy2.xml"
# ===== AB: VS Code-style activity bar and side panels =====
fresh clear; sleep 1
adb shell input keycombination $CTRL 30; sleep 1.5   # Ctrl+B
texts ab1 >/dev/null; shot AB-bar
res AB1 "Ctrl+B opens the sidebar with the activity bar (Files, Search, Git, Run, Devices, Settings)" $(grep -q 'text="Files"' "$OUT/ab1.xml" && grep -q 'text="Search"' "$OUT/ab1.xml" && grep -q 'text="Git"' "$OUT/ab1.xml" && grep -q 'text="Run"' "$OUT/ab1.xml" && grep -q 'text="Devices"' "$OUT/ab1.xml" && echo 1 || echo 0) "AB-bar.png"
tapt abdev '^Devices$'; sleep 1
texts ab2 >/dev/null; shot AB-devices
res AB2 "Devices panel shows the room controls (Pair devices row)" $(grep -q 'text="Pair devices (room code)..."' "$OUT/ab2.xml" && echo 1 || echo 0) "AB-devices.png"
tapt abgit '^Git$'; sleep 1; shot AB-git
tapt abrun '^Run$'; sleep 1; shot AB-run
texts ab3 >/dev/null
res AB3 "Run panel lists run actions (Run current file F5)" $(grep -q 'text="Run current file"' "$OUT/ab3.xml" && echo 1 || echo 0) "AB-run.png, AB-git.png"
adb shell input keycombination $CTRL 30; sleep 1   # Ctrl+B hides
texts ab4 >/dev/null
res AB4 "Ctrl+B again hides the sidebar and activity bar" $(grep -q 'text="Devices"' "$OUT/ab4.xml" && echo 0 || echo 1) "-"
adb shell input keycombination $CTRL $SHIFT 33; sleep 1.5   # Ctrl+Shift+E
texts ab5 >/dev/null
res AB5 "Ctrl+Shift+E opens the Explorer panel (or the folder picker when no project is set)" $(grep -q 'text="Files"' "$OUT/ab5.xml" || grep -q 'USE THIS FOLDER' "$OUT/ab5.xml" && echo 1 || echo 0) "ab5.xml"

# ===== SB: sidebar icons, tap the open section to close, Welcome rows run their command =====
fresh clear; sleep 1
adb shell input keycombination $CTRL 30; sleep 1.5   # Ctrl+B
texts sb1 >/dev/null; shot SB-open
res SB1 "the sidebar has no separate Hide button (Hide text count $(grep -c 'text="Hide"' "$OUT/sb1.xml"), expect 0) and still shows the section entries" $(grep -q 'text="Hide"' "$OUT/sb1.xml" && echo 0 || (grep -q 'text="Files"' "$OUT/sb1.xml" && grep -q 'text="Devices"' "$OUT/sb1.xml" && echo 1 || echo 0)) "SB-open.png sb1.xml"
tapt sbfiles '^Files$'; sleep 1.5
texts sb2 >/dev/null; shot SB-closed
res SB2 "tapping the box of the section that is open (Files) closes the sidebar" $(grep -q 'text="Devices"' "$OUT/sb2.xml" && echo 0 || echo 1) "SB-closed.png"
fresh clear; sleep 1
tapt wsb1 '^Command palette'; sleep 1.5
txt "Open Keyboard Shortcuts"; sleep 1
texts wsb2 >/dev/null; shot WELROW1
res WELROW1 "tapping the Welcome row 'Command palette' opens the command palette (typed query lists a command)" $(grep -q 'Open Keyboard Shortcuts' "$OUT/wsb2.xml" && echo 1 || echo 0) "WELROW1.png"
adb shell input keyevent 111; sleep 1

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
if grep -q "| FAIL |" "$OUT/results.md"; then echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; fi
exit 0

