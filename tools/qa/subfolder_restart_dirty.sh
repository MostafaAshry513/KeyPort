#!/usr/bin/env bash
# The two subfolder rows that need no terminal: the chosen root restored after the app is killed, and a root switch refused
# while a tab has unsaved edits. They are separate from the cwd row so a terminal question cannot hold them up.
#
# The folder itself is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: subfolder_restart_dirty.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-subfolder-rd-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/provenance.inc.sh"  # stamp_provenance: the ledger names the build it measured
# PROVE THE CALL, NOT JUST THE INCLUDE (run 49084523868's lesson): a helper that does not exist returns 127 and the stamp would be
# silently missing from a ledger that then looks complete.
declare -F stamp_provenance >/dev/null || { echo "FATAL: stamp_provenance is not defined, so lib/provenance.inc.sh was not sourced" >&2; exit 3; }
stamp_provenance
# THE HEADER GOES AFTER THE STAMP: written first, the stamp landed between the separator row and the first data row, which
# ends the markdown table and orphans every row below it.
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"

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
ROWS=(RD-SWITCH RD-RESTART RD-DIRTY)
# KEYED BY ROW ID, NOT BY POSITION: a caption that is addressed by index is a caption that can describe
# another row's feature after a reordering, which is exactly how run 49090027599's TERM-NEWROOT green came to print
# TERM-CONTINUES's sentence.
declare -A FEAT=(
 ['RD-SWITCH']='keys: the project root moves to the child folder (the precondition for the two rows below)'
 ['RD-RESTART']='the chosen root is restored with the folder after the app is killed and started again'
 ['RD-DIRTY']='a switch is refused while a tab has unsaved edits, and the root does not move'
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
# no-signal allowed: RD-DIRTY token=control-token-missing - the leg now witnesses its own precondition: run 49714960465
# reached the switch with the unsaved mark on the tab, tapped the parent folder, answered the grant dialog, and then found
# NO KeyPortLsp line in the whole logcat window - not folder.dirty, not folder.same, nothing - so the app's own status
# channel was silent for the entire leg and the row cannot read a refusal either way. Run 49713138452 showed the same
# empty window while its dirty-after.xml showed the tree moved to KpFlow, which is why the precondition above had to be
# witnessed before this could be called a product question. Withdraw the allowance when a run carries the status line and
# the row measures the refusal or its absence. Allowance until 2026-12-23
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
  for i in $(seq $((STAGE + 1)) $((${#ROWS[@]} - 1))); do resn "${ROWS[$i]}" "${FEAT[${ROWS[$i]}]}" "not run: the session stopped at $1"; done
  return 1; }
PROBE_WHY=""
probe() { local name=$1 i=0
  PROBE_WHY=""
  while [ "$i" -lt 3 ]; do i=$((i+1)); if _fresh_dump "$name"; then return 0; fi; PROBE_WHY="${_FRESH_DUMP_WHY:-no reason}"; sleep 1; done
  return 1; }
xml_has() { grep -q -- "$2" "$OUT/$1.xml" 2>/dev/null; }
node_bounds() { # dump name needle : the bounds of the first node whose text holds needle, or 'absent'
  # A NODE'S BOUNDS ARE A SEPARATE FINDING FROM ITS TEXT. A strip composed at zero height or outside the visible area is a
  # node with empty or off-screen bounds; a strip that was never composed is not a node at all. One line separates
  # "composed but clipped" from "not composed", which the text alone cannot do - that is why this exists beside xml_has.
  python3 - "$OUT/$1.xml" "$2" <<'PYB'
import sys, re, html
x = open(sys.argv[1], errors='ignore').read()
NODE = "<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>"
want = sys.argv[2]
for m in re.finditer(NODE, x):
    n = m.group(0)
    t = re.search(' text="([^"]*)"', n)
    t = html.unescape(t.group(1)) if t else ''
    if want in t:
        b = re.search(r'bounds="\[(-?\d+),(-?\d+)\]\[(-?\d+),(-?\d+)\]"', n)
        print(b.group(0)[7:-1] if b else 'no-bounds'); raise SystemExit(0)
print('absent')
PYB
}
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
# RD-SWITCH's command-absent declaration is WITHDRAWN. It said "withdraw this allowance when the capability exists and a
# device run proves it", and both are true: aeb98a38 landed on this branch as 07c15ab8 (pre-rewrite sha, tree-identical
# today at 492395a5; Cmd("File: Open Subfolder") at
# MainActivity.kt:351), and run 49727872745 on that build read RD-SWITCH PASS - list-root.xml, list-in.xml, switched.xml -
# with RD-RESTART PASS behind it. The row measures the switch now; there is no gap left to declare.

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
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  cshift o; sleep 3
  # THE PICKER IS A COLD START OF ANOTHER APP, AND THREE SECONDS IS NOT ENOUGH FOR IT. Run 49723768639's logcat starts
  # DocumentsUI 100ms after the chord (ActivityTaskManager: START act=android.intent.action.OPEN_DOCUMENT_TREE
  # cmp=com.google.android.documentsui) and then says "Waiting because no window has focus" - and picker-open.xml, taken
  # three seconds later, was still this app. The leg waits for the picker's own package, up to 25s, and names it rather
  # than a word: 'KpFlow' can appear in our own tree, the package cannot.
  _t0=$(date +%s)
  while [ $(( $(date +%s) - _t0 )) -lt 25 ]; do
    probe picker-open && xml_has picker-open 'package="com.google.android.documentsui"' && break
    sleep 1
  done
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  xml_has picker-open 'package="com.google.android.documentsui"' || { blocked picker 'the folder picker did not come up: picker-open.xml is not package="com.google.android.documentsui" after 25s of waiting, so the chord opened nothing' ; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # THE GRANT DIALOG IS DOCUMENTSUI'S, SO THE NEEDLE NAMES IT. The needle check caught this guard in run 49726225621: it
  # asked for the bare word 'ALLOW' and judged it against picker-confirm.xml, where 'ALLOW' belongs to
  # com.google.android.documentsui. A guard that asserts what is on screen names whose UI it means.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then
    control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3
  fi

  # the switch, by keys
  STAGE=0
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1
  # THE PALETTE'S ANSWER IS CAPTURED BEFORE THE ENTER, because it is the thing that says whether the command exists at all -
  # and the declaration above rests on it. A probe after the ENTER would show a closed palette and nothing else.
  probe list-typed || { blocked switch "no readable hierarchy after typing the command: $PROBE_WHY"; return 1; }
  key $ENTER; sleep 2
  probe list-root || { blocked switch "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  # THE FOLDER'S NAME IS ITS NAME, WITH NO SLASH. This precondition read 'sub/' from 03a5a0da (2026-12-13 08:59) until
  # run 49670681876, and the app renders a tree row as `text = row.name` (MainActivity.kt:1621) with the folder semantics in
  # the state description ("folder, collapsed"), so a trailing slash has never been in a dump: the needle could not match and
  # this row has stopped at this line on every run since - RD-DIRTY and RD-RESTART have measured nothing for three days while
  # reading as NO-SIGNAL "not run: the session stopped at switch". The needle is the node's exact text now, which is a
  # stronger claim than a substring: text="sub" is that folder and not a word that happens to contain it.
  xml_has list-root 'text="sub"' || { blocked switch 'the folder list does not show a node whose text is "sub" (see list-root.xml)' fail; return 1; }
  # THE COMMAND IS NOT IN THE APP, SO THIS LEG MEASURES NOTHING AND SAYS SO WITH A CAUSE. The palette was typed at above and
  # list-typed.xml is what it answered: no entry matches 'File: Open Subfolder', so ENTER closed the palette and returned focus
  # to the editor, and the DOWN and both ENTERs that follow are logged focus=EDITOR edFocus=true - they went into the open
  # document, which is why a tab read "● untitled.txt" afterwards. A red here would be a verdict on the product's keyboard
  # handling, which this leg never reached; the cause is the missing command, and the declaration above carries it.
  # THE PALETTE'S DUMP CANNOT ANSWER THIS QUESTION BY ITSELF. The first version of this guard asked list-typed for the typed
  # text and run 49679481603 answered yes - not because the entry exists, but because the palette echoes what was typed: the
  # matching node is index=15, class=android.widget.TextView, clickable="false", at [541,37][1028,100], which is the query
  # line and not a row. Entry rows put their text on a non-clickable child of a clickable parent with no text of its own, so
  # neither the text nor clickable= separates them from the echo. The capability is established outside this dump (the
  # palette list, the empty grep, the empty git log -S in the declaration above), so the row carries a flag a person flips
  # when the command lands - and the assertions that would then run are kept below, not deleted.
  # THE COMMAND EXISTS NOW. aeb98a38 landed on this branch as 07c15ab8 (pre-rewrite sha, tree-identical today at
  # 492395a5) and MainActivity.kt:351 carries
  # Cmd("File: Open Subfolder", "") { subfolderPicker() }, so the leg measures the switch instead of declaring it absent.
  # The flag stays because it is the one place a person flips if the capability ever leaves again.
  SWITCH_COMMAND_PRESENT=yes
  if [ "$SWITCH_COMMAND_PRESENT" = yes ]; then
    key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
    probe list-in || { blocked switch "no readable hierarchy inside the child: $PROBE_WHY"; return 1; }
    key $ENTER; sleep 2
    probe switched || { blocked switch "no readable hierarchy after the switch: $PROBE_WHY"; return 1; }
    xml_has switched 'inner.py' || { blocked switch 'the tree does not show inner.py after the switch (see switched.xml)' fail; return 1; }
    if xml_has switched 'flow.py'; then blocked switch 'the tree still shows the parent file flow.py (switched.xml)' fail; return 1; fi
    frame switched
    res RD-SWITCH "${FEAT['RD-SWITCH']}" 1 "list-root.xml list-in.xml switched.xml switched.png"
  else
    # THIS ROW MEASURES NOTHING AND THE TWO BELOW IT ARE NOT LEFT TO INHERIT THAT. blocked() would write them "not run" and
    # end the session; instead the row states its cause and the flow carries on to set the root the only way the app offers.
    resn RD-SWITCH "${FEAT['RD-SWITCH']}" "command-absent; cause: the palette lists no entry for 'File: Open Subfolder' on this build, so the ENTER after this dump closed the palette and returned focus to the editor - the keys that follow it are logged focus=EDITOR edFocus=true and reached the open document, not the tree; the app's only root-setting path is 'File: Open Folder' (the system picker) and 'Go: Recent Folders'; list-typed.xml list-root.xml"
    # A PICKER THAT CANNOT SET THE ROOT IS NOT THE TWO ROWS' FAILURE. blocked() would write ROWS[STAGE] - still RD-SWITCH,
    # already written above - as a red and the rest "not run"; each row is written once, with the reason it has none.
    # THE BRANCH THAT STOOD HERE NEVER RAN AND IS GONE. It read `if ! pick_sub; then ... fi`, and nothing in tools/qa
    # defines pick_sub - not this file, not anything it sources, not any other script - so the refusal it guarded was
    # never taken and the two rows below never inherited it. Removed rather than defined: the rows above already write
    # their own NO-SIGNAL when the subfolder route is unavailable, which is the fact this branch was reaching for.
    frame picker-sub-root
  fi

  # ---- the chosen root survives a kill --------------------------------------------------------------
  STAGE=1
  adb shell am force-stop "$PKG"; sleep 1
  adb shell am start -n "$PKG/.MainActivity" >/dev/null; sleep 4
  probe restart || { blocked restart "no readable hierarchy after the restart: $PROBE_WHY"; return 1; }
  xml_has restart 'inner.py' || { blocked restart 'after the restart the tree does not show inner.py, so the chosen root was not restored (restart.xml)' fail; return 1; }
  if xml_has restart 'flow.py'; then blocked restart 'the tree shows the parent file flow.py after the restart, so the restored root is the granted root, not the chosen one (restart.xml)' fail; return 1; fi
  frame restart
  res RD-RESTART "${FEAT['RD-RESTART']}" 1 "restart.xml restart.png (am force-stop then am start, no picker)"

  # ---- a switch is refused while a tab has unsaved edits ----------------------------------------------
  STAGE=2
  # THE WINDOW IS MARKED BEFORE THE LEG, so "exactly one folder.dirty" is a claim about this switch and not about the run.
  DMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
  # OPEN THE FILE BY TAPPING ITS ROW, NOT WITH END+ENTER. Run 49689409823's dirty-open.xml carries "Files" and "Search" -
  # the system picker - so the END+ENTER meant to open inner.py opened the folder chooser instead, and the character this
  # leg types went into the picker. The row is the only one under the child root and its text is the file's name.
  control_tap dirty-file 'inner.py' || { _ct=$?; blocked dirty "the tap on inner.py did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  # THE PICKER COMING UP IS PART OF OPENING THE FILE, NOT A FAILURE, AND A TWO-SECOND DUMP CATCHES IT. Run
  # 49700303812's logcat shows the DocumentsUI PickActivity window closing at 02:23:13 and the app then resolving
  # source.python and starting pylsp at 02:23:29: the tap brings the picker up, and the file opens after it returns. There
  # is no grant line and no SecurityException in that window, so nothing says the persisted access was lost - the leg was
  # simply reading the screen too early. It waits for the editor now, up to six dumps a second apart, and only then judges.
  _t0=$(date +%s)
  while [ $(( $(date +%s) - _t0 )) -lt 25 ]; do
    probe dirty-open && xml_has dirty-open 'inner.py' && break
    sleep 1
  done
  probe dirty-open || { blocked dirty "no readable hierarchy after opening the file: $PROBE_WHY"; return 1; }
  # THE APP'S OWN OPEN SIGNAL COUNTS TOO. Run 49700303812 closed the picker at 02:23:13 and then logged "lsp: starting
  # pylsp", "tm: source.python -> resolved" and "sig: line=0 col=0" at 02:23:29 - sixteen seconds after the tap - so a
  # wait that reads only the dump can still be looking at the picker while the file is open behind it. Either witness is
  # enough, and the guard below only fires when neither is there.
  DIRTY_OPENED=no
  xml_has dirty-open 'inner.py' && DIRTY_OPENED=screen
  if [ "$DIRTY_OPENED" = no ] && tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -qE 'tm: source\.python|sig: line='; then
    DIRTY_OPENED=logcat
  fi
  # THE FILE HAS TO BE IN THE EDITOR BEFORE THE LEG CAN TYPE INTO IT. Run 49687682689's dirty-open.xml carries "Files" and
  # "Search" - the system picker, not the editor - so the character this leg types went to the picker, the picker was still
  # up when the palette chord was sent, and the row stopped NO-SIGNAL on an app that had logged nothing at all. A leg that
  # walked on from there would have measured a switch nobody attempted; it stops here and says what is on screen instead.
  [ "$DIRTY_OPENED" != no ] || { blocked dirty "the file is not in the editor after the open: dirty-open.xml does not carry inner.py, and the logcat window since the leg started carries neither 'tm: source.python' nor 'sig: line='" fail; return 1; }
  # THE PICKER IS ITS PACKAGE, NOT THE WORD "Files". This guard asked the dump for text="Files" and matched the app's OWN
  # side-rail label: run 49705862715's dirty-open.xml carries "Files", "Search", "Git", "Run", "Devices", "Settings", "sub"
  # and "inner.py" - the editor with its explorer - and the guard called that the system picker and stopped four dispatches
  # on it. A DocumentsUI dump names its own package, so that is the needle: package="com.android.documentsui".
  if [ "$DIRTY_OPENED" = screen ] && xml_has dirty-open 'package="com.android.documentsui"'; then
    blocked dirty 'the system picker is up, not the editor, so the character and the chord below would go to it (dirty-open.xml)' fail
    return 1
  fi
  type_text 'x'; sleep 1                                            # a character that is never saved
  # THE ROW HAS TO WITNESS THE UNSAVED EDIT BEFORE IT CAN JUDGE A REFUSAL. Run 49713138452 switched to the parent folder
  # and dirty-after.xml shows the tree AT KpFlow with flow.py - so either the app allowed a switch with unsaved edits, or
  # there were none, and this leg never looks. A tab with unsaved edits marks itself, so the mark is the witness; without
  # it the row says it cannot tell those two apart rather than reporting one of them as the app's behaviour.
  probe dirty-typed || { blocked dirty "no readable hierarchy after typing: $PROBE_WHY"; return 1; }
  xml_has dirty-typed '●' || { blocked dirty "input-mismatch; cause: the character this leg typed is not witnessed in the buffer - no tab carries the unsaved mark after type_text 'x' - so this run cannot tell an app that allowed a switch with unsaved edits from a switch with nothing unsaved (dirty-typed.xml)"; return 1; }
  # THE PICKER, NOT THE ABSENT PALETTE COMMAND. With the root on the child folder this opens at that root, so the first row is
  # "Use this folder: /sub", the DOWN below reaches "../" and the two ENTERs descend to the parent list and grant "/" - which
  # is the switch this row needs refused. The row still proves the root did not move (dirty-after.xml carries inner.py).
  # THE PALETTE, NOT THE CHORD. With focus in the EDITOR the chord opened nothing: run 49685364782's dirty-list.xml
  # carries no text node at all, so the leg had no list to read and the row stopped NO-SIGNAL "no KeyPortLsp line".
  # 'File: Open Folder' is a command the app does have (MainActivity.kt:445's list), it runs from the palette whatever
  # has focus, and it opens the same picker at the granted root.
  # THE APP'S OWN SWITCH PATH, NOT THE SYSTEM PICKER. Until this change the leg drove DocumentsUI: it handed the app a URI
  # and the app never attempted a switch - run 49727872745's whole logcat holds two KeyPortLsp lines, both channel=ready, and
  # zero id=folder.* events, so nothing was refused and the row could only read NO-SIGNAL on its own precondition. The tree
  # carries the in-app route: "File: Open Subfolder" (MainActivity.kt:351) opens the app's own list, whose first row
  # "Use this folder: /..." calls switchRoot - the function that says folder.dirty when a tab has unsaved edits
  # (MainActivity.kt:2729-2734). Driving that list by its own rows is the switch this row exists to judge.
  # A DIFFERENT FOLDER HAS TO EXIST BEFORE THE APP CAN BE ASKED TO SWITCH TO ONE. Run 49752642954's dirty-list.xml is the
  # app's own list - package app.keyport.ide, one row "Use this folder: /sub" - and no '../' row, because the list is opened
  # at the granted root and a parent row only appears when the picker was entered below it. At the root the only switch the
  # list can ask for is the root itself, which answers folder.same; the leg stopped there on "the tap on '../' did not land",
  # and it was right to: there was no such row. So the child is created on the device's tree first, the way inner.py is
  # written at the top of this script, and the switch the app is asked for is /sub -> /sub/sub2.
  adb shell mkdir -p /sdcard/Documents/KpFlow/sub/sub2 >/dev/null
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 3
  probe dirty-list || { blocked dirty "no readable hierarchy after 'File: Open Subfolder': $PROBE_WHY"; return 1; }
  # THE LIST IS THE APP'S, AND IT SAYS SO BY PACKAGE: DocumentsUI would mean the command opened a picker and the app is
  # still not the one switching, which is the shape this change exists to end.
  xml_has dirty-list 'package="app.keyport.ide"' || { blocked dirty "the list after 'File: Open Subfolder' is not the app's own (dirty-list.xml) - a picker would put the switch back outside the app" fail; return 1; }
  # DRIVE BY THE ROW'S TEXT, NOT BY ITS POSITION. Run 49757456657: SUB-BACK landed and the app's list at /sub now holds three
  # rows - "Use this folder: /sub", "Back to project root: /KpFlow", "sub2/" - so one DOWN reached the middle row, the ENTER
  # asked to switch to the granted root, and the app refused because inner.py was dirty. dirty-parent.xml was that refusal and
  # this guard read it as a missing row, so a product that behaved correctly was reded by a positional drive. The count comes
  # from the dump: rows above the target, one DOWN each, so a list that grows a row above the child cannot change which folder
  # this leg switches to. lib/list_row_index.py carries the reader and its self-test.
  STEPS=$(python3 "$HERE/lib/list_row_index.py" "$OUT/dirty-list.xml" 'sub2/' 2>"$OUT/dirty-list-rows.txt") || STEPS=
  case "${STEPS:-}" in
    ''|*[!0-9]*) blocked dirty "the list after 'File: Open Subfolder' carries no row whose text is 'sub2/' (dirty-list.xml), so the folder this leg means is not on screen and nothing was switched; the rows it does carry: $(tr '\n' '|' < "$OUT/dirty-list-rows.txt" 2>/dev/null)" fail; return 1 ;;
  esac
  i=0; while [ "$i" -lt "$STEPS" ]; do key $DOWN; sleep 0.4; i=$((i+1)); done; sleep 0.5
  key $ENTER; sleep 1.5
  probe dirty-parent || { blocked dirty "no readable hierarchy inside the child folder: $PROBE_WHY"; return 1; }
  # THE CHILD IS JUDGED BY ITS SHAPE, NOT BY A PATH THE APP DOES NOT PRINT. Run 49764114117: the ENTER on the 'sub2/' row
  # descended correctly - dirty-list.xml carries the /sub rows and dirty-parent.xml the child's, '../' and all - and this
  # guard then reded the product for a rendering difference: inside /sub/sub2 the current-folder row reads
  # "Use this folder: /sub2", the folder's own name under the root the list was opened at, not the absolute /sub/sub2 the
  # line demanded. What exists only below the opened folder is the shape: a '../' row, no row for the child that was entered,
  # and exactly one current-folder row. Those are asserted, and the texts are recorded so the next reader sees what the app
  # actually drew instead of what this script expected.
  # THE READER'S OWN FAILURE IS NOT "the list carries no '../' row". Its status was dropped, so a helper that could not read
  # the dump wrote an empty file and the four counts below read 0, and :380 reported a blocked leg naming a row the app never
  # drew. The helper already answers 2 for an unreadable input; this is the line that now listens to it.
  # SABOTAGE_ROW_INDEX=1 injects the failure HERE, at the call site, so the branch below runs on its real path instead of
  # being skipped - a control-build mutation reaches the app, and this helper is the harness, which no app patch can break.
  if [ "${SABOTAGE_ROW_INDEX:-0}" = 1 ] || ! python3 "$HERE/lib/list_row_index.py" "$OUT/dirty-parent.xml" --texts > "$OUT/dirty-parent-rows.txt" 2>"$OUT/dirty-parent-rows.err"; then
    # NO-SIGNAL, NOT FAIL. The row's verdict says what the app did; a helper that could not read the dump says nothing about
    # the app, so this is the abstention branch and not the accusation branch. It carried "fail" and would have redded the
    # product for the harness's own failure - the same shape as the reads this whole pass is about, one level up.
    blocked dirty "list_row_index.py could not read dirty-parent.xml into dirty-parent-rows.txt ($(tr '\n' ' ' < "$OUT/dirty-parent-rows.err" 2>/dev/null | cut -c1-160)), so which rows the child's list carries is not measured"; return 1
  fi
  local CHILD_UP CHILD_SELF CHILD_CUR CHILD_CUR_TEXT CT_RC
  CHILD_UP=$(grep -c '^\.\./$' "$OUT/dirty-parent-rows.txt" 2>/dev/null)
  CHILD_SELF=$(grep -c '^sub2/$' "$OUT/dirty-parent-rows.txt" 2>/dev/null)
  CHILD_CUR=$(grep -c '^Use this folder:' "$OUT/dirty-parent-rows.txt" 2>/dev/null)
  CHILD_CUR_TEXT=$(grep -m1 '^Use this folder:' "$OUT/dirty-parent-rows.txt" 2>/dev/null)
  [ "${CHILD_UP:-0}" -ge 1 ] || { blocked dirty "the list after the ENTER carries no '../' row, so the leg is not inside the child and cannot say which folder it would have asked for (dirty-parent-rows.txt: $(tr '\n' '|' < "$OUT/dirty-parent-rows.txt" 2>/dev/null))" fail; return 1; }
  [ "${CHILD_SELF:-0}" -eq 0 ] || { blocked dirty "the list still offers the row 'sub2/' after the ENTER, so the leg never entered the child (dirty-parent-rows.txt: $(tr '\n' '|' < "$OUT/dirty-parent-rows.txt" 2>/dev/null))" fail; return 1; }
  [ "${CHILD_CUR:-0}" -eq 1 ] || { blocked dirty "the list inside the child carries ${CHILD_CUR:-0} 'Use this folder:' rows, not exactly one, so the row this leg would activate is not the folder it means (dirty-parent-rows.txt: $(tr '\n' '|' < "$OUT/dirty-parent-rows.txt" 2>/dev/null))" fail; return 1; }
  # THE SWITCH IS A TAP ON THAT ROW, NOT AN ENTER ON WHATEVER HAS FOCUS. The dump exposes no selection - every node in run
  # 49764114117's dirty-parent.xml reads selected="false" and focused="false" - so an ENTER after the descent would be the
  # same positional guess this row was already reded for once. control_tap takes the row's own bounds out of the dump and
  # taps its centre, which is the path the app's own UI takes.
  control_tap dirty-parent "$CHILD_CUR_TEXT"; CT_RC=$?
  [ "$CT_RC" -ne 2 ] || { blocked dirty "no readable hierarchy at the tap on '${CHILD_CUR_TEXT}': $PROBE_WHY"; return 1; }
  [ "$CT_RC" -eq 0 ] || { blocked dirty "the row '${CHILD_CUR_TEXT}' is not a node in dirty-parent.xml, so the switch this leg means was never asked for (dirty-parent-rows.txt)" fail; return 1; }
  sleep 2
  probe dirty-after || { blocked dirty "no readable hierarchy after the refused switch: $PROBE_WHY"; return 1; }
  # THE APP'S OWN EVENT IS THE WITNESS, AND THE SCREEN IS NOT. This row asserted the refusal sentence was in the accessibility
  # dump. Run 49093695487's dirty-after.xml carries no such text while logcat carries
  #   I KeyPortLsp: op=status result=said id=folder.dirty detail=Save or close unsaved files first: inner.py
  # so the row read FAIL on a product that refused the switch and held the root - the same rendering defect that made RD-DIRTY
  # read FAIL in run 49084525563, where the fix went into a second copy of this row (subfolder_dirty_refusal.sh) that has since
  # been deleted, which is why a row called green came back red for a reader fault.
  local LSP_N DIRTY_EV SAME_EV SCREEN_TXT
  LSP_N=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'KeyPortLsp')
  DIRTY_EV=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'id=folder.dirty')
  SAME_EV=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'id=folder.same')
  tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 'id=folder.dirty' > "$OUT/dirty-event.txt"
  SCREEN_TXT=no; xml_has dirty-after 'Save or close unsaved files first' && SCREEN_TXT=yes
  # WHAT THE SCREEN HAD, AND WHETHER THE RENDERER EXISTED AT ALL. This row could say "the message was set and the text was
  # not in the dump" and nothing more: on run 49155431960 the refusal was said at 19:54:16.721, the dump ran at 19:54:18.427,
  # no later op=status line exists, and the last layout line before the dump read squeeze=1 term=0 - so a message was set, a
  # renderer applied, and the text was still absent. Three fields make the next run able to re-read it:
  #   the LAYOUT LINES in the window, because they are the discriminator: one line means the same composition held the
  #     message and drew nothing, two or more means the app recomposed and the message died with the old instance - statusMsg
  #     is a plain non-saveable field (MainActivity.kt:306), so a recomposition drops it.
  #   a DUMP OF THE STRIP taken after the refusal, so the strip is read on its own file rather than inferred from a dump taken
  #     for another row.
  #   the STRIP'S BOUNDS as well as its text, because composed-but-clipped and not-composed-at-all look the same in a text
  #     search and differ in the bounds.
  # THE PRODUCT RECORD DOES NOT WIDEN: this row still says what it measured - the message was set, the text was not in the
  # dump - and these three fields are recorded, not concluded from.
  local LAYOUT_N LAYOUT_LAST STRIP_TXT=no STRIP_BOUNDS=absent STRIP_DUMP=no
  # THE TAG IS PADDED IN THIS FORMAT, SO THE PATTERN CANNOT CARRY THE COLON. The capture at :154 is `adb logcat -v threadtime`,
  # which prints the tag padded to eight characters - `W KeyPort : layout w=...` - with a space before the colon, and this
  # line used to grep `'KeyPort: layout'`. It therefore matched nothing on every run of every build, and reported
  # `layout_lines=0`, which is a plausible number (an app that recomposed nothing logs no layout line), so it read as a fact
  # for days: run 49804973384's cell says "the window held 0 KeyPort layout line(s) and the last read 'none'" while main
  # 8b588c1f still logs the line at MainActivity.kt:1343 from a LaunchedEffect on the layout state. The padding is the whole
  # defect, and the pattern is the fix - `KeyPort *: *layout` matches threadtime and a brief-format `I/KeyPort: layout` alike.
  LAYOUT_N=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'KeyPort *: *layout')
  LAYOUT_LAST=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'KeyPort *: *layout' | tail -1 | sed 's/.*KeyPort *: *//')
  if probe dirty-strip; then STRIP_DUMP=yes; xml_has dirty-strip 'Save or close unsaved files first' && STRIP_TXT=yes
    STRIP_BOUNDS=$(node_bounds dirty-strip ' Ln '); fi
  { printf 'keyportlsp_lines=%s\nfolder_dirty_events=%s\nfolder_same_events=%s\nscreen_text=%s\nlayout_lines=%s\nlayout_last=%s\nstrip_dump=%s\nstrip_text=%s\nstrip_bounds=%s\n' "${LSP_N:-0}" "${DIRTY_EV:-0}" "${SAME_EV:-0}" "$SCREEN_TXT" "${LAYOUT_N:-0}" "${LAYOUT_LAST:-none}" "$STRIP_DUMP" "$STRIP_TXT" "$STRIP_BOUNDS"; } > "$OUT/events.txt"
  # AN EMPTY CAPTURE IS NOT AN APP THAT SAID NOTHING: with no KeyPortLsp line the channel was not captured and the row has no
  # witness either way, so it is NO-SIGNAL and that is checked before the absence of the event is read.
  [ "${LSP_N:-0}" -ge 1 ] || { blocked dirty "the logcat window holds no KeyPortLsp line at all, so the app's own status channel was not captured and this run cannot read the refusal either way (events.txt)"; return 1; }
  [ "${DIRTY_EV:-0}" -eq 1 ] || { blocked dirty "the window holds ${DIRTY_EV:-0} folder.dirty event(s), not exactly one, so nothing on this run says the app refused this switch (events.txt)" fail; return 1; }
  [ "${SAME_EV:-0}" -eq 0 ] || { blocked dirty "the window also holds ${SAME_EV:-0} folder.same event(s), so the switch was reported as a no-op rather than refused (events.txt)" fail; return 1; }
  grep -q 'Save or close unsaved files first' "$OUT/dirty-event.txt" || { blocked dirty "the folder.dirty event does not carry the refusal sentence: $(cut -c1-160 "$OUT/dirty-event.txt")" fail; return 1; }
  # THE UNCHANGED ROOT IS A REQUIRED SECOND ASSERTION, not a nicety: an event alone would pass a switch that said no and moved anyway.
  xml_has dirty-after 'inner.py' || { blocked dirty 'the tree no longer shows inner.py, so the root moved despite the refusal (dirty-after.xml)' fail; return 1; }
  frame dirty
  res RD-DIRTY "${FEAT['RD-DIRTY']}" 1 "events.txt dirty-event.txt dirty-parent-rows.txt dirty-after.xml dirty-strip.xml dirty.png (the leg entered the child by the row's text and tapped the current-folder row '${CHILD_CUR_TEXT}' by its own bounds, the child list carrying a '../' row and no 'sub2/' row; the app logged id=folder.dirty carrying the refusal sentence and no folder.same; the tree still carries inner.py, so the root did not move; the refusal text was ${SCREEN_TXT} in the dump; the window held ${LAYOUT_N:-0} KeyPort layout line(s) and the last read '${LAYOUT_LAST:-none}'; in the strip dump taken after the refusal the status node's bounds were ${STRIP_BOUNDS} and the refusal text was ${STRIP_TXT})"
  return 0
}
run_flow
