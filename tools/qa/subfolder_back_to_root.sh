#!/usr/bin/env bash
# IS THE GRANTED ROOT A KEYBOARD DESTINATION FROM A CHILD FOLDER - no new grant, no system picker.
#
# WHY THIS ROW EXISTS. After a switch into sub/ the picker's top list held exactly one row, "Use this folder: /sub"
# (run 49079409992, dirty-list.xml), so a keyboard user who went one folder down had no way back: the system picker can
# only hand out the granted tree and it opens wherever it likes. The branch now lists "Back to project root: /<name>"
# when the project sits below the granted root. This row is the check for that destination and nothing else.
#
# The folder is opened with taps as SETUP: first authorization is not solved and this script does not claim it.
#
# Usage: subfolder_back_to_root.sh app-debug.apk outdir
set -u
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
APK=$(apk_arg "$@") || exit 2; OUT=${2:-back-to-root-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; OUT=$(realpath "$OUT")
HERE=$(cd "$(dirname "$0")" && pwd)
: > "$OUT/results.md"    # the ledger file exists before the provenance stamp appends to it
. "$HERE/lib/anr.inc.sh"
. "$HERE/lib/ready.inc.sh"
. "$HERE/lib/row_cells.inc.sh"
. "$HERE/lib/storage.inc.sh"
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
tapt() { return 1; }
frame() { adb exec-out screencap -p > "$OUT/$1.png"; }
resn() { local r=MANUAL
  # A DEVICE THAT IS GONE IS NOT AN APP THAT DIED. Run 49091197253 wrote TERM-NOTICE-UNGRANTED as FAIL while its own evidence
  # was prefixed NO-SIGNAL, because `alive` failed when adb had lost emulator-5554 mid-run: the ledger contradicted itself and a
  # lost emulator wore a product verdict. The device is checked first, so a missing device leaves the row as NO-SIGNAL and only a
  # reachable device can red it. (The same body is carried by about fifty scripts; the sweep is a separate change, and these five
  # plus lib/row_cells.inc.sh are the ones this run's rows and the run that produced the contradiction go through.)
  if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this resn is a local
  # copy and never called it; the row keeps its reason and gains the names it could not stand on, so the cell says
  # which file and why the verdict changed.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL
  echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
ROWS=(SUB-BACK)
# KEYED BY ROW ID, NOT BY POSITION: a caption that is addressed by index is a caption that can describe
# another row's feature after a reordering, which is exactly how run 49090027599's TERM-NEWROOT green came to print
# TERM-CONTINUES's sentence.
declare -A FEAT=(
 ['SUB-BACK']='from a subfolder the granted root is a keyboard destination in the picker, and choosing it moves the project back without a new grant and without the system picker'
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
blocked() { frame "stopped-${1}"; local why="$2" v=${3:-nosignal} i
  crashed "${ROWLOG:-}" && why="$why; $(crash_note)"
  printf 'Stopped at %s (%s): %s\n' "$1" "$v" "$why" | tee "$OUT/stop.txt"
  if [ "$v" = fail ]; then res "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" 0 "$why"; else resn "${ROWS[$STAGE]}" "${FEAT[${ROWS[$STAGE]}]}" "$why"; fi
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
# THE ROW IS READ BEFORE ENTER IS PRESSED. A blind Down would press whatever happens to be focused, and this row's whole
# claim is that a specific destination exists and that choosing it works.
# THE ROW IS COUNTED, NOT CHASED, AND THE COUNT IS THE CODE'S. The palette publishes no focused or selected node (run
# 49083755531 read 'nothing' on every attempt), so the index comes from the dump in screen order. The key sequence is fixed
# by MainActivity: showList sets paletteSel = 0, and paletteKey's DPAD_DOWN is `paletteSel = (paletteSel + 1)`
# (MainActivity.kt:4620), so the Nth row is reached with N Downs and row 0 is the one Enter already acts on when the query
# field has focus. A destination at index 0 therefore takes no Down at all, which this script states rather than leaves to
# a comment.
row_index() { # dump name, label prefix : prints the 0-based index of the first row whose text starts with the label
  python3 - "$OUT/$1.xml" "$2" <<'PYIDX'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    raise SystemExit(1)
rows = []
for m in re.finditer(r'<node\b[^>]*>', x):
    n = m.group(0)
    t = re.search(r'\btext="([^"]*)"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if not t or not b:
        continue
    v = html.unescape(t.group(1)).strip()
    if v.startswith('Use this folder:') or v.startswith('Back to project root:') or v.endswith('/'):
        rows.append((int(b.group(2)), v))
rows.sort()
for i, (_, v) in enumerate(rows):
    if v.startswith(sys.argv[2]):
        print(i)
        raise SystemExit(0)
raise SystemExit(1)
PYIDX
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
  cshift o; sleep 3
  probe picker-open || { blocked picker "no readable hierarchy after Ctrl+Shift+O: $PROBE_WHY"; return 1; }
  if ! xml_has picker-open 'KpFlow'; then control_tap picker-doc Documents || { blocked picker "the tap on Documents did not land ($PROBE_WHY)"; return 1; }; sleep 1; fi
  control_tap picker-folder KpFlow || { _ct=$?; blocked picker "the tap on KpFlow did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 1
  control_tap picker-use 'USE THIS FOLDER' || { _ct=$?; blocked picker "the tap on USE THIS FOLDER did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 2
  probe picker-confirm || { blocked picker-confirm "no readable hierarchy after USE THIS FOLDER: $PROBE_WHY"; return 1; }
  # Same rule as the picker-open needle above: the confirmation is DocumentsUI's own window, so the guard names its package
  # and the tap stays on the exact label.
  if xml_has picker-confirm 'package="com.google.android.documentsui"'; then control_tap picker-allow 'ALLOW' || { _ct=$?; blocked picker-confirm "the tap on ALLOW did not land (control_tap exit $_ct; probe said: ${PROBE_WHY:-no reason})"; return 1; }; sleep 3; fi

  # ---- one folder down, by keys (the state this row starts from) --------------------------------------
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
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
  if xml_has switched 'flow.py'; then blocked switch 'the tree still shows the parent file flow.py, so the project is not in sub/ and this row has no starting point (switched.xml)' fail; return 1; fi

  # ---- the way back, by keys -------------------------------------------------------------------------
  skipaf || { blocked setup "${SKIPAF_WHY:-the app all-files dialog could not be dismissed}"; return 1; }
  cshift p; sleep 2
  type_text 'File: Open Subfolder'; sleep 1; key $ENTER; sleep 2
  probe back-list || { blocked back "no readable hierarchy after the command: $PROBE_WHY"; return 1; }
  xml_has back-list 'Use this folder: /sub' || { blocked back 'the picker did not open on sub/, so the list this row reads is not the one it means (back-list.xml)' fail; return 1; }
  xml_has back-list 'Back to project root: /KpFlow' || { blocked back 'the picker offers no way back to the granted root from sub/ (back-list.xml)' fail; return 1; }
  local idx; idx=$(row_index back-list 'Back to project root') || { blocked back 'the granted-root row is not among the picker rows this dump holds (back-list.xml)' fail; return 1; }
  # idx Downs: see the contract above. At idx 0 the query field already points at row 0 and Enter runs it.
  local i=0
  while [ "$i" -lt "$idx" ]; do i=$((i+1)); key $DOWN; sleep 0.5; done
  { printf 'destination_row_index=%s\n' "$idx"; } >> "$OUT/paths.txt"
  key $ENTER; sleep 2
  probe back-after || { blocked back "no readable hierarchy after choosing the destination: $PROBE_WHY"; return 1; }
  frame back
  if xml_has back-after 'Close palette'; then blocked back 'the palette is still open after Enter, so the destination row was never invoked (back-after.xml)'; return 1; fi
  xml_has back-after 'KpFlow' || { blocked back 'the tree does not show KpFlow after choosing the destination, so the project did not return to the granted root (back-after.xml)' fail; return 1; }
  xml_has back-after 'flow.py' || { blocked back 'the tree does not show the granted root own file flow.py, so the project did not return to the granted root (back-after.xml)' fail; return 1; }
  if xml_has back-after 'inner.py'; then blocked back 'the tree still shows the child file inner.py, so the project is still in sub/ (back-after.xml)' fail; return 1; fi
  res SUB-BACK "${FEAT['SUB-BACK']}" 1 "back-list.xml back-after.xml back.png (the destination listed from sub/, and the granted root's own files after choosing it)"
  return 0
}
run_flow
