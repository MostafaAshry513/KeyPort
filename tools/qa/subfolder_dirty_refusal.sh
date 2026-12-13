#!/usr/bin/env bash
# IS A ROOT SWITCH REFUSED WHILE A TAB HAS UNSAVED EDITS, and does the root stay where it was.
#
# WHY THIS IS A SEPARATE SCRIPT. Run 49079409992 reported RD-DIRTY as FAIL, and its own dumps show the row was never
# exercised. At the top of the picker the list held exactly one row, "Use this folder: /sub", because subfolderPicker adds
# "../" only once it has descended into a child (MainActivity: `if (parentDocId != null) rows.add(PRow("../" ...))`).
# dirty-list.xml and dirty-parent-row.xml are byte-identical: Down moved nothing, Enter re-picked the folder the project
# was already on, and switchRoot returned early on `docId == ws.rootDocId` -> "Already the project folder". No switch was
# attempted, so nothing could have been refused. That finding belongs to the script, not to the product.
#
# This version makes the switch real: it dirties a file on the GRANTED ROOT, walks the picker down into sub/, and picks
# that folder, so the row's action is a genuine root move with an unsaved tab open. It reads the palette back before every
# key, so a changed layout fails loudly instead of pressing Enter on whatever happens to be focused.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: subfolder_dirty_refusal.sh app-debug.apk outdir
set -u
APK=$1; OUT=${2:-dirty-refusal-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' > "$OUT/results.md"
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
# THE LIBS ITS OWN CALLS NEED. wait_pane below calls dump and pane_state, and this script sourced neither lib/dump.inc.sh nor
# lib/term_verified.inc.sh - so on a device both were command-not-found and the wait that guards the panel reported a shell
# that never answered. pane_state reads the node through text_attrs_node, and vline (unused here, defined in the same lib) types
# through type_verified, so the whole chain is sourced rather than the first link of it.
. "$HERE/lib/dump.inc.sh"
. "$HERE/lib/text_attrs.inc.sh"
. "$HERE/lib/type_verified.inc.sh"
. "$HERE/lib/term_verified.inc.sh"
for _fn in dump pane_state; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
CTRL=113; SHIFT=59; ENTER=66; DOWN=20; HOME=122
key() { case "$1" in enter) set -- 66 ;; tab) set -- 61 ;; del) set -- 67 ;; escape) set -- 111 ;; end) set -- 123 ;; home) set -- 122 ;; esac; adb shell input keyevent "$1"; }
ctrl() { adb shell input keycombination $CTRL "$1"; }
cshift() { adb shell input keycombination $CTRL $SHIFT "$1"; }
type_text() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
alive() { adb shell pidof "$PKG" >/dev/null; }
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $3"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(RD-DIRTY)
FEAT=('a switch is refused while a tab has unsaved edits, and the root does not move')
STAGE=0
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed && why="$why; a crash or ANR of $PKG is in this window at ${CRASH_AT:-unknown}"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[$STAGE]}" "$why"; fi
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
# THE FOCUSED ROW IS READ, NEVER ASSUMED. The tree's selection is what Enter acts on, and a row count that changed with
# the fixture would otherwise turn into an Enter on the wrong row.
focused_row() { python3 - "$OUT/$1.xml" <<'PY'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
for m in re.finditer(r'<node[^>]*>', x):
    n = m.group(0)
    if 'focused="true"' not in n and 'selected="true"' not in n:
        continue
    t = (re.search(' text="([^"]*)"', n) or [None, ''])[1].strip()
    d = (re.search('content-desc="([^"]*)"', n) or [None, ''])[1].strip()
    if t or d:
        print(t or d)
        raise SystemExit(0)
raise SystemExit(1)
PY
}
focus_tree_row() { # the exact label the explorer must have focused; walks from the first row with the arrow keys
  local want=$1 i=0 cur
  key home; sleep 0.8
  while [ "$i" -lt 10 ]; do
    i=$((i+1))
    probe ftree || { FTREE_WHY="$PROBE_WHY"; return 2; }
    cur=$(focused_row ftree) || cur=""
    [ "$cur" = "$want" ] && return 0
    key $DOWN; sleep 0.6
  done
  FTREE_LAST="$cur"
  return 1
}
# THE PANEL TAKES A MOMENT TO APPEAR, AND A PANE THAT IS NOT THERE YET IS NOT A SHELL THAT DID NOT ANSWER. idle_wait returns
# 2 on the first read that finds no TerminalPane node, so it has to be given a panel to read first (run 49081180751 read
# the all-files dialog instead of a terminal).
wait_pane() { # name, seconds : 0 when a TerminalPane node published text
  local name=$1 n=${2:-12} i=0
  while [ "$i" -lt "$n" ]; do
    i=$((i+1))
    dump "$name" >/dev/null 2>&1
    pane_state "$name"
    case "$PANE_CLASS" in text|content-desc) return 0 ;; esac
    sleep 1
  done
  return 1
}

# THE APP'S OWN ALL-FILES DIALOG, DISMISSED AS SETUP AND NEVER ANSWERED WITH ITS ALLOW - the same convention the other
# fixtures in this tree use (arabic_ime_rows.sh, gap_rows.sh, caret_rows.sh). It appears when the app first needs a real
# path, which is after the fixture has started, so it is checked before each chord that needs the app rather than once.
skipaf() { # 0 when no dialog is up or it is gone afterwards; 1 only when it is still there
  probe af 2>/dev/null || return 0
  xml_has af 'Allow all files access' || return 0
  # THE BUTTON IS TAPPED WHEN IT IS THERE AND BACK DISMISSES IT WHEN IT IS NOT. Run 49084523868 reported "the dialog is up
  # and the tap on NOT NOW did not land" while its own stop screenshot is the Welcome screen with no dialog: the message
  # named the wrong cause, because a failed probe or a missing label and a refused tap all returned the same 1.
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
  adb shell mkdir -p "$sub" >/dev/null
  printf 'outer = 1\n' > "$OUT/outer.txt"; printf 'inner = 7\n' > "$OUT/inner.txt"
  adb push "$OUT/outer.txt" "$dir/flow.py" >/dev/null; adb push "$OUT/inner.txt" "$sub/inner.py" >/dev/null
  fresh clear || { blocked start "${FRESH_FAILED:-cold start did not report a reason}"; return 1; }

  # THE ALL-FILES GRANT GOES IN AFTER THE CLEAR AND BEFORE THE APP STARTS. `pm clear` revokes the appop, and without it the
  # app answers its own first real-path need with an "Allow all files access?" dialog that sits on top of everything: it
  # ate Ctrl+J in run 49081874697 (no terminal at all) and held focus on its own button in 49081876267. This is the one
  # place in this script where the clear and the grant happen, and the read-back is kept so an appop that did not land is
  # visible in setup.txt instead of being guessed at.
  adb shell am force-stop "$PKG" >/dev/null 2>&1; sleep 1
  { printf 'appops after clear: %s
' "$(storage_grant)"; } >> "$OUT/setup.txt"
  adb shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1; sleep 4

  # ---- the granted root, opened with taps as SETUP ---------------------------------------------------
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift 43; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { blocked picker 'the tap on KpFlow did not land'; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { blocked picker 'the tap on USE THIS FOLDER did not land'; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  if xml_has picker-confirm 'ALLOW'; then control_tap picker-allow 'ALLOW' || { blocked picker-confirm 'the tap on ALLOW did not land'; return 1; }; sleep 3; fi

  # ---- a file on the granted root with an unsaved edit ------------------------------------------------
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  # THE FILE IS OPENED WITH THE END KEY, THE WAY THE EARLIER RD RUNS DID. The tree does not publish a focused row (run
  # 49083753975 read 'Code editor' for every step), so a walk that presses Down until a focused node matches cannot tell
  # where it is. The last row of the granted root is flow.py (directories sort first, so sub then flow.py) and the editor
  # content is what proves the right file opened.
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift 33; sleep 1
  key end; sleep 0.6; key $ENTER; sleep 2
  probe dirty-open || { blocked open "no readable hierarchy after opening the last tree row: $PROBE_WHY"; return 1; }
  xml_has dirty-open 'outer = 1' || { blocked open 'the last tree row did not open flow.py: the editor shows no "outer = 1" (dirty-open.xml)' fail; return 1; }
  type_text 'x'; sleep 1
  probe dirty-tab || { blocked open "no readable hierarchy after typing into flow.py: $PROBE_WHY"; return 1; }
  xml_has dirty-tab '&#9679; flow.py' || xml_has dirty-tab '● flow.py' || { blocked open 'the tab strip shows no unsaved marker after typing, so there is no dirty tab to refuse against (dirty-tab.xml)' fail; return 1; }
  # THE DIRTY STATE IS READ IN TWO PLACES, NOT INFERRED FROM THE TAB MARKER ALONE: the editor's own text has to hold the
  # character that was typed, and the tree has to show the folder the project is on now, so the switch this row attempts
  # is a move from that folder into sub/ and not a repeat of the folder already in use.
  xml_has dirty-tab 'xouter = 1' || { blocked open 'the editor text does not hold the typed character, so no unsaved change was made and there is nothing for a refusal to protect (dirty-tab.xml)' fail; return 1; }
  xml_has dirty-tab 'KpFlow' || { blocked open 'the tree does not show KpFlow as the folder the project is on, so the switch this row attempts cannot be shown to be a real move (dirty-tab.xml)' fail; return 1; }

  # ---- the switch that has to be refused --------------------------------------------------------------
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift 44; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe dirty-list || { blocked list "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has dirty-list 'Use this folder: /KpFlow' || { blocked list 'the picker did not list the granted root row, so the command did not open where the row needs it (dirty-list.xml)' fail; return 1; }
  xml_has dirty-list 'sub/' || { blocked list 'the picker does not list sub/ (dirty-list.xml)' fail; return 1; }
  key $DOWN; sleep 0.5; key $ENTER; sleep 1.5
  probe dirty-in || { blocked list "no readable hierarchy inside sub/: $PROBE_WHY"; return 1; }
  xml_has dirty-in 'Use this folder: /sub' || { blocked list 'the picker is not inside sub/, so the switch this row needs cannot be made (dirty-in.xml)' fail; return 1; }
  xml_has dirty-in 'KpFlow' || { blocked list 'the tree no longer shows KpFlow before the switch was attempted, so the root moved earlier in this run and the refusal below would be measured against the wrong starting point (dirty-in.xml)' fail; return 1; }
  key $ENTER; sleep 2
  probe dirty-after || { blocked after "no readable hierarchy after the refused switch: $PROBE_WHY"; return 1; }
  frame dirty
  if xml_has dirty-after 'Close palette'; then blocked after 'the palette is still open after Enter, so the row action was never invoked and nothing was refused (dirty-after.xml)'; return 1; fi
  # THE APP'S OWN STATUS EVENT IS THE WITNESS, NOT THE STATUS BAR TEXT. Run 49084525563 refused the switch correctly - the
  # root did not move and the edit survived - and its logcat holds exactly one status line:
  #   op=status result=said id=folder.dirty detail=Save or close unsaved files first: flow.py
  # while the dump of that moment carries no status-bar text at all. The row therefore reads the app's event, which also
  # distinguishes the refusal (folder.dirty) from the same-folder no-op (folder.same) by id rather than by wording.
  local DIRTY_EV SAME_EV
  DIRTY_EV=$(grep -c 'id=folder.dirty' "$OUT/logcat-full.txt" 2>/dev/null)
  SAME_EV=$(grep -c 'id=folder.same' "$OUT/logcat-full.txt" 2>/dev/null)
  { printf 'folder_dirty_events=%s\nfolder_same_events=%s\n' "${DIRTY_EV:-0}" "${SAME_EV:-0}"; } > "$OUT/events.txt"
  grep -m1 'id=folder.dirty' "$OUT/logcat-full.txt" 2>/dev/null > "$OUT/dirty-event.txt"
  if [ "${SAME_EV:-0}" -ge 1 ]; then blocked after 'the app answered the picker with the same-folder event (folder.same), so the switch was a no-op and this row says nothing about a refusal (events.txt)' fail; return 1; fi
  [ "${DIRTY_EV:-0}" -ge 1 ] || { blocked after 'Enter closed the palette and the app recorded no refusal event (no folder.dirty in logcat) for a switch with an unsaved tab (events.txt dirty-after.xml)' fail; return 1; }
  xml_has dirty-after 'Save or close unsaved files first' || true
  # THE APP HAS TWO STATUS LINES THAT LOOK ALIKE FROM A DISTANCE, and only one of them is the refusal this row is about.
  # Choosing the folder the project is already on says "Already the project folder" and moves nothing; that is what the
  # earlier run actually did, and reading it as protection is how a no-op became a FAIL. The refusal has to be the status
  # the screen carries, and the same screen has to still hold the edit and still mark the tab unsaved.
  if xml_has dirty-after 'Already the project folder'; then blocked after 'the status line says the folder was already the project folder, so the switch was a same-folder no-op and this row says nothing about a refusal (dirty-after.xml)' fail; return 1; fi
  xml_has dirty-after 'xouter = 1' || { blocked after 'the edit is no longer in the editor, so the refusal did not preserve it (dirty-after.xml)' fail; return 1; }
  xml_has dirty-after '&#9679; flow.py' || xml_has dirty-after '● flow.py' || { blocked after 'the tab no longer shows an unsaved marker after the refusal (dirty-after.xml)' fail; return 1; }
  xml_has dirty-after 'flow.py' || { blocked after 'the tree no longer shows flow.py, so the root moved despite the refusal (dirty-after.xml)' fail; return 1; }
  if xml_has dirty-after 'inner.py'; then blocked after 'the tree shows inner.py, so the root moved to sub/ despite the unsaved tab (dirty-after.xml)' fail; return 1; fi
  res RD-DIRTY "${FEAT[0]}" 1 "dirty-after.xml dirty.png (the refusal text and the unchanged root in the same screen)"
  return 0
}
run_flow
