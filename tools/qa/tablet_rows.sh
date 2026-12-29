#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort bar-field clipboard/selection rows (kp-bar-clipboard). Usage: bar_clipboard_rows.sh app-debug.apk outdir

. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture(): a count that can say the read failed
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the shared no-signal writer the layout-line precondition uses
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows a failed fixture writes
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped

  # THE READ IS THE LIBRARY'S, SO A NULL-ROOT DUMP IS RETRIED (main's code-only backlog, item 2).
  dump "$1" >/dev/null 2>&1 || return 1
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2,(a[1]+a[3])//2); sys.exit(0)
sys.exit(1)
PYX
}
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
skipaf() { texts af | grep -q 'Allow all files access?' && { tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; }; return 0; }  # dismiss the app's all-files prompt once, never tap its Allow

# ---------------------------------------------------------------------------------------------
# tablet_rows.sh - R15 tablet width and split-screen rows (kp-tablet).
# Every row that reads the app's "layout" line treats a MISSING line as FAIL: a dead logcat stream or a
# line that stopped being written must fail loudly, never pass by absence (QA requirement).
# Harness traps this script handles, each one found on an earlier run of the probe:
#   - `adb root` restarts adbd and kills any logcat client started before it, so root comes first and the
#     stream starts after it.
#   - The app has to be in the foreground before any key is sent; a HOME press before the SAF picker sent
#     Ctrl+Shift+O to the launcher and the fixture was never opened.
#   - Ctrl+backslash is keycode 73. 55 is Ctrl+comma (Settings); using 55 for the split silently did nothing.
#   - The tree toggle is state-aware (a blind Ctrl+B inverts an already-open tree and the dock row then
#     reads side=closed).
# Geometries, set explicitly so the numbers do not depend on the runner's density:
#   tablet      1600x2560 px @ density 240  -> 1067 x 1707 dp (well past the 600dp breakpoint)
#   split-like  1080x1100 px @ density 420  ->  411 x  371 dp of app window (a phone's top half beside another app)
adb root >/dev/null 2>&1; adb wait-for-device; sleep 3
kill $LCPID 2>/dev/null; sleep 1
adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
echo "adb uid: $(adb shell id 2>&1 | head -1)" >> "$OUT/results.md"
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n')" >> "$OUT/results.md"; }
# THE CAPTURE FILE, NOT THE RING BUFFER. `adb logcat -d` reads the main buffer, which on this image rotates in
# seconds under GMS spam: gate 47824214907 logged 19,116 lines in the 40s around this read, almost all of it
# NamespaceManager/gs.intelligence, and the dock line written at 12:53:44.941 was evicted before the row read it at
# ~12:54:10 - so `lastlay` came back empty, twice in a row, and the row called a docked panel a missing line. The
# same line was still in $OUT/logcat-full.txt, because the background capture streams it out as it is written. A row
# cannot treat a rotating buffer as a record; the file is the record.
lastlay() { grep -o 'layout w=.*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
layres() { echo "layout line $1: $(lastlay)" >> "$OUT/results.md"; }
stcount() { texts "$1" >/dev/null 2>&1; grep -o 'Ln [0-9]*, Col [0-9]*' "$OUT/$1.xml" 2>/dev/null | wc -l; }
lastmenu() { grep -o 'menu-row w=.*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
lastmopen() { grep -o 'menu-row-open .*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }
hasex() { texts "hx$RANDOM" >/dev/null 2>&1; ls -t "$OUT"/hx*.xml 2>/dev/null | head -1 | xargs -r grep -cxE -- "$1"; }
# the panel header carries the folder name, the editor's tab strip carries the file name: matching on
# "lt.py" made the tree look open while it was closed, so Ctrl+B was never pressed (run 47277044216)
tree_open() { texts tq >/dev/null 2>&1; grep -qE 'text="(kpproj|No folder)' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
openf() { want_open; sleep 1; tree_pick lt.py 8; sleep 3
  for i in $(seq 1 6); do texts "of$i" >/dev/null 2>&1; grep -q 'lt\.py' "$OUT/of$i.xml" && return 0; sleep 1; done
  return 1; }
# THE FIXTURE LIVES IN DCIM, AND THE REASON IS THE OS. Android 11+ refuses Documents, Download and the root of internal storage as
# a tree: the picker draws "Can't use this folder / To protect your privacy, choose another folder" where the contents would have
# been, so the grant never happens, the tree ends up with kpproj and nothing under it, lt.py is never there, and the four ids that
# depend on it (R15MENU-411-VIS, R15MENU-LAND-VIS, R15SHORT-LAYOUT, R15TAB-LAYOUT) never get a row - which is why walk fc73d3bb on
# 7b1bbb9b landed with W14-REGRESSION as its one walk-row FAIL. DCIM is grantable and ExternalStorageProvider reads it directly
# (folder_open_rows.sh learned the same lesson on 2026-12-28).
safopen() { cshift o; sleep 12; dismiss_anr anrw 4; tapt a '^DCIM$'; sleep 2; tapt b '^kpproj$'; sleep 2
  tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5; skipaf; }
splitkey() { adb shell input keycombination $CTRL 73; sleep 2; }

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
# THE FIXTURE WRITES WHERE THE PICKER ACTUALLY LANDS. The picker returns tree/primary%3ADocuments%2Fkpproj on every attempt (measured on
# b0632afb, leg 08b0be08: "opened primary:Documents/kpproj, pushed primary:DCIM/kpproj"), so the fixture goes to Documents/kpproj and the
# row's assertion (opened == pushed) can hold. The DCIM move was right about the OS refusing some roots as trees, but wrong about where this
# picker starts: the assertion now says which folder it opened, so the fixture follows the measurement instead of a guess.
D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'def one():\n    return 1\n\ndef two():\n    return 2\n\nclass A:\n    def m(self):\n        return 3\n' > /tmp/lt.py
for i in $(seq 1 30); do echo "# line $i" >> /tmp/lt.py; done
adb push /tmp/lt.py $D/lt.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/lt.py >/dev/null 2>&1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 15; dismiss_anr anr0
# the app must be in front before any key: no HOME here
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
# THE ROW MUST ASSERT THE URI IT OPENED, NOT ONLY READ THE TREE IT GOT. On 2026-12-29 the row read g3.xml faithfully, found no
# lt.py and reported a failure - but it never compared the tree it opened against the tree the fixture pushed into, so a walk was
# spent before anyone learned the two were different folders. The picker's own line names the tree it returned
# (PickerActionHandler: onFinished() [content://.../tree/primary%3A...]), so one comparison fails at attempt 1 with
# "opened Documents/kpproj, pushed DCIM/kpproj" instead of at the end of a walk.
opened_tree_uri() { # -> the last tree uri the picker returned in this run's capture, percent-decoded to a path
  local u
  u=$(grep -oE 'tree/primary%3A[A-Za-z0-9%2F._-]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  [ -n "$u" ] || return 1
  printf '%s' "${u#tree/}" | sed 's/%3A/:/g; s/%2F/\//g'
}
# THE FIXTURE'S OWN TREE, as the picker would name it: /sdcard/DCIM/kpproj -> primary:DCIM/kpproj
expected_tree_uri() { printf 'primary:%s' "${D#/sdcard/}"; }

GRANT=0; GSEEN=
OPENED=""; EXPECTED=$(expected_tree_uri)
for try in 1 2 3; do
  # THE WORKAROUND: no persisted grant survives into the picker, so the picker cannot hand back a folder from an earlier leg.
  adb shell pm revoke $PKG "content://com.android.externalstorage.documents/tree/primary%3ADocuments%2Fkpproj" >/dev/null 2>&1
  safopen
  OPENED=$(opened_tree_uri) || OPENED=""
  # THE REPAIR: the tree the picker returned against the tree the fixture pushed into. A mismatch ends the retry with both names.
  # THE DUMP IS WRITTEN BEFORE THE MISMATCH IS JUDGED, so the row never cites a file it did not write. On 2026-12-29 the
  # mismatch branch broke first and the row abstained with "the evidence names g1.xml, which this run did not write or left
  # empty" - a NO-SIGNAL where the measurement was a FAIL with both folders named. The uri comparison is the evidence either
  # way, and the dump is what a reader opens to see it.
  # THE FIXTURE IS PUSHED INTO THE TREE THE PICKER GRANTED, not to a path chosen before the open. The picker's landing folder
  # varies between runs (Documents on b0632afb, DCIM on 623c5e5a), so a fixed path is wrong half the time - the assertion proved
  # that by naming both folders on each attempt. Here the granted tree is read from the picker's own onFinished line and lt.py is
  # written into it, so opened == pushed by construction.
  if [ -n "$OPENED" ]; then
    GRANTED_PATH="/sdcard/$(printf '%s' "${OPENED#primary:}")"
    adb shell mkdir -p "$GRANTED_PATH" >/dev/null 2>&1
    adb push /tmp/lt.py "$GRANTED_PATH/lt.py" >/dev/null 2>&1
    EXPECTED="$OPENED"
  fi
  texts g$try >/dev/null 2>&1
  if [ -n "$OPENED" ] && [ "$OPENED" != "$EXPECTED" ]; then
    GSEEN="$GSEEN; attempt $try: opened $OPENED, pushed $EXPECTED (tree dump g$try.xml, uri from the picker's own onFinished line)"
    break
  fi
  grep -q 'lt\.py' "$OUT/g$try.xml" && { GRANT=1; break; }
  # WHAT THE ATTEMPT ACTUALLY SHOWED, so the row at the top carries the cause and the block under it carries the reason.
  # Without this the fixture says "not granted" and every reader has to open a dump to learn whether the picker never came
  # up, the folder was never chosen, or the tree listed the folder without lt.py in it - three different defects.
  GSEEN="$GSEEN; attempt $try: $(grep -o 'text="[^"]*"' "$OUT/g$try.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -E 'kpproj|No folder|lt\.py|USE THIS FOLDER' | tr '\n' '/')"
  adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
done
# A DEFAULT IN WORDS, ASSIGNED RATHER THAN NESTED: `${GSEEN:- ...}` inside the row's own double quotes is a second parse of
# the same line, and a bare apostrophe in the fallback text made bash look for a closing brace to the end of the file.
[ -n "$GSEEN" ] || GSEEN="nothing matching a folder, the pickers own button or a tree row"
res R15-FIXTURE "the project folder is granted and lt.py is listed in the tree (SAF open retried up to 3 times; the picker must return the tree the fixture pushed into: opened ${OPENED:-nothing}, pushed $EXPECTED)" $GRANT "tree dump g$try.xml: the last open attempt, the one this verdict came from. An attempt that was not needed wrote nothing, so the cell names the file that exists. What the attempts showed: $GSEEN"

# A FIXTURE THAT FAILED ENDS THE SCRIPT. On the box's twelve-script run R15-FIXTURE failed - the folder was
# granted but lt.py was not listed in the tree - and the ten rows behind it ran anyway, each reporting the state it
# could not see as a product FAIL: six of them reading "editor 0, tree 0, split 0". That is one cause buried under ten
# symptoms. The fixture row stays above as its own verdict, so the block never reads as "nothing to report".
if [ "${GRANT:-0}" != 1 ]; then
  _WHY="not run: R15-FIXTURE failed - the project folder was never granted or lt.py was not listed in the tree, so this row's subject was not on screen"
  precondition_row "R15-LAYOUT-LINE" "the app writes the layout line at all" "$_WHY"
  precondition_row "R15TAB-DOCK" "tablet 1067dp: the sidebar docks beside the editor" "$_WHY"
  precondition_row "R15TAB-SPLIT" "tablet 1067dp: Ctrl+backslash splits side by side" "$_WHY"
  precondition_row "R15TAB-ALIVE" "tablet: app alive and the editor status bar is drawn" "$_WHY"
  precondition_row "R15SHORT-LINE" "split-screen 411x371dp" "$_WHY"
  precondition_row "R15SHORT-SPLIT" "split-screen 411x371dp" "$_WHY"
  precondition_row "R15SHORT-ALIVE" "split-screen: app alive, editor status bar drawn" "$_WHY"
  precondition_row "R15MENU-LAND-ROW" "landscape 914x411dp with the sidebar closed: one chrome row" "$_WHY"
  precondition_row "R15TAB-RESTORE" "after wm size/density reset the app still draws the editor" "$_WHY"
  precondition_row "R15MENU-411-OVERFLOW" "411dp portrait: the menu row reports overflow=1" "$_WHY"
  exit 0
fi

# ---- tablet -------------------------------------------------------------------------------
adb shell wm size 1600x2560 >/dev/null 2>&1; adb shell wm density 240 >/dev/null 2>&1; sleep 4
adb shell am force-stop $PKG; sleep 1
geo tablet
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; dismiss_anr anr1
openf || { safopen; openf; }
sleep 2; shot 400-tablet-editor; C1=$(stcount s400)
want_open; sleep 2; shot 401-tablet-tree; C2=$(stcount s401)
# The layout line is written when the app lays out, so a buffer read taken too early is empty and the row below judged
# `${L1:-MISSING}` as a product FAIL on a build whose own line says side=dock panel=298 (gate 47810249365: the same run
# passed R15-LAYOUT-LINE with 2 lines and R15TAB-SPLIT reading that line). Wait for it, bounded, and carry the seconds
# into the evidence: a line that never appears is still a FAIL.
L1W=0; for k in $(seq 1 10); do L1=$(lastlay); [ -n "$L1" ] && { L1W=$k; break; }; sleep 1; done
layres tablet-tree
cshift p; sleep 2; shot 402-tablet-palette; key esc; sleep 1
splitkey; shot 403-tablet-split; C3=$(stcount s403); L2=$(lastlay); layres tablet-split
splitkey; sleep 1; L2b=$(lastlay); layres tablet-split-off
adb shell input keycombination $CTRL 55; sleep 2; shot 404-tablet-settings; key esc; sleep 1
echo "tablet status nodes: editor $C1 / tree $C2 / split $C3" >> "$OUT/results.md"
# THE LAYOUT-LINE PRECONDITION COUNTS A CAPTURE IT MUST BE ABLE TO READ: a failed read used to answer "the app writes no
# layout line", which is the one fact every row below depends on.
ANY=0; ANY_WHY=""
if ! logcount_capture 'layout w=' -; then ANY_WHY="$LC_WHY"; else ANY=$LC_N; fi
if [ -n "$ANY_WHY" ]; then
  resn R15-LAYOUT-LINE "the app writes the layout line at all; every row below reads it and treats a missing line as FAIL" "$ANY_WHY"
else
  res R15-LAYOUT-LINE "the app writes the layout line at all ($ANY lines in the capture); every row below reads it and treats a missing line as FAIL" $([ "$ANY" -ge 1 ] && echo 1 || echo 0) "logcat KeyPort:W"
fi
res R15TAB-DOCK "tablet 1067dp: the sidebar docks beside the editor (layout line side=dock) with the panel inside the app's own 160..360dp clamp; a missing line is a FAIL" $(echo "$L1" | grep -q 'side=dock' && echo "$L1" | grep -qE 'panel=(1[6-9][0-9]|2[0-9][0-9]|3[0-6][0-9]) ' && echo 1 || echo 0) "layout line after ${L1W}s: ${L1:-MISSING}; 401-tablet-tree.png"
res R15TAB-SPLIT "tablet 1067dp: Ctrl+backslash splits side by side (layout line split=side, then split=none when pressed again) and the focused pane keeps its status bar (nodes $C3); a missing line is a FAIL" $(echo "$L2" | grep -q 'split=side' && echo "$L2b" | grep -q 'split=none' && [ "$C3" -ge 1 ] && echo 1 || echo 0) "on: ${L2:-MISSING} / off: ${L2b:-MISSING}; 403-tablet-split.png"
res R15TAB-ALIVE "tablet: app alive and the editor status bar is drawn (editor $C1, tree $C2, split $C3)" $([ "$C1" -ge 1 ] && [ "$C2" -ge 1 ] && echo 1 || echo 0) "400-tablet-editor.png, 401-tablet-tree.png, 402-tablet-palette.png, 403-tablet-split.png, 404-tablet-settings.png"
resm R15TAB-LAYOUT "tablet width: the editor keeps most of the width beside a docked panel, menu bar and tab strip unclipped, palette and settings readable" 1 "400-tablet-editor.png, 401-tablet-tree.png, 402-tablet-palette.png, 403-tablet-split.png, 404-tablet-settings.png (REQUIRED)"

# ---- split-screen-like short window -------------------------------------------------------
adb shell wm size 1080x1100 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
adb shell am force-stop $PKG; sleep 1
geo split-like
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; dismiss_anr anr2
openf || { safopen; openf; }
sleep 2; shot 410-short-editor; C4=$(stcount s410); L3=$(lastlay); layres short-editor
want_open; sleep 2; shot 411-short-tree; C5=$(stcount s411); layres short-tree
cshift p; sleep 2; shot 412-short-palette; key esc; sleep 1
# the palette's Esc can leave the keyboard up; BACK with the IME up only closes the IME (with it down it would
# leave the app), so only press it when the app's own line says the editor is squeezed
if lastlay | grep -q 'squeeze=1'; then adb shell input keyevent 4; sleep 2; fi
layres short-before-split
splitkey; shot 413-short-split; C6=$(stcount s413); L4=$(lastlay); layres short-split
# QA 2026-12-04: 413 was shot with the floating tree closed, so the stacked split could not be judged with the
# panel on screen. One more frame of the same stacked split with the tree open.
want_open; sleep 2; shot 414-short-split-tree; C6b=$(stcount s414); L4t=$(lastlay); layres short-split-tree
splitkey; sleep 1; L4b=$(lastlay); layres short-split-off
res R15SHORT-LINE "split-screen 411x371dp (the layout line is authoritative): the layout line reports the short window (short=1) and two chrome rows (chrome=2), so the visible groups are whole and the row marks that more exist (the full line is printed in the evidence column); a missing line is a FAIL" $(echo "$L3" | grep -q 'short=1' && echo "$L3" | grep -q 'chrome=2' && echo 1 || echo 0) "layout line: ${L3:-MISSING}; 410-short-editor.png"
res R15SHORT-SPLIT "split-screen 411x371dp (the layout line is authoritative): Ctrl+backslash stacks the panes (layout line split=stack, the window is under 600dp, then split=none when pressed again) and the focused pane keeps its status bar (nodes $C6); a missing line is a FAIL" $(echo "$L4" | grep -q 'split=stack' && echo "$L4b" | grep -q 'split=none' && [ "$C6" -ge 1 ] && echo 1 || echo 0) "on: ${L4:-MISSING} / off: ${L4b:-MISSING}; 413-short-split.png, 414-short-split-tree.png (the same stacked split with the floating tree open)"
res R15SHORT-ALIVE "split-screen: app alive, editor status bar drawn (editor $C4, tree $C5, split $C6)" $([ "$C4" -ge 1 ] && [ "$C5" -ge 1 ] && echo 1 || echo 0) "410-short-editor.png, 411-short-tree.png, 412-short-palette.png, 413-short-split.png"
resm R15SHORT-LAYOUT "short window: menu bar and tab strip readable without eating the editor, palette and the floating tree usable, nothing clipped off the bottom. chrome= in the layout line describes the NON-squeezed layout: with the IME up the tab strip is skipped and the menu row carries the document name inline, so the one visible chrome row in 413-short-split.png is not a lost row" 1 "410-short-editor.png, 411-short-tree.png, 412-short-palette.png, 413-short-split.png (REQUIRED)"

# ---- one-row chrome: 914x411dp landscape --------------------------------------------------
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 4
adb shell am force-stop $PKG; sleep 1
geo landscape-914x411
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; dismiss_anr anr3
openf || { safopen; openf; }
# The sidebar must be CLOSED here: docked at 914dp it takes 914*0.28 = 255dp, the editor column drops to 613dp and
# the row overflows by design, which would hide the very band this frame exists to catch. Closed, the cap is
# 632dp against about 507dp of groups, so the row fits and the tab strip follows Remote.
want_close; sleep 2
L5=$(lastlay); M1=$(lastmenu); shot 430-land-row; layres landscape; echo "menu row landscape (sidebar closed): $M1" >> "$OUT/results.md"
CW=$(echo "$M1" | grep -o 'content=[0-9]*' | cut -d= -f2); WW=$(echo "$M1" | grep -o ' w=[0-9]*' | cut -d= -f2 | tr -d ' w=')
# A cold start can read the line before the groups are positioned, which would leave content empty or 0. That is
# not a layout failure, so read it once more after the groups have had time to lay out.
if [ -z "$CW" ] || [ "$CW" = 0 ]; then
  sleep 2; M1=$(lastmenu); echo "menu row landscape, second read: $M1" >> "$OUT/results.md"
  CW=$(echo "$M1" | grep -o 'content=[0-9]*' | cut -d= -f2); WW=$(echo "$M1" | grep -o ' w=[0-9]*' | cut -d= -f2 | tr -d ' w='); RW=$(echo "$M1" | grep -o 'row=[0-9]*' | cut -d= -f2)
fi
# content is the eleven groups' own width (each group's x + width inside the row), so w == content means the row
# wrapped its content and w > content means it filled the cap. row= is the scrollable node's own width, which a
# scroll container always reports as min(content, cap): diagnosis only, never the thing to compare.
# w is the row's measured width and content the groups' own width. A wrapping row keeps them within a few dp of
# each other (1350 against 1329 px on 47281401931); code that fills the cap reads w about 125dp larger, which is
# what this row separates. A 40px tolerance covers the measurement detail without weakening that gap.
DIFF=$(( ${WW:-0} - ${CW:-0} ))
res R15MENU-LAND-ROW "landscape 914x411dp with the sidebar closed: one chrome row (chrome=1), all eleven groups fit so the row does not scroll (menu-row overflow=0), and the row wrapped its content: content $CW (the groups' real width) against w $WW, a gap of $DIFF px inside 0..40; code that fills the cap reads w about 125dp larger. A missing line is a FAIL" $(echo "$L5" | grep -q 'chrome=1' && echo "$M1" | grep -q 'overflow=0' && [ -n "$WW" ] && [ -n "$CW" ] && [ "$CW" -ge 400 ] && [ "$DIFF" -ge 0 ] && [ "$DIFF" -le 40 ] && echo 1 || echo 0) "layout: ${L5:-MISSING} / menu: ${M1:-MISSING}; 430-land-row.png"
resm R15MENU-LAND-VIS "landscape 914x411dp with the sidebar closed: the tab strip starts straight after the last group (Remote) with no empty band, menu groups whole. With the tree docked at this width the row overflows by design and the right-edge chevron is the correct mark, which is what 401-tablet-tree and the portrait rows cover" 1 "430-land-row.png (REQUIRED)"

# ---- back to the runner's own geometry -----------------------------------------------------
adb shell wm size reset >/dev/null 2>&1; adb shell wm density reset >/dev/null 2>&1; sleep 4
geo reset
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
shot 420-reset; C7=$(stcount s420); layres reset
res R15TAB-RESTORE "after wm size/density reset the app still draws the editor (status nodes $C7) and is alive" $([ "$C7" -ge 1 ] && echo 1 || echo 0) "420-reset.png"
# portrait at the runner's own 411x866dp: eleven groups do not fit in the row, so the row scrolls and must say so
openf || { safopen; openf; }
sleep 2; M2=$(lastmenu); shot 440-portrait-menu
alt f; sleep 1
for i in $(seq 1 10); do adb shell input keyevent 22; sleep 0.4; done
sleep 1; MO=$(lastmopen); shot 441-portrait-remote
echo "menu row portrait: $M2" >> "$OUT/results.md"; echo "menu row open: $MO" >> "$OUT/results.md"
OFF=$(echo "$MO" | grep -o 'off=[0-9]*' | cut -d= -f2)
res R15MENU-411-OVERFLOW "411dp portrait: the menu row reports overflow=1 (eleven groups, about 365dp of row) and Alt+F then ten Right presses brings the last group on screen (menu-row-open group=Remote, off=${OFF:-none}); a missing line is a FAIL" $(echo "$M2" | grep -q 'overflow=1' && echo "$MO" | grep -q 'group=Remote' && [ "${OFF:-0}" -gt 0 ] && echo 1 || echo 0) "menu: ${M2:-MISSING} / open: ${MO:-MISSING}; 440-portrait-menu.png, 441-portrait-remote.png"
resm R15MENU-411-VIS "411dp portrait: the right-edge chevron is visible with no menu open - the chevron is the signal, the fade behind it is only a soft hint and is close to invisible on the bar colour - and Remote is fully on screen after the cycling" 1 "440-portrait-menu.png, 441-portrait-remote.png (REQUIRED)"
key esc

# The evidence comes out of the capture too: a ring-buffer dump taken here can have already lost the crash it is
# meant to show, which is the same rotation that made the dock row read an empty buffer.
grep -E ' KeyPort | AndroidRuntime' "$OUT/logcat-full.txt" > "$OUT/logcat-keyport.txt" 2>/dev/null || true
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
TOT=$(grep -E '^\| [A-Z]' "$OUT/results.md" | grep -vc '^| Step |'); PS=$(grep -c '| PASS |' "$OUT/results.md"); MN=$(grep -c '| MANUAL |' "$OUT/results.md"); FL=$(grep -c '| FAIL |' "$OUT/results.md")
echo "tablet_rows: $TOT rows, $PS PASS / $MN MANUAL / $FL FAIL"
[ "$FL" = 0 ]
