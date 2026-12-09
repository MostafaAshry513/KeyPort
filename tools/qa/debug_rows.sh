#!/usr/bin/env bash
# KeyPort R14 debug rows: pdb in the server terminal, F9 breakpoint toggle, F10 step, F6 continue.
# Usage: debug_rows.sh app-debug.apk outdir
#
# The pdb session runs on the CI runner's throwaway sshd (a real Linux host with a real python3),
# never the user's VPS. The fixture script writes one marker file per line on that host, so the
# verdict comes from WHICH pdb LINES ACTUALLY RAN, not from a toast, a screenshot or a default:
#   F9 sets a breakpoint on the caret line  -> pdb stops before that line (its marker is missing)
#   F10 executes exactly one line           -> the next marker appears and the one after it does not
#   F6 runs to the end                      -> the last marker appears
#
# The runner's throwaway sshd must have the app's key in authorized_keys before any row runs, and the handshake
# must actually complete: the setup block below proves both, and stops the run with NO-SIGNAL rows when it cannot,
# because a refused handshake is a fixture fault, not a debugger verdict.
# DBG_EXPECT_RED=1 runs the same steps as a control against a build whose pdb key route is disabled
# (tools/qa/mutations/pdb-route-off.patch or f9-off.patch). The row must FAIL on that build, and the
# DBG1-CONTROL row passes only when it does. A build where the row still passes fails the control.
APK=$1; OUT=${2:-dbg-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
MARK=/home/qa/dbgm; FIX=/home/qa/dbg.py
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
F9=139; F10=140; F6=136; F5=135
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { $ADB shell input keyevent "${K[$1]}"; sleep 0.6; }
fkey()  { $ADB shell input keyevent "$1"; sleep 1; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
dump()  { $ADB shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; $ADB exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
alive() { $ADB shell pidof $PKG >/dev/null; }
crashed(){ grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0; return 1; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
resn() { echo "| $1 | $2 | MANUAL | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 NO-SIGNAL $3"; }   # PRECONDITION: the row could not reach its subject; never a PASS, never a FAIL on the feature
# THE FILE IS PROVEN OPEN BEFORE F9 IS JUDGED. Run 48313065421's dbg1-start picture shows only the Welcome tab: no dbg.py, so no F9 had
# a line to land on and pdb never started, and DBG1/DBG2 reported FAIL for a window with no document in it. The tab strip is read
# (a node 'dbg.py', optionally with the modified dot) and so is the caret line; a file that did not open is retried once.
dbgopen() { # $1 caret line to goto; sets OPENWHY when the file is not open at that line
  local t l tries
  for tries in 1 2; do
    rfile dbg.py; tapup; goto $1; sleep 1
    t=$(texts dbgopen >/dev/null; grep -cE 'text="(● )?dbg\.py"' "$OUT/dbgopen.xml"); l=$(stlnr dbgopen2)
    [ "${t:-0}" -ge 1 ] && [ "$l" = "$1" ] && { OPENWHY=""; return 0; }
    fresh
  done
  OPENWHY="dbg.py was not open at line $1 after two tries (tab nodes ${t:-0}, status line '${l:-none}', dbgopen.xml), so F9 had no document to act on"; return 1
}
fresh() { $ADB shell am force-stop $PKG; [ "${1:-}" = clear ] && $ADB shell pm clear $PKG >/dev/null; sleep 1
  $ADB shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 40); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col' && break; done; sleep 1; }
goto()  { ctrl g; txt "$1"; key enter; sleep 1; }
tapup() { $ADB shell input tap 400 600; sleep 2; }   # F-keys need focus == EDITOR
palcmd(){ cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
# Open a remote file over SFTP: Ctrl+Shift+R lists the server folder, the typed name filters it, Down+Enter opens.
rfile() { cshift r; sleep 4; txt "$1"; sleep 1; key down; key enter; sleep 8; }
# ---- marker files: one per fixture line, written by the script itself on the runner ----
mkfix() { local d=$1; printf "open('%s/m1','w').write('1')\nopen('%s/m2','w').write('2')\nopen('%s/m3','w').write('3')\nopen('%s/m4','w').write('4')\n" "$d" "$d" "$d" "$d"; }
clearmarks() { sudo -u qa rm -f "$MARK/m1" "$MARK/m2" "$MARK/m3" "$MARK/m4"; }
marks() { local s="" m; for m in m1 m2 m3 m4; do if [ -f "$MARK/$m" ]; then s="$s$m=1 "; else s="$s$m=0 "; fi; done; echo "${s% }"; }
waitmark() { local i; for i in $(seq 1 ${2:-40}); do [ -f "$MARK/$1" ] && return 0; sleep 1; done; return 1; }
# An SSH shell in the terminal (the debug run sends pdb there, and the local BusyBox shell has no python3).
sshopen() {
  local L0 L1 i
  L0=$(grep -c 'ssh: shell open' "$OUT/logcat-full.txt" 2>/dev/null || true); L0=${L0:-0}
  palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
  for i in $(seq 1 30); do
    L1=$(grep -c 'ssh: shell open' "$OUT/logcat-full.txt" 2>/dev/null || true)
    [ "${L1:-0}" -gt "$L0" ] && return 0
    [ "$i" = 8 ] && { key down; key enter; }   # saved profile list instead of a text field
    sleep 1
  done
  return 1
}
$ADB install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
$ADB shell settings put global window_animation_scale 0
$ADB shell settings put global transition_animation_scale 0
$ADB shell settings put global animator_duration_scale 0

# ---- fixtures on the runner, and the app's ssh key authorized ----
# SETUP IS PROVEN, NOT ASSUMED. Run 48359423868's DBG0 failed for a server that never had the app's key: the
# write below was skipped silently whenever the key read came back empty, the terminal's ssh was refused ("Auth
# fail for methods publickey,password"), so the SFTP profile was never saved, dbg.py never opened (dbgopen.xml:
# the Welcome tab only, 'Ln 1, Col 1') and the row blamed the debugger for a fixture it never reached. r04_rows.sh
# stops on an empty key; this copy must stop too, and it must prove the write landed before a row judges anything.
sudo -u qa mkdir -p "$MARK"; clearmarks
mkfix "$MARK" | sudo -u qa tee "$FIX" >/dev/null
sudo chown qa:qa "$FIX"; sudo chmod 644 "$FIX"
PYV=$(sudo -u qa python3 -V 2>&1)
readpub() { $ADB shell run-as $PKG cat shared_prefs/keyport_ssh.xml 2>/dev/null | grep -o 'name="pub">[^<]*' | sed 's/name="pub">//'; }
fresh clear; palcmd "Terminal: Show SSH Public Key"; sleep 6
PUB=""; for i in $(seq 1 40); do PUB=$(readpub); [ -n "$PUB" ] && break; sleep 2; done
# The palette command is the only route that makes the app generate its identity (showKey generates on first use,
# then copies it). If it did not land, run the command again rather than typing 'key' into whatever has focus: a
# stray 'key' in the editor would be a second defect on top of this one.
for i in 1 2; do [ -n "$PUB" ] && break; palcmd "Terminal: Show SSH Public Key"; sleep 8; PUB=$(readpub); done
ctrl grave; sleep 1; shot dbg-key
# sshd refuses the key when ~/.ssh or authorized_keys carry the wrong owner or modes, so set both and then read the
# key back out of the file: a write that did not land must never look like a server that rejected a good key.
KEYWHY=""
if [ -z "$PUB" ]; then
  KEYWHY="the app's public key never appeared in shared_prefs/keyport_ssh.xml (Show SSH Public Key ran 3 times), so the server was never given a key to accept"
else
  sudo -u qa mkdir -p /home/qa/.ssh && sudo chown -R qa:qa /home/qa/.ssh && sudo chmod 700 /home/qa/.ssh \
    && printf '%s\n' "$PUB" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null \
    && sudo chmod 600 /home/qa/.ssh/authorized_keys && sudo chown qa:qa /home/qa/.ssh/authorized_keys
  sudo -u qa grep -qF "$PUB" /home/qa/.ssh/authorized_keys || KEYWHY="the app's public key could not be written to /home/qa/.ssh/authorized_keys (write or read-back failed)"
fi
# The sshd's own account of the handshake: 'Accepted publickey for qa' is proof the setup landed, 'Failed publickey'
# or 'Authentication refused' names a setup fault, and neither of those is a product verdict.
sshauth() { local f="$OUT/sshd-auth.txt"
  # qa-multi.yml starts the throwaway sshd with -E /tmp/sshd.log -o LogLevel=VERBOSE and chmods it 644: that log is
  # this job's own handshake record, and auth.log/journalctl are only a fallback for a runner that keeps one.
  { cat /tmp/sshd.log 2>/dev/null || sudo tail -n 300 /var/log/auth.log 2>/dev/null || sudo journalctl -u ssh --no-pager -n 300 2>/dev/null; } > "$f"
  AUTHLINE=$(grep -iE "publickey for qa|Connection closed by authenticating user qa|Authentication refused" "$f" | tail -1 | cut -c1-160)
}
# One connect now, so the profile is saved and every row's SFTP open works without the shell.
AUTHLINE=""; SSHOK=0; fresh; tapup; sshopen && SSHOK=1
if [ "$SSHOK" = 0 ]; then
  sshauth
  PUB2=$(readpub)
  if [ -n "$PUB2" ] && [ "$PUB2" != "$PUB" ]; then
    # the app made a new identity between the write and the connect (a clear, or a regenerated key): authorize
    # that one and give the handshake one more try before the row is called anything at all
    printf '%s\n' "$PUB2" | sudo -u qa tee /home/qa/.ssh/authorized_keys >/dev/null; sudo chmod 600 /home/qa/.ssh/authorized_keys
    if sshopen; then SSHOK=1; PUB=$PUB2; fi
  fi
fi
shot dbg-ssh

# A row that cannot reach its subject is NO-SIGNAL, never FAIL. If a setup leg did not land, every row of the run
# is written as NO-SIGNAL with the setup reason and the run stops, instead of spending ten minutes on markers that
# no pdb can write. Row ids stay literals here: the index and the population check read them from this file.
stop_nosig() { # $1 setup reason
  resn DBG0 "runner python3 ($PYV), fixture /home/qa/dbg.py, ssh shell opens (control: $SSHOK, expect 1), remote dbg.py open with the caret on line 2" "$1"
  resn DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues" "setup: $1"
  if [ "${DBG_EXPECT_RED:-0}" = 1 ]; then resn DBG1-CONTROL "control: the same row against a build with the key route disabled must FAIL" "setup: $1"; fi
  resn DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3" "setup: $1"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
}
if [ -n "$KEYWHY" ]; then stop_nosig "$KEYWHY"; fi
SETUPWHY=""
[ -n "$PYV" ] || SETUPWHY="python3 is missing for the qa login on the runner (python3 -V said '$PYV')"
[ -f "$FIX" ] || SETUPWHY="${SETUPWHY:+$SETUPWHY; }the fixture $FIX is not on the runner"
[ "$SSHOK" = 1 ] || SETUPWHY="${SETUPWHY:+$SETUPWHY; }the terminal's ssh shell never opened (control: 0, expect 1)${AUTHLINE:+; sshd: $AUTHLINE}"
if [ -n "$SETUPWHY" ]; then stop_nosig "$SETUPWHY"; fi

# ===== DBG0: the product leg. The setup legs above landed (python3 for the qa login, the fixture, an authorized
# key, an open shell), so what is left to judge is that the app opens the remote file with the caret on the line
# the breakpoint will be set on. =====
fresh
rfile dbg.py; tapup; goto 2; sleep 1
LN=$(stlnr dbg0); TT=$(texts dbg0 >/dev/null; grep -oE 'text="(● )?dbg\.py"' "$OUT/dbg0.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
res DBG0 "runner python3 ($PYV), fixture /home/qa/dbg.py, ssh shell opens (control: $SSHOK, expect 1), remote dbg.py open (tab '$TT') with the caret on line 2 (status 'Ln $LN')" $([ "$LN" = 2 ] && echo 1 || echo 0) "dbg-key.png dbg-ssh.png dbg0.xml"

# ===== DBG1: F9 sets a breakpoint on the caret line, Ctrl+F5 starts pdb, F10 steps exactly one line, F6 runs to the end.
# Expected marks: at the stop m1 only (stopped BEFORE line 2); after F10 m1+m2 (one line ran, line 3 did not); after F6 m4.
dbg1() {
  clearmarks; fresh; VERDICT=1; NOSIG=""
  dbgopen 2 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; sleep 1; shot dbg1-bp
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; sleep 2; shot dbg1-start
  waitmark m1 45; sleep 4; shot dbg1-stop
  S1=$(marks)
  fkey $F10; waitmark m2 25; sleep 3; shot dbg1-step
  S2=$(marks)
  fkey $F6; waitmark m4 25; sleep 2; shot dbg1-cont
  S3=$(marks)
  local ok=0
  [ "$SSH" = 0 ] && echo "$S1" | grep -q 'm1=1 m2=0 m3=0 m4=0' && \
    echo "$S2" | grep -q 'm1=1 m2=1 m3=0 m4=0' && echo "$S3" | grep -q 'm4=1' && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed); stopped at the breakpoint: $S1 (expect m1 only); after F10: $S2 (expect m1+m2, not m3); after F6: $S3 (expect m4)"
}
# ===== DBG2: F9 is a TOGGLE. F9 on line 2, F9 again on line 2 (off), F9 on line 3 (on): pdb must stop before
# line 3, so m1 and m2 ran and m3 did not. A dead F9 leaves no breakpoint (pdb stops on line 1: m1=0); an
# add-only F9 leaves both (pdb stops before line 2: m2=0). =====
dbg2() {
  clearmarks; fresh; VERDICT=1; NOSIG=""
  dbgopen 2 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; fkey $F9; goto 3; fkey $F9; sleep 1; shot dbg2-bp
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; sleep 2; shot dbg2-start
  waitmark m2 45; sleep 4; shot dbg2-stop
  S1=$(marks)
  fkey $F6; sleep 3; $ADB shell input keycombination $SHIFT $F6; sleep 2
  local ok=0
  [ "$SSH" = 0 ] && echo "$S1" | grep -q 'm1=1 m2=1 m3=0' && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed); stopped at the breakpoint: $S1 (expect m1=1 m2=1 m3=0: line 2 toggled off, line 3 on)"
}

# Every row id stays a literal after res / resn (the index and the population check read them from here): NOSIG set means the file
# never opened, which is NO-SIGNAL for each row of the run, otherwise the row's own verdict.
if [ "${DBG_EXPECT_RED:-0}" = 1 ]; then
  # Control run: the build under test has the pdb key route (or the F9 handler) disabled, so the row must fail.
  dbg1; V=$VERDICT
  if [ -n "$NOSIG" ]; then
    resn DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues" "$NOSIG"
    resn DBG1-CONTROL "control: the same row against a build with the key route disabled must FAIL" "$NOSIG"
  else
    res DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues ($DETAIL)" $V "dbg1-*.png"
    res DBG1-CONTROL "control: the same row against a build with the key route disabled must FAIL (row verdict: $([ "$V" = 1 ] && echo PASS || echo FAIL))" $([ "$V" = 0 ] && echo 1 || echo 0) "$DETAIL"
  fi
else
  dbg1
  if [ -n "$NOSIG" ]; then resn DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues" "$NOSIG"
  else res DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues ($DETAIL)" $VERDICT "dbg1-*.png"; fi
  dbg2
  if [ -n "$NOSIG" ]; then resn DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3" "$NOSIG"
  else res DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3 ($DETAIL)" $VERDICT "dbg2-*.png"; fi
fi
printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
