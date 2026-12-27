#!/usr/bin/env bash
# WHERE IS THE SHELL AFTER THE ROOT SWITCH, AND IS IT THE SAME SHELL.
#
# Run 49082779305 got through its controls and measured this: TEP-WITNESS PASS, TEP-ACCESS PASS, TEP-CWD-ROOT PASS (a
# relative write on the granted root landed there and held the fixture line), then TEP-CWD-SUB FAIL - after the keyboard
# root switch the relative write landed in the granted root, not in sub/. Two readings fit that, and they are different
# findings: the same shell never changed directory, or a new shell started in the granted root. That run could not tell
# them apart, because the pid it tried to read after the switch never arrived (pids.txt: pid_before=6320, pid_after empty).
#
# This script asks the shell itself, in writing, on the device: `pwd` and `$$` are redirected to absolute paths that adb
# can read, before and after the switch. Nothing here is read from the pane, which after a hide/show can hold the previous
# session's text (run 49082779305's pane-open2.xml ends at the pid1 command while the later command still executed).
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: term_cwd_identity.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-cwd-identity-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/panel.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

CTRL=113; SHIFT=59; ENTER=66; DOWN=20
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; esac; adb shell input keyevent "$1"; }
# THE CHORD'S FINAL KEY IS A NAME, NOT A CODE. This file used to pass its argument straight to keycombination, so
# `ctrl p` sent Ctrl+P and `ctrl p` pressed NOTHING - the same helper speaking two contracts, one of them silent, which
# is what lib/screen.inc.sh's ctrl speaks instead: a name, resolved through the one map in lib/keycodes.inc.sh. The 40
# call sites in the thirteen files that did this were converted with a table showing each old code and its new name
# resolving to the same number. A name this map cannot resolve is a refusal that says so, never a no-op.
ctrl() {
  local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$k"
}
cshift() {
  local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$SHIFT" "$k"
}
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this resn is a local
  # copy and never called it; the row keeps its reason and gains the names it could not stand on, so the cell says
  # which file and why the verdict changed.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
# SESSION-SAME COMES FIRST. Run 49083752483 answered the cwd question (pwd said the granted root both times) and then stopped
# before the session row could be emitted, although its own before.txt and after.txt both carry pid 6645 - the answer was in
# the evidence and the ledger did not show it. The row that identifies the process now goes first, so a directory that did not
# move is always accompanied by the fact that it was the same shell.
ROWS=(SESSION-SAME CWD-AFTER)
FEAT=(
 'the shell that answers after the terminal is hidden and shown again is the same process, so a directory that did not move is this session not moving and not a new shell starting somewhere else'
 'after the keyboard root switch the shell runs in the child folder: pwd, redirected to a device file, names that folder')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"; done
  return 1; }
PROBE_WHY=""
probe() { # $1 = dump name : 0 with a certified dump, 1 with PROBE_WHY naming what the attempt hit
  # THE REASON IS THE TREE'S OWN DUMP'S, WORD FOR WORD. This file carried its own three-attempt loop and then one bare
  # `uiautomator dump --compressed`, and when uiautomator printed nothing its whole diagnosis was "(exit 137): " with
  # nothing after the colon - the sentence that sent two lanes to a picker that was on screen and correct on 2026-12-25.
  # lib/dump.inc.sh already retries, asks for --compressed once when the plain dump comes back empty, and names the exit
  # status, the elapsed seconds, the attempt and whether the command said anything at all. So this asks it, and keeps
  # the two names its callers read: PROBE_WHY for the sentence, and the return code for the branch.
  PROBE_WHY=""
  if dump_to "$1"; then return 0; fi
  PROBE_WHY="$(dump_reason)"
  return 1
}
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
control_tap() { local name=$1 label=$2 xy
  probe "$name" || return 2
  xy=$(python3 - "$OUT/$name.xml" "$label" <<'PYC'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1]
    d = (re.search('content-desc="([^"]*)"', n) or [None, ''])[1]
    if sys.argv[2] not in (t, d):
        continue
    b = (re.search('bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n) or None)
    if not b:
        continue
    x1, y1, x2, y2 = map(int, b.groups())
    print('%d %d' % ((x1 + x2) // 2, (y1 + y2) // 2)); raise SystemExit(0)
raise SystemExit(1)
PYC
)
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; sleep 1.5; return 0
}
dev_read() { adb exec-out cat "$1" 2>/dev/null | tr -d '\r'; }
dev_has() { adb shell "test -f $1" >/dev/null 2>&1; }
wait_pane() { local name=$1 n=${2:-12} i=0
  while [ "$i" -lt "$n" ]; do
    i=$((i+1)); dump "$name" >/dev/null 2>&1; pane_state "$name"
    case "$PANE_CLASS" in text|content-desc) return 0 ;; esac
    sleep 1
  done
  return 1; }
# THE COMMAND IS RETYPED, NOT ASSUMED. After the panel is shown again the pane can still hold the previous text, so vline's
# read-back can fail on a shell that is perfectly able to run the command; three attempts with the device file as the
# answer is what makes a miss a miss.
dev_cmd() { # command line, the absolute file it writes, seconds per attempt
  local cmd=$1 f=$2 n=${3:-8} try=0 i
  while [ "$try" -lt 3 ]; do
    try=$((try+1))
    adb shell rm -f "$f" >/dev/null 2>&1
    if vline "$cmd"; then
      i=0
      while [ "$i" -lt "$n" ]; do i=$((i+1)); dev_has "$f" && return 0; sleep 1; done
    fi
    sleep 2
  done
  return 1
}
skipaf() { # 0 when no dialog is up or it is gone afterwards; 1 only when it is still there
  probe af 2>/dev/null || return 0
  xml_has af 'Allow all files access' || return 0
  # THE BUTTON IS TAPPED WHEN IT IS THERE AND BACK DISMISSES IT WHEN IT IS NOT. Run 49084523868 reported "the dialog is up
  # and the tap on NOT NOW did not land" while its own stop screenshot is the Welcome screen with no dialog: the function it
  # called was not defined in that script at all, so the guard fired on a command that does not exist.
  if control_tap afn 'NOT NOW'; then sleep 2; else adb shell input keyevent 4; sleep 2; fi
  probe af2 2>/dev/null || return 0
  if xml_has af2 'Allow all files access'; then SKIPAF_WHY="the all-files dialog is still up after NOT NOW and Back"; return 1; fi
  printf 'setup: the all-files dialog was dismissed\n' >> "$OUT/setup.txt"
  return 0
}
run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true'   # appended: a plain trap here would take the exit chain out of the path
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local sub=$dir/sub
  local TAG; TAG=$(date -u +%H%M%S)
  local PB=$dir/pwd-before-$TAG.txt
  local PA=$dir/pwd-after-$TAG.txt
  local IB=$dir/pid-before-$TAG.txt
  local IA=$dir/pid-after-$TAG.txt
  { printf 'tag=%s\npwd_before=%s\npwd_after=%s\npid_before=%s\npid_after=%s\n' "$TAG" "$PB" "$PA" "$IB" "$IA"; } > "$OUT/paths.txt"
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  { printf 'appops after clear: %s\n' "$(storage_grant)"; } >> "$OUT/setup.txt"
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4

  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi

  # ---- the shell's own answer, before the switch -------------------------------------------------------
  STAGE=0
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  wait_pane pane-open 12 || { blocked open "no TerminalPane node appeared within 12s of Ctrl+J, so there was no terminal to read (see pane-open.xml)"; return 1; }
  idle_wait tep-open 15 || { blocked open "the terminal did not reach a prompt after Ctrl+J (see tep-open.xml)"; return 1; }
  dev_cmd "pwd > $PB" "$PB" 8 || { blocked before "the shell never wrote $PB, so it did not run a command on the granted root"; return 1; }
  dev_cmd "echo \$\$ > $IB" "$IB" 8 || { blocked before "the shell never wrote $IB, so its process id on the granted root is unknown"; return 1; }
  { printf 'pwd_before=%s\npid_before=%s\n' "$(dev_read "$PB")" "$(dev_read "$IB")"; } > "$OUT/before.txt"

  # ---- the switch, by keys -----------------------------------------------------------------------------
  STAGE=0
  ensure_hidden pane-hidden 4 || { blocked switch "the terminal panel could not be hidden, and the picker cannot be driven over it (panel.txt)"; return 1; }
  skipaf || { blocked switch "the app all-files dialog is up and the tap on NOT NOW did not land"; return 1; }
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe list-root || { blocked switch "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has list-root 'sub/' || { blocked switch 'the folder list does not show "sub/" (see list-root.xml)' fail; return 1; }
  key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
  probe list-in || { blocked switch "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
  xml_has list-in 'Use this folder: /sub' || { blocked switch 'the picker is not inside sub/ (list-in.xml)' fail; return 1; }
  key $ENTER; sleep 2
  probe switched || { blocked switch "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
  xml_has switched 'inner.py' || { blocked switch 'the tree does not show inner.py after the switch (switched.xml)' fail; return 1; }
  if xml_has switched 'flow.py'; then blocked switch 'the tree still shows the parent file flow.py, so the root did not move (switched.xml)' fail; return 1; fi
  frame switched


  STAGE=0
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  wait_pane pane-open2 12 || { blocked after "no TerminalPane node appeared within 12s of showing the panel again (see pane-open2.xml)"; return 1; }
  dev_cmd "pwd > $PA" "$PA" 8 || { blocked after "the shell never wrote $PA after the switch, so where it runs there is unknown (pane-open2.xml)" fail; return 1; }
  dev_cmd "echo \$\$ > $IA" "$IA" 8 || true
  { printf 'pwd_after=%s\npid_after=%s\n' "$(dev_read "$PA")" "$(dev_read "$IA")" ; } > "$OUT/after.txt"
  frame after

  # ---- SESSION-SAME FIRST: is the shell that answered the same process? ---------------------------------
  STAGE=0
  local ib ia
  ib=$(dev_read "$IB"); ia=$(dev_read "$IA")
  if [ -z "$ia" ]; then
    blocked session "the shell did not write its process id after the switch, so this run cannot tell a new shell from the same one (after.txt)"; return 1
  fi
  if [ "$ib" = "$ia" ]; then
    res SESSION-SAME "${FEAT[0]}" 1 "before.txt after.txt (same pid $ib before and after the switch)"
  else
    blocked session "the shell answering after the switch is a different process (pid $ib before, $ia after), so its directory is a new session starting directory, not one that moved (before.txt after.txt)" fail; return 1
  fi

  # ---- CWD-AFTER: where does that shell say it is? ------------------------------------------------------
  STAGE=1
  local pa; pa=$(dev_read "$PA")
  case "$pa" in
    */KpFlow/sub) res CWD-AFTER "${FEAT[1]}" 1 "paths.txt before.txt after.txt (pwd after the switch: $pa)" ;;
    */KpFlow)     blocked after "the shell runs in the granted root, not in the child folder: pwd after the switch says $pa (after.txt)" fail; return 1 ;;
    '')           blocked after "pwd wrote nothing to $PA, so the shell did not answer after the switch (after.txt)" fail; return 1 ;;
    *)            blocked after "the shell runs in a directory that is neither the child folder nor the granted root: pwd says $pa (after.txt)" fail; return 1 ;;
  esac
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
