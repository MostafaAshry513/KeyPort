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
UNRUN_WHY="the script exited before this row ran"
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
. "$(dirname "$0")/lib/unrun_rows.inc.sh"   # unrun_rows_flush(): every declared id the ledger is missing, when the script stops
APK=$(apk_arg "$@") || exit 2; OUT=${2:-land-flow-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/ready.inc.sh"          # fresh(): the cold start, and it can fail
. "$(dirname "$0")/lib/row_cells.inc.sh"      # res/resm, flattened cells, and the row window
. "$(dirname "$0")/lib/text_attrs.inc.sh"     # the one reader of text vs content-desc
. "$(dirname "$0")/lib/type_verified.inc.sh"  # tv_type: the typed line is read back before Enter
. "$(dirname "$0")/lib/term_verified.inc.sh"  # vline/pane_state: the terminal's own input line and pane
. "$(dirname "$0")/lib/panel.inc.sh"          # ensure_panel/ensure_hidden: Ctrl+J is a toggle, so read the state
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require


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
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_of: the one map, so ctrl/cshift take a name
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
# THE CHORD'S FINAL KEY IS A NAME, NOT A CODE. This file used to pass its argument straight to keycombination, so
# `ctrl p` sent Ctrl+P and `ctrl p` pressed NOTHING - the same helper speaking two contracts, one of them silent, which
# is what lib/screen.inc.sh's ctrl speaks instead: a name, resolved through the one map in lib/keycodes.inc.sh. The 40
# call sites in the thirteen files that did this were converted with a table showing each old code and its new name
# resolving to the same number. A name this map cannot resolve is a refusal that says so, never a no-op.
ctrl() {
  local k; k=$(keycode_of "$1") || { echo "harness: ctrl() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$k"
}
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
cshift() {
  local k; k=$(keycode_of "$1") || { echo "harness: cshift() cannot resolve the chord's final key '$1' - keycode_of knows ${#K[@]} names and none of them is that; a chord this cannot name is a refusal, not a no-op"; return 1; }
  adb shell input keycombination "$CTRL" "$SHIFT" "$k"
}
dump() { _fresh_dump "$1"; }
alive() { adb shell pidof "$PKG" >/dev/null; }
storage_grant() { adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow; }
# NO TOUCH FALLBACK. A tap would measure a different workflow than the one this row claims, so the helper that would tap
# refuses and the row stops where the keyboard path stopped instead of completing the flow by finger.
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature why : NO-SIGNAL, the same emitter gate_walk carries (MANUAL unless the app died or crashed "${ROWLOG:-}")
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule and this
  # local writer never called it, so a cell naming a dump the run did not produce was written as a row
  # all the same. The names it could not stand on are added to the cell, and the row says why.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding]"
  fi
  row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}

# EVERY ROW THIS SCRIPT DECLARES. A session that stops at stage 2 must still write a row for stages 3 and 4, saying it did
# not measure them: a ledger that shrinks reads as "nothing to report" and hides the stop. ROWS is the declaration the
# population check compares against, and blocked() walks it from the stage that stopped.
ROWS=(KFLOW-OPEN KFLOW-SAVE KFLOW-TERM KFLOW-RETURN KFLOW-GRANT)
# THE MODE IS IN THE TREE, NOT IN THE ENVIRONMENT: the workflow runs `bash tools/qa/<script> apk out` with no way to pass a
# variable, so the file next to this script says which open the session uses. No file means the strict, keys-only mode.
# THE MODE IS A SOURCED CONSTANT, NOT A FILE READ WITH cat. The closure walk follows `.`/source, interpreter
# paths and adb push; a mode read with cat sat outside it, so flipping that one word changed what this row
# asserts without moving any entry's closure or script hash. LAND_OPEN still overrides it for a probe dispatch.
. "$(dirname "$0")/lib/land_open_mode.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
OPENMODE=${LAND_OPEN:-${LAND_OPEN_MODE:-}}   # required: see the refusal after stop_before_app, below
FEAT=(
 "landscape: folder and file opened with $(case "$OPENMODE" in tap) echo 'TAPS AS SETUP - the picker cannot be ENTERED by keys on this emulator image (runs 49064311635, 49065932247), so this row is not the keyboard claim';; hybrid) echo 'the picker opened INSIDE the folder by injected keys only - the initial-URI hinge - and the grant step is TAP AS SETUP because the same image cannot be navigated by keys';; *) echo 'injected keys only, no touch on the open path';; esac)"
 'landscape: a keyboard edit and Ctrl+S write exactly the expected bytes to the selected project file'
 'landscape: Ctrl+J, the command echo read back before Enter, and cat flow.py printing the saved line in the visible pane'
 'landscape: Ctrl+J returns focus to the editor, a new keystroke lands in the document and saves'
 'the folder the picker confirmed is held as a persisted grant: the project and the saved bytes come back after the app is killed and restarted, with no picker')
# A RUN THAT NEVER REACHED THE APP MEASURED NOTHING, AND IT MUST SAY SO IN ITS OWN LEDGER. Without this, a failed
# install or an unapplied geometry writes no row at all: results.md carries the header only, the process status is
# run_flow's return value, and qa-multi.yml annotates exit 1 as a product failure - so a leg that installed nothing
# enters the record as "a row went red". The five rows are written as NO-SIGNAL with the reason, so the ledger says
# what happened, and the exit is 2, which means "measured nothing". This is not a second row gate: it is the same
# emitter the stopped stages use, with the one reason no stage can write, because no stage was reached.
# THE PICKER MUST BE GONE BEFORE THE APP'S TREE IS READ. A project.xml whose package is documentsui is the picker still
# up, and the assertion after it would report "$file did not appear in the KeyPort tree" - a product-looking red for a UI
# state. The app's own focus is waited for and written down whether it arrives or not, so the artifact says which happened.
app_foreground() { # up to 15s
  local i
  for i in $(seq 1 15); do
    fgsnap focus | grep -m1 mCurrentFocus > "$OUT/project.window.txt"
    grep -q 'mCurrentFocus=.*app.keyport.ide' "$OUT/project.window.txt" && return 0
    sleep 1
  done
  return 1
}

# THE GRANT BY TAP, WITH EVERY BRANCH DECIDED BY A FRAME THE RUN ALREADY TOOK rather than by an assumption about where the
# picker starts. That distinction is the whole point: in tap mode the picker opens at the volume ROOT (the app passes no
# initial URI - folderLauncher.launch(null) at MainActivity.kt:347/:497/:2065), so the path is root -> Documents -> the
# folder row. In hybrid mode the keys path has already handed the app the folder, so the picker opens INSIDE it and there
# is no folder row to tap; tapping one there would block with "the tap on KpFlow did not land" and blame the picker for a
# screen that never existed. So this keys on picker-open.xml, and GRANT_HOW records which branch ran for the row's cell.
GRANT_HOW=""
grant_by_tap() {
  if xml picker-open present "$file"; then
    GRANT_HOW="the picker was already inside $project (picker-open.xml lists $file); the grant below is taps"
  elif xml picker-open present "$project"; then
    GRANT_HOW="the picker was at the parent listing (picker-open.xml); tapped the $project row (picker-folder.xml), then USE THIS FOLDER and ALLOW"
    control_tap picker-folder "$project" || { blocked picker "the tap on $project could not be made: $CONTROL_TAP_WHY (see picker-folder.xml)"; return 1; }
    sleep 1
  else
    GRANT_HOW="the picker was at the volume root (picker-open.xml); tapped Documents then the $project row (picker-folder.xml), then USE THIS FOLDER and ALLOW"
    control_tap picker-doc Documents || { blocked picker "the tap on Documents could not be made: $CONTROL_TAP_WHY (see picker-doc.xml, the frame the tap was read from)"; return 1; }
    sleep 1
    control_tap picker-folder "$project" || { blocked picker "the tap on $project could not be made: $CONTROL_TAP_WHY (see picker-folder.xml)"; return 1; }
    sleep 1
  fi
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker "the tap on USE THIS FOLDER could not be made: $CONTROL_TAP_WHY (see picker-use.xml)"; return 1; }
  sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml picker-confirm present 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm "the tap on ALLOW could not be made: $CONTROL_TAP_WHY (see picker-allow.xml, the frame the tap was read from)"; return 1; }; sleep 3; fi
  return 0
}

# THE KEYS HALF: palette -> the command -> the path prompt -> the picker opening INSIDE the folder. :368-369 is the hinge
# of the whole milestone - it is the only assertion in this suite that tests whether the app opens the picker at the folder
# it was given, i.e. that EXTRA_INITIAL_URI is honoured - so it stays exactly as it was, and every mode that runs keys runs
# it.
keys_open_to_picker() {
  cshift p; sleep 2                    # Ctrl+Shift+P: the command palette, commands mode
  probe palette-open || { blocked palette "no readable hierarchy after Ctrl+Shift+P: $PROBE_WHY"; return 1; }
  type_text 'File: Open Folder at Path'; sleep 1
  probe palette-typed || { blocked palette "no readable hierarchy after typing the command name: $PROBE_WHY"; return 1; }
  # A PALETTE THAT ECHOES THE QUERY IS NOT A PALETTE THAT HAS THE COMMAND. The typed text is itself a node in the
  # palette's input row, so `present 'File: Open Folder at Path'` is satisfied by the query and not by a command: run
  # 49233335254 passed this line on a build whose palette printed "No command" underneath it, and stopped one step later
  # at the prompt. The discriminating fact is the palette's own empty-result marker, so the check asserts that marker is
  # ABSENT and the row is present. Either one alone can be satisfied by the wrong thing.
  xml palette-typed present 'No command' && { blocked palette 'the palette has no command matching "File: Open Folder at Path" - its own "No command" row is in the frame - so this build does not carry the command the keys path needs (see palette-typed.xml)'; return 1; }
  palette_has_command palette-typed 'File: Open Folder at Path'; _pal=$?
  if [ "$_pal" != 0 ]; then
    if [ "$_pal" = 2 ]; then
      blocked palette "the palette frame carries no input row at all (no node whose text starts with '>'), so the command row could not be looked for - this is not the palette this script expects (see palette-typed.xml)"
    else
      blocked palette 'the palette shows no RESULT ROW for "File: Open Folder at Path" - a node carries the string, but it is the typed query in the input row and not a command (see palette-typed.xml)'
    fi
    return 1
  fi
  key $ENTER; sleep 2
  probe folder-prompt || { blocked prompt "no readable hierarchy after Enter on the command: $PROBE_WHY"; return 1; }
  # THE PROMPT RENDERS AS TWO NODES: "<label>: " and the path itself.
  xml folder-prompt contains 'Folder path:' || { blocked prompt 'Enter on the command did not open the Folder path prompt (see folder-prompt.xml)'; return 1; }
  clear_prompt_field
  type_text "$fspath"; sleep 1
  probe folder-path || { blocked prompt "no readable hierarchy after typing the folder path: $PROBE_WHY"; return 1; }
  xml folder-path contains 'Folder path:' || { blocked prompt 'the prompt label is gone after typing (see folder-path.xml)'; return 1; }
  field_exact folder-path 'Folder path:' "$fspath" || { blocked prompt "the Folder path field does not read exactly $fspath (see folder-path.xml): the field opens prefilled with the app's preset, this script clears it and types the absolute path, so a mismatch here is the entry and not the product"; return 1; }
  key $ENTER; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Enter on the path: $PROBE_WHY (see picker-launch.txt for the app's own account of the launch)"; return 1; }
  capture_launch_log
  xml picker-open present 'USE THIS FOLDER' || { blocked picker 'Enter on the path did not reach the folder picker (see picker-open.xml, picker-launch.txt)'; return 1; }
  # THE HINGE NEEDS TWO ASSERTIONS, AND THE SECOND IS THE DISCRIMINATING ONE. "$project" is true one level ABOVE the
  # folder too: the Documents listing holds a KpFlow row (picker-folder.xml from run 49230464401 does), so a URI honoured
  # only to the parent would satisfy it, grant_by_tap would then take its parent branch, tap the folder row, and the row
  # would pass a claim it never tested. $file is visible only from inside the folder, so that is what the initial-URI
  # claim rests on; "$project" stays for the label and for the reader.
  xml picker-open present "$project" || { blocked picker "the picker opened at its own root, not inside $project: EXTRA_INITIAL_URI was not honoured (see picker-open.xml, picker-open.window.txt, picker-launch.txt)"; return 1; }
  xml picker-open present "$file" || { blocked picker "the picker opened at $project's PARENT, not inside it: its own first frame lists the folder but not $file, so EXTRA_INITIAL_URI was honoured to the parent at best (see picker-open.xml, picker-open.window.txt, picker-launch.txt)"; return 1; }
  return 0
}

# IS THE COMMAND A RESULT ROW, OR IS IT THE QUERY ECHO? `xml present` matches any node whose text or content-desc equals
# the value, and the palette renders the typed query as a node of its own - so `present 'File: Open Folder at Path'` is
# satisfied by the string this script just typed. Run 49233335254 passed that line on a build whose palette printed "No
# command" underneath it, and the next assertion then blamed the prompt. Blocking on "No command" narrows that hole but
# does not close it: a fuzzy match to some other command removes the marker and leaves the echo to satisfy the row check.
# A result row is BELOW the input row; the echo sits in it. This compares the two nodes' vertical bounds, so the answer
# comes from the frame's geometry rather than from the string being present somewhere in it.
palette_has_command() { # $1 = dump name, $2 = command label
  python3 - "$OUT/$1.xml" "$2" <<'PY'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
label = sys.argv[2]
NODE = re.compile(r"<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>")
nodes = []
for m in NODE.finditer(x):
    n = m.group(0)
    t = (re.search(r' text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if b:
        nodes.append((t, tuple(map(int, b.groups()))))
inp = [b for t, b in nodes if t.strip().startswith('>') or t.strip().startswith('&gt;')]
if not inp:
    sys.exit(2)                       # no input row in this frame at all: the caller says so in its own words
iy2 = inp[0][3]
# THE RESULT ROW IS PADDED. The app renders a command row with the shortcut column appended, so its text attribute
# carries trailing spaces ("File: Open Folder at Path    " in run 49235610248's own frame). Both sides are stripped, and
# the band test is what keeps the echo out - the echo matches exactly and sits IN the input row.
for t, b in nodes:
    if t.strip() == label.strip() and b[1] >= iy2:
        sys.exit(0)
sys.exit(1)
PY
}

# THE FIELD OPENS PREFILLED, SO "contains" CANNOT TELL A RIGHT PATH FROM A DOUBLED ONE. promptInput sets query = preset
# (MainActivity.kt:4234) with preset = projectFsPath() ?: prefs["folder_path"] ?: "/storage/emulated/0/Documents"
# (:2701-2703), and this script used to append "/KpFlow" to it and assert only that the full path appeared SOMEWHERE in
# the frame. On a fresh install that passed by luck; with any other preset the field read .../KpFlow/KpFlow and the
# assertion still passed, because the doubled path contains the right one as a prefix - and the run then blocked at the
# hinge with a product-looking "EXTRA_INITIAL_URI was honoured to the parent at best". So the field is cleared before
# typing, and this reads the field's own row and requires it to EQUAL the expected path.
#
# THE RULE BOTH THIS AND palette_has_command FOLLOW, because a UI dump breaks string equality in two specific ways: EVERY
# text comparison strips both sides (the dump pads a row with the adjacent column's whitespace), and EVERY lookup that can
# fail names the element it failed to find (a message that blames the wrong element costs a full dispatch to diagnose).
# palette_has_command strips because a result row carries the shortcut column; this strips because the field may carry
# the same padding, and it is cheaper than finding out on a device.
field_exact() { # $1 = dump name, $2 = the label as rendered, $3 = the expected value
  python3 - "$OUT/$1.xml" "$2" "$3" <<'PY'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
label, want = sys.argv[2].strip(), sys.argv[3]
NODE = re.compile(r"<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>")
rows = []
for m in NODE.finditer(x):
    n = m.group(0)
    t = (re.search(r' text="([^"]*)"', n) or [None, ''])[1]
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if b:
        rows.append((t, tuple(map(int, b.groups()))))
lab = [b for t, b in rows if t.strip() == label]
if not lab:
    sys.exit(2)                       # the label is not in the frame: nothing was read, and that is not a pass
y1, y2 = lab[0][1], lab[0][3]
for t, b in rows:
    if b[1] < y2 and b[3] > y1:       # the same vertical band as the label: the field's own row
        if t.strip() == want.strip():
            sys.exit(0)
sys.exit(1)
PY
}

# THE PRESET HAS TO GO BEFORE ANYTHING IS TYPED. One adb call runs the whole clear on the device, because sixty separate
# keyevent calls take ten seconds and this is setup, not evidence.
clear_prompt_field() {
  key $MOVE_END
  adb shell 'for i in $(seq 1 60); do input keyevent 67; done' >/dev/null 2>&1
}

# THE APP'S OWN LINE ABOUT THE LAUNCH, CAPTURED BEFORE ANYTHING IS JUDGED. openFolderAtPath logs the path, the tree URI,
# the URI it actually launched, isTreeUri() for both and the document id - the only place "was the extra set, and did the
# picker refuse it" can be answered. Captured after the section it would be missing on exactly the runs that ask the
# question, because every picker failure returns before it; captured here it exists on every path out. The fallback line
# keeps the file evidence rather than a hole in the modes where the app never launches a typed path at all.
capture_launch_log() {
  adb logcat -d -s KeyPort:I > "$OUT/picker-launch.txt" 2>/dev/null || true
  [ -s "$OUT/picker-launch.txt" ] || printf 'the app logged nothing under the KeyPort tag: this mode did not launch a typed path\n' > "$OUT/picker-launch.txt"
}

stop_before_app() { # $1 = why
  printf 'Stopped before any row: %s\n' "$1" | tee "$OUT/stop.txt" >&2
  local i
  for i in $(seq 0 $((${#ROWS[@]} - 1))); do
    resn "${ROWS[$i]}" "${FEAT[$i]}" "the run never reached the app - $1"
  done
  exit 2
}

# A MISSING MODE CONSTANT IS A REFUSAL, NOT A DEFAULT. Until today an empty LAND_OPEN_MODE fell back to `keys`, so a tree
# whose lib/land_open_mode.inc.sh had been deleted - 8c3b79ef did exactly that, and went in broken - still ran, still
# measured, and wrote PASS rows whose feature cell claimed a mode the tree no longer declared. The row then measured a
# different claim from the one its entry was certified under, and nothing anywhere said so. It goes through
# stop_before_app so the ledger shape is the established one for "measured nothing": every row written NO-SIGNAL with the
# reason, and exit 2.
if [ -z "$OPENMODE" ]; then
  # AND THE ROW MUST NOT CLAIM A MODE IT DOES NOT HAVE: FEAT[0] is written from $OPENMODE by the case below, so with no
  # mode it fell to the "keys only" branch and the row would say "injected keys only" for a run that refused to measure
  # anything. The cell says what happened instead.
  FEAT[0]="(this row's feature cell is written from the open mode, and this tree declares none)"
  stop_before_app "lib/land_open_mode.inc.sh declares no LAND_OPEN_MODE and LAND_OPEN is unset, so this run cannot say which open path it measures"
fi

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land, and it exits 2 rather than 3: a missing include means the script
# measured nothing, which is the one other status the member's vocabulary has, and stop_before_app says so in the ledger.
for _fn in ensure_panel ensure_hidden resn; do
  declare -F "$_fn" >/dev/null || stop_before_app "$_fn is not defined, so the include that provides it was not sourced"
done

STAGE=0
blocked() { # $1 = stage name, $2 = why : writes a NO-SIGNAL row for this stage and every stage after it, then stops
  frame "stopped-${1}"
  local why="$2" i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  # THE SETUP'S TAPS ARE CITED, NOT JUST WRITTEN. control_tap appends every tap it made - and the reason for each one it
  # could not make - to $OUT/control-tap.txt, and until now no row named that file: the trace was written for a reader
  # who had no way to know it existed. The evidence names it with its line count, because "which taps landed before this
  # one" is the question a stop in the picker setup leaves open and the xml of the frame it stopped on cannot answer.
  if [ -s "$OUT/control-tap.txt" ]; then
    why="$why; the setup's taps and their coordinates: control-tap.txt ($(wc -l < "$OUT/control-tap.txt") lines)"
  fi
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
  cshift o; sleep 3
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
  key $MOVE_END; sleep 0.4; key $DEL; sleep 0.4; key "$1"; sleep 0.4; ctrl s; sleep 2
}
run_flow() {
  adb wait-for-device && adb install -r -t "$APK" >/dev/null || stop_before_app "adb install of $APK failed, so nothing was installed"
  adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
  adb shell settings put global window_animation_scale 0
  adb shell settings put global transition_animation_scale 0
  adb shell settings put global animator_duration_scale 0
  { adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
  grep -q 'Override size: 2400x1080' "$OUT/geometry.txt" || stop_before_app "the geometry was not applied: $(tr '\n' ' ' < "$OUT/geometry.txt")"
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; # EVERY DECLARED ID GETS A ROW, EVEN WHEN THE SCRIPT STOPS BEFORE ITS OWN ROWS EXIST. Run 51894428011 wrote this leg's
  # results.md header and nothing else: device_select_require refused at the top, before ROWS and FEAT were declared, so
  # stop_before_app - the path that writes every row - was never reachable. The flush reads the declarations from this
  # file rather than from those arrays, so it works from the first line on, and it is chained with the log kill.
  exit_trap_add 'kill "$LOGPID" 2>/dev/null || true'   # the chain is installed by the include; this only appends the logcat reader
  anr_suppress "$OUT" setup || true
  # THE FIXTURE IS ONE LINE, so "the last character of the line" is a known place: value = 1 -> value = 2 -> value = 3.
  printf 'value = 1\n' > "$OUT/initial.txt"
  printf 'value = 2\n' > "$OUT/saved-expected.txt"
  printf 'value = 3\n' > "$OUT/return-expected.txt"
  local dir=/sdcard/Documents/KpFlow fspath=/storage/emulated/0/Documents/KpFlow project=KpFlow file=flow.py
  adb shell mkdir -p "$dir" >/dev/null && adb push "$OUT/initial.txt" "$dir/$file" >/dev/null || stop_before_app "the fixture could not be pushed to $dir/$file"
  adb exec-out cat "$dir/$file" > "$OUT/fixture-on-device.txt"

  fresh clear || { blocked start "${FRESH_FAILED:-the cold start did not report a reason}"; return 1; }

  # ---- 1. project and file, in one of three open modes ---------------------------------------------
  STAGE=0
  if [ "$OPENMODE" = tap ]; then
    # SETUP, NOT EVIDENCE, AND THE LIMIT IS THE IMAGE RATHER THAN THE APP. The picker cannot be ENTERED by keys on this
    # emulator image: runs 49064311635 and 49065932247 sent three key kinds, 24 presses each from an untouched picker, and
    # focus never left its own button. The app itself carries the keyboard route - Ctrl+Shift+O is "File: Open Folder" in
    # the command table (MainActivity.kt:347) and it is what opens the picker below - so what fails here is entering the
    # picker, not opening it. Only the stages after the grant are the keyboard claim in this mode.
    cshift o; sleep 3
    probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY (see picker-launch.txt)"; return 1; }
    capture_launch_log
    xml picker-open present 'USE THIS FOLDER' || { blocked picker 'Ctrl+Shift+O did not reach the folder picker'; return 1; }
    grant_by_tap || return 1
  else
    # THE FOLDER IS NAMED, NOT NAVIGATED TO, because the image cannot be navigated by keys (the two runs above).
    keys_open_to_picker || return 1
    if [ "$OPENMODE" = hybrid ]; then
      # THE HINGE IS MEASURED BY KEYS AND THE GRANT IS FINISHED BY TAP, DECLARED AS SETUP. keys_open_to_picker has already
      # asserted that the picker's own first frame holds USE THIS FOLDER and the folder name - the initial-URI claim - and
      # the same image that cannot be entered by keys cannot be walked by TAB to USE THIS FOLDER either. So the grant step
      # is taps, the row's evidence says so in those words, and the four rows after it never touch the picker again.
      grant_by_tap || return 1
    else
      choose picker-use 'USE THIS FOLDER' tab || { blocked picker-use "$CHOOSE_WHY (see picker-use-*.focus.txt)"; return 1; }
      enter_default picker-confirm ALLOW || choose picker-confirm-tab ALLOW tab || { blocked picker-confirm 'the system confirmation dialog was not dismissed by keys (see picker-confirm*.focus.txt)'; return 1; }
    fi
  fi
  # THE PICKER IS NOT THE APP'S TREE. Read the app's own focus first, so a picker left up by the grant cannot make the next
  # assertion read as "$file did not appear in the KeyPort tree" - a product-looking red for a UI state.
  # THE SENTENCE NAMES THE WINDOW IT READ, because a picker still up and a launcher in front look identical from here and
  # the file says which one it was. Run 51444792330's project.window.txt holds
  # `mCurrentFocus=Window{... com.google.android.apps.nexuslauncher/NexusLauncherActivity}` - the launcher, not the
  # picker - and anr.txt records "Pixel Launcher isn't responding" at setup, so the old sentence asserted a window the
  # run never saw.
  app_foreground || { blocked project "the app was not the focused window 15s after the grant: the last read in project.window.txt is '$(head -1 "$OUT/project.window.txt" 2>/dev/null | tr -d '\r')', so the app's tree was never read (a picker still up and another app in front both look like this; anr.txt says whether something was hanging)"; return 1; }
  sleep 2; probe project || { blocked project "no readable hierarchy after the folder was granted: $PROBE_WHY"; return 1; }
  xml project present "$file" || { blocked project "$file did not appear in the KeyPort tree after the folder was granted"; return 1; }
  cshift e; sleep 2                    # Ctrl+Shift+E -> Explorer, focus in the tree
  probe tree || { blocked tree "no readable hierarchy with the explorer focused: $PROBE_WHY"; return 1; }
  key $MOVE_END; sleep 0.5              # last row: the fixture folder holds exactly one file
  probe tree-sel || { blocked tree "no readable hierarchy after selecting the tree row: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2
  probe opened || { blocked open-file "no readable hierarchy after Enter on the tree row: $PROBE_WHY"; return 1; }
  xml opened editor 'value = 1
' || { blocked open-file "Enter on the tree row did not leave the fixture document focused in the editor (see opened.xml, opened.focus.txt)"; return 1; }
  frame opened
  # THE CELL NAMES THE FRAMES THIS MODE WRITES. picker-doc.xml is the Documents tap's own frame and hybrid never taps
  # Documents, so citing it unconditionally failed the row on an evidence file the mode cannot produce - run 49238755487
  # recorded KFLOW-OPEN as FAIL for exactly that, with the gate's own "[HARNESS: ... Not a product finding]" beside it.
  # THE CELL NAMES THE FRAMES THIS MODE WRITES, AND NAMES THEM - NOT A GLOB. picker-doc.xml is the Documents tap's frame
  # and picker-folder.xml the folder row's, and hybrid takes neither tap on its expected branch; picker-open.xml,
  # picker-use.xml and picker-confirm.xml are written on every branch of every mode, so those are the three the cell can
  # promise. A glob here papered over not knowing which frame a mode produces, and the gate now refuses a glob outright.
  local openframes="picker-open.xml picker-use.xml picker-confirm.xml"
  [ "$OPENMODE" = tap ] && openframes="picker-doc.xml picker-folder.xml $openframes"
  res KFLOW-OPEN "${FEAT[0]}" 1 "${GRANT_HOW:+grant: $GRANT_HOW; }picker-launch.txt $openframes project.xml opened.xml opened.png opened.focus.txt (the accessibility tree reports no selected row - the frame taken after End comes back byte-identical to project.xml - so the End leg is not cited as a selection frame: it is evidenced by opened.xml, where Enter opened the document the selection was on; $(case "$OPENMODE" in tap) echo 'opened by taps as setup; keys from the tree on: Ctrl+Shift+E, End, Enter';; hybrid) echo 'keys to the hinge: Ctrl+Shift+P, the command, the path prompt, Enter; taps for the grant; keys after it: Ctrl+Shift+E, End, Enter';; *) echo 'keys only: Ctrl+Shift+O, Ctrl+Shift+E, Enter';; esac))"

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
  # AN EMPTY FILE IS A HOLE, NOT EVIDENCE. When the dumpsys carries no entry for the package the grep writes nothing, and
  # the row then named a file that exists and is empty - which run 49238755487's gate recorded as a harness failure on a
  # row whose own measurement had passed. Saying so in the file makes it evidence either way.
  [ -s "$OUT/uri-permissions.txt" ] || printf 'no app.keyport.ide entry in dumpsys activity uri-permissions\n' > "$OUT/uri-permissions.txt"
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
  res KFLOW-GRANT "${FEAT[4]}" 1 "restart.xml restart-bytes.txt return-expected.txt restart.png (the project came back from the saved tree URI after am force-stop; the dumpsys query found no app.keyport.ide entry - a not-found rather than a grant record - so the grant is evidenced by restart.xml and restart-bytes.txt, not by that line)"
  return 0
}
run_flow
# THE RUN'S EXIT COMES FROM THE LEDGER, NOT FROM run_flow's RETURN VALUE. run_flow returns 1 for a stopped stage, a
# red row and a setup failure alike, and qa-multi.yml reads exit 1 as a product failure; the tail derives the status
# from results.md instead - NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2, a FAIL row
# does not drive the exit at all (GATE 20: the code reports measurement, not findings; the job's row gate is what turns
# a FAIL row into a red job). The member's whole vocabulary is 0 = measured and 2 = not measured; a finding is the
# ledger's and the job gate's, never this process's exit.
. "$(dirname "$0")/lib/exit_tail.inc.sh"
