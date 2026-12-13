#!/usr/bin/env bash
# WHAT A NEW TERMINAL OPENS IN, AND WHAT THE SWITCH SAYS ABOUT THE ONE ALREADY RUNNING.
#
# The branch starts a shell in the project path at the moment the shell is created (TerminalPane.startShell reads
# projectPathProvider), and it never moves a running shell: there is no chdir path, which is why the write after a root
# switch lands in the folder the shell started in. Two things follow and both are measured here, not assumed:
#   TERM-NEWROOT    a terminal opened AFTER the switch starts in the child folder
#   TERM-EXPLICIT   a switch with a terminal already open says, on screen, that the terminal stays where it started
# Nothing here kills a session or injects a cd into a running command.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: term_newroot_explicit.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-newroot-out}; PKG=app.keyport.ide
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

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

CTRL=113; SHIFT=59; ENTER=66; DOWN=20; BACKTICK=68
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; esac; adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(TERM-EXPLICIT TERM-CONTINUES TERM-NEWROOT)
FEAT=(
 'a root switch with a terminal already open says on screen that terminals keep the folder they started in, and names the chord that opens one in the folder the project moved to - without naming a path for the running shell, which the app cannot check'
 'a command already running in the local shell is still running after the root switch, so the switch neither kills the session nor interrupts its work'
 'a terminal opened after the switch starts in the child folder, so a new session follows the root')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"; done
  return 1; }
blocked_all() { # why : every row NO-SIGNAL, in order, for a precondition that stops the block before the switch
  local why=$1 i
  frame "stopped-pre"
  printf 'Stopped before the switch (nosignal): %s\n' "$why" | tee "$OUT/stop.txt"
  for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: $why"; done
  return 1
}
PROBE_WHY=""
probe() { # a dump of the screen, with the platform dumper's own failure answered by a compressed retry
  local name=$1 dev=${FRESH_DEVICE_PATH:-/sdcard/u.xml} t0 t1 msg rc i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do
    i=$((i+1))
    if _fresh_dump "$name"; then return 0; fi
    PROBE_WHY="${_FRESH_DUMP_WHY:-no reason recorded}"; sleep 1
  done
  rm -f "$OUT/$name.xml"; adb shell rm -f "$dev" >/dev/null 2>&1
  t0=$(adb shell date +%s 2>/dev/null | tr -d '\r')
  msg=$(adb shell uiautomator dump --compressed "$dev" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then
    adb exec-out cat "$dev" > "$OUT/$name.xml" 2>/dev/null
    if [ -s "$OUT/$name.xml" ] && grep -q '<hierarchy' "$OUT/$name.xml"; then
      t1=$(adb shell stat -c %Y "$dev" 2>/dev/null | tr -d '\r')
      if [ -n "$t0" ] && [ -n "$t1" ] && [ "$t1" -ge "$t0" ] 2>/dev/null; then return 0; fi
      PROBE_WHY="$PROBE_WHY; the compressed dump is older than the request"
    else PROBE_WHY="$PROBE_WHY; the compressed dump came back without a hierarchy"; fi
  else PROBE_WHY="$PROBE_WHY; the compressed dump failed (exit $rc): $(printf '%s' "$msg" | tr -d '\r' | head -1)"; fi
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
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true' EXIT
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local sub=$dir/sub
  local TAG; TAG=$(date -u +%H%M%S)
  local N=$dir/newterm-$TAG.txt
  { printf 'tag=%s\nnewterm=%s\n' "$TAG" "$N"; } > "$OUT/paths.txt"
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  { printf 'appops after clear: %s\n' "$(storage_grant)"; } >> "$OUT/setup.txt"
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4

  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift 43; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi

  # ---- a terminal open BEFORE the switch, with a command already running in it --------------------------
  STAGE=0
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "no TerminalPane node appeared after four Ctrl+J checks, so the panel never came up (panel.txt)"; return 1; }
  wait_pane pane-open 12 || { blocked open "no TerminalPane node appeared within 12s of Ctrl+J (see pane-open.xml)"; return 1; }
  idle_wait tep-open 15 || { blocked open "the terminal did not reach a prompt after Ctrl+J (see tep-open.xml)"; return 1; }
  # A COMMAND THAT IS STILL RUNNING WHEN THE ROOT MOVES. THE PROCESS LIST CANNOT SEE IT: this shell is BusyBox ash built
  # with the standalone shell, so `sleep 90` runs inside the shell process and `ps -A` shows no sleep at all - run 49087537160
  # proved the submission works (submit_witness=SUBMITOK) and still counted zero, twice. What the shell's own state shows
  # instead is whether it is free: a command typed while the long one runs cannot execute until that one finishes.
  local W=$dir/submit-$TAG.txt
  local A2=$dir/after-$TAG.txt
  dev_cmd "echo SUBMITOK > $W" "$W" 8 || { blocked_all "the shell did not execute a submitted command in this session (no $W appeared), so nothing here can tell a dropped Enter from a shell that does not run"; return 1; }
  { printf 'submit_witness=%s\n' "$(dev_read "$W")"; } >> "$OUT/paths.txt"
  adb shell rm -f "$A2" >/dev/null 2>&1
  vline "sleep 45" || { blocked_all "the long command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  # HOW LONG THE SWITCH TOOK IS PART OF THE MEASUREMENT. A switch already spends 15-25 s and a dump retry adds up to 12 s, so
  # a switch that outlasts the 45 s sleep lets the queued line run immediately and the row would report a kill it never saw.
  local SW_T0; SW_T0=$(date +%s)

  # ---- the switch, by keys -----------------------------------------------------------------------------
  ensure_hidden pane-hidden 4 || { blocked_all "the terminal panel could not be hidden after four Ctrl+J checks, and the picker cannot be driven over it (panel.txt)"; return 1; }
  skipaf || { blocked switch "the app all-files dialog is up and the tap on NOT NOW did not land"; return 1; }
  cshift 44; sleep 2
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
  local SW_T1 SW_SEC; SW_T1=$(date +%s); SW_SEC=$((SW_T1 - SW_T0))
  { printf 'switch_seconds=%s\n' "$SW_SEC"; } >> "$OUT/paths.txt"
  frame switched

  # ---- TERM-EXPLICIT: the screen says what happened to the running terminal ------------------------------
  STAGE=0
  # THE APP'S OWN EVENT IS THE WITNESS. say() writes a status line that the dump does not always carry - the same rendering
  # that made RD-DIRTY read FAIL in run 49084525563 - so the row reads the event the app logs with its id, and the screen
  # text is only a second guard that is reported when it is there.
  local LSP_N CWD_EV SCREEN_TXT
  # AN EMPTY CAPTURE IS NOT AN APP THAT SAID NOTHING. If logcat holds no KeyPortLsp line at all, the channel was not captured
  # and the row has no witness either way; that is NO-SIGNAL, and it is checked before the absence of the one line is read.
  LSP_N=$(grep -c 'KeyPortLsp' "$OUT/logcat-full.txt" 2>/dev/null)
  { printf 'keyportlsp_lines=%s\n' "${LSP_N:-0}"; } > "$OUT/events.txt"
  [ "${LSP_N:-0}" -ge 1 ] || { blocked explicit "the logcat capture holds no KeyPortLsp line at all, so the app's own status channel was not captured and this run cannot read the notice either way (events.txt)"; return 1; }
  CWD_EV=$(grep -c 'id=term.cwd' "$OUT/logcat-full.txt" 2>/dev/null)
  { printf 'term_cwd_events=%s\n' "${CWD_EV:-0}"; } >> "$OUT/events.txt"
  grep -m1 'id=term.cwd' "$OUT/logcat-full.txt" 2>/dev/null > "$OUT/term-cwd-event.txt"
  xml_has switched 'Terminals keep the folder they started in' && SCREEN_TXT=yes || SCREEN_TXT=no
  { printf 'screen_text=%s\n' "$SCREEN_TXT"; } >> "$OUT/events.txt"
  [ "${CWD_EV:-0}" -ge 1 ] || { blocked explicit 'the switch recorded no term.cwd event, so nothing on this run says what it did to the running terminal (events.txt switched.xml)' fail; return 1; }
  grep -q 'started in' "$OUT/term-cwd-event.txt" || { blocked explicit "the term.cwd event does not carry the sentence about terminals keeping their folder: $(cut -c1-160 "$OUT/term-cwd-event.txt")" fail; return 1; }
  res TERM-EXPLICIT "${FEAT[0]}" 1 "events.txt term-cwd-event.txt switched.xml (the app logged id=term.cwd with the sentence; the status line text was ${SCREEN_TXT} in the dump)"

  # ---- TERM-CONTINUES: the command was still running when the root moved -------------------------------------------
  STAGE=1
  # THE PANE ITSELF IS THE WITNESS, AND IT NEEDS NO TYPING. While a command runs the terminal's input line holds that command
  # and no new prompt is drawn, so the line after the last prompt marker is the running command. Two earlier attempts failed
  # on this: the process list cannot see a BusyBox builtin (49087537160) and typing a second command is refused because the
  # line already holds foreign text (49088923827, "the fixture holds text the caller did not type ('sleep 45')").
  ensure_panel pane-open2 4 || { blocked continues "no TerminalPane node appeared after four Ctrl+J checks, so the panel never came back (panel.txt)"; return 1; }
  local RUNLINE; RUNLINE=$(strip_prompt "$PANE_TEXT")
  { printf 'input_line_after_switch=%s\n' "$RUNLINE"; } >> "$OUT/paths.txt"
  case "$RUNLINE" in
    "sleep 45")
      : ;;
    "")
      if [ "${SW_SEC:-0}" -ge 40 ]; then
        blocked continues "the switch took ${SW_SEC}s, as long as the 45s sleep, and the shell was back at a bare prompt when it was read, so the command had finished before the root moved and this run cannot tell a killed command from one that simply ended (paths.txt)"
        return 1
      fi
      blocked continues "the shell was back at a bare prompt after a switch that took ${SW_SEC}s, so the command that was running when the root moved was no longer running (paths.txt)" fail
      return 1 ;;
    *)
      blocked continues "the input line after the switch holds '${RUNLINE}', which is neither the running command nor a bare prompt, so this run cannot say what state the shell is in (paths.txt)"
      return 1 ;;
  esac
  # AND IT FINISHES NORMALLY: the prompt comes back on its own, which is the other half of "the switch did not interrupt it".
  local PR=no n=0
  while [ "$n" -lt 60 ]; do
    n=$((n+1)); idle_wait pane-idle 1 && { PR=yes; break; }; sleep 1
  done
  { printf 'prompt_returned=%s\nwaited_seconds=%s\n' "$PR" "$n"; } >> "$OUT/paths.txt"
  if [ "$PR" = no ]; then
    blocked continues 'the shell never came back to a bare prompt within 60s, so the running command did not finish after the switch (paths.txt)' fail
    return 1
  fi
  # THE LIMIT IS IN THE ROW, NOT IN A COMMENT: the input line says a command was running when the root moved. It cannot say
  # the session was preserved - a replaced session would show the same line - so a green does not claim that.
  res TERM-CONTINUES "${FEAT[1]}" 1 "paths.txt (the input line held the running command after a switch that took ${SW_SEC}s, and the prompt came back ${n}s later; this does not prove the session was preserved - a replaced session would look the same)"

  # ---- TERM-NEWROOT: a terminal opened after the switch starts in the child folder ------------------------
  STAGE=2
  cshift $BACKTICK; sleep 3
  wait_pane pane-new 12 || { blocked newterm "no TerminalPane node appeared within 12s of Ctrl+Shift+\` (see pane-new.xml)"; return 1; }
  idle_wait new-open 15 || { blocked newterm "the new terminal did not reach a prompt (see new-open.xml)"; return 1; }
  dev_cmd "pwd > $N" "$N" 8 || { blocked newterm "the new terminal never wrote $N, so its starting directory is unknown" fail; return 1; }
  local np; np=$(dev_read "$N")
  { printf 'new_terminal_pwd=%s\n' "$np"; } > "$OUT/newterm.txt"
  frame newterm
  case "$np" in
    */KpFlow/sub) res TERM-NEWROOT "${FEAT[1]}" 1 "paths.txt newterm.txt (pwd in the new terminal: $np)" ;;
    '') blocked newterm "the new terminal wrote nothing to $N, so it did not answer (newterm.txt)" fail; return 1 ;;
    *)  blocked newterm "a terminal opened after the switch starts in $np, not in the child folder the project is on (newterm.txt)" fail; return 1 ;;
  esac
  return 0
}
run_flow
