#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort QA rows R03: the clauses about the TAB, which the disk rows cannot see.
# Usage: r03_tab_rows.sh app-debug.apk outdir
#
# tree_rows.sh already asserts the tree operations against the filesystem: fa.txt gone, fb.txt there, da/ gone.
# Every one of those rows passes a build that renames the file on disk and leaves the open tab showing the old
# name, or that closes the tab of a file it just deleted without a word. Those are the states the user keeps
# typing into, and they are what these four rows assert. Nothing here duplicates tree_rows.sh.
#
#   R03-TABRENAME  F2 on an open file: the tab shows the new name, the old name is nowhere, and the tab is
#                  still there afterwards (counted against the tree row, so a rename that closed the tab fails).
#   R03-EXPAND     r refreshes the tree without collapsing the folder that was expanded.
#   R03-DELOPEN    Delete on an open file: the tab survives and the editor still has a caret.
#   R03-DELOPEN-SAY  The app says so: the toast is not in the accessibility tree, but the same sentence is the
#                  editor's status line and that is, so the row asserts the sentence. The frame stays as the thing
#                  a person reads off the screen.
#
# Each row's precondition is asserted, not assumed: the rename prompt must name the selected file, the folder's
# child must be visible before the refresh, and the delete prompt must name the file. A wrong selection
# therefore reads as a named precondition in the evidence, not as a mystery red.
#
# There is no mutation build for these: tools/qa/mutations/ has nothing that makes tree ops no-ops. The
# precondition is the control - the same row on a build that does nothing leaves the tab stale (TABRENAME) or
# the child missing (EXPAND) and goes red.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-r03-out}; PKG=app.keyport.ide
C="$(cd "$(dirname "$0")" && pwd)/r03_tab_assert.py"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing: a row cannot stand on a file this run never wrote
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
alive() { adb shell pidof $PKG >/dev/null; }

# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resm() { local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. Same rule as res() above: a MANUAL row citing a file this run never
  # wrote is a promise about an artifact nothing opened, so it abstains instead and keeps its own measurement in the cell.
  if ! row_evidence_missing "$4"; then
    local measured=MANUAL
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# res wants the string 1 for PASS. A verdict helper's exit status is 0 for ok, so handing $? to res marks every
# passing row FAIL and every failing row PASS: on 2026-12-07 all three R03 rows read inverted, R03-TABRENAME and
# R03-EXPAND showing every printed fact satisfied with FAIL beside them. One conversion, named, used by all three.
okflag() { [ "$1" = 0 ] && echo 1 || echo 0; }
# The positive control for that conversion, run before any row: if okflag ever inverts, this script dies here
# instead of writing three rows that read as honest failures. Nothing below can run past a wrong conversion.
[ "$(okflag 0)" = 1 ] && [ "$(okflag 1)" = 0 ] || {
  echo "R03 verdict conversion is inverted: okflag 0 -> '$(okflag 0)', okflag 1 -> '$(okflag 1)'"; exit 3; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  fi
  # A ROW CANNOT STAND ON A FILE THIS RUN NEVER WROTE. The evidence cell is a literal this script writes, so without this
  # the verdict below is a promise about a file nothing opened: measured on this tree, a local writer of this shape wrote
  # PASS for a row citing gone.xml, gone.raw and gone.txt with none of the three on disk. The shared writer has applied
  # this rule since 2026-12-13; this copy did not, which is the whole of the defect.
  if ! row_evidence_missing "$4"; then
    local measured=$r; [ "$r" = PASS ] && measured="PASS (a row cannot stand on a file that does not exist)"
    r=NO-SIGNAL; set -- "$1" "$2" 0 "$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; the row's own measurement said ${measured}. Not a product finding, so this is NO-SIGNAL.]"
  fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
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
focus_tree() { cshift e; sleep 2; }        # Ctrl+Shift+E: sidebar + Focus.TREE
# HOME is the app's "first tree row" only while the app is the focused window: with anything else in front it goes to
# the system and brings the launcher up, which is what run 47875037394 measured - R03-DELOPEN's dump found
# mCurrentFocus=NexusLauncherActivity and the prompt was never up. So the app is put in front and verified before the
# key, and verified again after it, and the focused window is recorded as the row's evidence.
# The first `mCurrentFocus=` line in dumpsys window is not the app's: run 47876681026 read the launcher there while
# TABRENAME and EXPAND in the same run were passing against the app's own tree. So the test is membership - does any
# focus line name the package - and the evidence prints the app's line when there is one.
fgwin()  { adb shell dumpsys window 2>/dev/null | grep 'mCurrentFocus=' | grep "$PKG" | tail -1 \
             || adb shell dumpsys window 2>/dev/null | grep 'mCurrentFocus=' | tail -1; }
fgalive() { adb shell dumpsys window 2>/dev/null | grep -q "mCurrentFocus=.*$PKG"; }
fgapp()  { local i w
  for i in 1 2 3 4 5; do
    if fgalive; then printf '%s' "$(fgwin)"; return 0; fi
    adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 2
  done
  printf '%s' "$(fgwin)"; return 1; }
tree_home() { fgapp >/dev/null || true; key home; sleep 1; fgapp >/dev/null || true; }
clearq()    { for i in $(seq 1 30); do adb shell input keyevent 67; done; sleep 0.5; }
ondisk()   { [ -n "$(adb shell "[ -e '$1' ] && echo 1" 2>/dev/null)" ] && echo 1 || echo 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0

# fixture: one folder with one child, and one file at the root. Rows sort dirs first, then files alphabetically,
# so the selection arithmetic below is fixed by this list and every step still asserts the name it selected.
adb shell rm -rf /sdcard/Documents/kptree; adb shell mkdir -p /sdcard/Documents/kptree/da
adb shell "echo sub > /sdcard/Documents/kptree/da/sub.txt"; adb shell "echo root > /sdcard/Documents/kptree/fa.txt"
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kptree >/dev/null 2>&1
D=/sdcard/Documents/kptree

adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 18
for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done
# The all-files prompt on a fresh install can land the runner in Settings' "All files access" page, where Ctrl+Shift+O
# does nothing and the picker never opens. The first device run of this row failed exactly there: every dump it took
# was package="com.android.settings" showing "Allow access to manage all files". Dismiss the prompt, and if Settings is
# in front, come back to the app, before the picker steps. The rows and their expects are unchanged.
for i in 1 2 3; do
  texts af >/dev/null 2>&1
  if grep -q 'Allow all files access?' "$OUT/af.xml"; then tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; fi
  texts fg >/dev/null 2>&1
  if grep -q 'package="com.android.settings"' "$OUT/fg.xml"; then adb shell input keyevent 4; sleep 2; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; fi
done
texts fgchk >/dev/null 2>&1
FGCHK=$(grep -o 'package="[^"]*"' "$OUT/fgchk.xml" 2>/dev/null | sort -u | tr '\n' ' ')
# Opening a folder asks for all-files access, and on a fresh install that request lands on Settings' "All files access"
# page instead of the picker: run 47853860214 had the app in front before the chord and every picker dump after it was
# package="com.android.settings". The permission is granted here, as setup, so the row measures the folder flow rather
# than the permission prompt. The rows and their expects are unchanged.
# AF-FIRSTOPEN: the flow a new user actually meets, before any permission is granted. Fresh install, no all-files access,
# press open folder: the app must either open the picker or say something that names all-files access and why it needs
# it. A bare jump to Settings is a red - the person is dropped into a system screen with no explanation from the app.
# Measured on run 47853860214: every picker dump after the chord was com.android.settings showing "Allow access to
# manage all files", with nothing from the app in between.
adb shell am force-stop $PKG; adb shell pm clear $PKG >/dev/null; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 18
for i in 1 2 3; do tapt anr2 'Wait|Close app|OK' || break; sleep 2; done
cshift o; sleep 8
texts fo1 >/dev/null 2>&1
FO1=$(grep -o 'package="[^"]*"' "$OUT/fo1.xml" 2>/dev/null | sort -u | tr '\n' ' ')
FO1T=$(grep -o 'text="[^"]*"' "$OUT/fo1.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -v '^$' | head -6 | tr '\n' ' ' | tr '|' '/')
FO1OK=0; FO1WHY="foreground ${FO1:-nothing}"
case "$FO1" in
  *app.keyport.ide*)
    if printf '%s' "$FO1T" | grep -qi 'all files\|files access\|storage'; then FO1OK=1; FO1WHY="the app names all-files access itself: $FO1T"
    else FO1WHY="the app is in front but its text does not name all-files access: $FO1T"; fi ;;
  *documentsui*) FO1OK=1; FO1WHY="the picker opened with no permission granted: $FO1" ;;
  *com.android.settings*) FO1WHY="a bare jump to Settings with nothing from the app: $FO1T" ;;
esac
res AF-FIRSTOPEN "opening a folder on a fresh install with no all-files access opens the picker or the app explains the permission (${FO1WHY})" $FO1OK "fo1.xml; foreground ${FO1:-none}"

# AF-FIRSTOPEN-EXPLAIN: the half the chord alone cannot show. The picker is open from the row above; pick the folder
# with no grant, and the app must explain in its own words before it offers the step. A dialog with the wrong words
# is as much a failure as a missing one, so the sentence's four claims and both buttons are asserted, not the fact
# that a dialog exists. And a START line's uid decides who opened Settings - the app or the script - which is the
# check that both "folder never opened" and "a bare jump to Settings" needed and did not have.
# `dumpsys package <pkg> | grep userId=` came back empty on the device in run 47876681026, and the count below then
# grepped for "from uid none" and reported 0 - a zero that measured nothing. Two sources, and if both miss, the row
# says so instead of counting against a uid it never had.
UID_APP=$(adb shell cmd package list packages -U $PKG 2>/dev/null | sed -n 's/.*uid:\([0-9]*\).*/\1/p' | head -1)
[ -n "$UID_APP" ] || UID_APP=$(adb shell dumpsys package $PKG 2>/dev/null | grep -m1 -o 'userId=[0-9]*' | cut -d= -f2)
MARK=$(wc -l < "$OUT/logcat-full.txt")
FO2OK=0
for _fo in 1 2 3; do
  tapt fo1a '^Documents$'; sleep 2; tapt fo1b '^kptree$'; sleep 2; tapt fo1c 'USE THIS FOLDER|Use this folder'; sleep 3
  tapt fo1d '^ALLOW$|^Allow$'; sleep 4
  texts fo2 >/dev/null 2>&1
  grep -q 'Allow all files access' "$OUT/fo2.xml" && break
  cshift o; sleep 6
done
FO2=$(grep -o 'package="[^"]*"' "$OUT/fo2.xml" 2>/dev/null | sort -u | tr '\n' ' ')
FO2L=$(grep -o 'text="[^"]*"' "$OUT/fo2.xml" 2>/dev/null | sed 's/text="//;s/"$//' | grep -v '^$')
FO2T=$(printf '%s' "$FO2L" | tr '\n' ' ' | tr '|' '/')
SAY=0
printf '%s' "$FO2L" | grep -qi 'all files access' && SAY=$((SAY+1))
printf '%s' "$FO2L" | grep -qi 'read and write' && SAY=$((SAY+1))
printf '%s' "$FO2L" | grep -qi 'Android/data' && SAY=$((SAY+1))
printf '%s' "$FO2L" | grep -qi 'keeps working in the folder' && SAY=$((SAY+1))
B1=0; B2=0
# The dump on run 47880406874 read `NOT NOW ALLOW`: the two labels are the app's, rendered uppercase by the platform
# button style. The assertion is on those two labels, so it is case-insensitive rather than pinned to one rendering.
printf '%s\n' "$FO2L" | grep -qix 'Allow' && B1=1
printf '%s\n' "$FO2L" | grep -qix 'Not now' && B2=1
if [ -n "$UID_APP" ]; then
  SETJ=$(tail -n +$((MARK+1)) "$OUT/logcat-full.txt" | grep 'START u0' | grep 'cmp=com.android.settings' | grep -c "from uid $UID_APP")
else
  SETJ=unknown
fi
FO2WHY="foreground ${FO2:-nothing}; dialog phrases ${SAY}/4; Allow ${B1}; Not now ${B2}; Settings START lines from the app's uid ${UID_APP:-unknown} since the folder was picked: ${SETJ}"
case "$FO2" in
  *app.keyport.ide*) [ "$SAY" = 4 ] && [ "$B1" = 1 ] && [ "$B2" = 1 ] && [ "$SETJ" = 0 ] && FO2OK=1
    [ "$FO2OK" = 1 ] || FO2WHY="$FO2WHY; text: ${FO2T}" ;;
  *com.android.settings*) FO2WHY="a bare jump to Settings with nothing from the app: ${FO2T}" ;;
  *) FO2WHY="$FO2WHY; text: ${FO2T}" ;;
esac
res AF-FIRSTOPEN-EXPLAIN "a folder picked with no all-files access gets the app's own explanation and both of its buttons, with no Settings jump it did not explain (${FO2WHY})" $FO2OK "fo2.xml; foreground ${FO2:-none}"
adb shell input keyevent 4 >/dev/null 2>&1; sleep 2
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6

adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1
adb shell pm grant $PKG android.permission.READ_EXTERNAL_STORAGE >/dev/null 2>&1

for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done
  tapt a '^Documents$'; sleep 2; tapt b '^kptree$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2
  tapt d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'kptree' "$OUT/openchk.xml" && break
done
grep -q 'kptree' "$OUT/openchk.xml" || { echo "| R03-OPEN | open kptree via SAF picker | FAIL | folder never opened; foreground before the picker steps: ${FGCHK:-no dump}" >> "$OUT/results.md"; kill $LCPID; exit 1; }

# ===== R03-TABRENAME: F2 on an open file updates the tab =====
FG1=$(fgapp); focus_tree; tree_home; key j; sleep 1                 # rows: 0 da (dir), 1 fa.txt
key enter; sleep 3                                   # open it: a tab named fa.txt exists now
texts tab-before > "$OUT/tab-before.txt"; shot tab-before
focus_tree; tree_home; key j; sleep 1
adb shell input keyevent 132; sleep 1                # F2
texts p-ren >/dev/null
grep -q 'Rename to' "$OUT/p-ren.xml" && grep -q 'fa\.txt' "$OUT/p-ren.xml"; PR=$?
clearq; txt fb.txt; key enter; sleep 4
texts tab-after > "$OUT/tab-after.txt"; shot tab-after
OUTV=$(python3 "$C" rename "$OUT/tab-before.txt" "$OUT/tab-after.txt" fa.txt fb.txt kptree 2>&1); V=$?
OK=$(okflag "$V"); [ "$PR" = 0 ] || OK=0
res R03-TABRENAME "renaming an open file updates its tab: the old name is gone from the screen and the tab is still there" "$OK" \
  "prompt named fa.txt: $([ $PR = 0 ] && echo yes || echo no); $OUTV"

# ===== R03-EXPAND: r refreshes without collapsing what was expanded =====
FG2=$(fgapp); focus_tree; tree_home; sleep 1                        # row 0 = da
adb shell input keyevent 22; sleep 2                 # Right: expand
texts exp-before > "$OUT/exp-before.txt"; shot exp-before
adb shell touch $D/fd2.txt; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/fd2.txt >/dev/null 2>&1; sleep 1
focus_tree; key r; sleep 3
texts exp-after > "$OUT/exp-after.txt"; shot exp-after
OUTV=$(python3 "$C" expand "$OUT/exp-before.txt" "$OUT/exp-after.txt" sub.txt fd2.txt 2>&1); OK=$(okflag "$?")
res R03-EXPAND "r refreshes the tree without collapsing the folder that was expanded" "$OK" "$OUTV"

# ===== R03-DELOPEN: deleting an open file keeps its tab and says so =====
FG3=$(fgapp); focus_tree; tree_home; sleep 1
# The file is put on disk by the fixture, not by the app's "new file": on run 47882539770 the app created fd.txt under
# whatever the tree selection happened to be (row 1, the folder `da`), so the row's disk check looked in the root and
# found nothing while the tab and the tree both showed fd.txt. The row is about deleting an open file, so the file
# exists first, the tree is refreshed, and it is opened by name through the app's own Ctrl+P quick open.
adb shell "echo root > $D/fd.txt"
BEFORE=$(ondisk $D/fd.txt)                            # the delete below is only evidence if the file was there
key r; sleep 2                                        # refresh the tree so the new file is a row
ctrl p; sleep 2; txt fd.txt; sleep 2; key enter; sleep 4     # open it: a tab named fd.txt
texts del-before > "$OUT/del-before.txt"
focus_tree; tree_home; sleep 1
# The tree's rows are not fixed arithmetic: R03-EXPAND leaves `da` expanded, so what used to be 0 da / 1 fb.txt /
# 2 fd.txt was 0 kptree / 1 da / 2 sub.txt / 3 fb.txt / 4 fd.txt on run 47880406874, the row pressed fdel there and
# the app's own prompt read "Delete sub.txt? type y" - it deleted a file the row is not about. So the selection is
# walked until the prompt names the file this row is about, and no "y" is ever typed into a prompt naming another
# entry. The prompt is also a dialog window that one dump can miss, so each step dumps fresh, bounded.
PD=1
for _pd in 1 2 3 4 5 6 7 8; do
  key j; sleep 0.5
  key fdel; sleep 1
  texts p-del >/dev/null 2>&1
  grep -q 'Delete fd\.txt' "$OUT/p-del.xml" && { PD=0; break; }
  key esc; sleep 1
done
if [ "$PD" != 0 ]; then
  adb shell dumpsys window 2>/dev/null | grep -m2 -E 'mCurrentFocus|mFocusedApp' > "$OUT/p-del-focus.txt"
fi
txt y; key enter; sleep 4
texts del-after > "$OUT/del-after.txt"; shot del-after
OUTV=$(python3 "$C" delopen "$OUT/del-after.txt" fd.txt 2>&1); V=$?
GONE=$(ondisk $D/fd.txt)
OK=$(okflag "$V"); [ "$PD" = 0 ] || OK=0; [ "$GONE" = 0 ] || OK=0; [ "$BEFORE" = 1 ] || OK=0
res R03-DELOPEN "deleting an open file keeps its tab and the editor keeps its caret" "$OK" \
  "foreground at row start: ${FG3:-none}; file on disk before the delete: $([ "$BEFORE" = 1 ] && echo yes || echo no); prompt named fd.txt: $([ $PD = 0 ] && echo yes || echo no); focused window when it did not: $(tr '\n' ' ' < "$OUT/p-del-focus.txt" 2>/dev/null | cut -c1-160); file gone from disk: $([ "$GONE" = 0 ] && echo yes || echo no); $OUTV"
# The app's message was a manual row because a toast is not in the accessibility tree. The same sentence is also the
# editor's status line, and that IS in the tree: run 47884501547's del-after dump carried "Deleted. 1 open tab(s) keep
# their unsaved text; save as to keep them." So the row asserts the sentence itself and the frame stays as the thing a
# person reads off the screen. The verdict reds on the same run's tab-after.txt, which has the plain status line and no
# message, so it is a row that can fail.
SAYV=$(python3 "$C" delsay "$OUT/del-after.txt" 2>&1); SV=$?
res R03-DELOPEN-SAY "deleting an open file says the open tab keeps its unsaved text" "$(okflag "$SV")" "$SAYV; frame: del-after.png"

adb shell rm -rf /sdcard/Documents/kptree
kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"

# THE SCRIPT GATES ITSELF. It used to end on a cat, so it exited 0 whatever the rows said: three red rows and a run
# that measured nothing both read as a completed step, and only the workflow's count could notice - which cannot see
# WHY a row was not a PASS. FAIL exits 1; NO-SIGNAL, INVALID and PRECONDITION exit 2.
#
# TREE_NOOP=1 is the guard for tools/qa/mutations/tree-noop.patch. That patch inverts nothing - each of its hunks
# reds one row directly, and R03-DELOPEN-SAY follows R03-DELOPEN because a build that does not delete cannot say it
# did - so a guard was not needed to invert a verdict. It is needed for THIS tail: without
# it, a control leg that produced exactly the reds it exists to produce would exit 1 and fail the control job on its
# own success. Under the guard the leg passes only when all three rows went red and nothing passed, which is the
# whole claim of that mutation.
if [ "${TREE_NOOP:-0}" = 1 ]; then
  reds=$(grep -cE "^\| (R03-TABRENAME|R03-EXPAND|R03-DELOPEN|R03-DELOPEN-SAY) \|.*\| FAIL \|" "$OUT/results.md" || true)
  # The green count is the same four rows, not every PASS in the file: the AF rows above measure the all-files
  # permission flow, which this mutation does not touch, so they pass on this build by design. Counting them here
  # made the guard read "4 of four R03 rows went red and 2 row(s) still passed" on run 47887574141 - a guard that
  # named the right reds and then failed on rows it was never about.
  green=$(grep -cE "^\| (R03-TABRENAME|R03-EXPAND|R03-DELOPEN|R03-DELOPEN-SAY) \|.*\| PASS \|" "$OUT/results.md" || true)
  if [ "$reds" = 4 ] && [ "$green" = 0 ]; then
    echo "TREE_NOOP=1: all four R03 rows went red and none passed, which is what this leg asks for"; exit 0
  fi
  echo "QA CONTROL FAILED: $reds of the four R03 rows went red and $green of them still passed - a row that still"
  echo "passes on the tree-noop build cannot go red on the bug it claims to catch"
  grep "| PASS |" "$OUT/results.md" || true
  exit 1
fi
if grep -q "| FAIL |" "$OUT/results.md"; then
  echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1
fi
bad=0
if grep -q "NO-SIGNAL:" "$OUT/results.md"; then echo "QA NO-SIGNAL rows (the run measured nothing here):"; grep "NO-SIGNAL:" "$OUT/results.md"; bad=2; fi
if grep -q "| INVALID |" "$OUT/results.md"; then echo "QA INVALID rows (no screen was obtained, so these rows measured nothing):"; grep "| INVALID |" "$OUT/results.md"; bad=2; fi
if grep -q "| PRECONDITION |" "$OUT/results.md"; then echo "QA PRECONDITION rows (the row ran but its setup did not hold, so it measured nothing):"; grep "| PRECONDITION |" "$OUT/results.md"; bad=2; fi
[ "$bad" = 0 ] || exit 2
if ! grep -q "| PASS |" "$OUT/results.md"; then echo "QA INVALID: the run contains no PASS row"; exit 2; fi
exit 0
