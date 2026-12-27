#!/usr/bin/env bash
# ONE CONTROL, TWO LEGS, SAME BUILD, SAME KEYS: run a read-only command in the terminal on the granted root, then switch the
# project root to a subfolder by keys and run the same kind of command again. The only thing that differs between the legs
# is the root switch, so if the first leg prints and the second does not, the switch is what changed the terminal; if
# neither prints, the harness is what is broken and the product is not on trial.
#
# LEG 2 WAITS FOR THE NEW SHELL RATHER THAN FOR A PROMPT. The switch restarts the terminal in the new folder, and a prompt
# that arrives before that restart is the OLD shell's: a row that types on it sends its command to the shell about to be
# replaced and reads an echo with no output. wait_shell_ready anchors on the pane's own 'project folder moved' line with a
# prompt after it, or on the app's 'Terminal restarted in' log line, and TSW-AFTER's cell names which one it used.
#
# AND TWO ROWS THAT ARE NOT ABOUT THE SWITCH: TSW-DRAW and TSW-ERRDRAW ask whether the pane draws a failing command's error
# line, with a command that succeeds beside it as the control. They live here because they need the same open, granted pane
# and the same reader, and they run BEFORE the switch because TSW-AFTER is red on the device today and blocked() writes
# every row after the one that stopped as "not run" - a pair placed after it would never measure anything.
#
# The folder itself is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: terminal_switch_control.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-term-switch-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
# EVERY INCLUDE HERE IS WRITTEN AS $(cd "$(dirname "$0")" && pwd)/lib/..., NOT $HERE/lib/..., ON PURPOSE. source_path_check.py
# resolves the first form and cannot follow a variable, so nine $HERE lines in this file were nine dynamic paths - the whole
# of its 150-against-141 ratchet. The form is longer and the check is the reason; do not tidy it back.
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/term_verified.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/panel.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/tsw.inc.sh"   # wait_shell_ready(): the new shell after a root switch, anchored and named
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
. "$(cd "$(dirname "$0")" && pwd)/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"     # dump_to(): what screen.inc.sh reads through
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
dump() { _fresh_dump "$1"; }
alive() { adb shell pidof "$PKG" >/dev/null; }
storage_grant() { adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(TSW-BEFORE TSW-DRAW TSW-ERRDRAW TSW-SWITCH TSW-AFTER)
FEAT=(
 'control leg 1 (granted root): Ctrl+J, a command typed and submitted, and its output drawn in the pane'
 'the pane draws the output of a command that succeeds, by absolute path, in the pane the error row below uses'
 "the pane draws the error line of a command that cannot succeed, naming the file and the shell's own reason"
 'keys: the project root moves to the child folder'
 'control leg 2 (child root): the same kind of command in the terminal, and its output drawn in the pane')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"; done
  return 1; }
PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason}"; sleep 1; done
  return 1; }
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

# picker_tap DUMP LABEL : 0 tapped, 1 the picker holds no such label (and the sentence names the ones it does), 2 the
# screen could not be read. TOP LEVEL ON PURPOSE: a helper defined inside the function that calls it is invisible to
# helper_defs_check - measured on 2026-12-25, which reported "terminal_switch_control.sh calls picker_tap, which nothing
# in this tree defines" for a definition that sat four lines above the call.
picker_tap() { # dump, label -> 0 tapped, 1 the sentence and the labels it did hold, 2 the screen was unreadable
  control_tap "$1" "$2"; local rc=$?
  [ "$rc" = 0 ] && return 0
  if [ "$rc" = 1 ]; then
    blocked picker "no node on the picker carries the label '$2' exactly; the dump holds: $(grep -o 'text="[^"]*"' "$OUT/$1.xml" 2>/dev/null | sed 's/text="//; s/"$//' | grep -v '^$' | head -12 | tr '\n' '|')"
  else
    blocked picker "the screen could not be read before the tap on '$2': ${PROBE_WHY:-no reason}"
  fi
  return 1
}
wait_line() { local want=$1 secs=${2:-12} prefix=$3 i
  sleep 1
  for i in $(seq 1 "$secs"); do
    if probe "$prefix-$i"; then
      pane_state "$prefix-$i"; printf '%s\n' "$PANE_TEXT" > "$OUT/$prefix.txt"
      printf '%s\n' "$PANE_TEXT" | grep -Fxq "$want" && return 0
    fi
    sleep 1
  done
  return 1; }
# A FAILING COMMAND'S ERROR LINE IS NOT MATCHED EXACTLY, AND THAT IS THE ROW'S CLAIM RATHER THAN A LOOSENED ONE. The prefix
# of the message belongs to whichever cat is on the device - "cat: <path>: No such file or directory" on toybox, a quoted
# form on others - so the two facts the row asserts are the two that carry its meaning: the shell NAMED THE FILE, and it
# said there is no such file. 3 is the toy prompt answering instead of a shell, which is not a reading of the error path.
wait_err() { # secs prefix -> 0 the error line is drawn, 3 the toy prompt answered, 1 neither within secs
  local secs=${1:-12} prefix=$2 i
  sleep 1
  for i in $(seq 1 "$secs"); do
    if probe "$prefix-$i"; then
      pane_state "$prefix-$i"; printf '%s\n' "$PANE_TEXT" > "$OUT/$prefix.txt"
      printf '%s\n' "$PANE_TEXT" | grep -Fq 'Unknown command' && return 3
      printf '%s\n' "$PANE_TEXT" | grep -F -- "$ERRFILE" | grep -Fq 'No such file or directory' && return 0
    fi
    sleep 1
  done
  return 1; }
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
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  # setup: the folder, by taps
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  # TWO DIFFERENT FAILURES, TWO DIFFERENT SENTENCES. control_tap returns 1 when no node carries the label exactly and 2
  # when the screen could not be read, and the old guard said "the tap did not land" for both with $PROBE_WHY appended -
  # which is empty on the first path, because the probe SUCCEEDED there. Measured on 2026-12-25: TSW-BEFORE abstained with
  # "the tap on Documents did not land" and no reason after it, and the ledger could not say whether the picker held no
  # such row or held a row this reader could not match. Those need different fixes, so they get different sentences, and
  # the first one carries what the picker did show.
  if ! xml_has picker-open 'KpFlow'; then picker_tap picker-doc Documents || return 1; sleep 1; fi
  picker_tap picker-folder KpFlow || return 1; sleep 1
  picker_tap picker-use 'USE THIS FOLDER' || return 1; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi

  # LEG 1: the granted root
  STAGE=0
  ensure_panel pane-open 4 || { blocked before "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  idle_wait tsw-open 15; local irc=$?
  [ "$irc" != 0 ] && { blocked before "the terminal did not reach a prompt (exit $irc; see tsw-open.xml)"; return 1; }
  vline "cat flow.py" || { blocked before "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_line 'outer = 1' 12 tsw-before; then
    blocked before "the pane never drew 'outer = 1' within 12s on the granted root, so this harness cannot read a command's output at all here - leg 2 would say nothing (tsw-before.txt, pane attribute ${PANE_CLASS:-none})"
    return 1
  fi
  # THE FRAME IS NAMED WHAT THE CELL CITES. It was `frame before`, which writes before.png, while the cell named
  # tsw-before.png - so the row measured PASS, its evidence gate looked for a file this run never wrote, and the verdict
  # came back NO-SIGNAL on every run. The name in the cell was the intended one (it matches tsw-before.txt, which
  # wait_line writes, and switched.png beside it, which matches `frame switched`), so the CALL is what is corrected here:
  # every artifact this row stands on now carries the tsw- prefix its cell uses.
  frame tsw-before
  res TSW-BEFORE "${FEAT[0]}" 1 "tsw-before.txt tsw-before.png (cat flow.py printed 'outer = 1' on the granted root)"

  # THE PANE DRAWS A FAILURE'S ERROR LINE, AND THE COMMAND THAT SUCCEEDS BESIDE IT SAYS WHETHER THE PANE IS DRAWING AT ALL.
  # This is its own claim and not TSW-AFTER's. TSW-AFTER asks whether a command that SHOULD succeed prints after the root
  # switch, and it says nothing about what the pane does with a command that cannot succeed. The box's reading on f9747380
  # is why it is its own row: `cat inner.py` in a cwd that did not hold it drew no output AND no error line, where a shell
  # in the wrong directory prints "No such file or directory" - so the absence of any output is not what a wrong cwd looks
  # like, and something swallows the error. The command here names a path that cannot exist in any directory, so the row
  # does not depend on the shell's cwd; the control beside it is a cat by ABSOLUTE path, which cannot depend on it either,
  # so the pair measures the pane and not the cwd defect underneath it.
  # THE TWO ROWS RUN BEFORE THE SWITCH ON PURPOSE. TSW-AFTER is red on the device today, and blocked() writes every row
  # after the one that stopped as "not run" - a pair placed after it would never measure anything at all.
  STAGE=1
  idle_wait tsw-idle 10
  vline "cat $sub/inner.py" || { blocked draw "the control command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_line 'inner = 7' 12 tsw-draw; then
    blocked draw "the pane never drew 'inner = 7' within 12s for a cat by absolute path ($sub/inner.py), so this harness cannot read a command's output in this pane and nothing below can say anything about an error line (tsw-draw.txt, pane attribute ${PANE_CLASS:-none})"
    return 1
  fi
  frame tsw-draw
  res TSW-DRAW "${FEAT[1]}" 1 "tsw-draw.txt tsw-draw.png (cat $sub/inner.py by absolute path printed 'inner = 7' in the same pane)"

  STAGE=2
  ERRFILE="no-such-$RANDOM$RANDOM.py"
  vline "cat $sub/$ERRFILE" || { blocked errdraw "the failing command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  wait_err 12 tsw-errdraw; local erc=$?
  frame tsw-errdraw
  case "$erc" in
    0) res TSW-ERRDRAW "${FEAT[2]}" 1 "tsw-errdraw.txt tsw-errdraw.png (cat $sub/$ERRFILE drew the shell's error line naming $ERRFILE)" ;;
    3) resn TSW-ERRDRAW "${FEAT[2]}" "the pane answered from the toy prompt ('Unknown command' on screen), so no shell ran the failing command and its error line was never asked for (tsw-errdraw.txt)" ;;
    *) res TSW-ERRDRAW "${FEAT[2]}" 0 "the pane drew no error line for a command that cannot succeed (cat $sub/$ERRFILE): no line names $ERRFILE with 'No such file or directory' within 12s, while the cat by absolute path in the same pane drew its output (tsw-errdraw.txt)" ;;
  esac

  # the switch, by keys
  STAGE=3
  ensure_hidden pane-hidden 4 || { blocked switch "the panel could not be proven hidden: ${PANEL_WHY:-see panel.txt}"; return 1; }
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe list-root || { blocked switch "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has list-root 'sub/' || { blocked switch 'the folder list does not show "sub/" (see list-root.xml)' fail; return 1; }
  key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
  probe list-in || { blocked switch "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2
  probe switched || { blocked switch "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
  xml_has switched 'inner.py' || { blocked switch 'the tree does not show inner.py after the switch (see switched.xml)' fail; return 1; }
  if xml_has switched 'flow.py'; then blocked switch 'the tree still shows the parent file flow.py (switched.xml)' fail; return 1; fi
  frame switched
  res TSW-SWITCH "${FEAT[1]}" 1 "list-root.xml list-in.xml switched.xml switched.png"

  # LEG 2: the child root, same keys, same build
  STAGE=4
  ensure_panel pane-open2 4 || { blocked after "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  idle_wait tsw-open2 15; irc=$?
  [ "$irc" != 0 ] && { blocked after "the terminal did not reach a prompt after the switch (exit $irc)"; return 1; }
  # AND A PROMPT IS NOT A NEW SHELL - see wait_shell_ready. This is the line that made TSW-AFTER red all day on a build
  # where the product was right: it typed into the shell the switch was replacing.
  wait_shell_ready 12 tsw-ready || { blocked after "no new shell answered within 12s of the switch: the pane never showed its 'project folder moved' line with a prompt after it, and the log carried no 'Terminal restarted in' line either, so the command below would have gone to the shell the switch replaced (tsw-ready.txt, pane attribute ${PANE_CLASS:-none})"; return 1; }
  vline "cat inner.py" || { blocked after "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_line 'inner = 7' 12 tsw-after; then
    blocked after "the pane never drew 'inner = 7' within 12s after the switch, while leg 1 on the same build and the same keys printed - so the root switch is what changed the terminal (tsw-after.txt)" fail
    return 1
  fi
  frame tsw-after
  res TSW-AFTER "${FEAT[2]}" 1 "tsw-after.txt tsw-after.png (cat inner.py printed 'inner = 7' after the switch; readiness anchor: $READY_ANCHOR)"
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
