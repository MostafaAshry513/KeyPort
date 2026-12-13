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
# Usage: land_keyboard_flow.sh app-debug.apk outdir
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

CTRL=113; SHIFT=59; TAB=61; ENTER=66; DOWN=20; RIGHT=22; BACK=4; DEL=67; MOVE_END=123
key() { adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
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
ROWS=(KFLOW-OPEN KFLOW-SAVE KFLOW-TERM KFLOW-RETURN)
FEAT=(
 'landscape: folder picker, project and file selected with injected keys only, no touch on the open path'
 'landscape: a keyboard edit and Ctrl+S write exactly the expected bytes to the selected project file'
 'landscape: Ctrl+J, the command echo read back before Enter, and cat flow.py printing the saved line in the visible pane'
 'landscape: Ctrl+J returns focus to the editor, a new keystroke lands in the document and saves')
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
picker_keys_control() { # CONTROL: Enter on whatever the picker reports as focused, then read what that produced
  # THE READING IS THE DIALOG'S OWN CONTROLS, NOT THE WORDS 'New folder'. The first version counted the phrase before and
  # after and read 1 -> 1 because the toolbar button already carries it, so a picker that DID answer the key (its New
  # folder dialog came up with the Folder name field focused) was recorded as one that ignored it. The field and the two
  # dialog buttons exist only inside the dialog.
  probe pk-keys-pre || return 2
  local before after
  before=$(grep -cE 'EditText.*Folder name|\| CANCEL$|\| OK$' "$OUT/pk-keys-pre.targets.txt" 2>/dev/null)
  key $ENTER; sleep 2
  probe pk-keys-post || return 2
  after=$(grep -cE 'EditText.*Folder name|\| CANCEL$|\| OK$' "$OUT/pk-keys-post.targets.txt" 2>/dev/null)
  PK_KEYS_WHY="before Enter: $(head -1 "$OUT/pk-keys-pre.focus.txt" | tr -d '\n'); after Enter: $(head -1 "$OUT/pk-keys-post.focus.txt" | tr -d '\n'); dialog nodes $before -> $after; window: $(grep -o 'mCurrentFocus=[^ ]* [^ ]* [^}]*' "$OUT/pk-keys-pre.window.txt" 2>/dev/null | head -1)"
  PK_KEYS_OK=0
  if [ "${after:-0}" -gt "${before:-0}" ]; then PK_KEYS_OK=1; fi
  # THE DIALOG MUST NOT BE LEFT UP: the next control reads the same screen, and a modal in front of it would be read as
  # the picker refusing a tap it never received.
  if xml pk-keys-post present 'CANCEL'; then key $BACK; sleep 1.5; probe pk-keys-back >/dev/null 2>&1; fi
  [ "$PK_KEYS_OK" = 1 ] && return 0
  return 1
}
control_tap() { # a CONTROL, not the workflow: tap the labelled node. Only the picker control uses this.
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
  local dir=/sdcard/Documents/KpFlow project=KpFlow file=flow.py
  adb shell mkdir -p "$dir" >/dev/null && adb push "$OUT/initial.txt" "$dir/$file" >/dev/null || return 1
  adb exec-out cat "$dir/$file" > "$OUT/fixture-on-device.txt"

  fresh clear || { blocked start "${FRESH_FAILED:-the cold start did not report a reason}"; return 1; }

  # ---- 1. project and file, by keys ----------------------------------------------------------------
  STAGE=0
  cshift 43; sleep 3                    # Ctrl+Shift+O -> File: Open Folder -> the system folder picker
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  xml picker-open present 'USE THIS FOLDER' || { blocked picker 'Ctrl+Shift+O did not reach the folder picker (no USE THIS FOLDER node)'; return 1; }
  # THE CONTROL IS ALWAYS IN THE LEDGER. When the keyboard passes reach the folder rows there is nothing to control, and the
  # row says so as NO-SIGNAL rather than disappearing - a ledger that shrinks when a branch is not taken reads as "nothing
  # to report". When the passes fail, one tap on the picker's own List view toggle plus the same tab pass separates "keys
  # cannot reach the grid" from "keys cannot reach this picker at all". It is never part of the workflow.
  local cwhy="" prc=0
  if xml picker-open present "$project"; then
    resn KFLOW-PICKER-CONTROL "control (one tap, not the workflow): does the picker reach its folder rows by keys once it is in list view" \
      "not run: the picker already showed $project when it opened, so no folder move was needed"
    resn KFLOW-PICKER-KEYS "control (not the workflow): does the picker react to an injected key at all" \
      "not run: the picker already showed $project when it opened, so no key pass had to be judged"
  else
    choose picker-documents Documents down tab right; prc=$?
    if [ "$prc" = 0 ]; then
      resn KFLOW-PICKER-CONTROL "control (one tap, not the workflow): does the picker reach its folder rows by keys once it is in list view" \
        "not run: the keyboard passes reached Documents on the untouched picker, so there was nothing for the control to separate"
      resn KFLOW-PICKER-KEYS "control (not the workflow): does the picker react to an injected key at all" \
        "not run: the keyboard passes reached Documents on the untouched picker, so there was no failed pass for the control to explain"
    else
      cwhy="the keyboard passes did not reach Documents: $CHOOSE_WHY"
      PK_KEYS_OK=""; PK_KEYS_WHY=""
      if picker_keys_control; then
        res KFLOW-PICKER-KEYS "control (not the workflow): the picker does react to an injected key - Enter on its focused button opens that button's own dialog, so the keys reach the window and the passes above failed to move focus, not to arrive" 1 \
          "pk-keys-pre.xml pk-keys-post.xml pk-keys-pre.focus.txt pk-keys-post.focus.txt pk-keys-pre.window.txt ($(printf '%s' "$PK_KEYS_WHY" | cut -c1-200))"
      else
        resn KFLOW-PICKER-KEYS "control (not the workflow): does the picker react to an injected key at all" \
          "Enter on the button the picker itself reports as focused produced no dialog, so this run cannot say the passes measured the picker's own key handling: $PK_KEYS_WHY"
        cwhy="$cwhy; the Enter control did not show the picker reacting to a key either ($PK_KEYS_WHY)"
      fi
      CHOOSE_WHY=""
      if control_tap picker-control-list 'List view'; then
        if try_pass $TAB tab Documents picker-control-tab; then ctl=0; else ctl=1; fi
      else
        ctl=2; CHOOSE_WHY="the List view control could not be set up: its button was not on the screen or its tap did not land (picker-control-list.xml)"
      fi
      if [ "${ctl:-1}" = 0 ]; then
        res KFLOW-PICKER-CONTROL "control (one tap, not the workflow): with the picker in list view the same tab pass reaches the folder rows" 1 \
          "picker-control-list.xml picker-control-tab-*.xml picker-control-tab-*.focus.txt picker-control-tab-*.targets.txt (the tap is the control's setup, not the workflow's open)"
      elif [ "${ctl:-1}" = 2 ]; then
        resn KFLOW-PICKER-CONTROL "control (one tap, not the workflow): does the picker reach its folder rows by keys once it is in list view" \
          "$CHOOSE_WHY"
      else
        resn KFLOW-PICKER-CONTROL "control (one tap, not the workflow): does the picker reach its folder rows by keys once it is in list view" \
          "the control ran and did not reach the folder rows either: ${CHOOSE_WHY:-no reason recorded} (picker-control-list.xml, picker-control-tab-*.xml)"
        cwhy="$cwhy; with the picker switched to list view by one tap, the same tab pass did not reach the folder rows either: ${CHOOSE_WHY:-no reason recorded}"
      fi
      blocked picker-documents "$cwhy"
      return 1
    fi
  fi
  choose picker-project "$project" down tab || { blocked picker-project "$CHOOSE_WHY (see picker-project-*.focus.txt)"; return 1; }
  probe picker-inside || { blocked picker-inside "no readable hierarchy inside the project folder: $PROBE_WHY"; return 1; }
  xml picker-inside present "$file" || { blocked picker-inside "the fixture $file is not listed inside $project"; return 1; }
  choose picker-use 'USE THIS FOLDER' down tab || { blocked picker-use "$CHOOSE_WHY (see picker-use-*.focus.txt)"; return 1; }
  enter_default picker-confirm ALLOW || choose picker-confirm-tab ALLOW down tab || { blocked picker-confirm 'the system confirmation dialog was not dismissed by keys (see picker-confirm*.focus.txt)'; return 1; }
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
  ctrl 38; sleep 2                      # Ctrl+J: panel opens, focus moves to the terminal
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
  ctrl 38; sleep 2                      # Ctrl+J with the terminal focused: panel closes, focus returns to the editor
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
  return 0
}
run_flow
