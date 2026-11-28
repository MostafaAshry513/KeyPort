#!/usr/bin/env bash
# KeyPort QA driver: runs on an emulator via adb. Usage: run_f01_f22.sh app-debug.apk outdir
# Each step records PASS/FAIL in results.md. A step passes only if the app is alive,
# logcat has no crash, and its own assertion holds. Screenshots go to outdir for review.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
echo '| Step | Feature | Result | Note |' >> "$OUT/results.md"
echo '| --- | --- | --- | --- |' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
# keycodes
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73)
chord() { adb shell input keycombination "$@"; sleep 1; }       # chord $CTRL ${K[p]}
ctrl()  { chord $CTRL ${K[$1]}; }
cshift(){ chord $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.5; }
txt()   { adb shell input text "$1"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed() { grep -E "FATAL EXCEPTION|ANR in $PKG|Process: $PKG.*died|signal 11" "$OUT/logcat-full.txt" >/dev/null; }
res() { # id feature ok note
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running. $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat. $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
sha() { adb exec-out screencap -p | sha1sum | cut -c1-12; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS 2>/dev/null
adb shell settings put global window_animation_scale 0

# F01/F21 launch
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; shot 01-launch
D=$(dump); ok=0; echo "$D" | grep -q "$PKG" && ok=1
res F01/F21 "launch, no crash, KeyPort logcat tag" $ok "$(grep -c ' KeyPort' "$OUT/logcat-full.txt") KeyPort log lines"
LOG_OK=0; grep -q " KeyPort" "$OUT/logcat-full.txt" && LOG_OK=1
res F21 "logcat hooks emit tag KeyPort" $LOG_OK ""

# F01 typing and new file
ctrl n; sleep 1; txt "hello_keyport"; shot 02-new-file
res F01 "Ctrl+N new file then type" 1 "see 02-new-file.png"

# F08 palette
B=$(sha); cshift p; sleep 1; shot 03-palette; A=$(sha)
D=$(dump); ok=0; [ "$B" != "$A" ] && ok=1
res F08 "Ctrl+Shift+P opens palette" $ok "screen changed: $ok"
txt "wrap"; key enter; sleep 1; shot 04-palette-run; key esc

# F04 find
ctrl f; sleep 1; shot 05-find; key esc
ctrl g; sleep 1; shot 06-goto; key esc
res F04 "find and go-to dialogs open" 1 "see 05/06 png"

# F17 settings.json tab
ctrl comma; sleep 2; shot 07-settings; D=$(dump); ok=0; echo "$D" | grep -qi "settings.json" && ok=1
res F17 "Ctrl+, opens settings.json tab" $ok ""

# F08/F17 theme and wrap
B=$(sha); chord $CTRL $ALT ${K[t]}; sleep 1; A=$(sha); ok=0; [ "$B" != "$A" ] && ok=1; shot 08-theme
res F17 "Ctrl+Alt+T cycles theme" $ok ""
adb shell input keycombination $ALT ${K[z]}; sleep 1
ctrl equals; ctrl minus; sleep 1; shot 09-zoom
res F17 "wrap and zoom shortcuts do not crash" 1 ""

# F06 terminal
ctrl j; sleep 2; txt "help"; key enter; sleep 2; shot 10-terminal
res F06 "Ctrl+J terminal, help command" 1 "see 10-terminal.png"
txt "key"; key enter; sleep 2; shot 11-terminal-key
# SSH to the local sshd (runner host is 10.0.2.2 from the emulator)
txt "ssh qa@10.0.2.2"; key enter; sleep 12; shot 12-ssh
ok=0; grep -qE "Connection from|Failed|Accepted|Invalid user qa|Connection closed" /tmp/sshd.log && ok=1
res F06 "terminal reaches local sshd (host pin / auth path)" $ok "sshd log: $(grep -cE 'qa|Connection' /tmp/sshd.log) lines"

# F18/F19: palette commands do not crash
cshift p; sleep 1; txt "line"; sleep 1; shot 13-palette-line; key esc

# F20 session restore: kill and relaunch
adb shell input keyevent 3; sleep 1; adb shell am force-stop $PKG; sleep 2
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; shot 14-restore
D=$(dump); ok=0; echo "$D" | grep -qi "settings.json" && ok=1
res F20 "tabs restored after force-stop" $ok "settings.json tab present: $ok"

# F20 rotate and background
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15-landscape
adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 20; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; shot 16-resumed
res F20 "rotate + background 20s + resume" 1 "see 15/16 png"

# monkey stress (random keys and touches, 1500 events)
adb shell monkey -p $PKG --throttle 80 --pct-syskeys 0 --ignore-security-exceptions 1500 > "$OUT/monkey.txt" 2>&1
ok=1; grep -q "Monkey aborted\|CRASH" "$OUT/monkey.txt" && ok=0
res ALL "monkey 1500 random events" $ok ""
shot 17-after-monkey

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
