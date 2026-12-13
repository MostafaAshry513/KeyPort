#!/usr/bin/env bash
# DOES THE SHELL EXECUTE WHAT IS TYPED, AND WHERE DOES A RELATIVE PATH LAND - read from the DEVICE, not from the pane.
#
# The pane is a rendering surface: a command whose output never appears can mean the shell did not run it, or that the pane
# did not draw it. This probe takes the pane out of the question by having the terminal WRITE files, then reading them with
# adb from the device. A file that appears proves execution; WHICH directory a relative write landed in proves the cwd.
# Visible output stays a separate acceptance check and is not claimed here.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: terminal_exec_probe.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-term-exec-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
# term_verified.inc.sh reads the terminal node through dump(), and ready.inc.sh deliberately does NOT define one. Run
# 49079835794 stopped at TEP-EXEC with "the terminal did not reach a prompt (exit 2)" while its logcat shows the shell
# starting ("term: shell started ok=true after=387"): the pane was never readable because nothing wrote tep-open.xml -
# dump was an undefined command, and a missing dump is not a terminal that has not answered.
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
CTRL=113; SHIFT=59; ENTER=66; DOWN=20
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; esac; adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
storage_grant() { adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(TEP-EXEC TEP-REL TEP-SUB)
FEAT=(
 'the shell executes a typed command: a file it writes to an absolute path appears on the device'
 'on the granted root a relative write lands there, so the cwd is that root and relative paths resolve'
 'after the keyboard root switch a relative write lands in the child folder, so the cwd followed the root (read from the device, not the pane)')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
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
dev_read() { adb exec-out cat "$1" 2>/dev/null; }
dev_has() { adb shell "test -f $1" >/dev/null 2>&1; }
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
  adb shell rm -f "$dir/probe-abs.txt" "$dir/probe-rel.txt" "$sub/probe-rel.txt" >/dev/null 2>&1
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  cshift 43; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi

  # ---- 1. does the shell execute at all -------------------------------------------------------------
  STAGE=0
  ctrl 38; sleep 2
  idle_wait tep-open 15; local irc=$?
  [ "$irc" != 0 ] && { blocked exec "the terminal did not reach a prompt (exit $irc; see tep-open.xml)"; return 1; }
  vline "echo EXECOK > $dir/probe-abs.txt" || { blocked exec "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  local i=0 ok=0
  while [ "$i" -lt 10 ]; do i=$((i+1)); sleep 1; if dev_has "$dir/probe-abs.txt"; then ok=1; break; fi; done
  if [ "$ok" != 1 ]; then
    blocked exec "no $dir/probe-abs.txt appeared within 10s of the typed command, so the shell did not execute it (read from the device, independent of the pane)" fail
    return 1
  fi
  printf '%s\n' "$(dev_read "$dir/probe-abs.txt")" > "$OUT/probe-abs.txt"
  res TEP-EXEC "${FEAT[0]}" 1 "probe-abs.txt (the device file the typed command wrote: $(tr -d '\n' < "$OUT/probe-abs.txt"))"

  # ---- 2. a relative path on the granted root --------------------------------------------------------
  STAGE=1
  vline "cat flow.py > probe-rel.txt" || { blocked rel "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  i=0; ok=0
  while [ "$i" -lt 10 ]; do i=$((i+1)); sleep 1; if dev_has "$dir/probe-rel.txt"; then ok=1; break; fi; done
  if [ "$ok" != 1 ]; then
    blocked rel "no $dir/probe-rel.txt appeared within 10s, so a relative write on the granted root did not land there" fail
    return 1
  fi
  printf '%s\n' "$(dev_read "$dir/probe-rel.txt")" > "$OUT/probe-rel.txt"
  grep -q 'outer = 1' "$OUT/probe-rel.txt" || { blocked rel "the relative write landed but holds '$(tr -d '\n' < "$OUT/probe-rel.txt")' instead of the fixture's line" fail; return 1; }
  res TEP-REL "${FEAT[1]}" 1 "probe-rel.txt (relative cat of flow.py on the granted root)"

  # ---- 3. a relative path after the root switch ------------------------------------------------------
  STAGE=2
  ctrl 38; sleep 1
  cshift 44; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe list-root || { blocked sub "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has list-root 'sub/' || { blocked sub 'the folder list does not show "sub/" (see list-root.xml)' fail; return 1; }
  key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
  probe list-in || { blocked sub "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2
  probe switched || { blocked sub "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
  xml_has switched 'inner.py' || { blocked sub 'the tree does not show inner.py after the switch (see switched.xml)' fail; return 1; }
  ctrl 38; sleep 2
  idle_wait tep-open2 15; irc=$?
  [ "$irc" != 0 ] && { blocked sub "the terminal did not reach a prompt after the switch (exit $irc)"; return 1; }
  vline "cat inner.py > probe-rel.txt" || { blocked sub "the command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  i=0; ok=0
  while [ "$i" -lt 10 ]; do
    i=$((i+1)); sleep 1
    if dev_has "$sub/probe-rel.txt"; then ok=1; break; fi
    if dev_has "$dir/probe-rel.txt"; then ok=2; break; fi
  done
  printf 'sub:%s root:%s\n' "$(dev_has "$sub/probe-rel.txt" && echo yes || echo no)" "$(dev_has "$dir/probe-rel.txt" && echo yes || echo no)" > "$OUT/probe-paths.txt"
  case "$ok" in
    1) printf '%s\n' "$(dev_read "$sub/probe-rel.txt")" > "$OUT/probe-sub.txt"
       grep -q 'inner = 7' "$OUT/probe-sub.txt" || { blocked sub "the relative write landed in the child folder but holds '$(tr -d '\n' < "$OUT/probe-sub.txt")'" fail; return 1; }
       frame sub
       res TEP-SUB "${FEAT[2]}" 1 "probe-paths.txt probe-sub.txt (the relative write landed in the child folder and holds its line)" ;;
    2) blocked sub "the relative write landed in the granted root, not in the child folder: the terminal's cwd did not follow the root (probe-paths.txt)" fail; return 1 ;;
    *) blocked sub "no probe-rel.txt appeared in either the child folder or the granted root within 10s after the switch, so the command did not execute there (probe-paths.txt)" fail; return 1 ;;
  esac
  return 0
}
run_flow
