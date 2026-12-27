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
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read(): a log field that can say it was not read
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-newroot-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/panel.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
. "$HERE/lib/provenance.inc.sh"  # stamp_provenance: the ledger names the build it measured

# PROVE THE CALL, NOT JUST THE INCLUDE. An undefined helper returns 127, and a guard written as `ensure_panel ... || blocked`
# then reports a panel state for a function that does not exist - the skipaf bug of run 49084523868, one layer up. This stops
# the run before any row if the include did not land.
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done

# PROVE THE CALL, NOT JUST THE INCLUDE (run 49084523868's lesson): a helper that does not exist returns 127 and the stamp would be
# silently missing from a ledger that then looks complete.
declare -F stamp_provenance >/dev/null || { echo "FATAL: stamp_provenance is not defined, so lib/provenance.inc.sh was not sourced" >&2; exit 3; }
stamp_provenance
# THE HEADER GOES AFTER THE STAMP: written first, the stamp landed between the separator row and the first data row, which
# ends the markdown table and orphans every row below it.
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

CTRL=113; SHIFT=59; ENTER=66; DOWN=20; BACKTICK=68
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
dev_now() { adb shell date +%s 2>/dev/null | tr -d '\r'; }
sh_pids() { # the app's shells, one pid per line, sorted; empty when ps could not be read
  adb shell ps -A -o USER,PID,NAME 2>/dev/null | tr -d '\r' | awk '$3=="sh"{print $2}' | sort -n ; }
pid_relation() { # before-set, after-set : sets PID_REL to yes (every old shell still exists), no (none of them does) or unknown
  # SETS, NOT STRING EQUALITY. Comma-joined sets compared as strings flip to "different" the moment a second process named sh
  # appears on either side - a leftover terminal from another leg, or the app running sh -c for its own file work - and every
  # branch then claims the session was replaced. The question is only whether the shells that existed before the switch still
  # exist after it, and anything short of a clean answer is unknown rather than a fact about the product.
  local b=$1 a=$2 p all_in=yes any_in=no
  PID_REL=unknown
  [ -n "$b" ] && [ -n "$a" ] || return 0
  for p in $b; do
    if printf '%s\n' "$a" | grep -qx "$p"; then any_in=yes; else all_in=no; fi
  done
  if [ "$all_in" = yes ]; then PID_REL=yes
  elif [ "$any_in" = no ]; then PID_REL=no
  else PID_REL=unknown
  fi
}
term_total() { # dump name : the terminal COUNT from the header ("Terminal 2/2  shell (ash)" -> 2), empty when there is none
  grep -o 'Terminal [0-9][0-9]*/[0-9][0-9]*' "$OUT/$1.xml" 2>/dev/null | head -1 | sed 's#.*/##' | tr -d '\r'; }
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
ROWS=(TERM-EXPLICIT TERM-CONTINUES TERM-NEWROOT)
# THE CAPTION IS KEYED BY THE ROW ID, NOT BY ITS POSITION. Run 49090027599 shipped TERM-NEWROOT's PASS carrying TERM-CONTINUES's
# sentence because the rows were addressed by index (FEAT[2] after a reordering), so a green described a feature it had not
# measured. Keyed by id, that pairing cannot be written, and caption_selftest refuses to start if the two lists disagree.
declare -A FEAT=(
 ['TERM-EXPLICIT']='a root switch with a terminal already open says on screen that terminals keep the folder they started in, and names the chord that opens one in the folder the project moved to - without naming a path for the running shell, which the app cannot check'
 ['TERM-CONTINUES']='a command already running in the local shell is still running after the root switch, so the switch neither kills the session nor interrupts its work'
 ['TERM-NEWROOT']='a terminal opened after the switch starts in the child folder, so a new session follows the root'
)
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the session stopped at $1"; done
  return 1; }
# A ROW MUST BE EMITTED WITH ITS OWN SENTENCE. caption_selftest runs before any device work; caption_audit reads the finished
# ledger and fails loudly in caption-audit.txt if any row was written against a caption that is not its own.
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
blocked_all() { # why : every row NO-SIGNAL, in order, for a precondition that stops the block before the switch
  local why=$1 i
  frame "stopped-pre"
  printf 'Stopped before the switch (nosignal): %s\n' "$why" | tee "$OUT/stop.txt"
  for i in "${!ROWS[@]}"; do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: $why"; done
  return 1
}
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
# A ROW IN THE PICKER'S OWN DUMP, ASKED THE WAY THE TAP ASKS FOR IT: a node whose text is exactly this folder name, in
# DocumentsUI's own window. The guard that decides whether to open Documents first used to ask for the bare word, which a
# breadcrumb, a search field or another window's label can satisfy; the first attempt to tighten it asked for the picker's
# package instead, which is true of EVERY picker dump including the device root listing, so the Documents tap was skipped
# and the next tap had no row to land on (run 49780024602: picker-open.xml and picker-folder.xml byte-identical, neither
# carrying a KpFlow node). The predicate is now the row itself, so the guard skips the tap only when the row is there.
doc_row() { grep -q "text=\"$2\"[^>]*package=\"com.google.android.documentsui\"" "$OUT/$1.xml" 2>/dev/null; }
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
  # THE GEOMETRY IS ASSERTED, NOT JUST RECORDED. subfolder_switch.sh refuses to run when the override did not apply; the other three
  # wrote geometry.txt and never read it back, so a device that ignored the size would have carried on and measured something else.
  grep -q 'Override size: 2400x1080' "$OUT/geometry.txt" || { echo "geometry not applied: $OUT/geometry.txt does not carry Override size: 2400x1080" >&2; return 1; }
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
  LOGPID=$!; exit_trap_add 'kill "$LOGPID" 2>/dev/null || true; caption_audit'   # appended: a plain trap here would take the exit chain out of the path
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
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  # THE GUARD ASKS FOR THE ROW THE TAP WILL HIT, NOT FOR WHOSE WINDOW THIS IS. "Is this dump DocumentsUI's?" is true of
  # the device root listing as well, so it cannot decide whether the folder is on screen - and it does not: the picker
  # opens on the root listing whenever the last-used folder is not remembered (run 49780024602 opened on
  # sdk_gphone64_x86_64 with Pictures, Music, Documents and no KpFlow, and the tap after it had nothing to land on).
  if ! doc_row picker-open KpFlow; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked picker "the picker dump carries no KpFlow row to tap, and a missing row is not a failed tap (picker-folder.xml; reader: ${PROBE_WHY:-ok})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # THE NEEDLE NAMES WHOSE UI IT MEANS. This guard asked the dump for the bare word 'ALLOW' and the merge job's needle
  # witness caught it: the dump is com.google.android.documentsui's grant confirmation, so a bare word is satisfied by any
  # node carrying it, including the dialog's own explanation. Both the test and the tap name the package now.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then
    control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3
  fi

  # ---- a terminal open BEFORE the switch, with a command already running in it --------------------------
  STAGE=0
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  ensure_panel pane-open 4 || { blocked open "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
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
  # WHEN THE COMMAND STARTED, ON THE DEVICE'S OWN CLOCK. The prompt-return half of this row is a duration claim - 45 seconds of
  # sleep either ran or it did not - so it is measured as a duration against the same clock that stamps the switch and the
  # prompt, not as an iteration count on the host. Stamped after the Enter has landed, so the delta can only understate how
  # long the command ran, which is the direction that makes the check stricter.
  # THE COMMAND LEAVES A FILE BEHIND WHEN IT FINISHES, AND THE SHELL'S PID IS READ ON BOTH SIDES. A bare sleep could only be
  # observed as "still on the input line", which is the same picture a replaced session gives once it draws a prompt - the shape
  # that redded this row twice in runs 49093695487 and 49094568327 with the input line empty after a 29 s switch, when 45 s of
  # sleep cannot have finished. With a file and a pid the two mechanisms separate: a replaced session never writes the file and
  # shows a different pid; an interrupted command never writes it either but keeps the pid and shows the interrupt in the pane.
  local CONT=$sub/continued-$TAG.txt
  adb shell rm -f "$CONT" >/dev/null 2>&1
  local PID_BEFORE; PID_BEFORE=$(sh_pids)
  vline "sleep 45 && echo DONE > $CONT" || { blocked_all "the long command never reached the shell's input line: ${TV_WHY:-no reason}"; return 1; }
  local SUB_T; SUB_T=$(dev_now)
  { printf 'submit_epoch=%s\ncontinued_file=%s\nshell_pids_before=%s\n' "${SUB_T:-none}" "$CONT" "${PID_BEFORE:-unreadable}"; } >> "$OUT/paths.txt"
  # HOW LONG THE SWITCH TOOK IS PART OF THE MEASUREMENT. A switch already spends 15-25 s and a dump retry adds up to 12 s, so
  # a switch that outlasts the 45 s sleep lets the queued line run immediately and the row would report a kill it never saw.
  local SW_T0; SW_T0=$(dev_now)

  # ---- the switch, by keys -----------------------------------------------------------------------------
  ensure_hidden pane-hidden 4 || { blocked_all "the panel could not be proven hidden, so the picker cannot be driven over it: ${PANEL_WHY:-see panel.txt}"; return 1; }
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
  local SW_T1 SW_SEC; SW_T1=$(dev_now); SW_SEC=$((SW_T1 - SW_T0))
  { printf 'switch_seconds=%s\n' "$SW_SEC"; } >> "$OUT/paths.txt"
  frame switched

  # ---- TERM-EXPLICIT: the screen says what happened to the running terminal ------------------------------
  STAGE=0
  # THE SCREEN IS THE CLAIM. This row used to witness it with the app's own event-log line and report the screen text as a
  # second guard: "the status line text was no in the dump" sat inside a PASS, which is a row certifying a claim about the
  # screen with something that is not the screen. The reason it was written that way was a real product defect - the status
  # line has no renderer while the terminal is open, so the notice could not reach the screen at all (run 49135269894,
  # withdrawn from the certificate for it). The product now draws the message in the terminal pane (dc01ffba), so the dump
  # is required, and the event line stays as corroboration of which site spoke.
  # THE DUMP IS TAKEN IN THE RIGHT WINDOW. statusMsg is cleared on the next ACTION_DOWN, so the only dump that can carry the
  # notice is the one taken after the switch's own Enter and before any further key - which is switched.xml, probed three
  # lines into the switch above, with nothing sent in between.
  local LSP_N CWD_EV NOTICE NOTICE_ON_SCREEN EVENT_LINE CWDRC
  # THE APP'S LOG IS A FIELD, NOT A GATE. The criterion is that the app says it ON SCREEN, so the screen decides the verdict and
  # the event line only says which site spoke. Until this was fixed the log was read first: a build that drew the notice and did
  # not log it went FAIL with "the switch recorded no term.cwd event", a false red on the exact case the row exists to measure
  # (QA, review of a980a4c1). The same coupling one step softer sat on the KeyPortLsp capture, which made the row NO-SIGNAL on a
  # build where the screen carried the notice and logging was off - both are reported fields now, and neither can stop the row.
  # A FIELD THAT COULD NOT BE READ IS NOT "absent". Both are reported fields rather than gates (see above), so the cost of
  # the old shape was a RECORD: `grep -c ... 2>/dev/null` with ${X:-0} wrote term_cwd_events=0 and event_line=absent when the
  # capture could not be read, and a reader of events.txt cannot tell that from a build that stayed silent. The counts come
  # from the reader, and each unread one writes its own reason beside the field it belongs to.
  LSP_WHY=""; CWD_WHY=""
  if count_read "$OUT/logcat-full.txt" 'KeyPortLsp'; then LSP_N=$LC_N; else LSP_N=0; LSP_WHY=$LC_WHY; fi
  if count_read "$OUT/logcat-full.txt" 'id=term.cwd'; then CWD_EV=$LC_N; else CWD_EV=0; CWD_WHY=$LC_WHY; fi
  # THE FILE THE PASS CITES MUST SAY WHAT IT IS - AND ITS MARKERS MUST NOT SAY THE THING IT IS SEARCHED FOR. This was
  # `grep -m1 ... 2>/dev/null > term-cwd-event.txt`, and the row below cites that file as its evidence: a capture that could
  # not be read left a 0-byte file that exists, is cited, and holds nothing - indistinguishable from a build that logged
  # nothing. All three outcomes are now written into the file, and neither marker spells the pattern: a file whose purpose is
  # to be searched for the cwd event must not answer "present" to that search when the event was absent.
  CWDRC=0; grep -m1 'id=term.cwd' "$OUT/logcat-full.txt" > "$OUT/term-cwd-event.txt" 2>/dev/null || CWDRC=$?
  case "$CWDRC" in
    0) : ;;
    1) printf 'absent: logcat-full.txt was read and carries no cwd event line\n' > "$OUT/term-cwd-event.txt" ;;
    *) printf 'unread: the cwd event line was not read (grep exit %s)\n' "$CWDRC" > "$OUT/term-cwd-event.txt" ;;
  esac
  EVENT_LINE=absent
  if [ -n "$CWD_WHY" ]; then EVENT_LINE=unread; elif [ "$CWD_EV" -ge 1 ]; then EVENT_LINE=present; fi
  {
    printf 'keyportlsp_lines=%s\nterm_cwd_events=%s\nevent_line=%s\n' "$LSP_N" "$CWD_EV" "$EVENT_LINE"
    if [ -n "$LSP_WHY" ]; then printf 'keyportlsp_unread=%s\n' "$LSP_WHY"; fi
    if [ -n "$CWD_WHY" ]; then printf 'term_cwd_unread=%s\n' "$CWD_WHY"; fi
  } > "$OUT/events.txt"
  # THE THREE PARTS OF THE CRITERION, READ FROM ONE NODE. The sentence, the chord and the absence of a path for the running
  # shell are one claim about one piece of text, so a guard that greps the whole dump would pass on a shortcut-list row
  # anywhere on that screen while the notice named no chord (QA: honest today, one added hint away from a false pass).
  # WHAT THIS READER DOES NOT DO, so nobody reads more into a green: it checks the FIRST node that carries the sentence, so if the
  # app ever drew the notice twice the second copy is not read; and the two paths it refuses are this row's own fixture root
  # (/sdcard/Documents/KpFlow and its /storage/emulated/0 form), so if the fixture root moves this absence check stops being able
  # to fire. That is a property of the row, not a claim about arbitrary paths.
  NOTICE=$(python3 "$HERE/lib/notice_verdict.py" "$OUT/switched.xml")
  # THE READER IS A FILE NOW (tools/qa/lib/notice_verdict.py) with its own self-test, because the only way to know what
  # an inline reader did with an empty dump was to run a device - and it got that case wrong: a dump that parsed and held
  # no <node> at all printed sentence-missing, a PRODUCT red on a dump that measured nothing. It now prints no-nodes and
  # the arm below sends it to NO-SIGNAL (QA, review of run 49135269894's row).
  # ONE FIELD, ONE MEANING. It used to be screen_text=yes on the names-a-path arm as well, so events.txt read "the sentence was on
  # screen" beside a FAIL and the two could be read as disagreeing. It is yes only when the whole criterion holds; notice_verdict
  # carries the detail.
  NOTICE_ON_SCREEN=no; [ "$NOTICE" = ok ] && NOTICE_ON_SCREEN=yes
  { printf 'notice_verdict=%s\nnotice_on_screen=%s\n' "$NOTICE" "$NOTICE_ON_SCREEN"; } >> "$OUT/events.txt"
  # ONE RED NAMES ITS OWN ASSERTION. Four ways this criterion can fail and they send a reader to four different places, so the
  # cell says which one it was instead of "the notice was not on screen".
  case "$NOTICE" in
    ok) : ;;
    no-nodes) blocked explicit "the dump holds no node at all, so this row measured nothing: switched.xml parsed and carried zero <node> elements - an unreadable dump is NO-SIGNAL, not a product red (notice_verdict=$NOTICE; the app's event line for the switch: $EVENT_LINE)" ;;
    sentence-missing) blocked explicit "the screen did not carry the notice: switched.xml holds no node with 'Terminals keep the folder they started in', so the sentence this feature is about never reached the user (notice_verdict=$NOTICE; the app's event line for the switch: $EVENT_LINE; the dump is taken after the switch's Enter and before any further key)" fail; return 1 ;;
    chord-missing) blocked explicit "the notice is on screen and names no chord: switched.xml carries the sentence and no 'Ctrl+Shift+' in any node, so the row cannot say the app names how to open a terminal in the new root (notice_verdict=$NOTICE)" fail; return 1 ;;
    different-nodes) blocked explicit "the sentence and the chord are both on screen but not in the same node, so nothing says they are one notice: the sentence is in one node and 'Ctrl+Shift+' in another (notice_verdict=$NOTICE)" fail; return 1 ;;
    names-a-path:*) blocked explicit "the notice names a path for the running shell, which the app cannot check: the node carrying the sentence also carries ${NOTICE#names-a-path:} (notice_verdict=$NOTICE)" fail; return 1 ;;
    *) blocked explicit "the notice could not be read out of switched.xml at all (notice_verdict=$NOTICE)" ; return 1 ;;
  esac
  # THE NOTICE HAS TO OUTLIVE A KEYSTROKE, AND UNTIL NOW NO ROW MEASURED THAT. The defect the fix removed was statusMsg being
  # cleared on the next ACTION_DOWN (:2012); termNotice is the field that survives it (MainActivity.kt:318, set at :2901 beside
  # the term.notice id, rendered through `termNotice.ifEmpty { statusMsg }` at :1292). A dump taken between the switch's Enter
  # and the next key certifies that the notice REACHED the screen and says nothing about the property the clause is about, so
  # the row presses one key and reads again. If the second dump has lost it, the product reds - that is the finding.
  # THE KEY IS WITNESSED BY THE APP, NOT BY THE SCREEN. Two runs learned this the expensive way: 49764114117 pressed DOWN and
  # the retaken dump came back byte-identical, and 49767842446 typed a character and the dump was identical again - the
  # terminal draws its buffer in a view that exposes no per-character text to the accessibility tree, so "did the key show on
  # screen" is not a question this screen can answer, whatever key is pressed. Identical bytes are also not evidence that the
  # dump was not retaken (the dirty leg's child dump was identical across two runs and its row passed both times), so a screen
  # diff is simply the wrong instrument here. The app answers the delivery question itself: MainActivity.dispatchKeyEvent logs
  # every key before any view sees it (MainActivity.kt:2026, "dpad-key code=... action=... focus=..."). So the row presses one
  # key, waits for that line to appear after a log mark taken at the press, and only then reads the notice out of a fresh dump:
  # delivery is the log's witness, survival is the dump's, and a key the app never logged is NO-SIGNAL rather than a pass.
  # EVERY KEY COUNTS, AND ITS FOCUS IS RECORDED RATHER THAN REQUIRED. Run 49767842446 logged 'dpad-key code=39 ... focus=TREE'
  # four seconds after the switch - a letter typed with the tree focused, which the app correctly ignores - and the dump taken
  # after it still carried the notice. Focus=TREE is the ordinary case for a keystroke at that moment, not a weaker one: the
  # clause is that the notice outlives the key that clears the status line, and the status line is cleared on any ACTION_DOWN
  # (:2012) whatever has focus. So the row accepts the first 'dpad-key ... action=0' line after its mark, records which key
  # and which focus, and only a window with no such line at all is NO-SIGNAL.
  local PRE_SHA KEPT_SHA KEY_SEEN KEY_MARK KEY_LINE KEY_CODE KEY_FOCUS kw
  PRE_SHA=$(sha256sum "$OUT/switched.xml" | cut -c1-16)
  KEY_MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null)
  key $DOWN; sleep 1
  KEY_SEEN=no; KEY_LINE=; kw=0
  while [ "$kw" -lt 10 ]; do
    kw=$((kw+1))
    KEY_LINE=$(tail -n +$(( ${KEY_MARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 'dpad-key code=.* action=0')
    [ -n "$KEY_LINE" ] && { KEY_SEEN=yes; break; }
    sleep 1
  done
  KEY_CODE=$(printf '%s' "$KEY_LINE" | sed -n 's/.*dpad-key code=\([0-9]*\).*/\1/p')
  KEY_FOCUS=$(printf '%s' "$KEY_LINE" | sed -n 's/.*focus=\([^ ]*\).*/\1/p')
  probe switched-kept || { blocked explicit "no readable hierarchy after the keystroke that follows the switch: $PROBE_WHY" ; return 1; }
  KEPT_SHA=$(sha256sum "$OUT/switched-kept.xml" | cut -c1-16)
  NOTICE_KEPT=$(python3 "$HERE/lib/notice_verdict.py" "$OUT/switched-kept.xml")
  { printf 'notice_after_key=%s\nnotice_before_key=%s\nkey_delivery=%s\nkey_code=%s\nkey_focus=%s\nswitched_sha=%s\nswitched_kept_sha=%s\n' "$NOTICE_KEPT" "$NOTICE" "$KEY_SEEN" "${KEY_CODE:-none}" "${KEY_FOCUS:-none}" "$PRE_SHA" "$KEPT_SHA"; } >> "$OUT/events.txt"
  if [ "$KEY_SEEN" != yes ]; then
    blocked explicit "the app logged no key after the switch: no 'dpad-key ... action=0' line appeared in the logcat window in the 10s after the press, so nothing in this run says a key was delivered, and the notice read out of that dump is not a notice that outlived one (events.txt logcat-full.txt; the app's key log is MainActivity.kt:2026)"
    return 1
  fi
  if [ "$NOTICE_KEPT" != ok ]; then
    blocked explicit "the notice did not outlive a keystroke: switched.xml carried it before the key and switched-kept.xml does not (notice_after_key=$NOTICE_KEPT, notice_before_key=$NOTICE), so the notice reaches the screen only until the next key - which is the state the fix exists to end, and the clause is about the notice surviving the keys typed after the switch (switched.xml switched-kept.xml events.txt)" fail
    return 1
  fi
  res TERM-EXPLICIT "${FEAT['TERM-EXPLICIT']}" 1 "events.txt term-cwd-event.txt switched.xml switched-kept.xml (one node in switched.xml carries both 'Terminals keep the folder they started in' and the chord 'Ctrl+Shift+' - notice_verdict=$NOTICE - and the same node still carries it in switched-kept.xml, taken after a key the app logged itself: 'dpad-key code=${KEY_CODE:-none} ... focus=${KEY_FOCUS:-none}' appeared after the press (key_delivery=$KEY_SEEN), so a key was delivered and the notice outlived it (notice_after_key=$NOTICE_KEPT); the two dumps hash ${PRE_SHA} and ${KEPT_SHA}, recorded rather than judged, because this screen does not change for a keystroke; it names no path for the running shell; the app's own event line for the switch: $EVENT_LINE, which says which site spoke and not what the user saw)"

  # ---- TERM-CONTINUES: the command was still running when the root moved -------------------------------------------
  STAGE=1
  # THE PANE ITSELF IS THE WITNESS, AND IT NEEDS NO TYPING. While a command runs the terminal's input line holds that command
  # and no new prompt is drawn, so the line after the last prompt marker is the running command. Two earlier attempts failed
  # on this: the process list cannot see a BusyBox builtin (49087537160) and typing a second command is refused because the
  # line already holds foreign text (49088923827, "the fixture holds text the caller did not type ('sleep 45')").
  ensure_panel pane-open2 4 || { blocked continues "the panel could not be brought up: ${PANEL_WHY:-see panel.txt}"; return 1; }
  local RUNLINE; RUNLINE=$(strip_prompt "$PANE_TEXT")
  local PID_AFTER; PID_AFTER=$(sh_pids)
  { printf 'input_line_after_switch=%s\nshell_pids_after=%s\n' "$RUNLINE" "${PID_AFTER:-unreadable}"; } >> "$OUT/paths.txt"
  # THE FILE IS POLLED FROM THE SUBMIT, NOT FROM THE SWITCH: the question is whether the command that was running when the root
  # moved ran to its end, and the clock for that starts when it was submitted.
  local CONT_OK=no cn=0 CONT_DELTA=none CONT_DONE=0
  while [ "$cn" -lt 75 ]; do
    cn=$((cn+1))
    if dev_has "$CONT"; then CONT_OK=yes; CONT_DELTA=$(( $(dev_now) - ${SUB_T:-0} )); break; fi
    sleep 1
  done
  { printf 'continued_file_written=%s\ncontinued_file_delta=%s\n' "$CONT_OK" "$CONT_DELTA"; } >> "$OUT/paths.txt"
  # THE PID IS THE SECOND WITNESS, AND IT IS ONLY READ WHEN ps ANSWERED: an unreadable ps is not a changed process.
  local PID_SAME=unknown
  pid_relation "${PID_BEFORE:-}" "${PID_AFTER:-}"; PID_SAME=$PID_REL
  { printf 'shell_pid_same=%s\nshell_pids_before_count=%s\nshell_pids_after_count=%s\n' "$PID_SAME" "$(printf '%s' "${PID_BEFORE:-}" | grep -c . )" "$(printf '%s' "${PID_AFTER:-}" | grep -c . )"; } >> "$OUT/paths.txt"
  case "$CONT_OK" in
    yes)
      # THE COMMAND RAN TO ITS END THROUGH THE SWITCH - the strongest form of this row's claim, and it needs no reading of the
      # input line at all. The pid sentence is the qualifier: if the shell changed, the file cannot be attributed to the session
      # that was running when the root moved.
      case "$PID_SAME" in
        no) blocked continues "the command's file appeared ${CONT_DELTA}s after the submit, but the shell changed across the switch (pids '${PID_BEFORE}' -> '${PID_AFTER}'), so the file cannot be attributed to the session that was running when the root moved (paths.txt)" fail; return 1 ;;
        yes) res TERM-CONTINUES "${FEAT['TERM-CONTINUES']}" 1 "paths.txt ($CONT holds DONE, written ${CONT_DELTA}s after the submit, so the 45s command ran to its end through a switch that took ${SW_SEC}s; every shell that existed before the switch is still there after it: '${PID_BEFORE//$'\n'/ }' -> '${PID_AFTER//$'\n'/ }')" ;;
        *) res TERM-CONTINUES "${FEAT['TERM-CONTINUES']}" 1 "paths.txt ($CONT holds DONE, written ${CONT_DELTA}s after the submit, so the 45s command ran to its end through a switch that took ${SW_SEC}s; the pids were not readable on one side or the other ('${PID_BEFORE//$'\n'/ }' -> '${PID_AFTER//$'\n'/ }'), so this run cannot say whether the shell changed and does not claim it)" ;;
      esac
      CONT_DONE=1 ;;
    no)
      case "$RUNLINE" in
        ""|"sleep 45"*)
          # THREE ANSWERS, AND UNKNOWN IS NOT THE PRODUCT'S. When ps could not be read the row says so and stops: it cannot tell
          # a replaced session from an interrupted command, and printing either one as fact is what this fix removes.
          case "$PID_SAME" in
            no) blocked continues "the session was replaced: none of the shells that existed before the switch exists after it (pids '${PID_BEFORE//$'\n'/ }' -> '${PID_AFTER//$'\n'/ }'), the input line read '${RUNLINE}' and $CONT was never written, so the command that was running when the root moved was gone with the old session (paths.txt)" fail; return 1 ;;
            yes) blocked continues "the command was interrupted: every shell that existed before the switch still exists (pids '${PID_BEFORE//$'\n'/ }' -> '${PID_AFTER//$'\n'/ }'), the input line read '${RUNLINE}' and $CONT was never written within 75s of the submit, so the 45s command did not run to its end (paths.txt pane-idle.xml)" fail; return 1 ;;
            *) blocked continues "the pids could not be read ('${PID_BEFORE//$'\n'/ }' -> '${PID_AFTER//$'\n'/ }'), so this run cannot tell a replaced session from an interrupted command; the input line read '${RUNLINE}' and $CONT was never written (paths.txt)" ; return 1 ;;
          esac ;;
        *) blocked continues "the input line after the switch holds '${RUNLINE}' and $CONT was never written within 75s, so this run cannot say what state the shell is in (paths.txt)" ; return 1 ;;
      esac ;;
  esac
  # NO PROMPT-RETURN CLAUSE LIVES HERE ANY MORE. This block waited for the prompt and let the row claim "the command finished on its
  # own" from a duration. The file the command writes answers that question directly - it exists only if the command ran to its end -
  # and the block became unreachable when the file branch was added: it ran only when CONT_DONE=0, and every path with CONT_DONE=0
  # returns above. An unreachable FAIL branch ("the shell never came back to a bare prompt within 60s") is exactly what the next row
  # copies, so it is deleted rather than left looking like a measurement. What it measured is in paths.txt as continued_file_written
  # and continued_file_delta.

  # ---- TERM-NEWROOT: a terminal opened after the switch starts in the child folder ------------------------
  STAGE=2
  # THE SECOND TERMINAL HAS TO BE PROVEN TO EXIST BEFORE ITS pwd MEANS ANYTHING. wait_pane only needs A TerminalPane node, and
  # the terminal already on screen satisfies that while sitting at a prompt, so a chord that opened nothing would send pwd to
  # the OLD shell and the row would report the old shell's directory as what a new terminal opens in - a product claim
  # manufactured by a harness fault. The header carries the count ("Terminal 2/2  shell (ash)" in run 49090027599's
  # pane-new.xml, "Terminal 1/1" in pane-open2.xml), so the count before the chord and after it is the discriminator, and the
  # header is already how gate_walk.sh reads this.
  probe before-newterm || { blocked newterm "no readable hierarchy before Ctrl+Shift+\`: $PROBE_WHY"; return 1; }
  local NBEFORE; NBEFORE=$(term_total before-newterm)
  [ -n "$NBEFORE" ] || { blocked newterm "the terminal header was not readable before the chord (before-newterm.xml), so this run cannot tell whether a second terminal opened"; return 1; }
  cshift grave; sleep 3
  probe after-newterm || { blocked newterm "no readable hierarchy after Ctrl+Shift+\`: $PROBE_WHY"; return 1; }
  local NAFTER; NAFTER=$(term_total after-newterm)
  { printf 'terminals_before=%s\nterminals_after=%s\n' "$NBEFORE" "${NAFTER:-none}"; } > "$OUT/newterm.txt"
  [ -n "$NAFTER" ] || { blocked newterm "the terminal header was not readable after Ctrl+Shift+\` (after-newterm.xml), so this run cannot tell whether a second terminal opened"; return 1; }
  if [ "$NAFTER" -le "$NBEFORE" ]; then
    blocked newterm "Ctrl+Shift+\` opened no second terminal: the header reads Terminal x/$NAFTER after the chord against x/$NBEFORE before it, so a pwd typed now would go to the terminal that was already on screen and this run cannot say what a new one opens in (before-newterm.xml after-newterm.xml newterm.txt)"
    return 1
  fi
  wait_pane pane-new 12 || { blocked newterm "no TerminalPane node appeared within 12s of Ctrl+Shift+\` (see pane-new.xml)"; return 1; }
  idle_wait new-open 15 || { blocked newterm "the new terminal did not reach a prompt (see new-open.xml)"; return 1; }
  dev_cmd "pwd > $N" "$N" 8 || { blocked newterm "the new terminal never wrote $N, so its starting directory is unknown" fail; return 1; }
  local np; np=$(dev_read "$N")
  { printf 'new_terminal_pwd=%s\n' "$np"; } >> "$OUT/newterm.txt"
  frame newterm
  case "$np" in
    */KpFlow/sub) res TERM-NEWROOT "${FEAT['TERM-NEWROOT']}" 1 "paths.txt newterm.txt (the header went from $NBEFORE to $NAFTER terminals, so a second one opened; pwd in it: $np)" ;;
    '') blocked newterm "the new terminal wrote nothing to $N, so it did not answer (newterm.txt)" fail; return 1 ;;
    *)  blocked newterm "a terminal opened after the switch starts in $np, not in the child folder the project is on (newterm.txt)" fail; return 1 ;;
  esac
  return 0
}
run_flow

# THE RUN'S EXIT COMES FROM lib/exit_tail.inc.sh, SOURCED LAST. This script used to end at run_flow and exit 0 whatever
# its ledger held: a NO-SIGNAL row was written and the run was green, which is the one thing a row that measured nothing
# must never be. The tail is sourced after run_flow so every row is written before it judges, and it is one line because
# the policy lives in one file: NO-SIGNAL (unbought), INVALID, PRECONDITION and a run with no PASS row exit 2 here.
. "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh"
