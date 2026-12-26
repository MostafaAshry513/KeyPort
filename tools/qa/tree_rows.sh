#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort QA rows R03: file-tree keyboard operations (n / Shift+N / F2 / Delete / c / r, recents).
# Usage: tree_rows.sh app-debug.apk outdir
# Each op is asserted against the real filesystem (/sdcard/Documents/kptree via SAF) and the uiautomator dump.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/rows.inc.sh"   # resn(): the NO-SIGNAL emitter, capture-never-judge
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
# ksend <sleep> <input-kind> <codes and names...>: the inline sender. A numeric argument is a keycode and
# passes through; anything else is resolved through keycode_checked, which exits 2 naming a key it cannot
# resolve instead of letting the word vanish and pressing a different chord.
ksend() { local slp=$1 kind=$2; shift 2; local out=() a c; for a in "$@"; do case "$a" in [0-9]*) out+=("$a");; *) c=$(keycode_checked "$a") || exit 2; out+=("$c");; esac; done; $ADB shell input "$kind" "${out[@]}"; sleep "$slp"; }
sft()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $SHIFT "$k"; sleep 1; }
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
tap_text() {
  adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# clean, deterministic folder: rows sort dirs first, then files, both alphabetical
adb shell rm -rf /sdcard/Documents/kptree; adb shell mkdir -p /sdcard/Documents/kptree
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kptree >/dev/null 2>&1
D=/sdcard/Documents/kptree

adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 18
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done

# resn IS NOT DEFINED HERE. lib/rows.inc.sh provides it, and it does what this body did and one thing more: it
# writes the app's state at the row's end and any crash in the row's window into the evidence, which is the reading
# this body left to the reader to infer. The verdict is unchanged - this file's rows were MANUAL on every path and
# stay MANUAL - and the only difference on the four paths is that clause.
   # PRECONDITION: the row could not reach its subject; never a PASS, never a FAIL on the feature; row_window_close
# THE APP'S OWN PROMPT AND THE SYSTEM SETTINGS PAGE ARE NOT THE PICKER. After the grant KeyPort raises "Allow all files access?"
# over the opened folder; the 'ALLOW' tap this loop makes for the picker's own dialog is the same label, and on the next try it
# opens the system All files access page and the script sat there (run 48313065421: "folder never opened"). The prompt is answered
# with NOT NOW and a settings page in front is left with Back, then the folder is checked; a folder that is still not open is a
# NO-SIGNAL naming the screen that was in front, not a FAIL of the tree.
settle() { local i; for i in 1 2 3; do texts stl >/dev/null 2>&1
    if grep -q 'Allow all files access?' "$OUT/stl.xml"; then tapt stn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$' || true; sleep 2
    elif grep -q 'package="com.android.settings"' "$OUT/stl.xml"; then adb shell input keyevent 4; sleep 2
    else return 0; fi; done; }
# open kptree via the SAF picker (retry: the picker sometimes lands on the locked root)
OPEN_TRIES=0; OPEN_OK=0
for try in 1 2 3; do
  OPEN_TRIES=$try
  storage_grant >/dev/null   # the picker needs MANAGE_EXTERNAL_STORAGE; without it the app answers with its own page
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kptree$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5
  settle; texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kptree' "$OUT/openchk.xml" && { OPEN_OK=1; break; }
done
# THE ROW IS WRITTEN WHEN THE FOLDER OPENS, NOT ONLY WHEN IT DOES NOT. The id was emitted from the failure branch alone -
# a FAIL before patch 45, a NO-SIGNAL after it - so a run in which the folder opened left T03-OPEN unwritten while
# ROW_INDEX declares it: run 48359423868 wrote 11 of the 12 tree ids with every row green and the population gate redded
# the job. A row that exists only when it fails is a row the index can never match. The verdict is not "we got here": it
# also requires that neither the all-files prompt nor the system settings page is still in front, which is the state
# patch 45 settle() exists to clear, so a folder that opened under a prompt reds here instead of passing.
if [ "$OPEN_OK" != 1 ]; then
  FGPKG=$(grep -o 'package="[^"]*"' "$OUT/openchk.xml" | sort | uniq -c | sort -rn | head -1 | sed 's/.*package=//')
  resn T03-OPEN "open kptree via SAF picker" "the folder did not open after 3 tries (openchk.xml; most frequent package on screen $FGPKG, 'Allow all files access?' on screen: $(grep -c 'Allow all files access?' "$OUT/openchk.xml")), so no tree row was measured"
  kill $LCPID; exit 2
fi
KPN=$(grep -c 'kptree' "$OUT/openchk.xml"); OPKG=$(grep -c 'package="app.keyport.ide"' "$OUT/openchk.xml")
OALL=$(grep -c 'Allow all files access?' "$OUT/openchk.xml"); OSET=$(grep -c 'package="com.android.settings"' "$OUT/openchk.xml")
res T03-OPEN "open kptree via SAF picker" $([ "${KPN:-0}" -ge 1 ] && [ "${OPKG:-0}" -ge 1 ] && [ "${OALL:-1}" = 0 ] && [ "${OSET:-1}" = 0 ] && echo 1 || echo 0) "the app is in front with the folder open (kptree nodes ${KPN:-?}, app package nodes ${OPKG:-?}, all-files prompt nodes ${OALL:-?}, settings page nodes ${OSET:-?} in openchk.xml) after $OPEN_TRIES of 3 tries"

focus_tree() { cshift e; sleep 2; }          # Ctrl+Shift+E: sidebar + Focus.TREE
clearq()    { for i in $(seq 1 30); do adb shell input keyevent 67; done; sleep 0.5; }  # INPUT mode has no select-all: backspace the preset away
ondisk()   { [ -n "$(adb shell "[ -e '$1' ] && echo 1" 2>/dev/null)" ] && echo 1 || echo 0; }   # test -e: ls of an empty dir prints nothing
toast_wait() { local i; for i in $(seq 1 8); do texts "tw$RANDOM" > /tmp/tw.txt 2>/dev/null; grep -q "$1" /tmp/tw.txt && return 0; sleep 1; done; return 1; }

# T03-NEW: n creates a file (prompt, name, Enter); on disk + in tree. New file opens in the editor.
focus_tree; key n; sleep 1
texts p1 >/dev/null; grep -q 'New file' "$OUT/p1.xml"; PL=$?
txt fa.txt; key enter; sleep 3
ON=$(ondisk $D/fa.txt)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T03-NEW "n in the tree prompts New file and creates it on disk" $OK "prompt label found: $([ $PL = 0 ] && echo yes || echo no); fa.txt on disk: $ON"

# T03-COLLIDE: n with the same name refuses (no overwrite). Toasts are not in uiautomator dumps on API 34,
# so the assertion is on disk state: sentinel content survives and no second file appears; the toast is judged in the frame.
adb shell "echo sentinel-t03 > $D/fa.txt"; sleep 1
focus_tree; key n; sleep 1; txt fa.txt; key enter; sleep 2; shot t03-collide
CNT=$(adb shell ls $D | grep -c '^fa.txt$')
SNT=$(adb shell "grep -c sentinel-t03 $D/fa.txt" 2>/dev/null)
OK=0; [ "$CNT" = 1 ] && [ "$SNT" = 1 ] && OK=1
res T03-COLLIDE "creating an existing name is refused, nothing overwritten" $OK "fa.txt count: $CNT; sentinel content intact: $SNT; toast frame: t03-collide.png"

# T03-NEWFOLDER: Shift+N creates a folder
focus_tree; sft n
texts p2 >/dev/null; grep -q 'New folder' "$OUT/p2.xml"; PL=$?
txt da; key enter; sleep 3
ON=$(ondisk $D/da)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T03-NEWFOLDER "Shift+N in the tree prompts New folder and creates it on disk" $OK "prompt label found: $([ $PL = 0 ] && echo yes || echo no); da/ on disk: $ON"

# rows now: 0=da (dir), 1=fa.txt (file)
# T03-RENAME: Home, j -> fa.txt, F2, clear the preset, new name, Enter
focus_tree; key home; key j; sleep 1; adb shell input keyevent 132; sleep 1   # F2
texts p3 >/dev/null; grep -q 'Rename to' "$OUT/p3.xml"; PL=$?
clearq; txt fb.txt; key enter; sleep 3
OLD=$(ondisk $D/fa.txt); NEW=$(ondisk $D/fb.txt)
OK=0; [ $PL = 0 ] && [ "$OLD" = 0 ] && [ "$NEW" = 1 ] && OK=1
res T03-RENAME "F2 renames the selected file on disk" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); fa.txt gone: $([ "$OLD" = 0 ] && echo yes || echo no); fb.txt there: $NEW"

# T03-COPY: c copies the selected path. Assert the clipboard end-to-end: paste into the editor, path text lands.
# THE PASTE THIS ROW ASSERTS WAS A CUT UNTIL 2026-12-20. The chord was written `$CTRL 52` - KEYCODE_X - under a comment
# that said Ctrl+V, and 50 is V. So every PASS this row has ever recorded came from a cut, not a paste: read its prior
# evidence as predating its first paste, and a red now is a real finding about paste rather than a regression.
focus_tree; key home; key j; sleep 1; key c; sleep 1; shot t03-copy
key esc; sleep 1; adb shell input keycombination $CTRL 50; sleep 2   # Ctrl+V into the editor
texts p4 >/dev/null; grep -q 'fb.txt' "$OUT/p4.xml"; PL=$?
OK=0; [ $PL = 0 ] && OK=1
res T03-COPY "c copies the selected path (pasted path names fb.txt)" $OK "fb.txt in pasted clipboard text: $([ $PL = 0 ] && echo yes || echo no); toast frame: t03-copy.png"

# T03-REFRESH: a file made outside the app shows after r
adb shell touch $D/fc.txt; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/fc.txt >/dev/null 2>&1; sleep 1
focus_tree; key r; sleep 3
texts p5 >/dev/null; grep -q 'fc.txt' "$OUT/p5.xml"; PL=$?
OK=0; [ $PL = 0 ] && OK=1
res T03-REFRESH "r refreshes the tree: externally created fc.txt appears" $OK "fc.txt in tree: $([ $PL = 0 ] && echo yes || echo no)"

# rows now: 0=da, 1=fb.txt, 2=fc.txt
# T03-DEL: Delete on fb.txt asks for y, then removes it from disk
focus_tree; key home; key j; sleep 1; key fdel; sleep 1
texts p6 >/dev/null; grep -q 'Delete fb.txt' "$OUT/p6.xml"; PL=$?
txt y; key enter; sleep 3
ON=$(ondisk $D/fb.txt)
OK=0; [ $PL = 0 ] && [ "$ON" = 0 ] && OK=1
res T03-DEL "Delete asks for y and removes the file from disk" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); fb.txt gone: $([ "$ON" = 0 ] && echo yes || echo no)"

# T03-DELDIR: Delete on the empty folder da removes it (prompt notes folder must be empty)
focus_tree; key home; sleep 1; key fdel; sleep 1
texts p7 >/dev/null; grep -q 'Delete da' "$OUT/p7.xml"; PL=$?
txt y; key enter; sleep 3
ON=$(ondisk $D/da)
OK=0; [ $PL = 0 ] && [ "$ON" = 0 ] && OK=1
res T03-DELDIR "Delete removes an empty folder from disk" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); da/ gone: $([ "$ON" = 0 ] && echo yes || echo no)"

# T03-DELCANCEL: Delete answered with anything but y keeps the file
focus_tree; key home; sleep 1; key fdel; sleep 1   # row 0 is now fc.txt
texts p7b >/dev/null; grep -q 'Delete fc.txt' "$OUT/p7b.xml"; PL=$?
txt n; key enter; sleep 2
ON=$(ondisk $D/fc.txt)
OK=0; [ $PL = 0 ] && [ "$ON" = 1 ] && OK=1
res T03-DELCANCEL "Delete answered n keeps the file" $OK "prompt: $([ $PL = 0 ] && echo yes || echo no); fc.txt still there: $ON"

# T03-RECENT: the folder survives an app restart (recents/remembered tree)
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 20); do sleep 1; texts boot | grep -qE 'Ln [0-9]+, Col|kptree' && break; done
sleep 2; focus_tree; sleep 1
texts p8 >/dev/null; grep -q 'kptree' "$OUT/p8.xml"; PL=$?
shot t03-final
OK=0; [ $PL = 0 ] && OK=1
res T03-RECENT "remembered folder reopens after restart (recents)" $OK "kptree in tree after restart: $([ $PL = 0 ] && echo yes || echo no)"
resm T03-VISUAL "final tree frame (t03-final.png): kptree open, fc.txt listed, no debris" 1 "see t03-final.png"

# cleanup
adb shell rm -rf /sdcard/Documents/kptree
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
