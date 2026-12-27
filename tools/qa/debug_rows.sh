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
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-dbg-out}; PKG=app.keyport.ide; ADB=${ADB:-adb}
MARK=/home/qa/dbgm; FIX=/home/qa/dbg.py
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read()/count_occurrences(): a count that can say the read failed
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
# THE COLD START IS THE LIBRARY'S NOW (kp-188), AND THIS FILE'S SHAPE DIFFERED IN TWO WAYS. It called $ADB rather than
# adb, and the library calls adb: this script sets ADB for its own commands and the app-start steps now use the plain
# binary, which is the same one on every run this tree has. It also waited forty dumps with NO ANR-dialog handling at all,
# so a dialog left on screen was read as whatever came next; the library dismisses through tapt 'Wait|Close app|OK' and
# restarts the app. THAT IS THE ONE WAY A VERDICT COULD MOVE, and if a row below changes across this commit the question
# is whether the old verdict was the dialog, which a run answers and this comment cannot. The wait is clock-bounded now
# rather than forty dumps, so runtimes either side of this commit are not comparable.
. "$(dirname "$0")/lib/sshkey.inc.sh"   # the one copy of the app-key step: guard, read-back, sshd log
. "$(dirname "$0")/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: the panel is a toggle, so read it
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

# THE HELPERS THIS SCRIPT'S SSHKEY ROUTES NEED. lib/sshkey.inc.sh reads the terminal panel state through ensure_panel /
# ensure_hidden instead of pressing Ctrl+J and Ctrl+` blind, so the lib and the assertion have to be here, at top level,
# before the first device interaction. A missing include is exit 3, never a blind press.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
$ADB wait-for-device
$ADB logcat -c
$ADB logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
F9=139; F10=140; F11=141; F6=136; F5=135
ctrl()  { $ADB shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ $ADB shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
fkey()  { $ADB shell input keyevent "$1"; sleep 1; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; $ADB shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
shot()  { $ADB exec-out screencap -p > "$OUT/$1.png"; }
# THE SCREEN READ IS THE HELPER'S, NOT THIS SCRIPT'S. The local body ran `uiautomator dump` and `exec-out cat` with their
# statuses discarded, so a dump that failed left /sdcard/u.xml holding the previous screen and every row below judged an
# image of the past (lib/dump.inc.sh's header carries the measurement: r16r.xml byte-identical to r16pre.xml). The helper
# returns non-zero and sets DUMP_REASON instead, and lib/row_cells.inc.sh's res() abstains on it - so the rows here did not
# change and none of them can now report the product from a screen nobody read.
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
stln()  { status "$1" | sed -E 's/Ln ([0-9]+),.*/\1/'; }
stlnr() { local v=""; for i in 1 2 3; do v=$(stln "$1"); [ -n "$v" ] && break; sleep 1; done; echo "$v"; }
alive() { $ADB shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif ADB get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does what this body did and one thing more: it
# writes the app's state at the row's end and any crash in the row's window into the evidence, which is the reading
# this body left to the reader to infer. The verdict is unchanged - this file's rows were MANUAL on every path and
# stay MANUAL - and the only difference on the four paths is that clause.
   # PRECONDITION: the row could not reach its subject; never a PASS, never a FAIL on the feature; row_window_close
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
# DBG4 has its own fixture and its own marks (m5..m8), so adding it cannot move a line under DBG1-DBG3: the step
# rows need a function call to step into, and the old fixture has none. Line 5 is the call, line 3 the first line
# of the body, line 6 the line after the call.
mkstep() { local d=$1; printf "def f():\n    open('%s/m6','w').write('6')\n    open('%s/m7','w').write('7')\nopen('%s/m5','w').write('5')\nf()\nopen('%s/m8','w').write('8')\n" "$d" "$d" "$d" "$d"; }
clearmarks5() { sudo -u qa rm -f "$MARK/m5" "$MARK/m6" "$MARK/m7" "$MARK/m8"; }
marks5() { local s="" m; for m in m5 m6 m7 m8; do if [ -f "$MARK/$m" ]; then s="$s$m=1 "; else s="$s$m=0 "; fi; done; echo "${s% }"; }
stepopen() { # $1 caret line: open dbgstep.py there, or set OPENWHY
  local t l tries
  for tries in 1 2; do
    rfile dbgstep.py; tapup; goto $1; sleep 1
    t=$(texts stepopen >/dev/null; grep -cE 'text="(● )?dbgstep\.py"' "$OUT/stepopen.xml"); l=$(stlnr stepopen2)
    [ "${t:-0}" -ge 1 ] && [ "$l" = "$1" ] && { OPENWHY=""; return 0; }
    fresh
  done
  OPENWHY="dbgstep.py was not open at line $1 after two tries (tab nodes ${t:-0}, status line '${l:-none}', stepopen.xml), so the step keys had no document to act on"; return 1
}
# An SSH shell in the terminal (the debug run sends pdb there, and the local BusyBox shell has no python3).
sshopen() {
  local L0 L1 i
  # THE MARK IS A COUNT OF A CAPTURE THIS FUNCTION MUST BE ABLE TO READ. A capture that could not be read gave L0=0, the
  # loop then waited for any 'ssh: shell open' line at all - including one an earlier row wrote - and reported the shell
  # open when the app had said nothing. SSHWHY is read by the callers' DETAIL, so the reason reaches the row.
  if ! logcount_capture 'ssh: shell open' -; then SSHWHY="$LC_WHY"; return 1; fi
  L0=$LC_N
  palcmd "Terminal: SSH connect"; sleep 1; txt "qa@10.0.2.2"; key enter; sleep 3
  for i in $(seq 1 30); do
    if ! logcount_capture 'ssh: shell open' -; then SSHWHY="$LC_WHY"; return 1; fi
    L1=$LC_N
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

# A row that cannot reach its subject is NO-SIGNAL, never FAIL. If a setup leg did not land, every row of the run
# is written as NO-SIGNAL with the setup reason and the run stops, instead of spending ten minutes on markers that
# no pdb can write. Row ids stay literals here: the index and the population check read them from this file.
stop_nosig() { # $1 setup reason
  resn DBG0 "runner python3 ($PYV), fixture /home/qa/dbg.py, ssh shell opens (control: $SSHOK, expect 1), remote dbg.py open with the caret on line 2" "$1"
  resn DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues" "setup: $1"
  if [ "${DBG_EXPECT_RED:-0}" = 1 ]; then resn DBG1-CONTROL "control: the same row against a build with the key route disabled must FAIL" "setup: $1"; fi
  resn DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3" "setup: $1"
  resn DBG3 "F5 runs the current file on the server and the program's own markers land" "setup: $1"
  resn DBG4 "F11 steps into the call (the body's first line runs, the line after the call does not)" "setup: $1"
  resn DBG5 "Shift+F11 steps back out of the call: no predicate yet (see the note on the asserting branch)" "setup: $1"
  resn DBG6 "Shift+F6 ends the debug session (F10 afterwards answers 'not debugging' instead of stepping)" "setup: $1"
  resn DBG7 "Shift+F5 re-runs the last command, not the file that is open now" "setup: $1"
  resn DBG8 "the paused line is marked and the editor's label says which line (readable from a dump)" "setup: $1"
  resn DBG9 "the paused-line mark follows the file that is paused, not the tab that is open" "setup: $1"
  printf '\n' >> "$OUT/results.md"; kill $LCPID 2>/dev/null; exit 0
}

# ---- fixtures on the runner, and the app's ssh key authorized ----
# SETUP IS PROVEN, NOT ASSUMED. Run 48359423868's DBG0 failed for a server that never had the app's key: the key read
# came back empty, the write was skipped silently, the terminal's ssh was refused ("Auth fail for methods
# publickey,password"), so the SFTP profile was never saved, dbg.py never opened (dbgopen.xml: the Welcome tab only,
# 'Ln 1, Col 1') and the row blamed the debugger for a fixture it never reached. The key step, its read-back and the
# sshd's own account of the handshake are lib/sshkey.inc.sh now: one copy, with the guard this file was missing.
sudo -u qa mkdir -p "$MARK"; clearmarks
mkfix "$MARK" | sudo -u qa tee "$FIX" >/dev/null
mkstep "$MARK" | sudo -u qa tee "${FIX%/*}/dbgstep.py" >/dev/null
sudo chown qa:qa "${FIX%/*}/dbgstep.py"; sudo chmod 644 "${FIX%/*}/dbgstep.py"
sudo chown qa:qa "$FIX"; sudo chmod 644 "$FIX"
PYV=$(sudo -u qa python3 -V 2>&1)
SSHOK=0
fresh clear
if ! sshkey_authorize; then shot dbg-key; stop_nosig "$SSHKEY_WHY"; fi
shot dbg-key
# One connect now, so the profile is saved and every row's SFTP open works without the shell.
SSHOK=0; fresh; tapup; sshopen && SSHOK=1
if [ "$SSHOK" = 0 ]; then
  # The app may have made a new identity between the write and the connect (a clear, or a regenerated key): authorize
  # whatever it holds now and give the handshake one more try before the row is called anything at all.
  sshkey_sshd_authline
  if sshkey_authorize; then sshopen && SSHOK=1; fi
fi
shot dbg-ssh
SETUPWHY=""
[ -n "$PYV" ] || SETUPWHY="python3 is missing for the qa login on the runner (python3 -V said '$PYV')"
[ -f "$FIX" ] || SETUPWHY="${SETUPWHY:+$SETUPWHY; }the fixture $FIX is not on the runner"
[ "$SSHOK" = 1 ] || SETUPWHY="${SETUPWHY:+$SETUPWHY; }the terminal's ssh shell never opened (control: 0, expect 1)${SSHKEY_AUTHLINE:+; sshd: $SSHKEY_AUTHLINE}"
if [ -n "$SETUPWHY" ]; then stop_nosig "$SETUPWHY"; fi

# ===== DBG0: the product leg. The setup legs above landed (python3 for the qa login, the fixture, an authorized
# key, an open shell), so what is left to judge is that the app opens the remote file with the caret on the line
# the breakpoint will be set on. =====
fresh
rfile dbg.py; tapup; goto 2; sleep 1
LN=$(stlnr dbg0); TT=$(texts dbg0 >/dev/null; grep -oE 'text="(● )?dbg\.py"' "$OUT/dbg0.xml" | head -1 | sed 's/text="//;s/"$//;s/^● //')
# The verdict judges what the sentence claims: the caret line AND the ssh control AND the tab. Before this, only the
# caret line was in the ok expression, so DBG0 could pass on a run whose terminal never got a shell - the row would
# have said "ssh shell opens (control: 0)" in its own evidence and still gone green.
res DBG0 "runner python3 ($PYV), fixture /home/qa/dbg.py, ssh shell opens (control: $SSHOK, expect 1), remote dbg.py open (tab '$TT') with the caret on line 2 (status 'Ln $LN')" $([ "$LN" = 2 ] && [ "$SSHOK" = 1 ] && [ -n "$TT" ] && echo 1 || echo 0) "dbg-key.png dbg-ssh.png dbg0.xml"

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
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; stopped at the breakpoint: $S1 (expect m1 only); after F10: $S2 (expect m1+m2, not m3); after F6: $S3 (expect m4)"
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
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; stopped at the breakpoint: $S1 (expect m1=1 m2=1 m3=0: line 2 toggled off, line 3 on)"
}

# ===== DBG3: F5 runs the current file on the server (Run: Run Current File), and the program's own side effects
# land. The marker files are written by the fixture itself, so the row judges what the program did rather than what
# the terminal painted - the terminal draws on a canvas and a dump cannot read a line of it. A build whose run route
# is dead writes nothing, which is why this row can go red on its own subject. =====
dbg3() {
  clearmarks; fresh; VERDICT=1; NOSIG=""
  dbgopen 2 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  sshopen; SSH=$?
  tapup; $ADB shell input keyevent $F5; sleep 3; shot dbg3-run
  waitmark m4 45; sleep 2; shot dbg3-done
  local S ok=0
  S=$(marks)
  [ "$SSH" = 0 ] && echo "$S" | grep -q 'm1=1 m2=1 m3=1 m4=1' && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; markers after F5: $S (expect m1..m4 all 1; a run that never started leaves all four 0)"
}

# ===== DBG4: F11 steps INTO the call and Shift+F11 steps back OUT. The step-into key is the one that can be confused
# with F10 without anyone noticing: a build that sends "next" instead of "step" runs the whole call, so the body's
# marks appear at once and the line after the call runs too. The verdict separates them by what has NOT happened yet:
# after F11 the body's first line has run and the line after the call has not. =====
dbg4() {
  clearmarks5; fresh; VERDICT=1; NOSIG=""
  stepopen 5 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; sleep 1; shot dbg4-bp
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; sleep 2; shot dbg4-start
  waitmark m5 45; sleep 4; shot dbg4-stop
  S1=$(marks5)
  # Three presses, and the count is measured rather than assumed: pdb stops BEFORE the line it is on, and entering a
  # function first stops on its def line, then on its first body line, and only the third press runs that line. A
  # step-over (what a mis-wired F11 sends) runs the whole call in one press, which is what m8 separates.
  fkey $F11; sleep 1; fkey $F11; sleep 1; fkey $F11; waitmark m6 25; sleep 3; shot dbg4-into
  S2=$(marks5)
  $ADB shell input keycombination $SHIFT $F11; waitmark m7 25; sleep 3; shot dbg4-out
  S3=$(marks5)
  fkey $F6; waitmark m8 25; sleep 2; shot dbg4-cont
  S4=$(marks5)
  local kin=0 kout=0
  [ "$SSH" = 0 ] && echo "$S1" | grep -q 'm5=1 m6=0 m7=0 m8=0' && echo "$S2" | grep -q 'm5=1 m6=1 m7=0 m8=0' && kin=1
  V_IN=$kin
  # Step-out: after Shift+F11 the program must be paused on the line after the call, which the app now says in
  # op=debug result=paused line=N (DebugKeys.pausedLine). A dead Shift+F11 leaves it on the body line it was on.
  PL=$(grep 'op=debug result=paused' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | tr -d '\r')
  [ "$SSH" = 0 ] && echo "$PL" | grep -q 'line=6' && kout=1
  V_OUT=$kout
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; at the stop: $S1 (expect m5 only); after three F11: $S2 (expect m6, and m7/m8 NOT yet - a build that steps over the call shows m8 here, a dead key shows m6=0); after Shift+F11: $S3 (evidence only, no verdict); after F6: $S4 (expect m8)"
}

# ===== DBG6: Shift+F6 ENDS the debug session. The terminal cannot be read, so the proof is the app's own answer
# afterwards: F10 with no session says "Not debugging" and writes id=pdb.notdebug (STATUS_IDS.md). While a session
# is live that line cannot appear - F10 steps the paused program instead. A build whose stop key does nothing keeps
# the session, so the count does not move and the row fails. =====
dbg6() {
  clearmarks5; fresh; VERDICT=1; NOSIG=""
  stepopen 5 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; sleep 1
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; sleep 2
  waitmark m5 45; sleep 3; shot dbg6-paused
  local N0 N1 ok=0
  if ! logcount_capture 'id=pdb.notdebug' -; then
    VERDICT=0; NOSIG="the logcat capture could not be read before the stop, so the 'not debugging' count was never observed: $LC_WHY"; DETAIL="$NOSIG"; return 0
  fi
  N0=$LC_N
  $ADB shell input keycombination $SHIFT $F6; sleep 2; shot dbg6-ended
  fkey $F10; sleep 2
  if ! logcount_capture 'id=pdb.notdebug' -; then
    VERDICT=0; NOSIG="the logcat capture could not be read after the stop, so the 'not debugging' count was never observed: $LC_WHY"; DETAIL="$NOSIG"; return 0
  fi
  N1=$LC_N
  [ "$SSH" = 0 ] && [ "${N1:-0}" -gt "${N0:-0}" ] && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; 'not debugging' lines before Shift+F6: $N0, after the stop and one F10: $N1 (expect greater - a session that survived the stop answers F10 by stepping, and writes nothing)"
}

# ===== DBG7: Shift+F5 re-runs the LAST command, not the file that is open now. The row runs dbg.py with F5, clears
# the marks, opens dbgstep.py so the active file is a different one, and presses Shift+F5: dbg.py's marks must come
# back and dbgstep's must stay absent. A build that re-runs the current file produces the opposite pair, and a dead
# key produces neither. =====
dbg7() {
  clearmarks; clearmarks5; fresh; VERDICT=1; NOSIG=""
  dbgopen 2 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  sshopen; SSH=$?
  tapup; $ADB shell input keyevent $F5; waitmark m4 45; sleep 2; shot dbg7-first
  local R1; R1=$(marks)
  clearmarks; clearmarks5
  stepopen 5 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  tapup; $ADB shell input keycombination $SHIFT $F5; waitmark m4 45; sleep 2; shot dbg7-rerun
  local R2 S5 ok=0
  R2=$(marks); S5=$(marks5)
  [ "$SSH" = 0 ] && echo "$R1" | grep -q 'm1=1 m2=1 m3=1 m4=1' && \
    echo "$R2" | grep -q 'm1=1 m2=1 m3=1 m4=1' && echo "$S5" | grep -q 'm5=0 m6=0 m7=0 m8=0' && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; after F5 on dbg.py: $R1 (expect all 1); dbgstep.py then opened, marks cleared, Shift+F5: $R2 (expect dbg.py's all 1 again) and dbgstep's $S5 (expect all 0 - a build that re-runs the open file shows marks here instead)"
}

# ===== DBG8: the paused line is marked, and a dump can see the mark. The arrow itself is drawn on the canvas, so
# the row reads the editor's accessibility label, which carries the line while paused and returns to "Code editor"
# when the session ends. A build with no mark has no label to read. =====
dbg8() {
  clearmarks5; fresh; VERDICT=1; NOSIG=""
  stepopen 5 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; sleep 1
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; waitmark m5 45; sleep 3; shot dbg8-paused
  local CD1 CD2 ok=0
  dump dbg8p >/dev/null 2>&1
  CD1=$(grep -o 'content-desc="[^"]*Paused at line [0-9]*[^"]*"' "$OUT/dbg8p.xml" | head -1 | sed 's/content-desc="//;s/"$//')
  $ADB shell input keycombination $SHIFT $F6; sleep 2; shot dbg8-ended
  dump dbg8e >/dev/null 2>&1
  CD2=$(grep -c 'Paused at line' "$OUT/dbg8e.xml" 2>/dev/null || true); CD2=${CD2:-0}
  [ "$SSH" = 0 ] && echo "$CD1" | grep -q 'Paused at line 5' && [ "${CD2:-0}" = 0 ] && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; paused: '$CD1' (expect 'Paused at line 5'); after Shift+F6 the label still says it on $CD2 nodes (expect 0)"
}

# ===== DBG9: the paused-line mark belongs to the file that is paused. One editor view serves every tab, so a mark
# that is not re-derived on a tab change stays on whatever the user opens next - the arrow drawn beside the wrong
# file's line, and the label telling a blind user they are paused in a file that is not running. The row pauses in
# dbgstep.py, opens dbg.py, and requires the mark to be gone; it then comes back to dbgstep.py and requires it back.
dbg9() {
  clearmarks5; fresh; VERDICT=1; NOSIG=""
  stepopen 5 || { VERDICT=0; NOSIG="$OPENWHY"; DETAIL="$OPENWHY"; return 0; }
  fkey $F9; sleep 1
  sshopen; SSH=$?
  tapup; $ADB shell input keycombination $CTRL $F5; waitmark m5 45; sleep 3
  local A B C ok=0
  dump dbg9a >/dev/null 2>&1
  if ! count_read "$OUT/dbg9a.xml" 'Paused at line 5'; then
    VERDICT=0; NOSIG="the dump taken after the re-run could not be read, so whether the mark landed was not measured: $LC_WHY"; DETAIL="$NOSIG"; return 0
  fi
  A=$LC_N
  rfile dbg.py; sleep 2; shot dbg9-other
  dump dbg9b >/dev/null 2>&1; B=$(grep -c 'Paused at line' "$OUT/dbg9b.xml" 2>/dev/null || true); B=${B:-0}
  rfile dbgstep.py; sleep 2; shot dbg9-back
  dump dbg9c >/dev/null 2>&1
  if ! count_read "$OUT/dbg9c.xml" 'Paused at line 5'; then
    VERDICT=0; NOSIG="the dump taken after coming back to the file could not be read, so whether the mark was still there was not measured: $LC_WHY"; DETAIL="$NOSIG"; return 0
  fi
  C=$LC_N
  [ "$SSH" = 0 ] && [ "${A:-0}" -ge 1 ] && [ "${B:-0}" = 0 ] && [ "${C:-0}" -ge 1 ] && ok=1
  VERDICT=$ok
  DETAIL="ssh=$([ "$SSH" = 0 ] && echo open || echo failed)${SSHWHY:+ ($SSHWHY)}; paused in dbgstep.py: $A nodes say 'Paused at line 5' (expect 1+); after opening dbg.py: $B nodes still say it (expect 0 - a mark carried across tabs lands on the wrong file); back in dbgstep.py: $C (expect 1+)"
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
    dbg3; V3=$VERDICT
    if [ -n "$NOSIG" ]; then resn DBG3 "F5 runs the current file on the server and the program's own markers land" "$NOSIG"
    else
      res DBG3 "F5 runs the current file on the server and the program's own markers land ($DETAIL)" $V3 "dbg3-*.png"
      res DBG3-CONTROL "control: the same row against a build with the run route disabled must FAIL (row verdict: $([ "$V3" = 1 ] && echo PASS || echo FAIL))" $([ "$V3" = 0 ] && echo 1 || echo 0) "$DETAIL"
    fi
    dbg4
    if [ -n "$NOSIG" ]; then
      resn DBG4 "F11 steps into the call (the body's first line runs, the line after the call does not)" "$NOSIG"
      resn DBG5 "Shift+F11 steps back out of the call: the app reports the paused line as the line after the call" "$NOSIG"
    else
      res DBG4 "F11 steps into the call (the body's first line runs, the line after the call does not) ($DETAIL)" $V_IN "dbg4-*.png"
      res DBG4-CONTROL "control: F11 against a build whose step keys are not wired must FAIL (row verdict: $([ "$V_IN" = 1 ] && echo PASS || echo FAIL))" $([ "$V_IN" = 0 ] && echo 1 || echo 0) "$DETAIL"
      dbg6; V6=$VERDICT
      if [ -n "$NOSIG" ]; then resn DBG6 "Shift+F6 ends the debug session (F10 afterwards answers 'not debugging' instead of stepping)" "$NOSIG"
      else
        res DBG6 "Shift+F6 ends the debug session (F10 afterwards answers 'not debugging' instead of stepping) ($DETAIL)" $V6 "dbg6-*.png"
        res DBG6-CONTROL "control: Shift+F6 against a build whose stop key is not wired must FAIL (row verdict: $([ "$V6" = 1 ] && echo PASS || echo FAIL))" $([ "$V6" = 0 ] && echo 1 || echo 0) "$DETAIL"
      fi
      dbg7; V7=$VERDICT
      if [ -n "$NOSIG" ]; then resn DBG7 "Shift+F5 re-runs the last command, not the file that is open now" "$NOSIG"
      else
        res DBG7 "Shift+F5 re-runs the last command, not the file that is open now ($DETAIL)" $V7 "dbg7-*.png"
        res DBG7-CONTROL "control: Shift+F5 against a build whose rerun key is not wired must FAIL (row verdict: $([ "$V7" = 1 ] && echo PASS || echo FAIL))" $([ "$V7" = 0 ] && echo 1 || echo 0) "$DETAIL"
      fi
      dbg8; V8=$VERDICT
      if [ -n "$NOSIG" ]; then resn DBG8 "the paused line is marked and the editor's label says which line (readable from a dump)" "$NOSIG"
      else
        res DBG8 "the paused line is marked and the editor's label says which line (readable from a dump) ($DETAIL)" $V8 "dbg8-*.png"
        res DBG8-CONTROL "control: the same row against a build with no paused-line mark must FAIL (row verdict: $([ "$V8" = 1 ] && echo PASS || echo FAIL))" $([ "$V8" = 0 ] && echo 1 || echo 0) "$DETAIL"
      fi
      dbg9; V9=$VERDICT
      if [ -n "$NOSIG" ]; then resn DBG9 "the paused-line mark follows the file that is paused, not the tab that is open" "$NOSIG"
      else
        res DBG9 "the paused-line mark follows the file that is paused, not the tab that is open ($DETAIL)" $V9 "dbg9-*.png"
        res DBG9-CONTROL "control: the same row against a build that carries the mark across tabs must FAIL (row verdict: $([ "$V9" = 1 ] && echo PASS || echo FAIL))" $([ "$V9" = 0 ] && echo 1 || echo 0) "$DETAIL"
      fi
      res DBG5 "Shift+F11 steps back out of the call: the app reports the paused line as 6, the line after the call (last op=debug: '$PL'; marks $S3)" $V_OUT "dbg4-*.png"
      res DBG5-CONTROL "control: Shift+F11 against a build whose step-out key is not wired must FAIL (row verdict: $([ "$V_OUT" = 1 ] && echo PASS || echo FAIL))" $([ "$V_OUT" = 0 ] && echo 1 || echo 0) "last op=debug: '$PL'"
    fi
  fi
else
  dbg1
  if [ -n "$NOSIG" ]; then resn DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues" "$NOSIG"
  else res DBG1 "F9 sets a breakpoint on the caret line, F10 steps one line, F6 continues ($DETAIL)" $VERDICT "dbg1-*.png"; fi
  dbg2
  if [ -n "$NOSIG" ]; then resn DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3" "$NOSIG"
  else res DBG2 "F9 toggles: off on line 2, on on line 3, pdb stops before line 3 ($DETAIL)" $VERDICT "dbg2-*.png"; fi
  dbg3
  if [ -n "$NOSIG" ]; then resn DBG3 "F5 runs the current file on the server and the program's own markers land" "$NOSIG"
  else res DBG3 "F5 runs the current file on the server and the program's own markers land ($DETAIL)" $VERDICT "dbg3-*.png"; fi
  dbg4
  if [ -n "$NOSIG" ]; then
    resn DBG4 "F11 steps into the call (the body's first line runs, the line after the call does not)" "$NOSIG"
    resn DBG5 "Shift+F11 steps back out of the call: the app reports the paused line as the line after the call" "$NOSIG"
  else
    res DBG4 "F11 steps into the call (the body's first line runs, the line after the call does not) ($DETAIL)" $V_IN "dbg4-*.png"
    dbg6
    if [ -n "$NOSIG" ]; then resn DBG6 "Shift+F6 ends the debug session (F10 afterwards answers 'not debugging' instead of stepping)" "$NOSIG"
    else res DBG6 "Shift+F6 ends the debug session (F10 afterwards answers 'not debugging' instead of stepping) ($DETAIL)" $VERDICT "dbg6-*.png"; fi
    dbg7
    if [ -n "$NOSIG" ]; then resn DBG7 "Shift+F5 re-runs the last command, not the file that is open now" "$NOSIG"
    else res DBG7 "Shift+F5 re-runs the last command, not the file that is open now ($DETAIL)" $VERDICT "dbg7-*.png"; fi
    dbg8
    if [ -n "$NOSIG" ]; then resn DBG8 "the paused line is marked and the editor's label says which line (readable from a dump)" "$NOSIG"
    else res DBG8 "the paused line is marked and the editor's label says which line (readable from a dump) ($DETAIL)" $VERDICT "dbg8-*.png"; fi
    dbg9
    if [ -n "$NOSIG" ]; then resn DBG9 "the paused-line mark follows the file that is paused, not the tab that is open" "$NOSIG"
    else res DBG9 "the paused-line mark follows the file that is paused, not the tab that is open ($DETAIL)" $VERDICT "dbg9-*.png"; fi
    res DBG5 "Shift+F11 steps back out of the call: the app reports the paused line as 6, the line after the call (last op=debug: '$PL'; marks $S3)" $V_OUT "dbg4-*.png"
  fi
fi
printf '\n' >> "$OUT/results.md"
kill $LCPID 2>/dev/null
