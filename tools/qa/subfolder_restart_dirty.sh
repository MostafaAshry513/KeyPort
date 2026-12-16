#!/usr/bin/env bash
# The two subfolder rows that need no terminal: the chosen root restored after the app is killed, and a root switch refused
# while a tab has unsaved edits. They are separate from the cwd row so a terminal question cannot hold them up.
#
# The folder itself is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: subfolder_restart_dirty.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-subfolder-rd-out}; PKG=app.keyport.ide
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
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; esac; adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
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
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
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
# no-signal allowed: RD-SWITCH token=command-absent - the app has no in-app command that moves the project root onto a
# child folder. The palette's own list (MainActivity.kt:347-457) holds "File: Open Folder" (the system picker) and "Go:
# Recent Folders" and nothing that names a subfolder; `grep -rin subfolder app/src/main/kotlin` is empty and
# `git log -S "Open Subfolder" -- app/src/main/kotlin` returns nothing, so the entry this leg types has never been in the
# app. The leg came from the deleted subfolder_switch.sh, whose own row asserted the palette listed that command; run
# 49674259532 shows what happens without it - ENTER leaves focus=EDITOR and the DOWN and both ENTERs after it are logged
# focus=EDITOR edFocus=true, so they went into the open document and the tree never received a key. The row measures
# nothing until the capability exists; withdraw this allowance when it does and a device run proves it.
# THE TWO ROWS BELOW DO NOT INHERIT THIS. They need the root to be the child folder, not the command that sets it, so with the
# command absent this leg states its cause and the flow then sets that root through the picker - the path the app does have -
# and each of them asserts the root for itself. Allowance until 2026-12-30
# THE ROOT THE TWO ROWS BELOW MEASURE, SET BY THE PATH THE APP ACTUALLY HAS. RD-SWITCH types a palette command that is not in
# the app, so it cannot leave the root on the child folder; RD-RESTART and RD-DIRTY need the root to BE the child folder and
# have no opinion about how it got there. The picker sets it: Ctrl+Shift+O opens at the granted root, the child folder is one
# tap, and USE THIS FOLDER grants it. Each row still asserts the root itself (inner.py present, flow.py absent), so a picker
# that landed somewhere else fails the row rather than passing it.
pick_sub() {
  cshift 43; sleep 3
  probe picker-sub-open || { PROBE_WHY="no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-sub-open 'KpFlow'; then
    control_tap picker-sub-doc Documents || { PROBE_WHY="the tap on Documents did not land"; return 1; }; sleep 1
  fi
  if ! xml_has picker-sub-open 'sub'; then
    control_tap picker-sub-folder KpFlow || { PROBE_WHY="the tap on KpFlow did not land"; return 1; }; sleep 1
  fi
  control_tap picker-sub-child 'sub' || { PROBE_WHY="the tap on sub did not land"; return 1; }; sleep 1
  control_tap picker-sub-use 'USE THIS FOLDER' || { PROBE_WHY="the tap on USE THIS FOLDER did not land"; return 1; }; sleep 2
  probe picker-sub-confirm || { PROBE_WHY="no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-sub-confirm 'ALLOW'; then
    control_tap picker-sub-allow 'ALLOW' || { PROBE_WHY="the tap on ALLOW did not land"; return 1; }; sleep 3
  fi
  probe picker-sub-root || { PROBE_WHY="no readable hierarchy after the grant: $PROBE_WHY"; return 1; }
  xml_has picker-sub-root 'inner.py' || { PROBE_WHY="the tree does not show inner.py after choosing sub, so the root is not the child folder (picker-sub-root.xml)"; return 1; }
  if xml_has picker-sub-root 'flow.py'; then PROBE_WHY="the tree still shows flow.py after choosing sub, so the root is the parent folder (picker-sub-root.xml)"; return 1; fi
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
  LOGPID=$!; trap 'kill "$LOGPID" 2>/dev/null || true; caption_audit' EXIT
  anr_suppress "$OUT" setup || true
  local dir=/sdcard/Documents/KpFlow
  local sub=$dir/sub
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  cshift 43; sleep 3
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
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # THE GRANT DIALOG IS DOCUMENTSUI'S, SO THE NEEDLE NAMES IT. The needle check caught this guard in run 49726225621: it
  # asked for the bare word 'ALLOW' and judged it against picker-confirm.xml, where 'ALLOW' belongs to
  # com.google.android.documentsui. A guard that asserts what is on screen names whose UI it means.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then
    control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3
  fi

  # the switch, by keys
  STAGE=0
  cshift 44; sleep 2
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
  # THE COMMAND EXISTS NOW. aeb98a38 landed on this branch as 07c15ab8 and MainActivity.kt:351 carries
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
    if ! pick_sub; then
      resn RD-RESTART "${FEAT['RD-RESTART']}" "not run: the picker could not set the child root ($PROBE_WHY)"
      resn RD-DIRTY "${FEAT['RD-DIRTY']}" "not run: the picker could not set the child root ($PROBE_WHY)"
      return 1
    fi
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
  control_tap dirty-file 'inner.py' || { blocked dirty 'the tap on inner.py did not land'; return 1; }; sleep 2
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
  cshift 44; sleep 2
  type_text 'File: Open Folder'; sleep 1; key $ENTER; sleep 3
  probe dirty-list || { blocked dirty "no readable hierarchy after 'File: Open Folder': $PROBE_WHY"; return 1; }
  # THE PICKER IS DRIVEN BY TAPS, NOT BY KEY EVENTS. Run 49709642646 opened it correctly - dirty-list.xml is
  # package="com.google.android.documentsui" at the child root, with "Files in sub" and inner.py - and then the DOWN and
  # the two ENTERs did nothing: the picker is a touch UI, the app's own log shows focus back in EDITOR, and the window
  # carried no KeyPortLsp line because no switch was ever attempted. Tapping the parent folder and then USE THIS FOLDER is
  # the same route pick_sub already takes in this script.
  control_tap dirty-parent-row 'KpFlow' || { blocked dirty 'the tap on the parent folder KpFlow did not land'; return 1; }; sleep 1.5
  probe dirty-parent || { blocked dirty "no readable hierarchy in the parent list: $PROBE_WHY"; return 1; }
  control_tap dirty-use 'USE THIS FOLDER' || { blocked dirty 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  # THE GRANT CONFIRMATION IS A DIALOG THE LEG HAS TO ANSWER. Run 49711339563's dirty-after.xml is the DocumentsUI
  # confirmation - "Allow KeyPort to access files in KpFlow?", CANCEL and ALLOW - because granting the PARENT folder is a
  # new grant, not the child root the earlier leg already held. Until ALLOW is tapped the app never sees a switch, which
  # is why that window held no KeyPortLsp line at all. The dialog names itself, so the leg answers it and then reads.
  probe dirty-confirm || { blocked dirty "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has dirty-confirm 'ALLOW'; then
    control_tap dirty-allow 'ALLOW' || { blocked dirty 'the tap on ALLOW in the grant confirmation did not land'; return 1; }
    sleep 3
  fi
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
  LAYOUT_N=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'KeyPort: layout')
  LAYOUT_LAST=$(tail -n +$(( ${DMARK:-0} + 1 )) "$OUT/logcat-full.txt" 2>/dev/null | grep 'KeyPort: layout' | tail -1 | sed 's/.*KeyPort: //')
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
  res RD-DIRTY "${FEAT['RD-DIRTY']}" 1 "events.txt dirty-event.txt dirty-after.xml dirty-strip.xml dirty.png (the app logged id=folder.dirty carrying the refusal sentence and no folder.same; the tree still carries inner.py, so the root did not move; the refusal text was ${SCREEN_TXT} in the dump; the window held ${LAYOUT_N:-0} KeyPort layout line(s) and the last read '${LAYOUT_LAST:-none}'; in the strip dump taken after the refusal the status node's bounds were ${STRIP_BOUNDS} and the refusal text was ${STRIP_TXT})"
  return 0
}
run_flow
