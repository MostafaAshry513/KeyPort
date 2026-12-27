#!/usr/bin/env bash
# Keyboard switching inside a folder the user already granted. The folder itself is opened with taps as SETUP (the system
# picker cannot be entered by keys - measured, and it does not open at a named folder either), and every step after it is
# keys: the command, the folder list, the switch, the terminal's cwd, the file operations, the restore across a restart,
# and the refusal while a tab has unsaved edits.
#
# WHAT THIS DOES NOT CLAIM: first authorization. The grant still comes from the picker, by a finger, once.
#
# Usage: subfolder_switch.sh app-debug.apk outdir
# REMOVED 2026-12-13, three rows, each because another row owns its subject on the same build:
#   SUB-CWD     asserted that a running terminal shell follows a root switch. Run 49083752483 measured that it never did: pwd
#               said /storage/emulated/0/Documents/KpFlow before the switch and after it, with the same process id 6645 both
#               times. That is not an expectation the product changed, it is one it never met. TERM-CONTINUES and
#               TERM-EXPLICIT measure the subject now, in term_newroot_explicit.sh on the same build.
#   SUB-RESTART and SUB-DIRTY were this script's first versions of the restart and dirty-refusal rows. Both were rewritten in
#               subfolder_restart_dirty.sh after their navigation was measured wrong: the dirty one re-picked the folder the
#               project was already on, so it could not have been refused (run 49079409992), and the restart one carried no
#               assertion that the restored root was the CHILD rather than the granted root. RD-RESTART and RD-DIRTY own those
#               subjects, with the app's own folder.dirty event as the refusal witness.
# What is left here is what this script alone measures: SUB-OPEN and SUB-SWITCH.
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-subfolder-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$HERE/lib/provenance.inc.sh"  # stamp_provenance: the ledger names the build it measured
# NO panel.inc.sh HERE. This script pressed no Ctrl+J after the SUB-CWD row was retired, so the include and its prove-the-call
# guard were left proving a call that no longer exists - the mirror of the bug they were added for. A guard with no subject is
# worse than no guard: the next script copies it and believes the panel is checked. Removed with the row that needed it.

# PROVE THE CALL, NOT JUST THE INCLUDE (run 49084523868's lesson): a helper that does not exist returns 127 and the stamp would be
# silently missing from a ledger that then looks complete.
declare -F stamp_provenance >/dev/null || { echo "FATAL: stamp_provenance is not defined, so lib/provenance.inc.sh was not sourced" >&2; exit 3; }
stamp_provenance
# THE HEADER GOES AFTER THE STAMP: written first, the stamp landed between the separator row and the first data row, which
# ends the markdown table and orphans every row below it.
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; SHIFT=59; TAB=61; ENTER=66; DOWN=20; BACK=4
# THE SHARED TERMINAL HELPERS PRESS "enter" BY NAME, and `adb shell input keyevent enter` is not a key Android knows:
# KeyEvent.keyCodeFromString wants KEYCODE_ENTER or ENTER, so a lowercase name becomes KEYCODE_UNKNOWN and the app logs
# code=0 - run 49076372990 typed "cat inner.py" and never submitted it, which is why the pane showed the command line and
# no output for twelve seconds. This maps the names the helpers use and passes numeric codes straight through.
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$HERE/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
. "$HERE/lib/dump.inc.sh"     # dump_to(): what screen.inc.sh reads through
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
resn() { local r=MANUAL
  # A DEVICE THAT IS GONE IS NOT AN APP THAT DIED. Run 49091197253 wrote TERM-NOTICE-UNGRANTED as FAIL while its own evidence
  # was prefixed NO-SIGNAL, because `alive` failed when adb had lost emulator-5554 mid-run: the ledger contradicted itself and a
  # lost emulator wore a product verdict. The device is checked first, so a missing device leaves the row as NO-SIGNAL and only a
  # reachable device can red it. (The same body is carried by about fifty scripts; the sweep is a separate change, and these five
  # plus lib/row_cells.inc.sh are the ones this run's rows and the run that produced the contradiction go through.)
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(SUB-OPEN SUB-SWITCH)
# KEYED BY ROW ID, NOT BY POSITION: a caption that is addressed by index is a caption that can describe
# another row's feature after a reordering, which is exactly how run 49090027599's TERM-NEWROOT green came to print
# TERM-CONTINUES's sentence.
declare -A FEAT=(
 ['SUB-OPEN']='setup: the granted folder was opened with taps (first authorization is not solved) and the tree shows it'
 ['SUB-SWITCH']='keys: File: Open Subfolder, Enter on the child folder, Enter on its Use this folder row - the project root moves'
)
# A ROW MUST BE EMITTED WITH ITS OWN SENTENCE, NOT WITH WHATEVER SITS AT ITS INDEX. Run 49090027599 shipped TERM-NEWROOT's
# PASS carrying TERM-CONTINUES's sentence because the rows were addressed by position. The captions are keyed by row id, so a
# wrong pairing cannot be written; caption_selftest refuses to start if the two lists disagree at all, and caption_audit reads
# the finished ledger and names any row that was not written against its own sentence.
caption_selftest() {
  local r k bad=0
  for r in "${ROWS[@]}"; do
    [ -n "${FEAT[$r]:-}" ] || { printf 'FATAL: row %s has no caption of its own\n' "$r" >&2; bad=1; }
  done
  for k in "${!FEAT[@]}"; do
    case " ${ROWS[*]} " in *" $k "*) ;; *) printf 'FATAL: caption %s belongs to no row in ROWS\n' "$k" >&2; bad=1 ;; esac
  done
  [ "$bad" = 0 ] || exit 3
}
caption_audit() {
  local r bad=0
  : > "$OUT/caption-audit.txt"
  for r in "${ROWS[@]}"; do
    grep -F -- "| $r | ${FEAT[$r]} |" "$OUT/results.md" >/dev/null 2>&1 \
      || { printf 'caption audit: row %s was not emitted with its own caption\n' "$r" >> "$OUT/caption-audit.txt"; bad=1; }
  done
  [ "$bad" = 0 ] && printf 'caption audit: every row was emitted with its own sentence\n' >> "$OUT/caption-audit.txt"
  return 0
}
caption_selftest
STAGE=0
blocked() { # $1 = stage name, $2 = why, $3 = fail|nosignal (default nosignal) : this stage's own verdict, then the rest
  # A WRONG RESULT AND AN UNREADABLE SCREEN ARE DIFFERENT FINDINGS. This emitter used to write NO-SIGNAL for the stage that
  # stopped, which put "the shell printed no such line" and "the pane could not be read" in the same column - the collapse
  # QA flagged on this run. The caller now says which one it observed: fail writes a FAIL row carrying the reading,
  # nosignal writes NO-SIGNAL and names what could not be read. Only the stages AFTER it are unmeasured by definition.
  frame "stopped-${1}"
  local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then
    res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"
  else
    resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"
  fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do
    resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the session stopped at $1"
  done
  return 1
}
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
# wait_line() lived here and had no callers after SUB-CWD was retired (it polled the pane for an exact line, which only that row
# read). Removed rather than left for a script to find and trust.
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
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true; caption_audit'   # appended: a plain trap here would take the exit chain out of the path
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
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  # THE NEEDLE NAMES WHOSE WINDOW IT MEANS: this dump is com.google.android.documentsui's, and the question is only whether
  # the picker came up, so the picker's package is the assertion (the merge job's needle witness redded the bare word).
  xml_has picker-open 'package="com.google.android.documentsui"' || { blocked picker 'Ctrl+Shift+O did not reach the folder picker'; return 1; }
  if ! xml_has picker-open 'KpFlow'; then
    control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land (reader: $PROBE_WHY; see picker-doc.xml)"; return 1; }; sleep 1
  fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # Same rule as the picker-open needle above: the confirmation is DocumentsUI's own window, so the guard names its package
  # and the tap stays on the exact label.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi
  probe opened || { blocked project "no readable hierarchy after the grant: $PROBE_WHY"; return 1; }
  xml_has opened 'flow.py' || { blocked project 'flow.py did not appear in the tree after the grant (see opened.xml)' fail; return 1; }
  frame opened
  res SUB-OPEN "${FEAT['SUB-OPEN']}" 1 "geometry.txt opened.xml opened.png (taps: Ctrl+Shift+O, Documents, KpFlow, USE THIS FOLDER, ALLOW)"

  # ---- the switch, by keys --------------------------------------------------------------------------
  STAGE=1
  cshift p; sleep 2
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
  res SUB-SWITCH "${FEAT['SUB-SWITCH']}" 1 "list-root.xml list-child.xml list-in.xml switched.xml switched.png (keys: Ctrl+Shift+P, the command, Down, Enter, Enter)"
  return 0
}
run_flow
