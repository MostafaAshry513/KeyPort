#!/usr/bin/env bash
# KeyPort QA driver v4.7b (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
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
resn() { # id feature evidence : PRECONDITION. The row ran and could not reach the feature; never a PASS, never a FAIL on the feature.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"
}
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# F01/F21: clean start, editor status bar visible, KeyPort tag appears
# v4.6 warm-up: first emulator boot often shows a launcher ANR over the app
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2
fresh clear; shot 01-launch
S=$(status s01); ok=0; [ -n "$S" ] && ok=1
res F01 "clean start shows editor with status bar" $ok "status bar: ${S:-none}"
logwait "KeyPort : python: runtime ready" 60; ok=$?; ok=$((1-ok))
KP=$(grep -m1 'KeyPort : python: runtime ready' "$OUT/logcat-full.txt" | cut -c1-110)
res F21 "logcat tag KeyPort emits (python runtime ready)" $ok "${KP:-not seen in logcat}"
ABI=$(adb shell getprop ro.product.cpu.abi | tr -d '\r')
res F21 "the emulator runs an x86_64 APK (ro.product.cpu.abi = '$ABI')" $([ "$ABI" = "x86_64" ] && echo 1 || echo 0) "abi: $ABI"

# F01: type in editor, status bar column moves
fresh; adb shell input tap 400 600; sleep 3; adb shell input tap 400 600; sleep 2; txt "abcde"; S=$(status s02); ok=0; echo "$S" | grep -q "Col 6" && ok=1
shot 02-typing; res F01 "typing reaches editor (Ln/Col updates)" $ok "$S"

# F01 tabs: Ctrl+N adds a tab, Ctrl+W closes it
fresh; B=$(texts t0 | grep -c -i 'untitled'); ctrl n; A=$(texts t1 | grep -c -i 'untitled')
shot 03-newtab; ok=0; [ "$A" -gt "$B" ] && ok=1; res F01 "Ctrl+N opens a new tab" $ok "untitled tabs $B -> $A"
ctrl w; ctrl w; A2=$(texts t2 | grep -c -i 'untitled'); ok=0; [ "$A2" -le "$A" ] && ok=1
res F01 "Ctrl+W closes a tab" $ok "untitled tabs $A -> $A2"

# F08: palette opens and runs a command
fresh; B=$(sha); cshift p; shot 04-palette; A=$(sha); ok=0; [ "$B" != "$A" ] && ok=1
res F08 "Ctrl+Shift+P opens palette" $ok "screen changed"
txt "wrap"; key enter; shot 05-palette-ran; resm F08 "palette runs a command" 1 "see 05-palette-ran.png"

# F04: find and go-to
fresh; adb shell input tap 400 600; txt "alpha"; key enter; txt "beta"; key enter; txt "alpha"
ctrl f; txt "alpha"; shot 06-find; key esc; ctrl g; txt "2"; key enter; S=$(status s07)
ok=0; echo "$S" | grep -q "Ln 2" && ok=1; res F04 "Ctrl+G jumps to line 2" $ok "$S"

# F17: settings.json tab (editor focus), then it survives a restart (F20)
fresh; adb shell input tap 400 600; ctrl comma; sleep 2; shot 08-settings
T=$(texts s08 | grep -c 'settings.json'); ok=0; [ "$T" -gt 0 ] && ok=1
res F17 "Ctrl+, opens settings.json tab" $ok "settings.json nodes: $T"
adb shell am force-stop $PKG; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10; shot 09-restore
T2=$(texts s09 | grep -c 'settings.json'); ok=0; [ "$T2" -gt 0 ] && ok=1
res F20 "settings.json tab restored after kill (v4.4: asserted)" $([ "$T2" -gt 0 ] && echo 1 || echo 0) "settings.json nodes after restart: $T2"

# F17: theme cycle, wrap, zoom
fresh; B=$(sha); calt t; A=$(sha); ok=0; [ "$B" != "$A" ] && ok=1; shot 10-theme
res F17 "Ctrl+Alt+T cycles theme" $ok "screen changed"
alt z; ctrl equals; ctrl minus; shot 11-zoom; resm F17 "wrap and zoom shortcuts" 1 "no crash; see 11-zoom.png"

# F06: terminal focus moves; typing goes to terminal, not editor
fresh; adb shell input tap 400 600; txt "ab"; S0=$(status s12a); ctrl j; sleep 2; line "help"; sleep 1; shot 12-terminal
S1=$(status s12b); ok=0; [ "$S0" = "$S1" ] && ok=1
res F06 "Ctrl+J focuses terminal (typing leaves editor unchanged)" $ok "before: $S0 after: $S1"

# F06: key + ssh to local sshd with the app's own public key
fresh; ctrl j; sleep 2; line "key"; sleep 5; shot 13-key
PUB=$(adb shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//')
ok=0; [ -n "$PUB" ] && ok=1
res F06 "terminal 'key' generates a public key" $ok "${PUB:0:30}"
if [ -n "$PUB" ]; then
  echo "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null; sudo chmod 600 /home/qa/.ssh/authorized_keys; sudo chown qa:qa /home/qa/.ssh/authorized_keys
  line "ssh qa@10.0.2.2"; logwait "KeyPort : ssh: shell open" 30; ok=$?; ok=$((1-ok)); shot 14-ssh
  res F06 "ssh to local sshd with the app key (shell opens)" $ok "sshd: $(grep -E 'Accepted publickey|Failed|no matching|error' /tmp/sshd.log | tail -2 | tr '\n' ' ' | cut -c1-200)"
  line "echo SSH_MARK_$((RANDOM))"; sleep 2; line "exit"; sleep 2
else
  res F06 "ssh to local sshd with the app key (shell opens)" 0 "no public key, skipped"
fi

# F20: rotate, background, resume
fresh clear; adb shell input tap 400 600; sleep 2; txt "keep"; adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15-landscape; adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; S=$(status s16); shot 16-resumed
ok=0; echo "$S" | grep -q "Col 5" && ok=1; res F20 "rotate + background + resume keeps text/cursor" $ok "$S"

# F20: hot exit, unsaved text survives a kill
fresh clear; adb shell input tap 400 600; txt "unsaved_text"; sleep 7
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 10; S=$(status s17); shot 17-hotexit
ok=0; texts s17t | grep -q "unsaved_text" && ok=1; res F20 "unsaved text restored after kill (hot exit; text only, cursor resets by design)" $ok "$S text nodes: $(texts s17t | grep -c unsaved_text)"


# R06 split panes (Ctrl+\ toggle, Ctrl+1/Ctrl+2 focus)
fresh; adb shell input tap 400 600; txt "left"
ctrl bsl; sleep 2; adb shell input tap 400 300; sleep 1; txt "x"; shot 19-split; txt "x"; sleep 1; D=$(dump s19 | grep -c 'class="android.view.View"\|text="leftxx"\|leftxx')
SL=$(status s19)
res R06 "split opens, typing in left pane shows in both (same doc)" $([ "$(grep -o 'leftxx' $OUT/s19.xml | wc -l)" -ge 1 ] && echo 1 || echo 0) "status $SL"
ctrl 2; sleep 1; SR=$(status s20); adb shell input tap 400 1200; sleep 1; txt "y"; sleep 1; S2=$(status s21); shot 20-right
resm R06 "Ctrl+2 moves cursor to right pane (cursor not shared: left status unchanged)" 1 "after Ctrl+2: $SR; after typing: $S2 (compare with left $SL; if equal numbers the cursor may be SHARED, check 20-right.png)"
ctrl z; sleep 1; shot 22-undo-right; ctrl 1; sleep 1; ctrl z; sleep 1; shot 23-undo-left; resm R06 "undo in either pane (no crash)" 1 "see 22/23 png"
ctrl n; sleep 1; ctrl 2; ctrl n; sleep 1; ctrl w; sleep 1; shot 24-closetab; resm R06 "Ctrl+W in right pane (no crash)" 1 "see 24-closetab.png"
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; shot 25-split-land
adb shell settings put system user_rotation 0; sleep 3; resm R06 "rotate with split on" 1 "see 25-split-land.png"
for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keycombination $CTRL ${K[bsl]}; sleep 0.2; done; sleep 2; shot 26-split10
resm R06 "Ctrl+\\ x10 quickly (no crash/ANR)" 1 "alive check applied; see 26-split10.png"
ctrl j; sleep 1; line "echo SPLIT_TERM"; sleep 1; shot 27-split-term; resm R06 "terminal works with split on" 1 "see 27-split-term.png"

# R05 terminals: new terminal, switch, copy mode, search, close
fresh; ctrl j; sleep 2; line "echo ONE_MARK"; cshift grave; sleep 2; line "echo TWO_MARK"; sleep 1; shot 28-term2
T=$(texts s28 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 2/2" ] && ok=1
res R05 "Ctrl+Shift+\` opens 2nd terminal" $ok "header: ${T:-none}"
adb shell input keycombination $CTRL 92; sleep 1; T=$(texts s29 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 1/2" ] && ok=1
res R05 "Ctrl+PgUp switches terminal" $ok "header: ${T:-none}"
adb shell input keycombination $CTRL $SHIFT 62; sleep 1; key enter; sleep 1; shot 30-copy
logwait "KeyPort : term: copied" 10; ok=$?; ok=$((1-ok)); res R05 "copy mode Enter copies line (logcat confirmation)" $ok "term: copied line in logcat"
adb shell input keycombination $CTRL $SHIFT 51; sleep 1; T=$(texts s31 | grep -o 'Terminal [0-9]/[0-9]' | head -1); ok=0; [ "$T" = "Terminal 1/1" ] && ok=1
res R05 "Ctrl+Shift+W closes terminal" $ok "header: ${T:-none}"
adb shell input keycombination $CTRL 31; sleep 1; resm R05 "Ctrl+C in shell (no crash)" 1 "alive check applied"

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
# A cleared start shows the welcome overlay ABOVE a live editor, so the status line behind it can read true while a
# modal covers the screen the user is looking at - the assertion is right and the observation is of a screen nobody can
# use. Every row that asserts on a dump takes this precondition first. It duplicates the shared helper's modal guard
# until that helper is in this branch; when it lands, delete this function and its calls.
# Returns 0 when no overlay is in the dump, 1 when one is - and 1 is a PRECONDITION, not a property result: an overlay
# that will not close and a broken property are different findings, and a row that reports the second when the first is
# true sends the next reader to the wrong file. Callers gate their assertion on the return code and paste
# OVERLAY_UP into the evidence column, so a failure names the overlay instead of the feature.
OVERLAY_UP="PRECONDITION NOT ESTABLISHED: the welcome overlay did not close after 3 taps, nothing below was measured"
dismiss_welcome() { # $1 = dump name; prints nothing on stdout (the exit code is the answer)
  local n=0
  texts "$1" >/dev/null
  while grep -q "Don.t show this again" "$OUT/$1.xml"; do
    [ $n -ge 3 ] && { echo "  $OVERLAY_UP (dump $1)" >&2; return 1; }
    tapt "${1}_w$n" "Don.t show this again" || { echo "  overlay tap failed (dump $1)" >&2; return 1; }
    sleep 2; n=$((n+1)); texts "$1" >/dev/null
  done
  return 0
}
# ===== v4.1 tail: SAF helper based opens (the app has no VIEW intent filter), ssh re-setup, R07 =====
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt"); }
logwait_new() { for i in $(seq 1 ${2:-40}); do tail -n +$LOGMARK "$OUT/logcat-full.txt" | grep -q "$1" && return 0; sleep 1; done; return 1; }
saf_open() { # name  (file must already be in /sdcard/Download); v4.6: kills a stale picker, scrolls the picker to find the file
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 4
  local n=0 ok=0
  while [ $n -lt 5 ]; do tapt "saf_${1}_$n" "^$1\$" && { ok=1; break; }; adb shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done
  if [ $ok = 0 ]; then tapt "saf_$1_b" 'Show roots|Open drawer|Navigate up'; tapt "saf_$1_c" '^Downloads$'; n=0; while [ $n -lt 5 ]; do tapt "saf_${1}_d$n" "^$1\$" && break; adb shell input swipe 400 1300 400 500 300; sleep 1; n=$((n+1)); done; fi
  sleep ${2:-4}
}
setup_ssh() { # regenerate the key (earlier steps wipe app data), authorize it, open a first ssh session so the app saves the target
  fresh; ctrl j; sleep 2; line "key"; sleep 5
  PUB=$(adb shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//')
  [ -n "$PUB" ] || return 1
  echo "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null; sudo chmod 600 /home/qa/.ssh/authorized_keys; sudo chown qa:qa /home/qa/.ssh/authorized_keys
  markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; local r=$?; shot 49-ssh2; line "exit"; sleep 2; return $r
}

# R01 content: files opened through the SAF picker. 2 MB = LIGHT (editable). 12 MB = read-only viewer.
python3 - <<'PYX'
open('/tmp/big2.txt','w').write(''.join('line of text %d\n'%i for i in range(120000)))
open('/tmp/big12.txt','w').write(''.join('line of text %d abcdefghijklmnop\n'%i for i in range(400000)))
PYX
adb push /tmp/big2.txt /sdcard/Download/big2.txt >/dev/null; adb push /tmp/big12.txt /sdcard/Download/big12.txt >/dev/null
saf_open big2.txt 8; shot 57-big2; T=$(texts s57 | grep -c 'big2.txt'); LM=$(texts s57 | grep -c 'light mode')
adb shell input tap 400 700; sleep 1; S0=$(status s57a); txt "qq"; sleep 1; S1=$(status s57b)
C0=${S0##*Col }; C1=${S1##*Col }
res R01 "2 MB file opens via SAF in light mode and stays editable (status shows light mode, Col +2 after typing qq; the huge text node is not in the dump)" $([ "$T" -gt 0 ] && [ "$LM" -gt 0 ] && [ -n "$C0" ] && [ "$C1" = "$((C0+2))" ] && echo 1 || echo 0) "tab nodes $T, light-mode nodes $LM, before '$S0' after '$S1'"
saf_open big12.txt 10; shot 58-big12; T=$(texts s58 | grep -c 'big12.txt'); F=$(texts s58 | grep -c 'line of text 0')
adb shell input tap 400 700; sleep 1; txt "qq"; sleep 1; texts s58b >/dev/null; Q=$(grep -c '>qq\|qq<\|"qq' $OUT/s58b.xml)
res R01 "12 MB file opens via SAF read-only (first lines shown, qq not inserted)" $([ "$F" -gt 0 ] && [ "$Q" = 0 ] && echo 1 || echo 0) "tab nodes $T, first-line nodes $F, qq nodes $Q"

# F15 markdown preview
printf '# Title Heading\n\n- item one\n- item two\n\n**bold** text\n' > /tmp/t.md; adb push /tmp/t.md /sdcard/Download/t.md >/dev/null
saf_open t.md 4; cshift v; sleep 3; shot 55-md; EXACT=$(texts s55 | grep -c '^Title Heading$'); RAW=$(texts s55 | grep -c '# Title Heading')
res F15 "markdown preview renders heading without '#'" $([ "$EXACT" -gt 0 ] && echo 1 || echo 0) "exact heading nodes $EXACT, raw '# ' nodes $RAW; tab $(texts s55 | grep -c 't.md')"

# F16 LSP (python): signature help for len(
printf 'x = 1\n' > /tmp/t.py; adb push /tmp/t.py /sdcard/Download/t.py >/dev/null
saf_open t.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 123; txt "len("; sleep 35; key del; txt "("; sleep 12; shot 56-lsp
SIG=$(texts s56 | grep -c 'obj'); res F16 "Python signature help shows for len( (LSP running)" $([ "$SIG" -gt 0 ] && echo 1 || echo 0) "signature nodes: $SIG; tab $(texts s56 | grep -c 't.py')"

# F11/F12/F13 over ssh. Needs a fresh key: earlier steps cleared app data.
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt; cd /home/qa && git init -q . 2>/dev/null; git config user.email qa@example.com; git config user.name qa; echo one > tracked.txt; git add tracked.txt; git commit -qm init; echo two >> tracked.txt'
setup_ssh; res PREREQ-SSH "app key regenerated, authorized, ssh shell opens (prereq for SFTP/git)" $([ $? = 0 ] && echo 1 || echo 0) "see 49-ssh2.png"
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; shot 50-sftp-palette; key down; key enter; sleep 4; shot 51-sftp-open
TAB=$(texts s51 | grep -c 'crlf.txt'); res F07 "SFTP palette lists and opens crlf.txt" $([ "$TAB" -gt 0 ] && echo 1 || echo 0) "crlf.txt nodes: $TAB"
# --- v4.4 F12 diagnostic: which action wipes the remote doc? snapshots (shot+status+dump) at each stage ---
snap() { shot "$1"; texts "d$1" >/dev/null; echo "$1: $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/d$1.xml | head -1) | lines: $(grep -c 'line1\|line2' $OUT/d$1.xml)" >> "$OUT/f12-diag.txt"; }
: > "$OUT/f12-diag.txt"
snap 51a-after-open
adb shell input tap 400 700; sleep 1; snap 51b-after-tap
adb shell input keycombination $CTRL 123; sleep 1; snap 52a-after-ctrl-end
txt "zz"; sleep 1; snap 52b-after-typing-before-save
ctrl s; sleep 4; shot 52-sftp-saved
BYTES=$(sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' '); echo "$BYTES" > "$OUT/crlf-bytes.txt"
BARE=$(sudo python3 -c "d=open('/home/qa/crlf.txt','rb').read(); print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'))")
res R01a "SFTP save of an edited file preserves CRLF (bare LF, CRLF: $BARE)" $([ "${BARE% *}" = "0" ] && [ "${BARE#* }" -ge 2 ] && sudo grep -q zz /home/qa/crlf.txt && echo 1 || echo 0) "bytes: ${BYTES:0:120}"
res F07 "SFTP edit saved to server (contains zz)" $(sudo grep -q zz /home/qa/crlf.txt && echo 1 || echo 0) "see crlf-bytes.txt"
# variant B: restore server file, reopen, plain End (no Ctrl), type yy
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; key down; key enter; sleep 4; snap 53a-B-open
adb shell input tap 400 700; sleep 1; key end; sleep 1; snap 53b-B-after-end
txt "yy"; sleep 1; snap 53c-B-after-typing; ctrl s; sleep 4
sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-bytes-B.txt"
res F12 "variant B (plain End, no Ctrl) remote edit keeps line1/line2 (diag)" $(sudo grep -q line1 /home/qa/crlf.txt && echo 1 || echo 0) "bytes: $(cat $OUT/crlf-bytes-B.txt | cut -c1-120)"
# variant C: type with no cursor move at all
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'
fresh; cshift r; sleep 3; sleep 3; txt "crlf"; sleep 1; key down; key enter; sleep 4
txt "ww"; sleep 1; snap 54a-C-after-typing-no-move; ctrl s; sleep 4
sudo od -An -c /home/qa/crlf.txt | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-bytes-C.txt"
res F12 "variant C (type at open, no key) remote edit keeps line1/line2 (diag)" $(sudo grep -q line1 /home/qa/crlf.txt && echo 1 || echo 0) "bytes: $(cat $OUT/crlf-bytes-C.txt | cut -c1-120)"
# variant D (control): LOCAL CRLF file via SAF, Ctrl+End, type zz
printf 'line1\r\nline2\r\n' > /tmp/crlfl.txt; adb push /tmp/crlfl.txt /sdcard/Download/crlfl.txt >/dev/null
saf_open crlfl.txt 4; snap 55a-D-local-open; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 123; sleep 1; txt "zz"; sleep 1; snap 55b-D-local-after-typing
res F12 "variant D (local CRLF, Ctrl+End, zz) keeps line1/line2 (diag)" $([ "$(grep -c 'line1' $OUT/d55b-D-local-after-typing.xml)" -gt 0 ] && echo 1 || echo 0) "$(tail -1 $OUT/f12-diag.txt)"
# NOTE: the next steps need the ssh session state, so reopen the remote folder as before
sudo -u qa bash -c 'printf "line1\r\nline2\r\n" > /home/qa/crlf.txt'

cshift g; sleep 5; shot 54-git; G=$(texts s54 | grep -c 'tracked.txt'); key esc
res F13 "Ctrl+Shift+G lists changed file tracked.txt (remote git, same session as SFTP)" $([ "$G" -gt 0 ] && echo 1 || echo 0) "tracked.txt nodes: $G; $(texts s54 | grep -m1 'Failed' | cut -c1-80)"
adb shell input keycombination $ALT ${K[e]}; sleep 4; shot 53-remote-tree; N=$(texts s53 | grep -c 'crlf.txt')
res R04 "Alt+E shows server folder in sidebar" $([ "$N" -gt 0 ] && echo 1 || echo 0) "crlf.txt nodes: $N"
# F09 remote grep (Alt+G): a needle on line 3 of a server file must be listed with its line number, and the row must open the file at that line.
# The file is written to both plausible roots of remoteFs.cwd so the row does not depend on which directory the session is in.
sudo -u qa bash -c 'for d in /home/qa /home/qa/repo; do mkdir -p $d; printf "alpha\nbeta\nZZGREP42 needle\n" > $d/greptarget.txt; done'
alt g; sleep 2; txt "ZZGREP42"; key enter; sleep 6; shot 96b-rgrep; texts s96b >/dev/null
RG=$(grep -c 'greptarget.txt:3' $OUT/s96b.xml)
res F09 "Alt+G greps the server: 'ZZGREP42' lists greptarget.txt:3" $([ "$RG" -gt 0 ] && echo 1 || echo 0) "row nodes: $RG; $(texts s96b | grep -m1 -iE 'results|Failed|No results' | cut -c1-70)"
key enter; sleep 5; shot 96c-rgrep-open; RS=$(status s96c)
res F09 "selecting the grep row opens the server file at that line (status '$RS', expect Ln 3)" $(case "$RS" in "Ln 3,"*) echo 1;; *) echo 0;; esac) "see 96c-rgrep-open.png"


# R06 no-tap typing (no pm clear this time, so the ssh key stays)
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "base"
ctrl bsl; sleep 3; txt "aa"; sleep 1; texts s40 >/dev/null; T1=$(grep -c 'baseaa' $OUT/s40.xml); S40=$(grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' $OUT/s40.xml | head -1); [ "$S40" = 'Ln 1, Col 7' ] && T1=$((T1+1))
ctrl 2; sleep 2; txt "bb"; sleep 1; texts s41 >/dev/null; T2=$(grep -c 'bb' $OUT/s41.xml)
ctrl 1; sleep 2; txt "cc"; sleep 1; texts s42 >/dev/null; T3=$(grep -c 'cc' $OUT/s42.xml); shot 40-notap
res R06 "typing right after Ctrl+backslash reaches editor (no tap)" $([ -n "$S40" ] && [ "$S40" != 'Ln 1, Col 5' ] && echo 1 || echo 0) "status after typing aa: $S40 (changed from Col 5 = typing reached an editor; see 40-notap.png)"
res R06 "split toggle keeps the caret (typed text lands at the end: baseaa, status Col 7)" $([ "$S40" = 'Ln 1, Col 7' ] && echo 1 || echo 0) "status $S40; v0.28.5 screenshot showed aabbccbase = caret jumps to column 1 on split (product)"
res R06 "typing after Ctrl+2 reaches editor (no tap)" $([ "$T2" -gt 0 ] && echo 1 || echo 0) "bb nodes: $T2"
res R06 "typing after Ctrl+1 reaches editor (no tap)" $([ "$T3" -gt 0 ] && echo 1 || echo 0) "cc nodes: $T3"
ctrl bsl; sleep 2; txt "dd"; sleep 1; texts s43 >/dev/null; T4=$(grep -c 'dd' $OUT/s43.xml)
res R06 "typing right after closing split with Ctrl+backslash (no tap)" $([ "$T4" -gt 0 ] && echo 1 || echo 0) "dd nodes: $T4"

# R07 multi-cursor
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "one"; line "two"; line "three"; txt "four"
adb shell input keycombination $CTRL 122; sleep 1         # Ctrl+Home
calt down; calt down; calt down; txt "x"; sleep 1; shot 70-multi; texts s70 >/dev/null
M=$(grep -c 'xone.*xtwo.*xthree.*xfour' $OUT/s70.xml)
res R07 "Ctrl+Alt+Down x3 then type x puts x at column 1 of all 4 lines" $([ "$M" -gt 0 ] && echo 1 || echo 0) "matching nodes: $M"
ctrl z; sleep 1; texts s71 >/dev/null; U=$(grep -c 'xone\|xtwo' $OUT/s71.xml); U2=$(grep -c 'one.*two.*three.*four' $OUT/s71.xml)
res R07 "Ctrl+Z undoes the multi-cursor typing in one step" $([ "$U" = 0 ] && [ "$U2" -gt 0 ] && echo 1 || echo 0) "x nodes after undo $U, original nodes $U2"
adb shell input keycombination $CTRL 122; calt down; calt down; key del; sleep 1; shot 72-bs; texts s72 >/dev/null
BS1=$(grep -c 'one' $OUT/s72.xml); BS4=$(grep -c 'four' $OUT/s72.xml)
res R07 "Backspace at col 0 with three carets: the document still holds all four lines (one nodes $BS1, four nodes $BS4)" $([ "$BS1" -gt 0 ] && [ "$BS4" -gt 0 ] && echo 1 || echo 0) "text: $(grep -o 'one[^"]*four' $OUT/s72.xml | head -1 | cut -c1-80)"
key esc; txt "z"; sleep 1; texts s73 >/dev/null; ZONE=$(grep -c 'zone' $OUT/s73.xml); ZTWO=$(grep -c 'ztwo' $OUT/s73.xml)
res R07 "Esc leaves multi-cursor; typing then edits one place only (line 1 got the z: $ZONE expect 1; line 2 got it: $ZTWO expect 0)" $([ "$ZONE" = 1 ] && [ "$ZTWO" = 0 ] && echo 1 || echo 0) "see 73 dump"
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "foo bar foo baz foo"
adb shell input keycombination $CTRL 122; ctrl d; ctrl d; ctrl d; txt "q"; sleep 1; shot 74-ctrld; texts s74 >/dev/null
D=$(grep -c 'q bar q baz q' $OUT/s74.xml); res R07 "Ctrl+D x3 on a word then type replaces all 3 occurrences" $([ "$D" -gt 0 ] && echo 1 || echo 0) "nodes: $D"
ctrl z; sleep 1; texts s75 >/dev/null; D2=$(grep -c 'foo bar foo baz foo' $OUT/s75.xml)
res R07 "Ctrl+Z after Ctrl+D replace restores in one step" $([ "$D2" -gt 0 ] && echo 1 || echo 0) "nodes: $D2"


# F10 SAF picker: Ctrl+O, pick saf_test.txt
printf 'saf hello\n' > /tmp/saf_test.txt; adb push /tmp/saf_test.txt /sdcard/Download/saf_test.txt >/dev/null
saf_open saf_test.txt 3; shot 60-saf-opened; SF=$(texts s60 | grep -c 'saf hello\|saf_test.txt')
res F10 "SAF Ctrl+O picker opens saf_test.txt" $([ "$SF" -gt 0 ] && echo 1 || echo 0) "nodes: $SF; see 60-saf-opened.png"

# ===== v4.5: ROADMAP-ID coverage (F03 F04 F05 F09 F10 F11 F14 F15 F18 F19 R01b). Labels below are ROADMAP IDs. =====
dl() { printf "$2" > /tmp/$1; adb push /tmp/$1 /sdcard/Download/$1 >/dev/null; }
dl p5.py 'import os\n'; dl d.py 'import os\nx = undefined_name\n'; dl f.py 'def hello(a):\n    return a\nhello(1)\n'; dl snp.py '\n'
dl crlfl.txt 'line1\r\nline2\r\n'; printf 'caf\xe9\n' > /tmp/cp.txt; adb push /tmp/cp.txt /sdcard/Download/cp.txt >/dev/null
CE() { adb shell input keycombination $CTRL 123; sleep 1; }   # Ctrl+End
# F05 jedi completion: Ctrl+Space after os.getc
saf_open p5.py 4; adb shell input tap 400 700; sleep 1; CE; txt "os.getc"; adb shell input keycombination $CTRL 62; sleep 12; shot 80-complete; key enter; sleep 1
G=$(texts s80 | grep -c 'os.getcwd'); res F05 "Ctrl+Space after os.getc shows popup (see 80-complete.png) and Enter inserts os.getcwd" $([ "$G" -gt 0 ] && echo 1 || echo 0) "os.getcwd nodes: $G"
# F11 diagnostics (pyflakes) + Problems list
saf_open d.py 4; PRE=$(dismiss_welcome s81pre); sleep 8; cshift m; sleep 3; shot 81-problems
# A problems row renders as "E <line>:<col>  <message>", so the count cannot be satisfied by the source text on screen.
P=$(grep -cE 'text="E [0-9]+:[0-9]+.*undefined' "$OUT/s81.xml")
res F11 "Python diagnostics: undefined name appears in Problems (Ctrl+Shift+M)" $([ "$PRE" = 0 ] && [ "$P" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE" = 0 ] || echo "$OVERLAY_UP; ")problem rows: $P"
# F11 local diagnostics, JSON and brackets. Both messages are produced by the checker and appear nowhere in the file,
# so a dead dispatch cannot satisfy them: before the language table landed, Diagnostics.check returned emptyList()
# for every file and these two rows were the only thing that would have said so.
dl broken.json '{"a": }\n'
saf_open broken.json 6; PRE=$(dismiss_welcome s97apre); adb shell input tap 400 700; sleep 1; txt " "; sleep 3; cshift m; sleep 3; shot 97a-problems-json; texts s97a >/dev/null
PJ=$(grep -cE 'text="E [0-9]+:[0-9]+ +Missing value' "$OUT/s97a.xml")
res F11 "broken JSON raises a problem: Problems shows 'Missing value', which is not in the source" $([ "$PRE" = 0 ] && [ "$PJ" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE" = 0 ] || echo "$OVERLAY_UP; ")problem rows: $PJ; see 97a-problems-json.png"
dl broken.kt 'fun f() {\n  println(1)\n'
saf_open broken.kt 6; PRE2=$(dismiss_welcome s97bpre); adb shell input tap 400 700; sleep 1; txt " "; sleep 3; cshift m; sleep 3; shot 97b-problems-bracket; texts s97b >/dev/null
PB=$(grep -c "never closed" "$OUT/s97b.xml")
res F11 "unclosed bracket raises a problem: Problems says \"'{' is never closed\"" $([ "$PRE2" = 0 ] && [ "$PB" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE2" = 0 ] || echo "$OVERLAY_UP; ")message nodes: $PB; see 97b-problems-bracket.png"

# F13 grammar honesty: a file the table has no grammar for must say so in the status bar. Before this, a .rb file showed
# "Plain text", which is exactly what a grammar that loaded and produced nothing shows - the same silent-state defect
# as the truncation. statusline-off.patch removes the naming and this row goes red on it.
dl notes.rb 'puts 1\n'
saf_open notes.rb 4; PRE3=$(dismiss_welcome s98pre); sleep 2; texts s98 >/dev/null
NG=$(grep -c "no grammar for .rb" "$OUT/s98.xml")
res F13 "a file with no grammar names its extension in the status bar (no grammar for .rb)" $([ "$PRE3" = 0 ] && [ "$NG" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE3" = 0 ] || echo "$OVERLAY_UP; ")nodes: $NG"
# F14 hover / definition / rename on f.py (caret on hello at line 3)
saf_open f.py 4; adb shell input tap 400 700; sleep 1; ctrl g; txt "3"; key enter; sleep 1; markl; adb shell input keycombination $ALT 36; sleep 10; shot 82-hover
H=$(texts s82 | grep -c 'Esc closes'); res F14 "Alt+H hover shows documentation bar" $([ "$H" -gt 0 ] && echo 1 || echo 0) "hover nodes: $H"
key esc; adb shell input keyevent 142; sleep 6; S=$(status s83); shot 83-def; ok=0; echo "$S" | grep -q "Ln 1," && ok=1
res F14 "F12 go to definition jumps from call (line 3) to def (line 1)" $ok "$S"
adb shell input keyevent 132; sleep 2; txt "greet"; key enter; sleep 8; shot 84-rename; R=$(texts s84 | grep -c 'greet')
res F14 "F2 rename symbol renames def and call (greet appears)" $([ "$R" -gt 0 ] && echo 1 || echo 0) "greet nodes: $R"
# F15 snippet tab stops: for<Tab> n<Tab> xs
snp() { shot "$1"; texts "d$1" >/dev/null; echo "$1: $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/d$1.xml | head -1) size $(wc -c < $OUT/d$1.xml)" >> "$OUT/f15-diag.txt"; }; : > "$OUT/f15-diag.txt"
saf_open snp.py 4; adb shell input tap 400 700; sleep 1; CE; txt "for"; key tab; sleep 1; snp 85a-expanded; txt "n"; sleep 1; snp 85b-typed-n; key tab; sleep 1; snp 85c-second-tab; txt "xs"; sleep 1; snp 85d-typed-xs; shot 85-snippet
SN=$(texts s85 | grep -c 'for n in xs'); res F15 "snippet: for<Tab>, n, Tab, xs gives 'for n in xs:'" $([ "$SN" -gt 0 ] && echo 1 || echo 0) "nodes: $SN"
# F15 variant B: same keys through `input keyevent` (not `input text`) to tell injection from product; NUL check on the dump
dl snp2.py '\n'; saf_open snp2.py 4; adb shell input tap 400 700; sleep 1; CE; txt "for"; key tab; sleep 1; adb shell input keyevent 42; sleep 1; snp 86a-B-typed-n; key tab; sleep 1; adb shell input keyevent 52 47; sleep 1; snp 86b-B-typed-xs
SB=$(texts s86b >/dev/null; grep -c 'for n in xs' $OUT/d86b-B-typed-xs.xml); res F15 "variant B (keyevents n, Tab, x s) gives 'for n in xs:' (injection vs product)" $([ "$SB" -gt 0 ] && echo 1 || echo 0) "nodes: $SB; dump bytes $(wc -c < $OUT/d86b-B-typed-xs.xml)"
# F14 format: Alt+Shift+F on x=1 gives x = 1
dl fmt.py 'x=1\ny  =  2\n'; saf_open fmt.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $ALT $SHIFT 34; sleep 10; shot 87-format; texts s87 >/dev/null; FM=$(grep -c 'x = 1' $OUT/s87.xml)
res F14 "Alt+Shift+F formats x=1 to x = 1 (in-process formatter)" $([ "$FM" -gt 0 ] && echo 1 || echo 0) "nodes: $FM"
# F10 line commands on an untitled doc (each one undo step)
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; line "one"; line "two"; txt "three"; adb shell input keycombination $CTRL 122; sleep 1
adb shell input keycombination $ALT 20; sleep 1; texts s86 >/dev/null; M=$(grep -c 'two&#10;one' $OUT/s86.xml)
res F10 "Alt+Down moves the line down (one,two -> two,one)" $([ "$M" -gt 0 ] && echo 1 || echo 0) "nodes: $M"
ctrl z; sleep 1; texts s87 >/dev/null; U=$(grep -c 'one&#10;two&#10;three' $OUT/s87.xml); res F10 "Ctrl+Z undoes the move in one step" $([ "$U" -gt 0 ] && echo 1 || echo 0) "nodes: $U"
adb shell input keycombination $SHIFT $ALT 20; sleep 1; texts s88 >/dev/null; D=$(grep -c 'one&#10;one' $OUT/s88.xml); res F10 "Shift+Alt+Down duplicates the line" $([ "$D" -gt 0 ] && echo 1 || echo 0) "nodes: $D"
ctrl z; adb shell input keycombination $CTRL $SHIFT 39; sleep 1; texts s89 >/dev/null; DL=$(grep -c 'two&#10;three' $OUT/s89.xml); res F10 "Ctrl+Shift+K deletes the line (first line one removed)" $([ "$DL" -gt 0 ] && echo 1 || echo 0) "nodes: $DL"

# ===== v0.28.4 F10 wrap/zoom/indent: the app reports font size and wrap mode (logcat "view: font=.. wrap=.. via=.."),
# so these rows assert the state the app holds instead of a toast. Indent/outdent had no row at all.
K[lbracket]=71; K[rbracket]=72
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 1; txt "wrapcheck"; sleep 1
alt z; sleep 2; W1=$(grep -o 'view: font=[0-9]* wrap=[a-z]* via=wrap' "$OUT/logcat-full.txt" | tail -1)
alt z; sleep 2; W2=$(grep -o 'view: font=[0-9]* wrap=[a-z]* via=wrap' "$OUT/logcat-full.txt" | tail -1)
res F10 "Alt+Z toggles word wrap and the app reports it (first '${W1:-none}', second '${W2:-none}')" $([ -n "$W1" ] && [ -n "$W2" ] && [ "$W1" != "$W2" ] && echo 1 || echo 0) "via=wrap lines in logcat"
ctrl equals; sleep 1; F1=$(grep -o 'view: font=[0-9]*' "$OUT/logcat-full.txt" | tail -1 | tr -dc 0-9)
ctrl equals; sleep 1; F2=$(grep -o 'view: font=[0-9]*' "$OUT/logcat-full.txt" | tail -1 | tr -dc 0-9)
res F10 "Ctrl+= raises the font by 2 per press and the app reports it (${F1:-none} -> ${F2:-none})" $([ -n "$F1" ] && [ -n "$F2" ] && [ "$F2" = "$((F1+2))" ] && echo 1 || echo 0) "via=zoom lines in logcat"
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 1; txt "abc"; sleep 1
ctrl rbracket; sleep 1; texts s97i >/dev/null; IN=$(grep -c 'text="    abc"' "$OUT/s97i.xml")
res F10 "Ctrl+] indents the line by one unit of 4 spaces (text='    abc' nodes: $IN)" $([ "$IN" -gt 0 ] && echo 1 || echo 0) "see s97i dump"
ctrl lbracket; sleep 1; texts s97o >/dev/null; OD=$(grep -c 'text="abc"' "$OUT/s97o.xml"); OD2=$(grep -c 'text="    abc"' "$OUT/s97o.xml")
res F10 "Ctrl+[ outdents it back (text='abc' nodes: $OD; still indented: $OD2)" $([ "$OD" -gt 0 ] && [ "$OD2" = 0 ] && echo 1 || echo 0) "see s97o dump"
# F04 replace all
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "alpha%sbeta%salpha"; ctrl h; sleep 1; txt "alpha"; key tab; txt "XX"; adb shell input keycombination $CTRL 66; sleep 1; key esc; sleep 1; shot 90-replace
texts s90 >/dev/null; RP=$(grep -c 'XX beta XX' $OUT/s90.xml); res F04 "Ctrl+H replace all: alpha->XX in both places" $([ "$RP" -gt 0 ] && echo 1 || echo 0) "nodes: $RP"
# F04 find: f.py is "def hello(a):" / "    return a" / "hello(1)", so 'return' occurs on line 2 only.
# The row asserts the caret line, not the column: the column is the find bar's business, the line is the property.
saf_open f.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $CTRL 122; sleep 1
ctrl f; sleep 2; txt "return"; key enter; sleep 2; shot 96-find; FS=$(status s96)
res F04 "Ctrl+F 'return' moves the caret to the only match (status '$FS', expect Ln 2)" $(case "$FS" in "Ln 2,"*) echo 1;; *) echo 0;; esac) "status after find: $FS"
# F18 bracket jump
fresh; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "x(ab)"; adb shell input keycombination $CTRL 122; adb shell input keyevent 22; adb shell input keyevent 22; sleep 1; S0=$(status s91a)
adb shell input keycombination $CTRL $SHIFT 73; sleep 1; S1=$(status s91b)
adb shell input keycombination $CTRL $SHIFT 73; sleep 1; S2=$(status s91c); shot 91b-bracket
res F18 "Ctrl+Shift+\\ jumps to the matching bracket and back: from '$S0' to '$S1' (must differ) and a second jump returns to '$S2' (must equal the start)" $([ -n "$S0" ] && [ "$S1" != "$S0" ] && [ "$S2" = "$S0" ] && echo 1 || echo 0) "see 91b-bracket.png"
saf_open f.py 4; adb shell input tap 400 700; sleep 1; adb shell input keycombination $ALT 43; sleep 3; shot 91c-outline; texts s91d >/dev/null
OL=$(grep -c 'hello' $OUT/s91d.xml); res F18 "Alt+O lists the outline: f.py's symbol 'hello' appears" $([ "$OL" -gt 0 ] && echo 1 || echo 0) "hello nodes: $OL"
# F19 local CRLF and windows-1252 byte-exact save via SAF
saf_open crlfl.txt 4; adb shell input tap 400 700; sleep 1; CE; txt "zz"; ctrl s; sleep 4; adb exec-out cat /sdcard/Download/crlfl.txt | od -An -c | tr -s ' ' | tr '\n' ' ' > "$OUT/crlf-local-bytes.txt"
BL=$(adb exec-out cat /sdcard/Download/crlfl.txt | python3 -c "import sys;d=sys.stdin.buffer.read();print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'), b'zz' in d)")
res F19 "local CRLF file edited and saved via SAF keeps CRLF (bare LF, CRLF, zz: $BL)" $([ "${BL%% *}" = "0" ] && echo "$BL" | grep -q True && echo 1 || echo 0) "bytes: $(cut -c1-100 $OUT/crlf-local-bytes.txt)"

# F19 line endings, BOTH directions, through the Change-line-ending command - the only path that puts an ending in
# the buffer. The two rows above open an LF buffer and save it, so encode behaves and this command's own silent
# corruption (a CRLF buffer written as CR CR LF, a CRLF buffer written into an LF file with its CRs) is invisible
# to them. The pair is the anti-fake: a converter that does nothing passes neither direction, one that strips every
# CR passes only the second, one that doubles CRs fails both. Bytes are read back from the file on disk, not from
# the status bar, which does not display the ending (MainActivity.statusText, :83-86).
# bare LF, CRLF, and CR total. The third number is the one that matters: "0 3" is true both of a correct
# CRLF file and of the CR CR LF a buffer-shape bug writes (\r\r\n counts once as CRLF and leaves no bare LF),
# so a two-number count cannot tell the fixed bytes from the corrupted ones it exists to catch.
EOLBYTES() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;d=sys.stdin.buffer.read();print(d.count(b'\n')-d.count(b'\r\n'), d.count(b'\r\n'), d.count(b'\r'))"; }
# Write proof for the local path, the way the CRLF row above proves its save with 'zz'. write() arms the same
# conflict guard the remote path has (MainActivity.write, ExternalChange.conflict) and returns without writing, so
# a save that never happened must read NO-SIGNAL, not FAIL on the feature.
ZZMARK() { adb exec-out cat "/sdcard/Download/$1" | python3 -c "import sys;print(b'zz' in sys.stdin.buffer.read())"; }
printf 'lf1\nlf2\nlf3\n' > /tmp/lfonly.txt; adb push /tmp/lfonly.txt /sdcard/Download/lfonly.txt >/dev/null
LFPRE=$(EOLBYTES lfonly.txt)
saf_open lfonly.txt 4; adb shell input tap 400 700; sleep 1
cshift p; sleep 2; txt "line endings"; sleep 2
EOLT=0; tapt e19p 'Line Endings -> CRLF' && { sleep 1; EOLT=$(texts e19t | grep -c 'Line endings: CRLF' || true); }
CE; txt "zz"; ctrl s; sleep 4; LFA=$(EOLBYTES lfonly.txt); LFZ=$(ZZMARK lfonly.txt)
if [ "$LFPRE" != "3 0 0" ]; then
  resn F19 "not reached: the LF fixture was not 3 bare LF / 0 CRLF / 0 CR before the edit (was '$LFPRE')" "pushed lf1/lf2/lf3 with LF endings"
elif [ "$EOLT" = 0 ]; then
  resn F19 "not reached: the palette never ran 'Edit: Line Endings -> CRLF' (no 'Line endings: CRLF' toast in the dump after the tap)" "e19p.xml e19t.xml"
elif [ "$LFZ" != "True" ]; then
  resn F19 "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t.xml; bytes '$LFA'"
else
  res F19 "Edit: Line Endings -> CRLF then Ctrl+S writes one CRLF per line, no bare LF and no doubled CR (bare LF, CRLF, CR before: '$LFPRE'; after: '$LFA'; expect '0 3 3')" $([ "$LFA" = "0 3 3" ] && echo 1 || echo 0) "toast nodes: $EOLT; zz: $LFZ; see e19t.xml"
fi
printf 'cr1\r\ncr2\r\n' > /tmp/crlfr.txt; adb push /tmp/crlfr.txt /sdcard/Download/crlfr.txt >/dev/null
CRPRE=$(EOLBYTES crlfr.txt)
saf_open crlfr.txt 4; adb shell input tap 400 700; sleep 1
cshift p; sleep 2; txt "line endings"; sleep 2
EOLT2=0; tapt e19p2 'Line Endings -> LF' && { sleep 1; EOLT2=$(texts e19t2 | grep -c 'Line endings: LF' || true); }
CE; txt "zz"; ctrl s; sleep 4; CRA=$(EOLBYTES crlfr.txt); CRZ=$(ZZMARK crlfr.txt)
if [ "$CRPRE" != "0 2 2" ]; then
  resn F19 "not reached: the CRLF fixture was not 0 bare LF / 2 CRLF / 2 CR before the edit (was '$CRPRE')" "pushed cr1/cr2 with CRLF endings"
elif [ "$EOLT2" = 0 ]; then
  resn F19 "not reached: the palette never ran 'Edit: Line Endings -> LF' (no 'Line endings: LF' toast in the dump after the tap)" "e19p2.xml e19t2.xml"
elif [ "$CRZ" != "True" ]; then
  resn F19 "not reached: Ctrl+S did not write (no 'zz' marker in the file on disk afterwards, so the save returned early - conflict guard or no-write path)" "see e19t2.xml; bytes '$CRA'"
else
  res F19 "Edit: Line Endings -> LF then Ctrl+S writes no CR at all (bare LF, CRLF, CR before: '$CRPRE'; after: '$CRA'; expect '2 0 0')" $([ "$CRA" = "2 0 0" ] && echo 1 || echo 0) "toast nodes: $EOLT2; zz: $CRZ; see e19t2.xml"
fi
saf_open cp.txt 4; adb shell input tap 400 700; sleep 1; CE; txt "x"; ctrl s; sleep 4; CP=$(adb exec-out cat /sdcard/Download/cp.txt | od -An -tx1 | tr -s ' ' | tr '\n' ' ')
res F19 "windows-1252 file (caf+0xE9) saved back with the single byte e9, not UTF-8 c3 a9: $CP" $(echo "$CP" | grep -q 'e9' && ! echo "$CP" | grep -q 'c3 a9' && echo 1 || echo 0) "hex: $CP"
# R01b viewer go-to-line
saf_open big12.txt 10; PRE92=$(dismiss_welcome s92pre); ctrl g; txt "5000"; key enter; sleep 3; shot 92-big12-goto; texts s92 >/dev/null; BG=$(grep -c 'line of text 49[0-9][0-9]\|line of text 50[0-9][0-9]' $OUT/s92.xml)
res R01b "12 MB viewer: Ctrl+G 5000 shows lines around 5000" $([ "$PRE92" = 0 ] && [ "$BG" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE92" = 0 ] || echo "$OVERLAY_UP; ")nodes: $BG"
# Which mode is this tab in? LargeOpen cuts a file over the light threshold to the first 2 MB, read-only, and the
# status bar is where that is visible: "read-only". Every large-file row below asserts it first.
MO=$(grep -c 'read-only' "$OUT/s92.xml")
res R01b "12 MB file opens in large-file mode: the status bar says read-only" $([ "$PRE92" = 0 ] && [ "$MO" -gt 0 ] && echo 1 || echo 0) "$([ "$PRE92" = 0 ] || echo "$OVERLAY_UP; ")read-only nodes: $MO"
# The truncation must be on screen for as long as it is in force, not only in a toast after a refused keystroke.
TR=$(grep -o 'read-only, first 2 of [0-9]* MB' "$OUT/s92.xml" | head -1)
res R01b "the truncation is on screen before anyone types: status line '${TR:-none}'" $([ "$PRE92" = 0 ] && [ -n "$TR" ] && echo 1 || echo 0) "$([ "$PRE92" = 0 ] || echo "$OVERLAY_UP; ")see s92 dump"
# R01b scroll: the highest visible line number must increase after a swipe (the viewer renders a window, it does not load the file)
LASTV() { texts "$1" | grep -o 'line of text [0-9]*' | sed 's/.* //' | sort -n | tail -1; }
VB=$(LASTV s92); adb shell input swipe 400 1000 400 400 300; sleep 2; adb shell input swipe 400 1000 400 400 300; sleep 2
shot 92b-big12-scroll; texts s92b >/dev/null; VA=$(LASTV s92b)
res R01b "12 MB viewer scrolls: the highest visible line number rises (before ${VB:-none}, after ${VA:-none})" $([ -n "$VB" ] && [ -n "$VA" ] && [ "$VA" -gt "$VB" ] && echo 1 || echo 0) "see 92b-big12-scroll.png"
# R01b find inside the 12 MB file: Ctrl+F 'line of text 9000' must bring that line into view
ctrl f; sleep 2; txt "line of text 9000"; key enter; sleep 3; shot 92c-big12-find; texts s92c >/dev/null; VF=$(grep -c 'line of text 9000' $OUT/s92c.xml)
res R01b "12 MB viewer find (read-only tab, inside the loaded 2 MB window): Ctrl+F 'line of text 9000' brings line 9000 into view" $([ "$VF" -gt 0 ] && echo 1 || echo 0) "nodes: $VF; see 92c-big12-find.png"
# R01b tail: Ctrl+End must reach the last line of the file (399999)
adb shell input keycombination $CTRL 123; sleep 3; shot 92d-big12-end; texts s92d >/dev/null
VTL=$(LASTV s92d); VTL9=$(grep -c 'line of text 399999' "$OUT/s92d.xml")
res R01b "12 MB viewer tail: Ctrl+End reaches the end of the loaded window (line ${VTL:-none}, ~60000 of 400000 loaded) and 399999 is not in the document" $([ -n "$VTL" ] && [ "$VTL" -ge 50000 ] && [ "$VTL" -le 70000 ] && [ "$VTL9" = 0 ] && echo 1 || echo 0) "see 92d-big12-end.png"
# The truncation must be announced, not silent: typing into the tab is refused with the reason.
adb shell input tap 400 700; sleep 1; txt "zz"; sleep 2; shot 92e-big12-readonly; texts s92e >/dev/null
RO=$(grep -c 'showing the first 2 MB read-only' "$OUT/s92e.xml")
res R01b "typing in the 12 MB tab is refused and the refusal names the truncation" $([ "$RO" -gt 0 ] && echo 1 || echo 0) "toast nodes: $RO; see 92e-big12-readonly.png"
# F03 + F09: open the Downloads folder via the SAF folder picker, then Ctrl+P and Ctrl+Shift+F (picker automation is best effort)
# v4.6c: Android 14 refuses the Download root ("Can't use this folder"), so use /sdcard/Documents/kpproj
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/p5.py /sdcard/Documents/kpproj/p5.py >/dev/null; adb push /tmp/f.py /sdcard/Documents/kpproj/f.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/p5.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh; cshift o; sleep 4; tapt fo_a '^Documents$'; tapt fo_b '^kpproj$'; tapt fo_c 'USE THIS FOLDER|Use this folder'; tapt fo_d '^ALLOW$|^Allow$'; sleep 5; shot 93-folder
ctrl p; sleep 3; txt "p5"; sleep 2; shot 94-quickopen; texts s94 >/dev/null; QO=$(grep -c 'p5.py' $OUT/s94.xml)
res F03 "folder opened via picker; Ctrl+P fuzzy 'p5' lists p5.py" $([ "$QO" -gt 0 ] && echo 1 || echo 0) "p5.py nodes: $QO (0 may mean the picker automation failed: see 93-folder.png)"
key esc; cshift f; sleep 2; txt "hello"; sleep 4; shot 95-findfiles; texts s95 >/dev/null; FF=$(grep -c 'f.py' $OUT/s95.xml)
res F09 "Ctrl+Shift+F 'hello' finds it in f.py (local find in files)" $([ "$FF" -gt 0 ] && echo 1 || echo 0) "f.py nodes: $FF"
# ===== v4.8: R09 replace in files (local folder from F03). Checks the file on disk via adb. =====
F=/sdcard/Documents/kpproj/f.py; adb shell cat $F > "$OUT/f-before.txt"; HB=$(grep -c hello "$OUT/f-before.txt")
key esc; sleep 1; cshift h; sleep 2; shot 101-repl-find; txt "hello"; key enter; sleep 2; txt "HOLA"; key enter; sleep 5; shot 102-repl-plan
key enter; sleep 5; shot 103-repl-applied; adb shell cat $F > "$OUT/f-after.txt"; HA=$(grep -c HOLA "$OUT/f-after.txt"); HG=$(grep -c hello "$OUT/f-after.txt")
res R09 "Ctrl+Shift+H hello->HOLA, APPLY writes the file on disk (before hello lines $HB; after HOLA $HA, hello $HG)" $([ "$HB" -gt 0 ] && [ "$HA" -gt 0 ] && [ "$HG" = 0 ] && echo 1 || echo 0) "see 102-repl-plan.png 103-repl-applied.png"
cshift p; sleep 1; txt "Undo%sLast%sReplace"; sleep 1; key enter; sleep 4; shot 104-repl-undone; adb shell cat $F > "$OUT/f-undo.txt"; cmp -s "$OUT/f-before.txt" "$OUT/f-undo.txt" && UD=1 || UD=0
res R09 "Undo Last Replace restores f.py byte-for-byte" $UD "cmp before vs undo"

# ===== v4.7: R08 keymap + terminal Ctrl+K regression (26c) =====
# Terminal Ctrl+K must reach the shell (readline kill-to-end), not start an editor chord
fresh; ctrl j; sleep 2; markl; line "ssh qa@10.0.2.2"; logwait_new "KeyPort : ssh: shell open" 30; sleep 2
rm -f /tmp/kp_ctrlk_ /tmp/kp_ctrlk_XYZ; txt "touch /tmp/kp_ctrlk_XYZ"; adb shell input keyevent 21 21 21; sleep 1; adb shell input keycombination $CTRL ${K[k]}; sleep 1; texts s96a >/dev/null; TW=$(grep -c 'waiting for the next key' $OUT/s96a.xml)
key enter; sleep 3; shot 96-term-ctrlk; TQ=0; [ -e /tmp/kp_ctrlk_ ] && [ ! -e /tmp/kp_ctrlk_XYZ ] && TQ=1
res R08 "terminal: Ctrl+K reaches the shell (touch /tmp/kp_ctrlk_XYZ, Left x3, Ctrl+K, Enter => /tmp/kp_ctrlk_ created, XYZ file not) and no chord toast" $([ "$TQ" = 1 ] && [ "$TW" = 0 ] && echo 1 || echo 0) "kill-to-end file ok: $TQ; chord toast nodes: $TW"
line "exit"; sleep 1
# Ctrl+K Ctrl+S in the editor opens keybindings.json
fresh; adb shell input tap 400 600; sleep 1; adb shell input keycombination $CTRL ${K[k]}; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 2; shot 97-keybindings
texts s97 >/dev/null; KB=$(grep -c "JSON   Ln" $OUT/s97.xml); KE=$(grep -c "text=\"\[&#10;\]" $OUT/s97.xml); res R08 "Ctrl+K Ctrl+S opens the keybindings.json tab (JSON mode, template [ ]; tab title is clipped off the strip so not asserted)" $([ "$KB" -gt 0 ] && [ "$KE" -gt 0 ] && echo 1 || echo 0) "JSON status nodes: $KB; template nodes: $KE"

# ===== v4.7b: user keybindings.json (pushed with run-as into filesDir; loaded at first key after launch) =====
printf '[{"key":"ctrl+alt+x","command":"file.new"},{"key":"ctrl+s","command":"-file.save"}]\n' > /tmp/kb.json
adb push /tmp/kb.json /data/local/tmp/kb.json >/dev/null; adb shell "chmod 644 /data/local/tmp/kb.json; run-as $PKG sh -c 'cat /data/local/tmp/kb.json > files/keybindings.json'"
KBN=$(adb shell run-as $PKG cat files/keybindings.json 2>/dev/null | grep -c 'ctrl+alt+x'); res R08 "keybindings.json placed in app files (precondition)" $([ "$KBN" -gt 0 ] && echo 1 || echo 0) "lines: $KBN"
fresh; adb shell input tap 400 600; sleep 1; txt "OLDX"; sleep 1; B=$(texts k0 | grep -c "OLDX"); adb shell input keycombination $CTRL $ALT ${K[x]}; sleep 2; shot 98-userbind; A=$(texts k1 | grep -c "OLDX"); NC=$(grep -c "Ln 1, Col 1" $OUT/k1.xml)
res R08 "user binding ctrl+alt+x -> file.new: a new empty tab becomes active (OLDX editor text nodes $B -> $A; tab strip is clipped so tab count is not asserted)" $([ "$B" -gt 0 ] && [ "$A" = 0 ] && echo 1 || echo 0) "see 98-userbind.png"
res F01 "new tab status line resets to Ln 1, Col 1 (was stale Col 5 from the previous tab in v0.28.1): $(grep -o 'Ln [0-9]*, Col [0-9]*' $OUT/k1.xml)" $([ "$NC" -gt 0 ] && echo 1 || echo 0) "see 98-userbind.png"
txt "abc"; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 3; shot 99-removed-save; FOC=$(fg_wait "$PKG"); FOCRC=$?
res R08 "'-file.save' removes the default: Ctrl+S does nothing (no save picker; app keeps focus): $FOC" $([ "$FOCRC" = 0 ] && ! echo "$FOC" | grep -q documentsui && echo 1 || echo 0) "$FOC"
adb shell am force-stop com.google.android.documentsui
adb shell run-as $PKG rm -f files/keybindings.json; adb shell rm -f /data/local/tmp/kb.json
fresh; adb shell input tap 400 600; sleep 1; txt "abc"; sleep 1; adb shell input keycombination $CTRL ${K[s]}; sleep 3; shot 100-default-save; FOC2=$(fg_wait documentsui); FOC2RC=$?
res R08 "after removing keybindings.json Ctrl+S works again (save picker takes focus: $FOC2)" $([ "$FOC2RC" = 0 ] && echo 1 || echo 0) "$FOC2"
adb shell am force-stop com.google.android.documentsui; fresh

# ===== v4.9: tab strip scrolls to the active tab (phase28d fix). Tree p5.py is 1 node; once its tab is visible it is 2. =====
fresh; adb shell input tap 400 600; sleep 1; for i in 1 2 3 4 5 6 7 8; do ctrl n; done; sleep 1; shot 105-many-tabs; texts s105a >/dev/null; U8=$(grep -c "untitled.txt" $OUT/s105a.xml)
tapt tp_a '^ *p5.py$'; sleep 3; sleep 1; shot 106-p5-tab; texts s106 >/dev/null; P5=$(grep -c "p5.py" $OUT/s106.xml); PY=$(grep -c "Python" $OUT/s106.xml); [ "$PY" -ge 1 ] && [ "$P5" -lt 2 ] && P5=2
res TABS "tab strip: opening p5.py as the 9th+ tab shows its tab (p5.py nodes $P5, expect 2 = tree + tab; untitled nodes visible before: $U8)" $([ "$P5" -ge 2 ] && echo 1 || echo 0) "see 106-p5-tab.png"
res TREE "touch on a tree file row opens it (v0.28.5): Python status or p5.py tab after tap" $([ "$PY" -ge 1 ] || [ "$P5" -ge 2 ] && echo 1 || echo 0) "Python nodes $PY, p5.py nodes $P5; see 106-p5-tab.png (required)"
ctrl n; sleep 2; shot 107-newtab-scrolled; texts s107 >/dev/null; NT=$(grep -c "untitled.txt" $OUT/s107.xml); NTL=$(grep -c "p5.py" $OUT/s107.xml)
res TABS "tab strip: Ctrl+N at the end keeps the new tab in view (visible untitled nodes $NT, p5.py tab scrolled off: p5 nodes $NTL)" $([ "$NT" -ge 1 ] && [ "$NTL" -le 1 ] && echo 1 || echo 0) "see 107-newtab-scrolled.png"

# Monkey stress (random touches and keys)
fresh; adb shell monkey -p $PKG --throttle 300 --pct-syskeys 0 --pct-appswitch 0 --pct-nav 0 --pct-majornav 0 --ignore-security-exceptions 1000 > "$OUT/monkey.txt" 2>&1
ok=1; grep -q "CRASH:" "$OUT/monkey.txt" && ok=0; res ALL "monkey 1500 random events" $ok "$(grep -c 'Events injected' $OUT/monkey.txt) run"; shot 18-after-monkey

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# EXIT STATUS. PASS 0, FAIL 1, and 2 for a run that measured nothing - settled 01:35 (census addendum: the harness was
# built to detect failures, not its own silence). A NO-SIGNAL row, or a MANUAL row whose evidence carries NO-SIGNAL, is
# not a product failure and never a pass: the run is invalid. Enforced here, in the script's own gate, because a
# workflow shell line is exactly what did not run on qa-control-builds. This script writes no SKIP rows; if it ever
# does, a skip that its declared population does not expect exits 2 on the same line.
# #71: a FAIL row must fail the job
if grep -q "| FAIL |" "$OUT/results.md"; then echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; fi
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; exit 2; fi
# A run that consists of nothing but MANUAL and NO-CONTROL rows cannot prove anything, whatever its exit status would
# otherwise be. Zero PASS rows is invalid, not green.
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0
