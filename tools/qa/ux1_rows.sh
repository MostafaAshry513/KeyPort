#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort code-folding QA rows SPLIT rows SP1-SP5 (adb on an emulator). Usage: run_f01_f22.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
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
# THE DUMP IS THE SHARED HELPER, NOT A LOCAL COPY: the local one read whatever was on the device after a failed
# uiautomator call, so a screen that was never captured counted as zero nodes (lib/dump.inc.sh, run 47727565939).
. "$(dirname "$0")/lib/dump.inc.sh"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
# THE RULE HAS TO EXIST IN THIS FILE TOO. This script writes its own rows and never sourced the file that
# defines row_evidence_missing, so the gate in its writers below would be a command not found rather than a
# refusal. row_evidence.inc.sh defines no writer and no flatten, so nothing it brings can shadow this file.
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): the names in a cell this run did not write
declare -F row_evidence_missing >/dev/null || { echo "FATAL: row_evidence_missing is not defined, so a lib was not sourced" >&2; exit 3; }
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5: on phone widths a file opened from the tree closes the floating tree by itself, so Ctrl+B is a plain
# toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED, AND A ROW THAT RECORDS A DEATH SAYS SO. The app-death checks below
# run only against a device adb can still see, and not at all for a row that set ROW_EXPECT_DEAD=1 - the predicate
# lib/row_cells.inc.sh's res and resm already carry. A lost emulator leaves the row's own verdict instead of a FAIL
# for an app that never died (run 49091197253), and a row written after `am force-stop` records its death (PERSIST-KILL-KIND).
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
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
# resn: a row whose subject was not in this run. MANUAL unless the app died or crashed, evidence prefixed NO-SIGNAL, so
# it is never a PASS and never a verdict on the feature. This script's helper set stops at res/resm and nothing it
# sources defines resn, so it carries the three-argument copy the tree's default arity is checked against.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$3"
  if ! row_evidence_missing "$3"; then
    why="$3 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $why |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  echo "| $1 | $2 | $r | $why |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  dump "$1" >/dev/null 2>&1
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

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
LN()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1 | sed -E 's/Ln ([0-9]+),.*/\1/'; }
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
wrapk()   { adb shell input keycombination $ALT 54; sleep 1.5; }        # Alt+Z
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3\n        return item\n\ndef tail():\n    return item\n' > /tmp/sp.py
for i in $(seq 1 16); do echo "# filler $i" >> /tmp/sp.py; done
python3 -c "print('# long line ' + 'word%03d ' % 0 + ' '.join('word%03d' % i for i in range(1, 40)))" >> /tmp/sp.py
python3 -c "print(' '.join(['\u0645\u0631\u062d\u0628\u0627 \u0628\u0643\u0645 \u0641\u064a \u0643\u064a\u0628\u0648\u0631\u062a']*14))" >> /tmp/sp.py
adb shell mkdir -p /sdcard/Documents/kpproj; python3 -c "print('\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645'); print('\u0645\u0631\u062d\u0628\u0627 \u0628\u0627\u0644\u0639\u0627\u0644\u0645')" >> /tmp/sp.py
adb push /tmp/sp.py /sdcard/Documents/kpproj/sp.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/sp.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
cshift o; sleep 4; tapt a '^Documents$'; tapt b '^kpproj$'; tapt c 'USE THIS FOLDER|Use this folder'; tapt d '^ALLOW$|^Allow$'; sleep 5
tree_pick sp.py 8; sleep 3; want_close
land() { adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3; }
port() { adb shell settings put system user_rotation 0; sleep 3; }
# binary fixtures
head -c 9437184 /dev/urandom > /tmp/zzbig.bin; printf 'PK\003\004\000\000\000binary\000data' > /tmp/zzsmall.bin
adb push /tmp/zzbig.bin /sdcard/Documents/kpproj/zzbig.bin >/dev/null; adb push /tmp/zzsmall.bin /sdcard/Documents/kpproj/zzsmall.bin >/dev/null
# UX-MENU: landscape, open the menu bar and step through every group; each frame must show the whole panel above the nav bar
land; want_close; alt f; sleep 1.5; shot ux1-menu-0
for i in 1 2 3 4 5 6 7 8 9 10; do adb shell input keyevent 22; sleep 1; shot ux1-menu-$i; done
adb shell input keyevent 111; sleep 0.6; port; alt f; sleep 1.5; shot ux1-menu-port-0; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; adb shell input keyevent 22; sleep 1; shot ux1-menu-port-8; adb shell input keyevent 111; sleep 0.6
# UX1-MENU is two claims, and only one of them has a signal. The bar's own numbers are logged
# (MainActivity:871 menu-row w= content= max= overflow= groups=), so the bar half is asserted here; the
# dropdown's position above the nav bar is drawn inside the bar and nothing logs its bounds, so it stays a
# named manual item instead of a row that claims to check it.
MB=$(grep -o 'menu-row w=[0-9]* content=[0-9]* max=[0-9]* overflow=[0-9] groups=[0-9]*' "$OUT/logcat-full.txt" | tail -1)
MG=$(sed -n 's/.*groups=\([0-9]*\).*/\1/p' <<< "$MB"); MO=$(sed -n 's/.*overflow=\([0-9]*\).*/\1/p' <<< "$MB")
res UX1-MENU-BAR "the menu bar reports all eleven groups and a defined overflow state in landscape and portrait (menu-row log line, MainActivity:871)" $([ "${MG:-0}" = 11 ] && [ -n "$MO" ] && echo 1 || echo 0) "menu-row: ${MB:-none}"
# UX1-MENU: the dropdown's own bounds are now logged (menu-box group=... x= y= w= h= panelW= cap= topPx= contentBottom=).
# One menu-box line per group: x>=0, x+w<=W (from the dump root), y>=topPx, y+h<=contentBottom, h>0, h<=cap.
# When no menu-box line is present the row is NO-SIGNAL (the build does not carry the line), not a pass.
UX1_W=$(python3 - "$OUT/ux1-menu-0.xml" <<'PYX'
import re, sys
try: x = open(sys.argv[1], errors='ignore').read()
except OSError: print(0); sys.exit(0)
m = re.search(r'<node [^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
print(int(m.group(3)) if m else 0)
PYX
)
UX1_MB=$(grep -o 'menu-box group=[a-zA-Z]* anchorX=[0-9]* x=[0-9-]* y=[0-9-]* w=[0-9]* h=[0-9]* panelW=[0-9]* cap=[0-9]* topPx=[0-9]* contentBottom=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -20)
# A COUNT THAT FAILED IS NOT A MENU WITH NO GROUPS. `|| true` swallowed grep's exit 2, and 0 menu-box lines sends the
# branch below to "the menu never drew" - a product finding taken from a reader that did not read.
UX1_N=0; UX1_N_WHY=""
_ux1_rc=0; UX1_N=$(printf '%s\n' "$UX1_MB" | grep -c '^menu-box ') || _ux1_rc=$?
if [ "$_ux1_rc" -gt 1 ]; then
  UX1_N=0; UX1_N_WHY="counting the menu-box lines failed (grep exit $_ux1_rc), so a zero here would be the reader and not the menu"
fi
UX1_OK=$(printf '%s\n' "$UX1_MB" | python3 -c "
import re, sys
W = int('$UX1_W')
ok = 0; bad = 0
for line in sys.stdin:
    m = re.search(r'group=([a-zA-Z]+) .*x=(-?\d+) y=(-?\d+) w=(\d+) h=(\d+) .*cap=(\d+) topPx=(\d+) contentBottom=(\d+)', line)
    if not m: continue
    g, x, y, w, h, cap, top, cb = m.group(1), *map(int, m.groups()[1:])
    if x >= 0 and x + w <= W and y >= top and y + h <= cb and h > 0 and h <= cap: ok += 1
    else: bad += 1
print(1 if ok > 0 and bad == 0 else 0)
")
# A WIDTH OF ZERO IS A READ THAT FAILED, NOT A SCREEN WITH NO WIDTH. UX1_W comes from the first node in ux1-menu-0.xml, and
# the python above prints 0 when that file is missing or its first node carries no bounds - which is what a dump that was
# never written looks like. Every group then fails `x + w <= 0`, UX1_OK goes 0, and the row reds the dropdown position for a
# file the run never wrote. Measured on 2026-12-25: UX1-MENU red on run 51811831685 and the row's own cell is the way to tell
# which it was - it prints W=<the number it used>, so W=0 is this defect and any real width is a product red.
if [ -n "$UX1_N_WHY" ]; then
  resn UX1-MENU "every menu group in landscape/portrait fits above the nav bar" "$UX1_N_WHY"
elif [ "${UX1_N:-0}" -ge 1 ] && [ "${UX1_W:-0}" -le 0 ]; then
  resn UX1-MENU "every menu group in landscape/portrait fits above the nav bar" "the menu-box lines were read ($UX1_N of them) but the screen width came back 0 from ux1-menu-0.xml, so every group would fail x+w<=W for a dump this run may not have written: no verdict on the dropdown position"
elif [ "${UX1_N:-0}" -ge 1 ]; then
  res UX1-MENU "every menu group in landscape/portrait fits above the nav bar (menu-box lines $UX1_N, groups ${UX1_OK} good; x>=0, x+w<=W=$UX1_W, y>=topPx, y+h<=contentBottom, h>0, h<=cap)" "$UX1_OK" "logcat menu-box lines: $UX1_MB"
else
  resn UX1-MENU "every menu group in landscape/portrait fits above the nav bar" "no menu-box line in this window - the build does not carry the dropdown bounds line, so this row cannot judge the dropdown position (bar half is UX1-MENU-BAR)"
fi
# UX-SETTINGS: theme chip applies live and the editor stays visible
land; palcmd "Settings: Open Settings"; sleep 2; shot ux1-settings-before; tapt qt 'quietlight'; sleep 2; shot ux1-settings-quietlight
tapt dk 'darcula'; sleep 2; shot ux1-settings-darcula; adb shell input keyevent 111; sleep 0.6; port
resm UX1-SETTINGS "landscape: tapping quietlight re-colors the editor behind the panel at once (ux1-settings-*.png)" 1 "see ux1-settings-*.png"
# ---------- UX1-WELCOME-TREE ----------
# THE CHORD THE WELCOME PAGE ADVERTISES, ON THE SCREEN IT ADVERTISES IT FROM. MainActivity.kt:3941 states the rule -
# "Ctrl+B File tree" is printed on the Welcome page itself, so the chord has to work while that page is up - and
# :4105-4113 records the defect the rule was written for: on a fresh install openFolder set sidebar = true behind the
# page, and "a Ctrl+B that toggled a flag with no drawer to draw" was one of three doors that were "dead the same way".
# :4121 clearWelcomeForTree() is the repair and it logs "welcome.close reason=tree".
#
# NOTHING MEASURED THAT REPAIR. Every other Ctrl+B in the tree is pressed after a folder is open, and the one place it is
# pressed without one - folder_open_rows.sh's tree_up() - is a fixture that gives up after four tries and leaves its rows
# NO-SIGNAL. So if clearWelcomeForTree() broke tomorrow, no row in this project would notice; this is the first one that
# would. The app's own log line is read beside the screen, because "the drawer is drawn" and "the page closed because of
# the tree" are different facts and a chord that closed the page for another reason would satisfy the screen alone.
#
# A READ THAT FAILED IS NOT A ZERO. grep -c exits 1 when the pattern is simply absent, which is a reading, and 2 when the
# file could not be read, which is not one. `${n:-0}` turned both into a zero, and this row then compared that zero and
# reported a verdict about the product - the row was doing the thing it exists to catch. rd() keeps the status, every
# comparison below is skipped when a read failed, and the row says which read it was.
RD_WHY=""
rd() { # file pattern -> sets RD_N (count) and appends to RD_WHY when the read itself failed
  RD_N=0
  local rc=0
  RD_N=$(grep -c -- "$2" "$1") || rc=$?
  if [ "${rc:-0}" -ge 2 ]; then RD_WHY="$RD_WHY; '$2' could not be read from $1 (grep exit $rc)"; fi
}
fresh clear; sleep 3
texts uwt-before >/dev/null; shot ux1-welcome-tree-before
rd "$OUT/uwt-before.xml" 'text="Welcome"'; WEL0=$RD_N
rd "$OUT/uwt-before.xml" 'text="No folder"'; TREE0=$RD_N
ctrl b; sleep 2
texts uwt-after >/dev/null; shot ux1-welcome-tree-after
rd "$OUT/uwt-after.xml" '[Ww]elcome'; WEL1=$RD_N
rd "$OUT/uwt-after.xml" 'text="No folder"'; TREE1=$RD_N
rd "$OUT/logcat-full.txt" 'welcome.close reason=tree'; TREELOG=$RD_N
if [ -n "$RD_WHY" ]; then
  # THE READ FAILED, SO THIS RUN CANNOT ANSWER. A verdict here would be about a file that was never read, which is the
  # one thing this row must not produce.
  resn UX1-WELCOME-TREE "Ctrl+B on the Welcome page opens the tree and closes the page" "not measured: a read this row judges with failed${RD_WHY}"
  resn UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" "not measured: a read this row judges with failed${RD_WHY}"
elif [ ! -s "$OUT/uwt-before.xml" ] || [ ! -s "$OUT/uwt-after.xml" ]; then
  # A ROW THAT NEVER SAW THE SCREEN BEFORE THE CHORD CANNOT SAY THE CHORD CHANGED IT, and one that never read the screen
  # after it is judging an empty file. Both are named rather than counted as a pass.
  resn UX1-WELCOME-TREE "Ctrl+B on the Welcome page opens the tree and closes the page" "not measured: one of this row's two dumps is empty (uwt-before.xml $(wc -c < "$OUT/uwt-before.xml" 2>/dev/null || echo 0) bytes, uwt-after.xml $(wc -c < "$OUT/uwt-after.xml" 2>/dev/null || echo 0) bytes), so the screen before or after the chord was never read"
  resn UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" "not measured: the control's own dump (uwt-ctl.xml) could not be taken"
elif [ "$WEL0" -lt 1 ]; then
  # THE PAGE HAS TO BE THERE FIRST. A fresh install that came up on something else (a restored tab, a different start
  # screen) would let a chord that did nothing look like a chord that closed a page nobody had opened.
  resn UX1-WELCOME-TREE "Ctrl+B on the Welcome page opens the tree and closes the page" "not measured: the Welcome page was not on screen before the chord (uwt-before.xml carries $WEL0 'Welcome' node(s) and $TREE0 'No folder' node(s)), so this is not a fresh install on the page the chord is advertised from"
  resn UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" "not measured: the Welcome page was not on screen at the start (uwt-before.xml carries $WEL0 'Welcome' node(s))"
else
  res UX1-WELCOME-TREE "Ctrl+B on the Welcome page opens the tree and closes the page" $([ "$WEL1" = 0 ] && [ "$TREE1" -ge 1 ] && [ "$TREELOG" -ge 1 ] && echo 1 || echo 0) "after ctrl b on a fresh install: 'Welcome' nodes $WEL0 -> $WEL1 (expect 0, the page is gone), tree header 'No folder' nodes $TREE0 -> $TREE1 (expect 1+, the drawer is drawn), and the app logged 'welcome.close reason=tree' $TREELOG time(s) - the screen alone would also pass a page that closed for another reason"
  # THE CONTROL IS WHAT MAKES THE ROW A MEASUREMENT. A second fresh install, read the same way and given the same two
  # seconds, with no chord pressed: the page has to still be there. A page that closes by itself would make the row above
  # pass on a build where Ctrl+B does nothing at all.
  fresh clear; sleep 3
  texts uwt-ctl >/dev/null; shot ux1-welcome-tree-ctl
  RD_WHY=""
  rd "$OUT/uwt-ctl.xml" '[Ww]elcome'; WELC=$RD_N
  rd "$OUT/logcat-full.txt" 'welcome.close reason=tree'; TCFG=$RD_N
  if [ -n "$RD_WHY" ]; then
    resn UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" "not measured: a read this control judges with failed${RD_WHY}"
  elif [ ! -s "$OUT/uwt-ctl.xml" ]; then
    resn UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" "not measured: the control's own dump (uwt-ctl.xml) is empty, so the page it judges was never read"
  else
    res UX1-WELCOME-TREE-CTL "the Welcome page does not close on its own" $([ "$WELC" -ge 1 ] && [ "$TCFG" = "$TREELOG" ] && echo 1 || echo 0) "with no chord pressed: 'Welcome' nodes $WELC (expect 1+, the page is still there) and the 'welcome.close reason=tree' line is at $TCFG, the same count as before the control ran ($TREELOG) - a page that closed itself, or a tree close this row never caused, reds here and not above"
  fi
fi

# UX-WELCOME: Welcome on every start with nothing to restore unless "Don't show this again" (startDoc), and closing it leaves no Welcome tab that respawns.
fresh clear; sleep 3; shot ux1-welcome-first; texts uw0 >/dev/null; W0=$(grep -c 'text="Welcome"' "$OUT/uw0.xml")
ctrl w; sleep 1.5; shot ux1-welcome-closed; texts uw1 >/dev/null
T1=$(grep -ci 'welcome' "$OUT/uw1.xml"); U1=$(grep -ci 'untitled' "$OUT/uw1.xml")
sleep 4; texts uw2 >/dev/null
T2=$(grep -ci 'welcome' "$OUT/uw2.xml"); U2=$(grep -ci 'untitled' "$OUT/uw2.xml"); shot ux1-welcome-closed-4s
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; shot ux1-welcome-second-launch
texts uw3 >/dev/null; T3=$(grep -ci 'welcome' "$OUT/uw3.xml")
# THE RESTART EXPECTATION WAS THE OPPOSITE OF THE PRODUCT'S RULE. startDoc() (MainActivity.kt:4483-4486) opens the
# Welcome tab on every start with nothing to restore unless "Don't show this again" turned showWelcome off, and this row
# never tapped that link - so run 48368408618's "1" after the restart was the documented behaviour reported as a failure.
# What the build does with the editor when the Welcome tab closes is not a contract either: wire2 leaves an empty
# editor, kp-f20-fix opens an untitled tab, so the untitled count is recorded and only a returning Welcome tab is
# asserted. Every count also requires the dump to have been read, or a failed capture reads as "nothing respawned".
# THE FLOOR AND THE ABSENCES WERE READING DIFFERENT DUMPS. This row's own comment already says "every count also requires
# the dump to have been read", and the implementation tested uw1.xml only - while W0 comes from uw0.xml, T2 from uw2.xml
# and T3 from uw3.xml. So a written uw1 certified three dumps that may never have been taken, and the absence half would
# pass on their silence. That is the GAP-WELCOME-CLOSE shape: not a read that tolerates failing, but two reads of different
# objects treated as one. All four are tested here, and a missing one is NO-SIGNAL naming it.
UWMISS=""
for _u in uw0 uw1 uw2 uw3; do [ -s "$OUT/$_u.xml" ] || UWMISS="${UWMISS}${UWMISS:+, }$_u.xml"; done
if [ -n "$UWMISS" ]; then
  resn UX1-WELCOME "first launch shows a Welcome tab; closing it (Ctrl+W) creates no Welcome tab that respawns, right after and 4 s later; the second launch shows it again" "not measured: ${UWMISS} was not written by this run, so the counts this row asserts (W0 $W0, T1 $T1, T2 $T2, T3 $T3) would be the silence of a dump that was never taken rather than the app's behaviour; the screenshots are named in the cell"
else
res UX1-WELCOME "first launch shows a Welcome tab ($W0 node, expect >=1); closing it (Ctrl+W) creates no Welcome tab that respawns: none right after ($T1, expect 0) and none 4 s later ($T2, expect 0); a restart with 'Don't show this again' still untapped shows Welcome again (MainActivity.kt:4483-4486; $T3 node, expect >=1). Untitled tabs after the close are recorded, not asserted: none on this build ($U1, $U2)" $([ "${W0:-0}" -ge 1 ] && [ "${T1:-1}" = 0 ] && [ "${T2:-1}" = 0 ] && [ "${T3:-0}" -ge 1 ] && [ -s "$OUT/uw1.xml" ] && [ -s "$OUT/uw2.xml" ] && echo 1 || echo 0) "uiautomator dumps uw0..uw3.xml; ux1-welcome-*.png"
fi
# UX1-WELCOME-UNTITLED: the product branch opens an untitled tab when the Welcome tab closes, so a user is never left in
# a tab-less editor (the rule for kp-f20-fix). wire2 and the builds before it leave an empty editor, so there this row is
# NO-SIGNAL rather than a red for a contract the branch does not carry: the behaviour is judged where it exists, and the
# row says which build it saw. It reads the dumps UX1-WELCOME already took - uw1 right after Ctrl+W, uw2 4 s later - so
# it costs no extra run time. Run 48368408618 on wire2 read 0 untitled nodes in both, which is this row's NO-SIGNAL case.
if [ "${U1:-0}" -ge 1 ] || [ "${U2:-0}" -ge 1 ]; then
  res UX1-WELCOME-UNTITLED "closing the Welcome tab leaves an untitled tab that stays (product branch: a user is never left in a tab-less editor)" $([ "${U1:-0}" -ge 1 ] && [ "${U2:-0}" -ge 1 ] && [ -s "$OUT/uw1.xml" ] && [ -s "$OUT/uw2.xml" ] && echo 1 || echo 0) "untitled nodes right after Ctrl+W: $U1 (expect 1+), 4 s later: $U2 (expect 1+, so it is a tab and not a transient)"
else
  resn UX1-WELCOME-UNTITLED "closing the Welcome tab leaves an untitled tab that stays (product branch: a user is never left in a tab-less editor)" "this build leaves an empty editor when the Welcome tab closes (untitled nodes: $U1 right after, $U2 4 s later), so the untitled-tab contract is not carried here; it is judged on the product branch"
fi
# Welcome in landscape: never-show link visible without scrolling; tap it, restart: no Welcome
fresh clear; land; sleep 4; shot ux1-welcome-land; tapt nv "(?i)show this again|never show|don.t show"; sleep 1.5; shot ux1-welcome-neverTapped
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; shot ux1-welcome-after-never
resm UX1-WELCOME2 "landscape Welcome shows the never-show link unscrolled; tapping it then restart shows no Welcome (ux1-welcome-land/neverTapped/after-never.png)" 1 "see frames"
# UX-BINARY: opening a binary file asks first (fresh clear wiped the project: reopen it)
cshift o; sleep 4; tapt a '^Documents$'; tapt b '^kpproj$'; tapt c 'USE THIS FOLDER|Use this folder'; tapt d '^ALLOW$|^Allow$'; sleep 5; adb shell input keyevent 4; sleep 1
ctrl p; sleep 1; txt "zzsmall.bin"; sleep 1; key enter; sleep 3; shot ux1-binary-small
tapt ba '(?i)^cancel$'; sleep 1; shot ux1-binary-cancelled; ctrl p; sleep 1; txt "zzbig.bin"; sleep 1; key enter; sleep 4; shot ux1-binary-big
tapt bb '(?i)^open anyway$'; sleep 6; shot ux1-binary-viewer
adb shell input tap 1017 116; sleep 2; shot ux1-binary-closed
resm UX1-BINARY "small and big binary files ask first; viewer has an on-screen close that works (ux1-binary-*.png)" 1 "see ux1-binary-*.png"
# UX-LINK: link screen exit + disabled remote radio, landscape
land; adb shell am start -n $PKG/.LinkTerminalActivity >/dev/null 2>&1; sleep 3; shot ux1-link-land; tapt lk 'Remote server'; sleep 1; shot ux1-link-remote-tap; tapt lc '(?i)^close$'; sleep 2; shot ux1-link-closed; port
resm UX1-LINK "link screen: Close button exits, Remote server radio does not select (ux1-link-*.png)" 1 "see ux1-link-*.png"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
