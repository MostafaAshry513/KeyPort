#!/usr/bin/env bash
# ONE CONTROL, TWO LEGS, SAME BUILD, SAME KEYS: run a read-only command in the terminal on the granted root, then switch the
# project root to a subfolder by keys and run the same kind of command again. The only thing that differs between the legs
# is the root switch, so if the first leg prints and the second does not, the switch is what changed the terminal; if
# neither prints, the harness is what is broken and the product is not on trial.
#
# The folder itself is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: terminal_switch_control.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-term-switch-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/device_guard.inc.sh"   # device_guard_rows: a device that left writes NO-SIGNAL for the rows it took with it
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$HERE/lib/panel.inc.sh"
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
. "$HERE/lib/dump.inc.sh"     # dump_to(): what screen.inc.sh reads through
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
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(TSW-BEFORE TSW-SWITCH TSW-AFTER)
FEAT=(
 'control leg 1 (granted root): Ctrl+J, a command typed and submitted, and its output drawn in the pane'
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
run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true' EXIT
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
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi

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
  frame before
device_guard_rows "terminal_switch_control rows" TSW-BEFORE TSW-SWITCH TSW-AFTER && exit 0   # DEVICE GONE IS NO-SIGNAL, APP DEAD IS STILL A FAIL: lib/device_guard.inc.sh
  # THE FRAME IS NAMED WHAT THE CELL CITES. It was `frame before`, which writes before.png, while the cell named
  # tsw-before.png - so the row measured PASS, its evidence gate looked for a file this run never wrote, and the verdict
  # came back NO-SIGNAL on every run. The name in the cell was the intended one (it matches tsw-before.txt, which
  # wait_line writes, and switched.png beside it, which matches `frame switched`), so the CALL is what is corrected here:
  # every artifact this row stands on now carries the tsw- prefix its cell uses.
  frame tsw-before
  res TSW-BEFORE "${FEAT[0]}" 1 "tsw-before.txt tsw-before.png (cat flow.py printed 'outer = 1' on the granted root)"

  # the switch, by keys
  STAGE=1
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
  STAGE=2
  ensure_panel pane-open2 4 || { blocked after "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  idle_wait tsw-open2 15; irc=$?
  [ "$irc" != 0 ] && { blocked after "the terminal did not reach a prompt after the switch (exit $irc)"; return 1; }
  vline "cat inner.py" || { blocked after "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  if ! wait_line 'inner = 7' 12 tsw-after; then
    blocked after "the pane never drew 'inner = 7' within 12s after the switch, while leg 1 on the same build and the same keys printed - so the root switch is what changed the terminal (tsw-after.txt)" fail
    return 1
  fi
  frame tsw-after
  res TSW-AFTER "${FEAT[2]}" 1 "tsw-after.txt tsw-after.png (cat inner.py printed 'inner = 7' after the switch)"
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
