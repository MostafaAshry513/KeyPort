#!/usr/bin/env bash
# Keyboard switching inside a folder the user already granted. The folder itself is opened with taps as SETUP (the system
# picker cannot be entered by keys - measured, and it does not open at a named folder either), and every step after it is
# keys: the command, the folder list, the switch, the terminal's cwd, the file operations, the restore across a restart,
# and the refusal while a tab has unsaved edits.
#
# WHAT THIS DOES NOT CLAIM: first authorization. The grant still comes from the picker, by a finger, once.
#
# Usage: subfolder_switch.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-subfolder-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$HERE/lib/panel.inc.sh"

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

CTRL=113; SHIFT=59; TAB=61; ENTER=66; DOWN=20; BACK=4
# THE SHARED TERMINAL HELPERS PRESS "enter" BY NAME, and `adb shell input keyevent enter` is not a key Android knows:
# KeyEvent.keyCodeFromString wants KEYCODE_ENTER or ENTER, so a lowercase name becomes KEYCODE_UNKNOWN and the app logs
# code=0 - run 49076372990 typed "cat inner.py" and never submitted it, which is why the pane showed the command line and
# no output for twelve seconds. This maps the names the helpers use and passes numeric codes straight through.
key() {
  case "$1" in
    enter) set -- 66 ;;
    tab) set -- 61 ;;
    del|backspace) set -- 67 ;;
    escape|esc) set -- 111 ;;
    space) set -- 62 ;;
  esac
  adb shell input keyevent "$1"
}
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
dump() { _fresh_dump "$1"; }
alive() { adb shell pidof "$PKG" >/dev/null; }
storage_grant() { adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(SUB-OPEN SUB-SWITCH SUB-CWD SUB-RESTART SUB-DIRTY)
FEAT=(
 'setup: the granted folder was opened with taps (first authorization is not solved) and the tree shows it'
 'keys: File: Open Subfolder, Enter on the child folder, Enter on its Use this folder row - the project root moves'
 'keys: the terminal cwd is the new root, and a read-only command reads a file that only that folder holds'
 'the chosen root is restored with the folder after the app is killed and started again'
 'a switch is refused while a tab has unsaved edits, and the root does not move')
STAGE=0
blocked() { # $1 = stage name, $2 = why, $3 = fail|nosignal (default nosignal) : this stage's own verdict, then the rest
  # A WRONG RESULT AND AN UNREADABLE SCREEN ARE DIFFERENT FINDINGS. This emitter used to write NO-SIGNAL for the stage that
  # stopped, which put "the shell printed no such line" and "the pane could not be read" in the same column - the collapse
  # QA flagged on this run. The caller now says which one it observed: fail writes a FAIL row carrying the reading,
  # nosignal writes NO-SIGNAL and names what could not be read. Only the stages AFTER it are unmeasured by definition.
  frame "stopped-${1}"
  local why="$2" v=${3:-nosignal} i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then
    res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"
  else
    resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"
  fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do
    resn "${ROWS[$i]}" "${FEAT[$i]}" "not run: the session stopped at $1"
  done
  return 1
}
probe() { # $1 = dump name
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
wait_line() { # $1 = the exact line, $2 = seconds, $3 = dump prefix : polls the pane until that line is drawn
  # THE PANE IS READ BEFORE THE SHELL HAS PRINTED. idle_wait returns as soon as the input line is empty, which is true the
  # moment the prompt is redrawn after Enter - so a single read can catch the screen between the echo and the output, and
  # cat.txt from run 49075588641 shows exactly that: banner, prompt, echoed command, prompt, no output line. The output was
  # not missing from the product; the reader did not wait for it.
  local want=$1 secs=${2:-12} prefix=$3 i
  sleep 1
  for i in $(seq 1 "$secs"); do
    if probe "$prefix-$i"; then
      pane_state "$prefix-$i"
      printf '%s\n' "$PANE_TEXT" > "$OUT/$prefix.txt"
      printf '%s\n' "$PANE_TEXT" | grep -Fxq "$want" && return 0
    fi
    sleep 1
  done
  return 1
}
control_tap() { # SETUP ONLY: locate the labelled node and tap its centre
  local name=$1 label=$2 xy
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
palette_row() { # $1 = dump, $2 = exact row label : prints the row index among the palette's labelled nodes
  python3 - "$OUT/$1.xml" "$2" <<'PYR'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
want = sys.argv[2]
for i, m in enumerate(re.finditer(NODE, x)):
    n = m.group(0)
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1]
    if t == want:
        print(i); raise SystemExit(0)
raise SystemExit(1)
PYR
}
run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  grep -q 'Override size: 2400x1080' "$OUT/geometry.txt" || { echo "geometry not applied" >&2; return 1; }
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true' EXIT
  anr_suppress "$OUT" setup || true
  # ONE ASSIGNMENT PER LINE: `local a=1 b=$a` expands $a BEFORE local runs, and under set -u that ends the script.
  local dir=/sdcard/Documents/KpFlow
  local sub=$dir/sub
  local fspath=/storage/emulated/0/Documents/KpFlow/sub
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  printf 'inner = 8\n' > "$OUT/inner-expected.txt"
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  # ---- setup: the folder, by taps (first authorization is not solved) -------------------------------
  STAGE=0
  cshift 43; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  xml_has picker-open 'USE THIS FOLDER' || { blocked picker 'Ctrl+Shift+O did not reach the folder picker'; return 1; }
  if ! xml_has picker-open 'KpFlow'; then
    control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land (reader: $PROBE_WHY; see picker-doc.xml)"; return 1; }; sleep 1
  fi
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi
  probe opened || { blocked project "no readable hierarchy after the grant: $PROBE_WHY"; return 1; }
  xml_has opened 'flow.py' || { blocked project 'flow.py did not appear in the tree after the grant (see opened.xml)' fail; return 1; }
  frame opened
  res SUB-OPEN "${FEAT[0]}" 1 "geometry.txt opened.xml opened.png (taps: Ctrl+Shift+O, Documents, KpFlow, USE THIS FOLDER, ALLOW)"

  # ---- the switch, by keys --------------------------------------------------------------------------
  STAGE=1
  cshift 44; sleep 2
  probe list-command || { blocked switch "no readable hierarchy after Ctrl+Shift+P: $PROBE_WHY"; return 1; }
  type_text 'File: Open Subfolder'; sleep 1
  probe list-typed || { blocked switch "no readable hierarchy after typing the command: $PROBE_WHY"; return 1; }
  xml_has list-typed 'File: Open Subfolder' || { blocked switch 'the palette does not list the command "File: Open Subfolder" on this build (see list-typed.xml)' fail; return 1; }
  key $ENTER; sleep 2
  probe list-root || { blocked switch "no readable hierarchy after Enter on the command: $PROBE_WHY"; return 1; }
  xml_has list-root 'sub/' || { blocked switch 'the folder list does not show the child folder "sub/" (see list-root.xml)' fail; return 1; }
  key $DOWN; sleep 0.5                      # from "Use this folder: /KpFlow" to the first child row
  probe list-child || { blocked switch "no readable hierarchy after moving to the child row: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 1.5                     # stay=true: descend into sub
  probe list-in || { blocked switch "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
  xml_has list-in 'Use this folder: /sub' || { blocked switch 'the list did not descend into "sub" (no "Use this folder: /sub" row; see list-in.xml)' fail; return 1; }
  key $ENTER; sleep 2                       # the first row makes it the project root
  probe switched || { blocked switch "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
  xml_has switched 'inner.py' || { blocked switch 'the tree does not show inner.py after the switch (see switched.xml)' fail; return 1; }
  if xml_has switched 'flow.py'; then blocked switch 'the tree still shows the parent folder file flow.py, so the project root did not move (switched.xml)' fail; return 1; fi
  frame switched
  res SUB-SWITCH "${FEAT[1]}" 1 "list-root.xml list-child.xml list-in.xml switched.xml switched.png (keys: Ctrl+Shift+P, the command, Down, Enter, Enter)"

  # ---- the terminal cwd follows the root ------------------------------------------------------------
  STAGE=2
  ensure_panel pane-open 4 || { blocked switch "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  idle_wait sub-term 15; local irc=$?
  [ "$irc" != 0 ] && { blocked cwd "the terminal did not reach a prompt (exit $irc; see sub-term.xml)"; return 1; }
  # THE READING IS A FILE THAT ONLY THE CHILD FOLDER HOLDS, read by a relative path: it can only answer if the shell's cwd
  # is that folder. pwd is recorded beside it as the explicit statement of the same fact, but a shell that prints nothing
  # for pwd must not turn a correct cwd into a red - the file is the stronger witness and it is read first.
  vline "cat inner.py" || { blocked cwd "the cat command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  wait_line 'inner = 7' 12 cat || { blocked cwd "the pane never drew a line reading exactly 'inner = 7' within 12s, so a relative path did not resolve inside the child folder - the shell's cwd is not the new root (cat.txt, pane attribute ${PANE_CLASS:-none})" fail; return 1; }
  vline "pwd" || { blocked cwd "the pwd command never reached the shell: ${TV_WHY:-no reason}"; return 1; }
  wait_line "$fspath" 12 pwd || { : ; }
  PWDSEEN=$(grep -E '^/' "$OUT/pwd.txt" 2>/dev/null | tail -1)
  frame cwd
  if [ -n "$PWDSEEN" ] && [ "$PWDSEEN" != "$fspath" ]; then
    blocked cwd "pwd printed $PWDSEEN while the project root is $fspath (see pwd.txt)" fail
    return 1
  fi
  res SUB-CWD "${FEAT[2]}" 1 "sub-cat.xml sub-pwd.xml cat.txt pwd.txt cwd.png (cat inner.py printed 'inner = 7' from a relative path; pwd said ${PWDSEEN:-nothing})"

  # ---- the chosen root survives a restart -----------------------------------------------------------
  STAGE=3
  ensure_hidden pane-hidden 4 || { blocked switch "the panel could not be proven hidden: ${PANEL_WHY:-see panel.txt}"; return 1; }
  adb shell am force-stop "$PKG"; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null; sleep 4
  probe restart || { blocked restart "no readable hierarchy after the restart: $PROBE_WHY"; return 1; }
  xml_has restart 'inner.py' || { blocked restart 'after the restart the tree does not show inner.py, so the chosen root was not restored (see restart.xml)' fail; return 1; }
  if xml_has restart 'flow.py'; then blocked restart 'the tree shows the parent file flow.py after the restart, so the restored root is the granted root, not the chosen one (restart.xml)' fail; return 1; fi
  frame restart
  res SUB-RESTART "${FEAT[3]}" 1 "restart.xml restart.png (am force-stop then am start, no picker)"

  # ---- a switch is refused while a tab has unsaved edits ----------------------------------------------
  STAGE=4
  cshift 33; sleep 1; key 123; sleep 0.5; key $ENTER; sleep 2      # Ctrl+Shift+E, last row, Enter: open inner.py
  probe dirty-open || { blocked dirty "no readable hierarchy after opening the file: $PROBE_WHY"; return 1; }
  type_text 'x'; sleep 1                                            # a character that is never saved
  cshift 44; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe dirty-list || { blocked dirty "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2                                               # the first row is "Use this folder: /sub" - a no-op
  # go up one level and ask for the parent: that WOULD move the root, and the tab is dirty
  probe dirty-list2 || { blocked dirty "no readable hierarchy after the no-op switch: $PROBE_WHY"; return 1; }
  if xml_has dirty-list2 '../'; then
    key $DOWN; key $DOWN; sleep 0.5                                  # from "Use this folder: /sub" down to "../"
    probe dirty-up || { blocked dirty "no readable hierarchy on the parent row: $PROBE_WHY"; return 1; }
    key $ENTER; sleep 1.5
    probe dirty-parent || { blocked dirty "no readable hierarchy in the parent list: $PROBE_WHY"; return 1; }
    key $ENTER; sleep 2                                              # "Use this folder: /" -> refused
  fi
  probe dirty-after || { blocked dirty "no readable hierarchy after the refused switch: $PROBE_WHY"; return 1; }
  xml_has dirty-after 'Save or close unsaved files first' || { blocked dirty 'no refusal was shown for a switch with an unsaved tab (see dirty-after.xml)' fail; return 1; }
  xml_has dirty-after 'inner.py' || { blocked dirty 'the tree no longer shows inner.py, so the root moved despite the refusal (dirty-after.xml)' fail; return 1; }
  frame dirty
  res SUB-DIRTY "${FEAT[4]}" 1 "dirty-after.xml dirty.png (the refusal text and the unchanged root in the same screen)"
  return 0
}
run_flow
