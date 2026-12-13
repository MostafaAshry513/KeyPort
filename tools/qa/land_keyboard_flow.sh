#!/usr/bin/env bash
# One landscape session, one APK: open a project folder and a file with injected keys only, make a known edit, save it,
# prove the saved bytes, run a read-only project command in the terminal and read its output off the pane, then come back
# to the editor and prove a new keystroke lands in the document.
#
# WHY THIS SCRIPT EXISTS. The gate measures the parts apart: landscape_rows.sh rotates and measures LAYOUT, pty_rows.sh
# proves commands, and the local open/save rows live in run_f01_f22.sh on a different build. No run rotates and then does
# the work, so the workflow a person actually does - rotate the phone, open the project, edit, save, run a command, get
# back to the text - was never one continuous measurement. This is that one session.
#
# WHAT IS EVIDENCE AND WHAT IS PROVISIONING. Pushing the fixture, granting the app all-files access and setting the
# geometry are setup, not UI evidence. Every interaction after the cold start is an injected KEY: this script defines
# tapt() as a refusal, so a path that needs a touch cannot silently take one - it stops and says where.
#
# THE KEYS ARE NOT A PHYSICAL KEYBOARD. adb-injected keyevents are input EVIDENCE for this workflow; a real external
# keyboard on a real phone is a separate claim this row does not make.
#
# TWO MODES, AND THE ROW SAYS WHICH ONE IT IS. LAND_OPEN=keys (default) is the claim this milestone is about: the folder
# and the file are opened by injected keys only. LAND_OPEN=tap opens the folder with taps as SETUP, for the build where the
# system picker cannot be entered by keys at all, so the rest of the workflow can still be measured - and the KFLOW-OPEN
# row then states in its own feature cell that the open was taps, so no reader can mistake it for the keyboard claim.
#
# Usage: [LAND_OPEN=tap] land_keyboard_flow.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-land-flow-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"          # fresh(): the cold start, and it can fail
. "$HERE/lib/row_cells.inc.sh"      # res/resm, flattened cells, and the row window
. "$HERE/lib/text_attrs.inc.sh"     # the one reader of text vs content-desc
. "$HERE/lib/type_verified.inc.sh"  # tv_type: the typed line is read back before Enter
. "$HERE/lib/term_verified.inc.sh"  # vline/pane_state: the terminal's own input line and pane
. "$HERE/lib/panel.inc.sh"          # ensure_panel/ensure_hidden: Ctrl+J is a toggle, so read the state

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done


CTRL=113; SHIFT=59; TAB=61; ENTER=66; DOWN=20; RIGHT=22; BACK=4; DEL=67; MOVE_END=123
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
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
dump() { _fresh_dump "$1"; }
alive() { adb shell pidof "$PKG" >/dev/null; }
storage_grant() { adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow; }
# NO TOUCH FALLBACK. A tap would measure a different workflow than the one this row claims, so the helper that would tap
# refuses and the row stops where the keyboard path stopped instead of completing the flow by finger.
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { # id feature why : NO-SIGNAL, the same emitter gate_walk carries (MANUAL unless the app died or crashed)
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL
  row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}

# EVERY ROW THIS SCRIPT DECLARES. A session that stops at stage 2 must still write a row for stages 3 and 4, saying it did
# not measure them: a ledger that shrinks reads as "nothing to report" and hides the stop. ROWS is the declaration the
# population check compares against, and blocked() walks it from the stage that stopped.
ROWS=(KFLOW-OPEN KFLOW-SAVE KFLOW-TERM KFLOW-RETURN KFLOW-GRANT)
# THE MODE IS IN THE TREE, NOT IN THE ENVIRONMENT: the workflow runs `bash tools/qa/<script> apk out` with no way to pass a
# variable, so the file next to this script says which open the session uses. No file means the strict, keys-only mode.
OPENMODE=${LAND_OPEN:-$(cat "$(dirname "$0")/land_open_mode" 2>/dev/null | tr -d '[:space:]')}
OPENMODE=${OPENMODE:-keys}
FEAT=(
 "landscape: folder and file opened with $(if [ "$OPENMODE" = tap ]; then echo 'TAPS AS SETUP - this build cannot open by keys, so this row is NOT the keyboard claim'; else echo 'injected keys only, no touch on the open path'; fi)"
 'landscape: a keyboard edit and Ctrl+S write exactly the expected bytes to the selected project file'
 'landscape: Ctrl+J, the command echo read back before Enter, and cat flow.py printing the saved line in the visible pane'
 'landscape: Ctrl+J returns focus to the editor, a new keystroke lands in the document and saves'
 'the folder the picker confirmed is held as a persisted grant: the project and the saved bytes come back after the app is killed and restarted, with no picker')
STAGE=0
blocked() { # $1 = stage name, $2 = why : writes a NO-SIGNAL row for this stage and every stage after it, then stops
  frame "stopped-${1}"
  local why="$2" i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  printf 'Stopped at %s: %s\n' "$1" "$why" | tee "$OUT/stop.txt"
  for i in $(seq "$STAGE" $((${#ROWS[@]} - 1))); do
    resn "${ROWS[$i]}" "${FEAT[$i]}" "the session stopped before this stage - stopped at $1: $why"
  done
  return 1
}

# THE FOCUS INVENTORY IS EVIDENCE. When a keyboard path stops, the question is always "what had focus?", and a cell that
# only says "focus never reached X" cannot answer it. Every probe writes the focused nodes' own text to <dump>.focus.txt.
focus_nodes() { python3 - "$OUT/$1.xml" "$OUT/$1.focus.txt" <<'PY'
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except (OSError, ET.ParseError):
    open(sys.argv[2], 'w').write('the dump could not be parsed\n'); raise SystemExit(0)
out = []
for n in root.iter('node'):
    if n.get('focused') != 'true' and n.get('selected') != 'true':
        continue
    lbl = [x.get('text') or x.get('content-desc') or '' for x in n.iter('node')]
    lbl = [s for s in lbl if s.strip()]
    out.append('%s | %s' % (n.get('class'), ' / '.join(lbl)[:160]))
open(sys.argv[2], 'w').write('\n'.join(out) + ('\n' if out else 'no node reports focused=true\n'))
PY
}
targets_nodes() { # every node that carries a label, with the flags that decide whether a key can reach it
  python3 - "$OUT/$1.xml" "$OUT/$1.targets.txt" <<'PYT'
import sys, re
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    open(sys.argv[2], 'w').write('the dump was never written\n'); raise SystemExit(0)
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
out = []
for i, m in enumerate(re.finditer(NODE, x)):
    n = m.group(0)
    g = lambda a: (re.search(' ' + a + '="([^"]*)"', n) or [None, ''])[1]
    label = g('text') or g('content-desc')
    if not label:
        continue
    out.append('%3d %-22s focusable=%-5s clickable=%-5s focused=%-5s selected=%-5s %s | %s'
               % (i, g('class').split('.')[-1], g('focusable'), g('clickable'), g('focused'), g('selected'),
                  g('bounds'), label[:70]))
open(sys.argv[2], 'w').write('\n'.join(out) + ('\n' if out else 'no labelled nodes\n'))
PYT
}
xml() { # dump, query, optional exact argument
  python3 - "$OUT/$1.xml" "$2" "${3:-}" <<'PY'
import sys, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except (OSError, ET.ParseError):
    sys.exit(2)
mode, value = sys.argv[2:]
nodes = list(root.iter('node'))
def has(n, v):
    return any((x.get('text') or '') == v or (x.get('content-desc') or '') == v for x in n.iter('node'))
if mode == 'focus':
    ok = any((n.get('focused') == 'true' or n.get('selected') == 'true') and has(n, value) for n in nodes)
elif mode == 'contains':
    try:
        ok = value in open(sys.argv[1], errors='ignore').read()
    except OSError:
        ok = False
elif mode == 'editor':
    ok = any(n.get('focused') == 'true' and n.get('content-desc') == 'Code editor' and (n.get('text') or '') == value for n in nodes)
elif mode == 'editor-any':
    ok = any(n.get('content-desc') == 'Code editor' and (n.get('text') or '') == value for n in nodes)
else:
    ok = any(has(n, value) for n in nodes)
sys.exit(0 if ok else 1)
PY
}
# THE PLATFORM DUMPER CAN DIE ON THE PICKER, AND THAT IS NOT A FINDING ABOUT THE APP. Run 49061594803 stopped at the
# third dump of the folder picker: uiautomator's own AccessibilityNodeInfoDumper threw a NullPointerException in
# childNafCheck and the shell reported exit 137. The screen was there and keys were moving focus - the reader was the
# thing that broke - so a single failed dump must not end the session. probe_dump retries, then falls back to the
# compressed dump under the same certification (device file deleted first, a hierarchy that came back, and an mtime no
# older than the request), and records every attempt and the dumper's own words in <dump>.attempts.txt.
PROBE_ATTEMPTS=0; PROBE_WHY=""
probe_dump() { # $1 = dump name : 0 with a certified dump, 1 with PROBE_WHY saying what every attempt hit
  local name=$1 dev=${FRESH_DEVICE_PATH:-/sdcard/u.xml} t0 t1 msg rc
  PROBE_ATTEMPTS=0; PROBE_WHY=""
  while [ "$PROBE_ATTEMPTS" -lt 3 ]; do
    PROBE_ATTEMPTS=$((PROBE_ATTEMPTS + 1))
    if _fresh_dump "$name"; then
      printf 'attempt %d: uiautomator dump\n' "$PROBE_ATTEMPTS" > "$OUT/$name.attempts.txt"
      return 0
    fi
    PROBE_WHY="${_FRESH_DUMP_WHY:-no reason recorded}"
    sleep 1
  done
  rm -f "$OUT/$name.xml"; adb shell rm -f "$dev" >/dev/null 2>&1
  t0=$(adb shell date +%s 2>/dev/null | tr -d '\r')
  msg=$(adb shell uiautomator dump --compressed "$dev" 2>&1); rc=$?
  if [ "$rc" -eq 0 ]; then
    adb exec-out cat "$dev" > "$OUT/$name.xml" 2>/dev/null
    if [ -s "$OUT/$name.xml" ] && grep -q '<hierarchy' "$OUT/$name.xml"; then
      t1=$(adb shell stat -c %Y "$dev" 2>/dev/null | tr -d '\r')
      if [ -n "$t0" ] && [ -n "$t1" ] && [ "$t1" -ge "$t0" ] 2>/dev/null; then
        printf 'attempts 1..%d failed (%s); the compressed dump answered\n' "$PROBE_ATTEMPTS" "$PROBE_WHY" > "$OUT/$name.attempts.txt"
        return 0
      fi
      PROBE_WHY="$PROBE_WHY; the compressed dump is older than the request (mtime ${t1:-none} vs ${t0:-none})"
    else
      PROBE_WHY="$PROBE_WHY; the compressed dump came back without a hierarchy"
    fi
  else
    PROBE_WHY="$PROBE_WHY; the compressed dump failed (exit $rc): $(printf '%s' "$msg" | tr -d '\r' | head -1)"
  fi
  printf 'attempts 1..%d failed: %s\n' "$PROBE_ATTEMPTS" "$PROBE_WHY" > "$OUT/$name.attempts.txt"
  return 1
}
probe() { probe_dump "$1" || return 2; focus_nodes "$1"; targets_nodes "$1"; focus_window "$1"; }

# control_tap NAME LABEL : tap the node whose text or content-desc is exactly LABEL. 0 tapped, 1 no node carries the label,
# 2 the screen could not be read. The reason is in CONTROL_TAP_WHY and appended to $OUT/control-tap.txt.
# IT WAS MISSING FROM THIS SCRIPT and called four times in the picker setup below, so on a device each call was
# command-not-found and the guard behind it reported "the tap on Documents did not land" - the setup leg of every LAND row
# failing with a message that blamed the tap for a helper that was never there. Ten other QA scripts carry this helper.
control_tap() {
  local name=$1 label=$2 xy rc
  CONTROL_TAP_WHY=""
  probe "$name"; rc=$?
  if [ "$rc" != 0 ]; then
    CONTROL_TAP_WHY="the screen could not be read before the tap on '$label' (${PROBE_WHY:-see $name.xml})"
    printf '%s: %s\n' "$name" "$CONTROL_TAP_WHY" >> "$OUT/control-tap.txt"; return 2
  fi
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
  if [ -z "$xy" ]; then
    CONTROL_TAP_WHY="no node on screen is labelled '$label' ($name.xml)"
    printf '%s: %s\n' "$name" "$CONTROL_TAP_WHY" >> "$OUT/control-tap.txt"; return 1
  fi
  adb shell input tap $xy; sleep 1.5
  printf '%s: tapped %s at %s\n' "$name" "'$label'" "$xy" >> "$OUT/control-tap.txt"
  return 0
}
focus_window() { # which window has INPUT focus - the picker's own dump does not say, and a key that never reaches it is not a key that was refused
  adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | tr -d '\r' > "$OUT/$1.window.txt" 2>/dev/null
}
shot_hash() { adb exec-out screencap -p 2>/dev/null | md5sum | cut -c1-12; }

# ONE PASS IS ONE KIND OF KEY, FROM ONE STARTING STATE. Run 49062567949 pressed TAB twenty-four times and focus never left
# the picker's CREATE NEW FOLDER button; the pass after it then pressed DPAD_DOWN twenty-four times FROM THAT SAME BUTTON,
# so the second pass never tested what a person's first key would do on a picker nobody had touched. Each pass here starts
# from a freshly opened picker, and every move records whether the SCREEN changed as well as what the tree says has focus -
# a highlight that moves without the tree reporting it is a different finding from a key that does nothing.
try_pass() { # $1 = key code, $2 = move name, $3 = label, $4 = stage : 0 found (Enter sent), 1 not found, 2 could not read
  local k=$1 move=$2 label=$3 stage=$4 i h0 h1 mv
  for i in $(seq 1 24); do
    if ! probe "$stage-$i"; then
      CHOOSE_WHY="the screen could not be read after $i move(s) of the $move pass (the reader's own words are in $stage-$i.attempts.txt): ${PROBE_WHY:-no reason recorded}"
      return 2
    fi
    if xml "$stage-$i" focus "$label"; then key $ENTER; sleep 1; return 0; fi
    h0=$(shot_hash); key "$k"; sleep 0.4; h1=$(shot_hash)
    if [ "$h0" = "$h1" ]; then mv=no; else mv=yes; fi
    printf 'before=%s after=%s moved=%s\n' "$h0" "$h1" "$mv" > "$OUT/$stage-$i.pix.txt"
  done
  CHOOSE_WHY="no node carrying '$label' reported focus or selection in 24 $move moves, and every dump in the pass was certified"
  return 1
}
reopen_picker() { # BACK out, then Ctrl+Shift+O again: the next pass starts from the same state as the first
  key $BACK; sleep 1.5
  probe reopen-back >/dev/null 2>&1
  if xml reopen-back present 'USE THIS FOLDER'; then return 0; fi
  cshift 43; sleep 3
  probe reopen || return 2
  xml reopen present 'USE THIS FOLDER' || return 1
}
CHOOSE_WHY=""
choose() { # $1 = stage, $2 = label, $3.. = passes in order (down tab right) : Enter on the node that carries the label
  local stage=$1 label=$2 pass first=1 k rc
  CHOOSE_WHY=""
  shift 2
  for pass in "$@"; do
    if [ "$first" = 1 ]; then first=0; else
      reopen_picker || { CHOOSE_WHY="the picker could not be reopened for the $pass pass, so that pass was never run"; return 2; }
    fi
    case "$pass" in down) k=$DOWN ;; right) k=$RIGHT ;; *) k=$TAB ;; esac
    try_pass "$k" "$pass" "$label" "$stage-$pass"; rc=$?
    [ "$rc" = 0 ] && return 0
    [ "$rc" = 2 ] && return 2
  done
  return 1
}
enter_default() { # a dialog with a default button: Enter, then say whether the dialog is gone
  local stage=$1 label=$2
  probe "$stage-pre" || return 2
  xml "$stage-pre" present "$label" || return 1
  key $ENTER; sleep 2
  probe "$stage-post" || return 2
  xml "$stage-post" present "$label" && return 1 || return 0
}
edit_digit() { # $1 = the digit that replaces the last character of the single-line document
  key $MOVE_END; sleep 0.4; key $DEL; sleep 0.4; key "$1"; sleep 0.4; ctrl 47; sleep 2
}
run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || return 1
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  grep -q 'Override size: 2400x1080' "$OUT/geometry.txt" || { echo "geometry was not applied: $(tr '\n' ' ' < "$OUT/geometry.txt")" >&2; return 1; }
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true' EXIT
  anr_suppress "$OUT" setup || true
  # THE FIXTURE IS ONE LINE, so "the last character of the line" is a known place: value = 1 -> value = 2 -> value = 3.
  printf 'value = 1\n' > "$OUT/initial.txt"
  printf 'value = 2\n' > "$OUT/saved-expected.txt"
  printf 'value = 3\n' > "$OUT/return-expected.txt"
  local dir=/sdcard/Documents/KpFlow fspath=/storage/emulated/0/Documents/KpFlow project=KpFlow file=flow.py
  adb shell mkdir -p "$dir" >/dev/null && adb push "$OUT/initial.txt" "$dir/$file" >/dev/null || return 1
  adb exec-out cat "$dir/$file" > "$OUT/fixture-on-device.txt"

  fresh clear || { blocked start "${FRESH_FAILED:-the cold start did not report a reason}"; return 1; }

  # ---- 1. project and file, by keys ----------------------------------------------------------------
  STAGE=0
  if [ "$OPENMODE" = tap ]; then
    # SETUP, NOT EVIDENCE: the picker cannot be entered by keys on this build, so the folder is opened the way a person
    # would with a finger, and only the stages after it are the keyboard claim.
    cshift 43; sleep 3
    probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
    xml picker-open present 'USE THIS FOLDER' || { blocked picker 'Ctrl+Shift+O did not reach the folder picker'; return 1; }
    if ! xml picker-open present "$project"; then
      control_tap picker-doc Documents || { blocked picker 'the tap on Documents did not land (see picker-doc.xml)'; return 1; }
      sleep 1
    fi
    control_tap picker-folder "$project" || { blocked picker "the tap on $project did not land (see picker-folder.xml)"; return 1; }
    sleep 1
    control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land (see picker-use.xml)'; return 1; }
    sleep 2
    probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
    if xml picker-confirm present 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi
  else
  # THE FOLDER IS NAMED, NOT NAVIGATED TO. The system picker cannot be entered by keys (runs 49064311635 and
  # 49065932247: three key kinds, 24 presses each from untouched pickers, focus never leaving its own button), so this
  # path types the folder into KeyPort and lets the app open the picker inside it. Everything from there is keys.
  cshift 44; sleep 2                    # Ctrl+Shift+P: the command palette, commands mode
  probe palette-open || { blocked palette "no readable hierarchy after Ctrl+Shift+P: $PROBE_WHY"; return 1; }
  type_text 'File: Open Folder at Path'; sleep 1
  probe palette-typed || { blocked palette "no readable hierarchy after typing the command name: $PROBE_WHY"; return 1; }
  xml palette-typed present 'File: Open Folder at Path' || { blocked palette 'the command "File: Open Folder at Path" is not in the palette (this build does not carry it)'; return 1; }
  key $ENTER; sleep 2
  probe folder-prompt || { blocked prompt "no readable hierarchy after Enter on the command: $PROBE_WHY"; return 1; }
  # THE PROMPT RENDERS AS TWO NODES: "<label>: " and the path itself.
  xml folder-prompt contains 'Folder path:' || { blocked prompt 'Enter on the command did not open the Folder path prompt (see folder-prompt.xml)'; return 1; }
  type_text '/KpFlow'; sleep 1
  probe folder-path || { blocked prompt "no readable hierarchy after typing the folder name: $PROBE_WHY"; return 1; }
  xml folder-path contains 'Folder path:' || { blocked prompt 'the prompt label is gone after typing (see folder-path.xml)'; return 1; }
  xml folder-path contains "$fspath" || { blocked prompt "the prompt does not hold $fspath (see folder-path.xml)"; return 1; }
  key $ENTER; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Enter on the path: $PROBE_WHY"; return 1; }
  xml picker-open present 'USE THIS FOLDER' || { blocked picker 'Enter on the path did not reach the folder picker'; return 1; }
  xml picker-open present "$project" || { blocked picker "the picker opened at its own root, not inside $project: EXTRA_INITIAL_URI was not honoured (see picker-open.xml, picker-open.window.txt)"; return 1; }
  choose picker-use 'USE THIS FOLDER' tab || { blocked picker-use "$CHOOSE_WHY (see picker-use-*.focus.txt)"; return 1; }
  enter_default picker-confirm ALLOW || choose picker-confirm-tab ALLOW tab || { blocked picker-confirm 'the system confirmation dialog was not dismissed by keys (see picker-confirm*.focus.txt)'; return 1; }
  fi
  sleep 2; probe project || { blocked project "no readable hierarchy after the folder was granted: $PROBE_WHY"; return 1; }
  xml project present "$file" || { blocked project "$file did not appear in the KeyPort tree after the folder was granted"; return 1; }
  xml picker-open present "$file" || { blocked picker-inside "the picker shows $project but not $file, so it is not inside it (see picker-open.xml)"; return 1; }
  choose picker-use 'USE THIS FOLDER' tab || { blocked picker-use "$CHOOSE_WHY (see picker-use-*.focus.txt)"; return 1; }
  enter_default picker-confirm ALLOW || choose picker-confirm-tab ALLOW tab || { blocked picker-confirm 'the system confirmation dialog was not dismissed by keys (see picker-confirm*.focus.txt)'; return 1; }
  sleep 2; probe project || { blocked project "no readable hierarchy after the folder was granted: $PROBE_WHY"; return 1; }
  xml project present "$file" || { blocked project "$file did not appear in the KeyPort tree after the folder was granted"; return 1; }
  cshift 33; sleep 2                    # Ctrl+Shift+E -> Explorer, focus in the tree
  probe tree || { blocked tree "no readable hierarchy with the explorer focused: $PROBE_WHY"; return 1; }
  key $MOVE_END; sleep 0.5              # last row: the fixture folder holds exactly one file
  probe tree-sel || { blocked tree "no readable hierarchy after selecting the tree row: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2
  probe opened || { blocked open-file "no readable hierarchy after Enter on the tree row: $PROBE_WHY"; return 1; }
  xml opened editor 'value = 1
' || { blocked open-file "Enter on the tree row did not leave the fixture document focused in the editor (see opened.xml, opened.focus.txt)"; return 1; }
  frame opened
  res KFLOW-OPEN "${FEAT[0]}" 1 "geometry.txt picker-open.xml picker-documents-*.xml picker-project-*.xml picker-use-*.xml project.xml tree-sel.xml opened.xml opened.png opened.focus.txt (keys only: Ctrl+Shift+O, Ctrl+Shift+E, Enter)"

  # ---- 2. a known edit, saved, proved by bytes ----------------------------------------------------
  STAGE=1
  edit_digit 9                          # KEYCODE_2: value = 1 -> value = 2
  adb exec-out cat "$dir/$file" > "$OUT/saved.txt"
  if ! cmp -s "$OUT/saved-expected.txt" "$OUT/saved.txt"; then
    blocked save "after the keyboard edit and Ctrl+S the device copy is $(od -An -c "$OUT/saved.txt" | tr -s ' ') and not the expected $(od -An -c "$OUT/saved-expected.txt" | tr -s ' ')"
    return 1
  fi
  frame saved
  res KFLOW-SAVE "${FEAT[1]}" 1 "saved.txt saved-expected.txt saved.png (device bytes read back with adb exec-out cat, compared with cmp)"

  # ---- 3. the terminal: echo read back, then visible output of the same file ------------------------
  STAGE=2
  ensure_panel pane-open 4 || { blocked run "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  idle_wait tvopen 15; local irc=$?
  [ "$irc" = 2 ] && { blocked terminal-open "the terminal pane could not be read: $(pane_unreadable_why tvopen)"; return 1; }
  [ "$irc" = 1 ] && { blocked terminal-open 'the shell showed no empty prompt within 15s of Ctrl+J (see tvopen.xml)'; return 1; }
  vline "cat $file" || { blocked terminal-echo "the command never reached the shell's input line: ${TV_WHY:-no reason recorded} (the line held '${TV_LAST:-nothing}')"; return 1; }
  idle_wait tvout 15; irc=$?
  [ "$irc" = 2 ] && { blocked terminal-output "the terminal pane could not be read after the command: $(pane_unreadable_why tvout)"; return 1; }
  [ "$irc" = 1 ] && { blocked terminal-output 'the shell did not return to a prompt within 15s of the command (see tvout.xml)'; return 1; }
  pane_state tvout; printf '%s\n' "$PANE_TEXT" > "$OUT/terminal.txt"
  # THE OUTPUT MUST BE THE FILE'S CONTENT, NOT THE COMMAND. The echo of 'cat flow.py' cannot contain 'value = 2', so a
  # line that reads exactly that is the shell's output of the saved bytes.
  if ! grep -Fxq 'value = 2' "$OUT/terminal.txt"; then
    blocked terminal-output "the visible pane holds no line reading exactly 'value = 2' after the command (pane attribute ${PANE_CLASS:-none}, last line '${PANE_LAST:-empty}'; terminal.txt)"
    return 1
  fi
  frame terminal
  res KFLOW-TERM "${FEAT[2]}" 1 "tvopen.xml tvout.xml terminal.txt terminal.png (echo verified before Enter; output read from the pane's ${PANE_CLASS} attribute)"

  # ---- 4. back to the editor, and a new keystroke lands in the document -----------------------------
  STAGE=3
  ensure_hidden pane-hidden 4 || { blocked run "the panel could not be proven hidden: ${PANEL_WHY:-see panel.txt}"; return 1; }
  edit_digit 10                         # KEYCODE_3: value = 2 -> value = 3
  probe returned || { blocked return "no readable hierarchy after the return to the editor: $PROBE_WHY"; return 1; }
  adb exec-out cat "$dir/$file" > "$OUT/returned.txt"
  if ! xml returned editor 'value = 3
'; then
    blocked return "the editor is not focused on the document holding 'value = 3' after Ctrl+J and a keystroke (see returned.xml, returned.focus.txt) - the keystroke did not land in the editor"
    return 1
  fi
  cmp -s "$OUT/return-expected.txt" "$OUT/returned.txt" || { blocked return "the editor showed the new text but the device copy is $(od -An -c "$OUT/returned.txt" | tr -s ' '), not the expected bytes"; return 1; }
  frame returned
  res KFLOW-RETURN "${FEAT[3]}" 1 "returned.xml returned.focus.txt returned.txt return-expected.txt returned.png"

  # ---- 5. the grant is a persisted permission, not a transition ------------------------------------
  # A PICKER THAT CLOSED IS NOT A PERMISSION THAT PERSISTS. The folder is taken with takePersistableUriPermission, so the
  # reading is the state AFTER the process is gone: the app is killed, started again, and the project has to come back
  # from the saved tree URI with no picker in sight, listing the fixture file and holding the bytes the last save wrote.
  STAGE=4
  adb shell dumpsys activity uri-permissions 2>/dev/null | grep -i -B2 -A6 'app.keyport.ide' > "$OUT/uri-permissions.txt" 2>/dev/null
  adb shell am force-stop "$PKG"; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null; sleep 4
  probe restart || { blocked restart "no readable hierarchy after the restart: $PROBE_WHY"; return 1; }
  adb exec-out cat "$dir/$file" > "$OUT/restart-bytes.txt"
  if ! xml restart present "$file"; then
    blocked restart "after the restart the tree does not list $file, so the folder the picker confirmed is not held as a persisted grant (see restart.xml, uri-permissions.txt)"
    return 1
  fi
  cmp -s "$OUT/return-expected.txt" "$OUT/restart-bytes.txt" || { blocked restart "the tree came back but the device bytes are $(od -An -c "$OUT/restart-bytes.txt" | tr -s ' ') instead of the saved $(od -An -c "$OUT/return-expected.txt" | tr -s ' ')"; return 1; }
  frame restart
  res KFLOW-GRANT "${FEAT[4]}" 1 "restart.xml restart-bytes.txt return-expected.txt uri-permissions.txt restart.png (the project came back from the saved tree URI after am force-stop)"
  return 0
}
run_flow
