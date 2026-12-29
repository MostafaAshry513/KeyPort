#!/usr/bin/env bash
# KeyPort touch / IME / implicit-VIEW rows (audit #71). Needs a root AVD with hw.keyboard=no. Usage: qa_touch.sh app-debug.apk out-dir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
# THE TOGGLE IS THE SUBJECT HERE: the Ctrl+` presses below measure the terminal toggle (GT5c-ctrl-backtick and the focus
# rows that follow it), they are not a way of reaching a state. Read by a state helper they would stop measuring the chord.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK this leg was invoked with, refusing a flag there
. "$(dirname "$0")/lib/sha.inc.sh"   # sha(): the twelve characters that identify a screen
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
# THE DUMP IS CERTIFIED, NOT ASSUMED. lib/dump.inc.sh deletes the device file before every attempt, empties the local one
# first, and proves the returned file carries an mtime no older than the moment it was asked for - so a uiautomator run that
# failed cannot hand back the previous screen under a new name. This script defined its own dump() instead, with the
# command's output and status thrown away, and run 51444792330 shows what that costs: 87 of the dumps in that job set are
# byte-identical (md5 0cfac822f88550a554a67b2543d94695), so every row citing one of them was reading one screen - and
# nothing in the run could tell, because nothing checked.
. "$(dirname "$0")/lib/dump.inc.sh"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
# row_flatten(), res() and resm(): res and resm come from this include now, with row_guard_fail and row_post_write below; resn() (135) is still this file's own, because its reason sentence and its resnc sibling are qa_touch-specific
anr_suppress "$OUT" setup || true   # the TV block runs before any fresh(): the dialog has to go first
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
install_or_stop "$APK"
if [ -n "$QA_GEOM" ]; then adb shell wm size "$QA_GEOM" >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 3; echo "geometry: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n')" >> "$OUT/results.md"; trap 'adb shell wm size reset >/dev/null 2>&1; adb shell wm density reset >/dev/null 2>&1' EXIT; fi
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
device_select_require
# THROUGH keycode_checked(), WHICH REFUSES A NAME THE MAP CANNOT SEND. These five expanded ${K[$1]} unquoted, so `ctrl zz`
# built `adb shell input keycombination 113`, exit 0 and no message: Ctrl pressed alone, which on the device reads exactly
# like a chord that did something and a row that then measures the app's response to it. The name is now resolved where
# it can be refused, and a refusal exits 2 before adb is called at all.
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
calt()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $ALT "$k"; sleep 1; }
alt()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $ALT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.6; }
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# texts() RETURNS NON-ZERO WHEN THE SCREEN COULD NOT BE READ, and prints nothing then, so a caller can say NO-SIGNAL
# instead of counting zero on a file that was never written. The output shape is the one the rows already grep: one
# unescaped text value per line.
texts() { local _x; _x=$(dump "$1") || return 1; printf '%s\n' "$_x" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$' || true; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
raw()  { adb exec-out screencap > "$OUT/$1.raw"; }
# terminal header: echoes "guard bottom left right" - guard=1 when a 'Terminal N/M' node exists, then its header-row bounds
termhdr() { dump "$1" >/dev/null || { echo '0 0 0 0'; return 0; }
  python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
import xml.etree.ElementTree as ET
try: root=ET.parse(sys.argv[1]).getroot()
except Exception: print('0 0 0 0'); sys.exit(0)
hit=[]
def walk(e,p):
    t=e.get('text') or ''
    if re.match(r'Terminal \d+/\d+',t) and p is not None:
        m=re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]',p.get('bounds') or '')
        if m: hit.append(list(map(int,m.groups())))
    for c in e: walk(c,e)
walk(root,None)
if hit: print(1,hit[0][3],hit[0][0],hit[0][2])
else: print('0 0 0 0')
PYX
}
# blue focus border (0xFF3574F0, 1dp) at the top edge of the terminal pane, just under its header row: 10 samples, echoes how many match
panebounds() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    if 'TerminalPane' in n:
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
        if b: print(b.group(1),b.group(2),b.group(3),b.group(4)); sys.exit()
print('0 0 0 0')
PYX
}
# left edge of the terminal pane, below its header and the optional all-files banner: the pane's own border (the editor's border is above the header). 20 rows x 2 columns = 40 points.
borderleft() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
# A RAW DUMP THAT IS NOT THERE IS NOT A PANE WITH NO BORDER, AND IT EXITS 2 SO THE CALLER CANNOT MISTAKE IT FOR ONE.
# "There are no blue pixels" is exactly the state this row reports as "focus was lost", so a capture that failed used to be
# reported as the product losing focus. UNREAD is the capture failing; 0 is the capture succeeding and holding no border,
# which is a reading. The four callers below consume the status with `if !`, so exit 2 cannot kill the script under set -e
# and cannot leave the string UNREAD in a variable the next test compares as a number.
try:
    d=open(sys.argv[1],'rb').read()
except OSError:
    print('UNREAD'); sys.exit(2)
if len(d) < 12:
    print('UNREAD'); sys.exit(2)
w,h,f=struct.unpack('<III',d[:12])
hb=int(sys.argv[2]); l=int(sys.argv[3]); n=0
if hb<=0: print(0); sys.exit()
for k in range(20):
    yy=hb+10+k*12
    if yy>=h: continue
    for xx in (l+1,l+2):
        if xx>=w: continue
        o=12+(yy*w+xx)*4; r,g,b=d[o],d[o+1],d[o+2]
        if abs(r-0x35)<28 and abs(g-0x74)<28 and abs(b-0xf0)<28: n+=1
print(n)
PYX
}
# bottom edge of the terminal pane: the pane's own border (the editor's border never touches this row)
borderbot() { python3 - "$OUT/$1.raw" "$2" "$3" "$4" "$5" <<'PYX'
import struct,sys
d=open(sys.argv[1],'rb').read(); w,h,f=struct.unpack('<III',d[:12])
x0=int(sys.argv[2]); b=int(sys.argv[3]); x1=int(sys.argv[4]); n=0
if b<=0: print(0); sys.exit()
for yy in (b-3,b-2,b-1):
    if yy<0 or yy>=h: continue
    for q in (0.2,0.35,0.5,0.65,0.8):
        x=int(x0+(x1-x0)*q)
        if x<=0 or x>=w: continue
        o=12+(yy*w+x)*4; r,g,bb=d[o],d[o+1],d[o+2]
        if abs(r-0x35)<28 and abs(g-0x74)<28 and abs(bb-0xf0)<28: n+=1
print(n)
PYX
}
borderblue() { borderleft "$1" "$2" "$3"; }   # args: raw-name header-bottom header-left (right edge unused); banner-independent
# resl: a LINK row, judged by the app's in-process loopback self-test. <marker> is how many times that area's ok
# marker was logged after the mark, <ran> is how many self-test lines appeared at all, and qatouch_pred.link_verdict
# turns the pair into the row's verdict: PASS when the marker is there, FAIL when the self-test ran and it is not,
# MANUAL only when no self-test line appeared at all. It writes its own row rather than handing the verdict to
# res/resn: a wrapper that only forwards is invisible to row_population_check, which is how seven rows went
# undeclared until they were given emitters. There is no second device in this flow - the self-test runs both ends
# inside one process - so the row no longer says there is one.
resl() { # id feature marker ran evidence [area-reported]
  local v r
  v=$(link_verdict "$3" "$4" "${6:-1}")
  if [ "$v" = MANUAL ] || [ "$v" = NO-SIGNAL ]; then
    # NO-SIGNAL IS NOT MANUAL AND NOT FAIL: the caller's evidence says which area never reported and why, and
    # precondition_row writes it with that reason intact. A dead app or a crash in the window is still a red, which is
    # the same rule resn follows.
    r=MANUAL; app_guard || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL
    precondition_row "$1" "$2" "$5" "$r"; return
  fi
  r=PASS; [ "$v" = PASS ] || r=FAIL
  app_guard || { r=FAIL; set -- "$1" "$2" "$3" "$4" "the app was launched in this row's window and is not running at its verdict; $5"; }
  crashed "${ROWLOG:-}" && { r=FAIL; set -- "$1" "$2" "$3" "$4" "a crash in this row's logcat window; $5"; }
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$5"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $5"; win_advance; row_window_close
}
# resq: a row whose subject is outside the app's process - a package-manager query, a file on disk - so it is judged on
# its own terms. res() would turn it FAIL when KeyPort is not running, which is a false red about a question the app was
# never asked. It is still a real assertion: PASS or FAIL from the guard alone, never MANUAL.
resq() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "$4"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r $4"; win_advance; row_window_close
}
# res and resm ARE NOT DEFINED HERE. lib/row_cells.inc.sh provides both, and the two things this file reads differently go
# through its hooks above: row_guard_fail is app_guard, row_post_write is win_advance. Before that they were copies, and the
# later definition won - the shadow this file carried from the day the shared writers landed.
# resn: a row whose guard failed, so it says nothing this run. Tallied with MANUAL, never PASS; evidence starts with NO-SIGNAL.
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then app_guard || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  precondition_row "$1" "$2" "$4" "$r"; }
# resnc: a NO-SIGNAL the harness caused, where the flow never got as far as asking the app for anything. A dead
# process here says nothing about the product - KeyPort was never launched - so it must not turn the row red, while a
# crash in logcat still does. MANUAL, and never a pass: NO-SIGNAL rows are not verified by anything.
resnc() { local r=MANUAL; crashed "${ROWLOG:-}" && r=FAIL
  precondition_row "$1" "$2" "$3" "$r"; }
termresize_ok() { # $1 ARMED lines the trap wrote, $2 W lines : 1 = few enough, 0 = a storm, 2 = nothing to judge
  # A ZERO ONLY MEANS "NOTHING RESIZED" IF THE TRAP WAS ARMED. The row counts SIGWINCH lines a trap appends to a file,
  # and 0 is both what a working trap with no resizes writes and what a trap that never armed writes - a shell that
  # never ran the trap line, or ran it in a shell the app does not resize, leaves the same empty file. So the trap line
  # writes a marker of its own after the trap builtin returns, and without that marker there is no reading to judge.
  # A count with no marker is a file the row cannot explain, which is also 2 rather than a pass.
  [ -n "${1:-}" ] && [ -n "${2:-}" ] || { echo 2; return; }
  [ "${1:-0}" -ge 1 ] || { echo 2; return; }
  [ "$2" -le 6 ] && echo 1 || echo 0
}
# The menu bar scrolls sideways on a phone, so a group past the right edge is not on screen until the bar is
# swiped - and a swipe has to run ALONG the bar. The old rows swiped at y=165, which is under the bar (it sits at
# y=74), so the bar never moved and the group could only be missed; the row then reported a NO-SIGNAL instead of a
# verdict. bar_y reads the bar's own y out of the dump, barmenu swipes until the group is on screen, and both
# return non-zero when the bar or the group is not there, which the row must red on rather than skip.
# THE SCREEN'S OWN SIZE, READ ONCE. A swipe endpoint written as a number is a point on one screen: the menu-bar drags
# below run along a bar whose y is read from the dump, and their x endpoints have to be read from the screen for the same
# reason. Cached, because wm size is a round trip and every caller asks the same question.
SCREEN_W=""; SCREEN_H=""
screen_size() {
  if [ -z "$SCREEN_W" ]; then
    local s; s=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
    SCREEN_W=${s%x*}; SCREEN_H=${s#*x}
  fi
  [ -n "$SCREEN_W" ] && [ -n "$SCREEN_H" ]
}
# THE EDITOR COLUMN'S HORIZONTAL CENTRE, from a dump already taken: the status bar spans the column (it starts right of
# the rail), so its own bounds give the x a tap needs without a second dump.
editor_x_from() { # dump name -> x on stdout; 1 when the status line is not in that dump
  python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and t and re.search(r'Ln \d+, Col \d+', t.group(1)):
        a=list(map(int,b.groups())); print((a[0]+a[2])//2); sys.exit(0)
sys.exit(1)
PYX
}
# THE VIEW MENU'S OWN BOX, from the dump that lists its entries. A drag inside a popup has to be derived from the popup
# and not from the screen: the menu opens under the menu bar and is far shorter than the screen, so a screen-fraction
# drag starts under it. The union of the bounds of the entries this row already names.
menu_box() { # dump name -> "x1 y1 x2 y2"; 1 when the menu's own entries are not in that dump
  python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
LAB=r'^(Toggle Sidebar|Explorer Panel|Search Panel|Git Panel|Run Panel|Devices Panel|Toggle Terminal|Show / Hide Terminal Panel|Cycle Color Theme|Focus Next Part)$'
x=open(sys.argv[1],errors='ignore').read(); box=None
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not (b and t) or not re.match(LAB, t.group(1)): continue
    a=list(map(int,b.groups()))
    box=a if box is None else [min(box[0],a[0]),min(box[1],a[1]),max(box[2],a[2]),max(box[3],a[3])]
if box is None: sys.exit(1)
print('%d %d %d %d' % tuple(box))
PYX
}
BAREXP=${BAREXP:-File,Settings,Edit,Search,View,Go,Code,Run,Terminal,Git,Remote}
bar_y() { texts "$1" >/dev/null 2>&1; python3 tools/qa/menubar_seen.py --expect "$BAREXP" --bar-y "$OUT/$1.xml" 2>/dev/null; }
barmenu() { # barmenu <group> <dump-prefix>: leave the bar scrolled so <group> is on screen; 1 when it never appeared
  local g=$1 p=$2 y i
  y=$(bar_y "${p}0"); [ -n "$y" ] || return 1
  for i in 0 1 2 3 4 5; do
    [ "$i" -gt 0 ] && { screen_size && adb shell input swipe $((SCREEN_W*9/10)) "$y" $((SCREEN_W/5)) "$y" 300; sleep 1; texts "${p}$i" >/dev/null 2>&1; }
    grep -q "text=\"$g\"" "$OUT/${p}$i.xml" 2>/dev/null && { echo "$y"; return 0; }
  done
  echo "$y"; return 1
}
bar_home() { [ -n "${1:-}" ] && { screen_size && adb shell input swipe $((SCREEN_W/5)) "$1" $((SCREEN_W*9/10)) "$1" 300; sleep 1; }; }
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
# A count out of the streaming capture, always a number. The ring buffer is not a record: `adb logcat -d` rotates in
# seconds under GMS spam on this image (19,116 lines in 40s in gate 47824214907), so a count taken from it can lose
# the line it is counting and a row whose verdict is "this line exists" would red for the buffer, not the app.
. "$(dirname "$0")/lib/logcount.inc.sh"   # logmark / logcount / logcount_whole; a count without a mark refuses
. "$(dirname "$0")/lib/panel_named.inc.sh"   # panel_named(): which section the app is on, from its own window-focus line
. "$(dirname "$0")/lib/row_precondition.inc.sh"   # precondition_row(): the NO-SIGNAL rows, one shape
# EVERY ROW READS ITS OWN WINDOW, NOT THE WHOLE RUN. A verdict used to read the whole streaming capture and a live pidof, so
# evidence from outside the row could decide it: on the qa_touch solo that blocked the merge, TV1 and TV5 came back FAIL with
# "app not running" for a process the suite's own `pm clear; force-stop` setup had stopped before the row began, and the launch
# test accepted a START line written by any earlier row. The window is the span between verdicts: WIN_MARK is the capture's
# line count when the previous row was judged, and every emitter advances it after writing its row, so the lines an emitter
# counts are the ones its own row wrote.
WIN_MARK=$(logmark)
win_advance() { WIN_MARK=$(logmark); row_window_close; }   # the shared crashed() reads ROWLOG: close both
precondition_close() { win_advance; }   # this script moves its own log mark as well as the window
# THE TWO HALVES OF THE GUARD THIS SCRIPT READS DIFFERENTLY, expressed as the shared writers' hooks so its res and resm can go.
# app_guard is a measurement: the app was launched inside this row's window and is gone at its verdict, which is a FAIL; an app
# that was never running here is the harness's business and reds nothing. win_advance moves WIN_MARK with the shared window,
# and every winlines() count in this file reads it.
row_guard_fail() { app_guard && return 1; ROW_GUARD_WHY="the app was launched in this row's window and is not running at its verdict"; return 0; }
row_post_write() { win_advance; }
winlines() { # <pattern>: matching lines since the previous verdict; always a number, because REFUSED cannot satisfy -ge
  local n; n=$(logcount "$1" "${WIN_MARK:-0}")
  case $n in ''|*[!0-9]*) echo 0;; *) echo "$n";; esac; }
launched_here() { [ "$(winlines "START u0.*$PKG")" -ge 1 ]; }
# 0 = the alive guard has nothing to say about this row; 1 = the app was launched inside this row's window and is gone now.
# A dead pid on its own is not a row's evidence: the app may have been stopped by setup, by the previous row's teardown, or
# never started at all, and "app not running" then describes the harness. A row that asserts a screen state and finds the app
# dead still reds on its own facts, because the dump it read was not KeyPort's.
app_guard() { alive && return 0; launched_here && return 1; return 0; }
. "$(dirname "$0")/qatouch_pred.sh"   # the qa_touch verdict predicates, tested in qatouch_nocontrol_selftest.sh
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
  dump "$1" >/dev/null || return 1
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
# THE EDITOR TAP POINT IS DERIVED FROM THE SCREEN, NOT A CONSTANT (todo-01MA728AN4KWDK7F0FEJESTBCP). 540 600 is a
# point in a 1080x2400 screen: right there, and a red on the app anywhere else, because a tap that misses the editor
# never raises the keyboard and the row then reports a product failure for a device size. The editor column is the span
# the status bar reports - it starts right of the rail - and the editor's height is between the tab strip and that status
# bar, so the point is the middle of those two readings, both taken from one dump. Two text readings, no constant, and
# the row prints what it derived so a wrong derivation is visible as numbers.
editor_point() { # dump name [top]; sets EP_X, EP_Y, EP_EV, or EDITOR_POINT_WHY and returns 1
  local mode=${2:-middle}
  EDITOR_POINT_WHY=""
  local tries=3 out=""
  # BOUNDED RETRIES, because the rows that call this tap right after a screen change - TT1b closes the fullscreen
  # terminal, TT4 waits for the IME to re-attach - and a dump taken mid-transition can carry neither reading yet. Three
  # reads a second apart, then NO-SIGNAL with the last reason: a retry loop with no bound is a hang with a story.
  while [ "$tries" -gt 0 ]; do
    tries=$((tries - 1))
    dump "$1" >/dev/null || { EDITOR_POINT_WHY="the display could not be read: $(dump_reason)"; return 1; }
    out=$(python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
def find(pat):
    for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
        n=m.group(0)
        t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n)
        s=(t.group(1) if t else '')+(d.group(1) if d else '')
        b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
        if b and re.search(pat,s): return tuple(map(int,b.groups()))
    return None
st=find(r'Ln \d+, Col \d+')
tab=find(r'[A-Za-z0-9_.-]+\.(py|kt|js|sh|txt|md|java|c|rs|go|sql)\b')
if not st or not tab:
    print('MISSING '+('status ' if not st else '')+('tab' if not tab else '')); sys.exit(1)
print('%d %d %d tab=[%d,%d][%d,%d] status=[%d,%d][%d,%d]' % ((st[0]+st[2])//2, (tab[3]+st[1])//2, tab[3]+24,
      tab[0],tab[1],tab[2],tab[3], st[0],st[1],st[2],st[3]))
PYX
)
    case "$out" in
      MISSING*) EDITOR_POINT_WHY="the screen does not carry both readings the point is derived from (${out#MISSING }), so nothing was tapped"; [ "$tries" -gt 0 ] && sleep 1; continue ;;
    esac
    [ -n "$out" ] || { EDITOR_POINT_WHY="the dump could not be read, so nothing was tapped"; [ "$tries" -gt 0 ] && sleep 1; continue; }
    EP_X=${out%% *}; local rest=${out#* }; local ymid=${rest%% *}; rest=${rest#* }; local ytop=${rest%% *}; EP_EV=${rest#* }
    # MIDDLE BY DEFAULT, AND THE TOP OF THE COLUMN WHEN ASKED FOR. The middle is the editor's centre only while the
    # editor owns the column down to the status bar; with the terminal panel open the panel takes the bottom of the
    # column, so in a squeezed landscape window the midpoint can land inside the panel. Just below the tab strip is
    # inside the editor whatever is below it, and a caller that only needs to focus the editor asks for that.
    case "$mode" in
      top) EP_Y=$ytop; EP_EV="top-anchored: $EP_EV" ;;
      *)   EP_Y=$ymid ;;
    esac
    return 0
  done
  return 1
}

# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
# adb root restarts adbd and ends the logcat capture started above (the touch job logcat-full.txt came out empty): capture again, appending
kill $LCPID 2>/dev/null; adb logcat -v threadtime >> "$OUT/logcat-full.txt" &
LCPID=$!
D=/sdcard/Documents/kpproj; adb shell mkdir -p $D
printf 'first file\n' > /tmp/ta.txt; printf 'second file\n' > /tmp/tb.txt
for f in ta.txt tb.txt; do adb push /tmp/$f $D/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$D/$f >/dev/null 2>&1; done
adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 6
cu() { local id n=0
  while [ $n -lt 8 ] && [ -z "$id" ]; do
    id=$(adb shell "content query --uri content://media/external/file --projection _id:_data --where \"_display_name='$1'\"" 2>/dev/null | grep "kpproj" | grep -o '_id=[0-9]*' | head -1 | cut -d= -f2)
    [ -z "$id" ] && { adb shell cmd media_provider scan-volume external_primary >/dev/null 2>&1; sleep 3; n=$((n+1)); }
  done
  [ -n "$id" ] && echo "content://media/external/file/$id"; }
# implicit VIEW through a real granting source: the system Files app (DocumentsUI) opens the file with KeyPort, as a user does
# (Files > Download > tap file > Open with KeyPort, Just once). A shell `am start -d content://media/...` does not hand KeyPort a read grant, so it is not used for opens.
for f in ta.txt tb.txt; do adb push /tmp/$f /sdcard/Download/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
# WHETHER THE CHOOSER IS STILL UP IS READ FROM THE DUMP, NEVER INFERRED FROM AN EARLIER STATE, and every artifact this
# flow writes carries the ROW's name: TV1 and TV5 both view ta.txt, so chooser-ta.txt-taps.txt was written by one and cited
# by the other, and a citation that may belong to another flow is worse than none because it invites trust. The probe itself
# is chooser_up in qatouch_pred.sh, which the selftest runs against fixture dumps.
viewi() { # <file-name> <row-id>: the row id names every artifact, so a cell cites its own row's files
  adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "$2-files"
  local vmark; vmark=$(logmark)   # the launch test below reads only the lines this call wrote
  tapt "vf-$2" "^$1\$" || tapt "vf2-$2" "$1"; sleep 2
  # Tapping "KeyPort" before the resolver has rendered leaves it UNSELECTED, and the resolver then keeps "Just once"
  # enabled="false" - a tap on a disabled button does nothing at all. That is how TV1 and TV5 came to report "chooser
  # still open after 3 Just once taps" on a build KeyPort was never asked to open the file on (gate 47818636957: the
  # final dump carried button_once enabled="false", the app's own logcat had zero KeyPort lines, and nothing recorded
  # where the three taps went). So: wait for the row to render, tap it, and tap the button only once the dump says it
  # is enabled, writing every attempt and its coordinates to chooser-<row>-taps.txt.
  for i in $(seq 1 10); do texts "vcs-$2" >/dev/null; if grep -q 'text="KeyPort"' "$OUT/vcs-$2.xml"; then break; fi; sleep 1; done
  # WHETHER THE SYSTEM OFFERED THE APP AT ALL IS A FACT THE CELL SHOULD CARRY. "0 of 5 attempts" says the button never
  # enabled; it does not say whether the chooser listed KeyPort and disabled its own button, or never offered the app -
  # two different findings for a reader, and the second is a product-adjacent fact rather than a flake. Read from the same
  # dump the wait above looked at, so it is a reading and not an inference.
  local KEYPORT_LISTED=0
  grep -q 'text="KeyPort"' "$OUT/vcs-$2.xml" 2>/dev/null && KEYPORT_LISTED=1
  sleep 1; tapt "vchoose-$2" '^KeyPort$'; : > "$OUT/chooser-$2-taps.txt"
  local k XY EN EN_ANY=0
  for k in 1 2 3 4 5; do
    XY=$(tap_text "vonce-$2-$k" '(?i)^just once$' 2>/dev/null)
    EN=0
    if [ -n "$XY" ] && grep -o '<node[^>]*text="Just once"[^>]*>' "$OUT/vonce-$2-$k.xml" | grep -q 'enabled="true"'; then EN=1; EN_ANY=$((EN_ANY+1)); fi
    echo "attempt $k: button node=$([ -n "$XY" ] && echo present || echo absent) enabled=$EN tap=${XY:-none}" >> "$OUT/chooser-$2-taps.txt"
    if [ "$EN" = 1 ]; then adb shell input tap $XY; fi
    sleep 2; texts "vchk$2-$k" >/dev/null
    chooser_up "$OUT/vchk$2-$k.xml" || break
  done
  # THE FOUR FACTS THE VERDICT READS, each from a dump or a log line this call produced: the final dump's chooser state, the
  # final dump's package, a START line for the package inside this call's window, and whether an ENABLED "Just once" was ever
  # tapped. A tap on the disabled button does nothing at all, so without that last fact a row could call itself answered.
  texts "vchkfinal-$2" >/dev/null
  # AND WHETHER KEYPORT WAS ALREADY THE DEFAULT FOR THIS MIME, asked of the resolver itself for the same uri the row views.
  # A chooser that appears at all means no default is set, so this is the fact that says which of the two states the run
  # was in rather than leaving a reader to infer it. Both commands are asked because the emulator image carries one or the
  # other; an empty answer is recorded as "unknown", never as "not KeyPort".
  local URI DEF DEF_IS_PKG=0
  URI=$(cu "$1" 2>/dev/null)
  DEF=""
  if [ -n "$URI" ]; then
    DEF=$(adb shell cmd package resolve-activity --brief -a android.intent.action.VIEW -d "$URI" 2>/dev/null | tr -d '\r' | grep -v '^[[:space:]]*$' | tail -1)
    [ -z "$DEF" ] && DEF=$(adb shell pm resolve-activity --brief -a android.intent.action.VIEW -d "$URI" 2>/dev/null | tr -d '\r' | grep -v '^[[:space:]]*$' | tail -1)
  fi
  case "$DEF" in *"$PKG"*) DEF_IS_PKG=1 ;; esac
  TAP_SENT=0; [ "$EN_ANY" -ge 1 ] && TAP_SENT=1
  if chooser_up "$OUT/vchkfinal-$2.xml"; then CHOOSER_STUCK=1; else CHOOSER_STUCK=0; fi
  # LAUNCHED MEANS LAUNCHED BY THIS VIEW INTENT. The row's own helpers restart the app with a bare
  # `am start -n app.keyport.ide/.MainActivity`, and a START line from one of those says "the row restarted the app", not
  # "the app was asked to open this file". Only the resolver hands over a VIEW intent, so the line has to carry both
  # act=android.intent.action.VIEW and a dat=, and the check reads this call's window, never the whole capture.
  LAUNCHED=0
  for i in $(seq 1 10); do
    local lc; lc=$(logcount "START u0.*act=android\.intent\.action\.VIEW.*dat=.*$PKG" "$vmark"); case $lc in ''|*[!0-9]*) lc=0;; esac
    if [ "$lc" -ge 1 ]; then LAUNCHED=1; break; fi
    sleep 1; texts "vchkfinal-$2" >/dev/null
  done
  # ONE SENTENCE NAMING WHAT HAPPENED, from those four facts: the row's cell quotes it instead of re-deriving the state.
  if [ "$LAUNCHED" = 1 ]; then VIEW_WHY="KeyPort was launched by the VIEW intent (a START line carrying act=android.intent.action.VIEW and a dat= inside this call's window); KeyPort on screen=$(keyport_front "$OUT/vchkfinal-$2.xml")"
  elif [ "$CHOOSER_STUCK" = 1 ] && [ "$TAP_SENT" = 0 ]; then VIEW_WHY="the chooser was still on screen (vchkfinal-$2.xml) and its \"Just once\" button was never enabled (0 of 5 attempts, in chooser-$2-taps.txt), so no tap was ever sent to it; the chooser listed KeyPort=$KEYPORT_LISTED (vcs-$2.xml) and the default VIEW handler for $URI is ${DEF:-unknown}$([ "$DEF_IS_PKG" = 1 ] && echo ' - KeyPort itself')"
  elif [ "$CHOOSER_STUCK" = 1 ]; then VIEW_WHY="the chooser was still on screen after the taps (vchkfinal-$2.xml; \"Just once\" was enabled on $EN_ANY of 5 attempts, each recorded in chooser-$2-taps.txt)"
  elif [ "$(keyport_front "$OUT/vchkfinal-$2.xml")" = 1 ]; then VIEW_WHY="KeyPort is on screen, but no START line in this call's logcat window shows it was launched by the VIEW intent (vchkfinal-$2.xml)"
  else VIEW_WHY="the chooser went away and no VIEW launch of KeyPort is in this call's logcat window"; fi
  echo "chooser listed KeyPort=$KEYPORT_LISTED default VIEW handler=${DEF:-unknown} (is KeyPort=$DEF_IS_PKG) for uri=${URI:-unresolved}" >> "$OUT/chooser-$2-taps.txt"
  echo "launch observed=$LAUNCHED tap sent=$TAP_SENT chooser still on screen=$CHOOSER_STUCK: $VIEW_WHY" >> "$OUT/chooser-$2-taps.txt"
  sleep 3
  { echo "--- viewi $1 ($2)"; grep -F ' KeyPort ' "$OUT/logcat-full.txt"; } >> "$OUT/keyport-logcat.txt" 2>&1; }
selected() { # $1 dump, $2 name: 1 if the tab with this name exists and the editor shows that file's content (tab nodes carry no selected state)
  python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); name=sys.argv[2]
body={'ta.txt':'first file','tb.txt':'second file'}.get(name)
tab=re.search(r' text="[^"]*'+re.escape(name)+'"',x) is not None
ed=re.search(r'class="io.github.rosemoe.sora.widget.CodeEditor"',x) is not None
m=re.search(r'<node [^>]* text="([^"]*)"[^>]*class="io.github.rosemoe.sora.widget.CodeEditor"',x)
txt=m.group(1) if m else ''
print(1 if tab and body and body in txt else 0)
PYX
}
resolves=$(adb shell cmd package query-activities --brief -a android.intent.action.VIEW -d "$(cu ta.txt)" -t text/plain 2>&1 | grep -c $PKG)
resq TV0 "implicit VIEW text/plain content:// resolves to KeyPort ($resolves)" $([ "$resolves" -ge 1 ] && echo 1 || echo 0) "cmd package query-activities"
# TV1: cold VIEW with NO saved session
adb shell pm clear $PKG >/dev/null; storage_grant >/dev/null; adb shell am force-stop $PKG; sleep 1; viewi ta.txt tv1; sleep 6; texts tv1 >/dev/null; shot TV1
grep -E " KeyPort" "$OUT/logcat-full.txt" > "$OUT/tv1-keyport-logcat.txt"; grep -o 'text="[^"]*\(Cannot open\|reason\|denied\|Permission\)[^"]*"' "$OUT/tv1.xml" > "$OUT/tv1-dialog-text.txt"; S=$(selected tv1 ta.txt)
V=$(chooser_verdict "$S" "${CHOOSER_STUCK:-0}" "${LAUNCHED:-0}")
if [ "$V" = PASS ]; then res TV1 "cold implicit VIEW opens ta.txt as the ACTIVE tab (editor shows its content=$S)" 1 "tv1.xml TV1.png"
elif [ "$V" = MANUAL ]; then resnc TV1 "cold implicit VIEW: KeyPort was never shown ta.txt, so this row measured the resolver and not the app - ${VIEW_WHY:-the chooser state was not recorded}" "TV1.png chooser-tv1-taps.txt vchkfinal-tv1.xml"
else res TV1 "cold implicit VIEW: KeyPort was launched by the VIEW intent and no tab carries the file's content (content=$S, chooser still on screen=${CHOOSER_STUCK:-0}, launched by the VIEW intent=${LAUNCHED:-0}, an enabled Just once was tapped=${TAP_SENT:-0}; ${VIEW_WHY:-no chooser state recorded})" 0 "TV1.png chooser-tv1-taps.txt vchkfinal-tv1.xml"
fi
# TV5: the app names a recent file, read from the Ctrl+E palette (showRecentFiles). The welcome screen was the old
# route and the product closes that door on purpose: MainActivity's closeActive says "Closing Welcome (or the last
# tab) leaves an empty editor: no tab is created and none comes back", and the Recent files panel renders only
# inside WelcomePanel - so no wait after Ctrl+W could ever show it. The palette is the surface the app has, and its
# close button (contentDescription "Close palette") is the marker that it is open at all.
texts tv5a >/dev/null; TN=$(grep -c 'text="ta.txt"\|text="[^"]*ta.txt"' "$OUT/tv5a.xml"); ctrl w; ctrl e
# The palette draws at once, but a dump taken before the overlay settles reads an empty screen: wait for its marker,
# bounded, and record the seconds. A palette that never appears is a FAIL carrying the wait, not a NO-SIGNAL.
TVW=0; for i in $(seq 1 10); do sleep 1; texts tv5 >/dev/null; grep -q 'content-desc="Close palette"' "$OUT/tv5.xml" && { TVW=$i; break; }; done
shot TV5-recents
RN=$(grep -c 'ta.txt' "$OUT/tv5.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5.xml"); RP=$(grep -q 'content-desc="Close palette"' "$OUT/tv5.xml" && echo 1 || echo 0)
if [ "${TN:-0}" -lt 1 ] && [ "$(chooser_verdict 0 "${CHOOSER_STUCK:-0}" "${LAUNCHED:-0}")" = MANUAL ]; then resnc TV5 "the VIEW viewer tab never opened because KeyPort was never shown ta.txt, so the recent-files list cannot be judged - TV5 reads TV1's VIEW flow: ${VIEW_WHY:-the chooser state was not recorded} (TV1's taps are in chooser-tv1-taps.txt)" "tv5a.xml chooser-tv1-taps.txt vchkfinal-tv1.xml"
elif [ "${TN:-0}" -lt 1 ]; then res TV5 "the VIEW viewer tab never opened (tab nodes $TN, expect 1+, launched by the VIEW intent=${LAUNCHED:-0}, an enabled Just once was tapped=${TAP_SENT:-0}, chooser still on screen=${CHOOSER_STUCK:-0}; ${VIEW_WHY:-no chooser state recorded}): the recent-files list cannot be judged" 0 "tv5a.xml TV5-recents.png"
else res TV5 "VIEW content:// text: tab named ta.txt (nodes $TN) and the Ctrl+E recent-files palette lists it by name (palette open=$RP after ${TVW}s, name nodes $RN, numeric id nodes $RB, expect 0)" $(tv_recents_ok "$TN" "$RP" "$RN" "$RB" && echo 1 || echo 0) "tv5.xml TV5-recents.png"; fi
# TV2: VIEW with an existing saved session (audit #7 race): open ta, edit so a session exists, kill, then VIEW tb cold
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 5
txt "session"; ctrl s 2>/dev/null; sleep 1; adb shell am force-stop $PKG; sleep 1
viewi tb.txt tv2; sleep 7; texts tv2 >/dev/null; shot TV2
S=$(selected tv2 tb.txt); N=$(grep -c 'tb.txt' "$OUT/tv2.xml")
if [ "$N" -ge 1 ] && [ "$S" = 1 ]; then res TV2 "VIEW tb.txt with a restored session: tab present ($N) and ACTIVE (selected=$S)" 1 "tv2.xml TV2.png"
elif [ "$(chooser_verdict 0 "${CHOOSER_STUCK:-0}" "${LAUNCHED:-0}")" = MANUAL ]; then resnc TV2 "VIEW tb.txt with a restored session: KeyPort was never shown tb.txt, so this row measured the resolver and not the app - ${VIEW_WHY:-the chooser state was not recorded}" "TV2.png chooser-tv2-taps.txt vchkfinal-tv2.xml"
else res TV2 "VIEW tb.txt with a restored session: no tab carrying the file, or the tab is not ACTIVE (tab nodes $N, selected=$S; chooser still on screen=${CHOOSER_STUCK:-0}, launched by the VIEW intent=${LAUNCHED:-0}, an enabled Just once was tapped=${TAP_SENT:-0}; ${VIEW_WHY:-no chooser state recorded})" 0 "TV2.png chooser-tv2-taps.txt vchkfinal-tv2.xml"
fi
# TV3: VIEW immediately after launch (no sleep), warm and racing restoreSession
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewi ta.txt tv3; sleep 7; texts tv3 >/dev/null; shot TV3
S=$(selected tv3 ta.txt); N=$(grep -c 'ta.txt' "$OUT/tv3.xml")
if [ "$N" -ge 1 ] && [ "$S" = 1 ]; then res TV3 "VIEW sent right after launch: ta.txt tab present ($N) and ACTIVE (selected=$S)" 1 "tv3.xml TV3.png"
elif [ "$(chooser_verdict 0 "${CHOOSER_STUCK:-0}" "${LAUNCHED:-0}")" = MANUAL ]; then resnc TV3 "VIEW sent right after launch: KeyPort was never shown ta.txt, so this row measured the resolver and not the app - ${VIEW_WHY:-the chooser state was not recorded}" "TV3.png chooser-tv3-taps.txt vchkfinal-tv3.xml"
else res TV3 "VIEW sent right after launch: no tab carrying the file, or the tab is not ACTIVE (tab nodes $N, selected=$S; chooser still on screen=${CHOOSER_STUCK:-0}, launched by the VIEW intent=${LAUNCHED:-0}, an enabled Just once was tapped=${TAP_SENT:-0}; ${VIEW_WHY:-no chooser state recorded})" 0 "TV3.png chooser-tv3-taps.txt vchkfinal-tv3.xml"
fi
# TV4: VIEW of a file that cannot be read must say so, not silently do nothing.
# The frame has to show the APP. A bare implicit VIEW goes to the system resolver first, and the "Open with KeyPort"
# chooser then sits over the app: the old shot, taken 3s in, was that chooser, so this row could never show KeyPort's
# answer even when the answer was underneath it. Target the app's own component instead - no resolver, no chooser -
# and let the app's own view-intent line and the dialog it raises be the evidence.
# The answer is a persistent "Cannot open file" dialog, not a toast: MainActivity.openUri routes a failed read to
# openFailed, whose comment says "a failed open stays on screen until dismissed (a toast is easy to miss)". So the
# judgement names the dialog, and the row stops asking for a toast the product does not show.
TV4MARK=$(logmark)
adb shell am start -n $PKG/.MainActivity -a android.intent.action.VIEW -d "content://media/external/file/99999999" -t text/plain --grant-read-uri-permission >/dev/null 2>&1
VW=0; for i in $(seq 1 10); do sleep 1; texts tv4 >/dev/null; grep -q 'text="Cannot open file"' "$OUT/tv4.xml" && { VW=$i; break; }; done
shot TV4
VI=$(logcount "view-intent data=content://media/external/file/99999999" "$TV4MARK"); case $VI in ''|*[!0-9]*) VI=-1;; esac
DN=$(grep -c 'text="Cannot open file"' "$OUT/tv4.xml")
if [ "$VI" -lt 1 ]; then resn TV4 "the app's own view-intent line for the unreadable uri never appeared after the VIEW was sent (count from the mark: $VI), so KeyPort was never asked to open it and tv4.xml, taken ${VW}s in, answers a different question" 0 "TV4.png tv4.xml"
else resm TV4 "VIEW of an unreadable uri: the app says so on screen (\"Cannot open file\" nodes $DN, appeared after ${VW}s) and stays alive; judge TV4.png" 1 "TV4.png tv4.xml"; fi
# TV1d/TV5d/TV3d: a REAL granting source. The system Files app (DocumentsUI) opens the file with KeyPort (user flow: Files > Download > tap file > Open with KeyPort, Just once)
adb push /tmp/ta.txt /sdcard/Download/tadl.txt >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/tadl.txt >/dev/null 2>&1; sleep 2
# A VIEW THE APP NEVER RECEIVED IS NOT A ROW ABOUT THE APP. The route below goes through the Files app's own UI - VIEW_DOWNLOADS,
# a tap on the file, then KeyPort and "Just once" in the chooser - and both taps can miss without saying so: a file tap that
# lands on the toolbar opens the New folder dialog, and a chooser that never offers KeyPort leaves the resolver on screen. The
# rows used to count nodes in whatever was photographed and report zero tabs, which is a claim about the product in a run where
# the product was never asked. So this function proves what it is looking at, and when it is not the app it hands the caller a
# sentence that names the screen instead: VIEWDOC_OK=1 means a START line in this call's window shows KeyPort was launched by
# this VIEW and KeyPort is on screen now; 0 means the caller writes NO-SIGNAL with $VIEWDOC_WHY.
viewdoc() { local t=$1 vmark lc why=''
  vmark=$(logmark)
  adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; shot "$t-files"
  tapt "$t-f" '^tadl.txt$' || tapt "$t-f2" 'tadl'
  sleep 2
  tapt "$t-choose" '^KeyPort$'; sleep 1; tapt "$t-once" '^Just once$'; sleep 5
  { echo "--- viewdoc $t"; grep -F ' KeyPort ' "$OUT/logcat-full.txt"; } >> "$OUT/keyport-logcat.txt" 2>&1
  texts "$t-chk" >/dev/null
  VIEWDOC_FRONT=$(keyport_front "$OUT/$t-chk.xml")
  VIEWDOC_LAUNCHED=0
  lc=$(logcount "START u0.*act=android\.intent\.action\.VIEW.*dat=.*$PKG" "$vmark"); case $lc in ''|*[!0-9]*) lc=0;; esac
  [ "$lc" -ge 1 ] && VIEWDOC_LAUNCHED=1
  # WHAT WAS PHOTOGRAPHED, IN WORDS. A NO-SIGNAL that says "not the app" leaves the reader to work out why; this names the
  # dialog, so the next run knows whether the file tap or the chooser was the one that missed.
  if grep -q 'text="New folder"' "$OUT/$t-chk.xml" 2>/dev/null; then
    why="the screen is the Files app's New folder dialog (New folder / Folder name / CANCEL / OK), so the tap meant for tadl.txt landed on the toolbar and KeyPort was never asked to open anything"
  elif grep -q 'text="Folder name"' "$OUT/$t-chk.xml" 2>/dev/null; then
    why="the screen is the Files app's folder-name dialog, so the tap meant for tadl.txt landed in the toolbar and KeyPort was never asked to open anything"
  elif [ "$VIEWDOC_FRONT" = 1 ]; then
    why="KeyPort is on screen, but no START line in this call's logcat window shows it was launched by this VIEW intent"
  elif grep -q 'text="KeyPort"' "$OUT/$t-choose.xml" 2>/dev/null; then
    why="the chooser listed KeyPort, but no VIEW launch of it is in this call's logcat window and KeyPort is not on screen now ($t-chk.xml)"
  else
    why="neither KeyPort nor a Files dialog is on screen ($t-chk.xml), and no VIEW launch of KeyPort is in this call's logcat window"
  fi
  if [ "$VIEWDOC_LAUNCHED" = 1 ] && [ "$VIEWDOC_FRONT" = 1 ]; then
    VIEWDOC_OK=1; VIEWDOC_WHY="KeyPort was launched by the VIEW intent from the Files app and is on screen ($t-chk.xml)"
  else VIEWDOC_OK=0; VIEWDOC_WHY="$why"; fi
  echo "viewdoc $t: launched=$VIEWDOC_LAUNCHED front=$VIEWDOC_FRONT ok=$VIEWDOC_OK: $VIEWDOC_WHY" >> "$OUT/chooser-$t-taps.txt"
}
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1; viewdoc tv1d; texts tv1d >/dev/null; shot TV1d
N=$(grep -c 'tadl.txt' "$OUT/tv1d.xml"); D1=$(grep -c 'Cannot open file' "$OUT/tv1d.xml"); N1D=$N; TV1D_OK=${VIEWDOC_OK:-0}; TV1D_WHY=$VIEWDOC_WHY
# THE TAB COUNTS BELOW ONLY MEAN ANYTHING IF THE APP IS THE THING THAT WAS PHOTOGRAPHED. When it is not, the row says which
# screen it actually got instead of reporting zero tabs about the product.
if [ "$TV1D_OK" = 1 ]; then
  res TV1d "VIEW from the Files app (real read grant): tab tadl.txt present ($N), no 'Cannot open file' dialog ($D1, expect 0)" $([ "$N" -ge 1 ] && [ "$D1" = 0 ] && echo 1 || echo 0) "tv1d.xml TV1d.png tv1d-files.png keyport-logcat.txt"
else
  resn TV1d "the Files-app VIEW never reached KeyPort: $TV1D_WHY. The tab counts in tv1d.xml (tadl.txt nodes $N, 'Cannot open file' nodes $D1) describe a screen the app was never on, so they are not a product claim" 0 "tv1d.xml TV1d.png tv1d-files.png keyport-logcat.txt"
fi
# TV5d judges the same surface as TV5 (the Ctrl+E palette, not a welcome screen that the product never restores).
ctrl w; ctrl e
T5W=0; for i in $(seq 1 10); do sleep 1; texts tv5d >/dev/null; grep -q 'content-desc="Close palette"' "$OUT/tv5d.xml" && { T5W=$i; break; }; done
shot TV5d-recents
RN=$(grep -c 'tadl.txt' "$OUT/tv5d.xml"); RB=$(grep -c '1000000[0-9]*' "$OUT/tv5d.xml"); RP5=$(grep -q 'content-desc="Close palette"' "$OUT/tv5d.xml" && echo 1 || echo 0)
if [ "${N1D:-0}" -lt 1 ]; then resn TV5d "the Files-app viewer tab never opened (tab nodes ${N1D:-0}, expect 1+), so the recent-files list cannot be judged; TV1d's view measured ${TV1D_WHY:-an unrecorded screen}" 0 "tv1d.xml TV5d-recents.png"
else res TV5d "Files-app VIEW: the Ctrl+E recent-files palette lists tadl.txt by name (palette open=$RP5 after ${T5W}s, nodes $RN) not a numeric id (nodes $RB, expect 0)" $(tv_recents_ok "$N1D" "$RP5" "$RN" "$RB" && echo 1 || echo 0) "tv5d.xml TV5d-recents.png"; fi
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; viewdoc tv3d; texts tv3d >/dev/null; shot TV3d
N=$(grep -c 'tadl.txt' "$OUT/tv3d.xml")
if [ "${VIEWDOC_OK:-0}" = 1 ]; then
  res TV3d "Files-app VIEW right after launch: tab tadl.txt present ($N)" $([ "$N" -ge 1 ] && echo 1 || echo 0) "tv3d.xml TV3d.png"
else
  resn TV3d "the Files-app VIEW right after launch never reached KeyPort: $VIEWDOC_WHY. The tadl.txt node count ($N) describes a screen the app was never on, so it is not a product claim" 0 "tv3d.xml TV3d.png"
fi
# WEL/CLOSE/TABX: the Welcome tab, Ctrl+W close, and the per-tab close button
fresh clear; sleep 1
  # A PROMPT THAT IS UP IS A SCREEN THE ROW IS NOT MEASURING. The app raises "Allow all files access?" right after a
  # grant, and a dump taken through it reads the dialog as if it were the tree; lib/skipaf.inc.sh exists for exactly
  # that prompt - dismiss it and read it back before anything below is measured.
  skipaf || echo "skipaf: ${SKIPAF_WHY:-the all-files prompt was not dismissed}" >&2
texts wel1 >/dev/null
WT=$(grep -c 'text="Welcome"' "$OUT/wel1.xml"); WN=$(grep -c 'Open file by name' "$OUT/wel1.xml")
shot WEL1
res WEL1 "fresh install: the first tab is the Welcome tab (tab text x$WT) and the full shortcut text 'Open file by name' is visible ($WN)" $([ "$WT" -ge 1 ] && [ "$WN" -ge 1 ] && echo 1 || echo 0) "wel1.xml WEL1.png"

# WEL2: WHAT THE FIRST RUN OFFERS, NOT JUST THAT IT DREW. WEL1 passes when the Welcome tab is up and one shortcut string is
# in it - which is exactly what was true on the run where the panel was offering the wrong thing, so the tab row cannot
# tell a good first run from a bad one. This row reads the offer itself: the open-folder affordance and its shortcut, and
# both paths the palette names. Each count is its own clause in the cell and the missing one is named, so a red here says
# which thing went missing rather than that something did.
# THE SIDEBAR HEADER IS NOT ASSERTED HERE, and the reason is a measurement rather than an omission: on the fresh-clear
# dump this row reads (mb1.xml, 360x780) there is no "No folder" node at all, because the sidebar is closed on the Welcome
# screen. A header assertion here would red on a correct build, which is how a check becomes decorative within a week.
OF=$(grep -c 'text="Open folder"' "$OUT/wel1.xml"); OK=$(grep -c 'text="Ctrl+Shift+O"' "$OUT/wel1.xml")
PN=$(grep -c 'text="Open file by name"' "$OUT/wel1.xml"); WB=$(grep -c 'text="Start typing, or:"' "$OUT/wel1.xml")
MISS=
[ "$OF" -ge 1 ] || MISS="$MISS open-folder-affordance"
[ "$OK" -ge 1 ] || MISS="$MISS folder-shortcut-hint"
[ "$PN" -ge 1 ] || MISS="$MISS palette-open-by-name"
[ "$WB" -ge 1 ] || MISS="$MISS welcome-body"
WEL2CELL="the first run offers: 'Open folder' node x$OF, its Ctrl+Shift+O hint x$OK, palette 'Open file by name' x$PN, the panel body 'Start typing, or:' x$WB"
[ -n "$MISS" ] && WEL2CELL="$WEL2CELL - MISSING:$MISS"
res WEL2 "$WEL2CELL" $([ -z "$MISS" ] && echo 1 || echo 0) "wel1.xml (the fresh-clear dump WEL1 reads)"
ctrl n; sleep 1
texts cl1a >/dev/null
UT=$(grep -c 'text="untitled.txt"' "$OUT/cl1a.xml")
ctrl w; sleep 1
texts cl1b >/dev/null
WB=$(grep -c 'text="Welcome"' "$OUT/cl1b.xml"); UG=$(grep -c 'text="untitled.txt"' "$OUT/cl1b.xml")
res CLOSE1 "Ctrl+W on a clean tab closes it and returns to Welcome when it was the last (untitled before: $UT, expect >=1; after: Welcome x$WB, untitled x$UG, expect 0)" $([ "$UT" -ge 1 ] && [ "$WB" -ge 1 ] && [ "$UG" = 0 ] && echo 1 || echo 0) "cl1a.xml cl1b.xml"
ctrl n; sleep 1
TX1T=0; tapt tx1 '^Close tab untitled.txt$' && TX1T=1; sleep 1
texts tx1b >/dev/null
TW=$(grep -c 'text="Welcome"' "$OUT/tx1b.xml"); TU=$(grep -c 'text="untitled.txt"' "$OUT/tx1b.xml")
shot TABX1
if [ "$TX1T" != 1 ]; then
  resn TABX1 "not measured: the second tab's close button was not on screen to tap" 0 "tx1.xml; no node matching ^Close tab untitled.txt\$ in the dump before the tap, so no close was asked for and the counts in tx1b.xml describe a screen the tap never reached"
else
res TABX1 "tapping the tab close button of a second tab closes it (after: Welcome x$TW, untitled x$TU, expect 0)" $([ "$TW" -ge 1 ] && [ "$TU" = 0 ] && echo 1 || echo 0) "tx1.xml tx1b.xml TABX1.png"
fi
# GUEST: one launcher icon; the guest client is reached from Remote > Join as Guest
adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -p $PKG > "$OUT/launchers.txt" 2>&1
LN=$(grep -cE "^ *$PKG/" "$OUT/launchers.txt")
res GUEST0 "exactly one launcher activity in the manifest (found $LN, expect 1)" $([ "$LN" = 1 ] && echo 1 || echo 0) "launchers.txt"
fresh clear; sleep 1
GM=0; GO=0; GY=
if GY=$(barmenu Remote gstb); then   # the bar scrolls sideways on a phone: Remote is past the right edge until it does
  if tapt gst1 '^Remote$'; then texts gst2 >/dev/null; grep -q 'text="Join as Guest"' "$OUT/gst2.xml" && GM=1; tapt gst3 '^Join as Guest$' && { sleep 2; texts gst4 >/dev/null; grep -q 'text="KeyPort Terminal"' "$OUT/gst4.xml" && grep -q 'text="LINK"' "$OUT/gst4.xml" && GO=1; }; fi
fi
bar_home "$GY"
shot GUEST1
res GUEST1 "Remote menu has 'Join as Guest' ($GM) and tapping it opens the guest pairing screen ($GO); the bar was swiped along its own y=${GY:-unknown} to reach Remote" $(guest_ok "$GM" "$GO" && echo 1 || echo 0) "gst2.xml gst4.xml GUEST1.png"
adb shell input keyevent 4; sleep 1
# TA: first terminal open on a fresh install must not block the UI thread (busybox applets unpack in the background)
fresh clear; sleep 1
adb logcat -c; T0=$(date +%s)
adb shell input keycombination $CTRL 68; sleep 1
texts ta1h >/dev/null; TAH=$(grep -c 'Terminal [0-9]/[0-9]' "$OUT/ta1h.xml")
TAF=0; if tapt ta1f '^File$'; then texts ta1m >/dev/null; TAF=$(grep -c 'text="Save"' "$OUT/ta1m.xml"); adb shell input keyevent 111; sleep 1; else TAF=-1; fi
T1=$(date +%s); shot TA1-open
res TA1 "first terminal open on a fresh install keeps the UI responsive (terminal header drawn: $TAH, File menu answered: $TAF (-1 = menu bar not reachable with the terminal open), ${T1}-${T0} s elapsed incl. dumps)" $([ "$TAH" -ge 1 ] && [ "$TAF" != 0 ] && echo 1 || echo 0) "ta1h.xml ta1m.xml TA1-open.png"
rm -f /tmp/ta1.txt; adb shell rm -f /sdcard/Download/ta1.txt
TAOK=0; for i in $(seq 1 10); do adb shell input keycombination $CTRL 68 >/dev/null 2>&1; line "echo TA1OK > /sdcard/Download/ta1.txt"; sleep 2; adb shell cat /sdcard/Download/ta1.txt 2>/dev/null | tr -d '\r' > "$OUT/ta1.txt"; grep -q TA1OK "$OUT/ta1.txt" && { TAOK=1; break; }; done
{ echo "--- preparing shell / terminal lines"; grep -i 'preparing shell\|python: runtime' "$OUT/logcat-full.txt"; } >> "$OUT/keyport-logcat.txt" 2>&1
res TA2 "within ~20 s of the first open the shell runs a command (file written: $TAOK)" $TAOK "ta1.txt (the file the shell wrote, copied off the device on the attempt that decided this row)"
# TERMRESIZE1: the soft keyboard opening/closing must not send a SIGWINCH storm to the shell
fresh clear; sleep 1
adb shell rm -f /sdcard/Download/winch.txt
adb shell input keycombination $CTRL 68; sleep 6
WS=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1); WW=${WS%x*}; WH=${WS#*x}
# THE TRAP PROVES IT ARMED, IN THE SAME LINE THAT ARMS IT. 'echo ARMED' runs only when the trap builtin returned 0, and
# writing it proves this shell can write the file at all. The file is cleared first in that same line, so every W after
# it is a SIGWINCH the armed trap recorded; clearing it afterwards from adb, as this row used to, would have thrown the
# proof away and left a zero indistinguishable from a trap that never ran.
line 'rm -f /sdcard/Download/winch.txt; trap "echo W >> /sdcard/Download/winch.txt" WINCH && echo ARMED >> /sdcard/Download/winch.txt'; sleep 2
for i in 1 2 3; do
  adb shell input tap $((WW/2)) $((WH/2)); sleep 2
  adb shell dumpsys input_method | grep -q 'mInputShown=true' && { adb shell input keyevent 4; sleep 2; }
done
sleep 2; shot TERMRESIZE1
adb shell cat /sdcard/Download/winch.txt 2>/dev/null | tr -d '\r' > "$OUT/winch.txt" || true
ARMED=$(grep -c '^ARMED$' "$OUT/winch.txt" || true); WL=$(grep -c '^W$' "$OUT/winch.txt" || true)
TRV=$(termresize_ok "$ARMED" "$WL")
if [ ! -s "$OUT/winch.txt" ]; then
  resn TERMRESIZE1 "keyboard shown/hidden 3 times sends the shell few window-size signals, counted only once the trap armed" 0 "not measured: 'adb shell cat /sdcard/Download/winch.txt' $( [ -e "$OUT/winch.txt" ] && echo "wrote no bytes into winch.txt" || echo "never created winch.txt" ), so the trap's own marker was never read and a zero count would be the file's silence rather than a shell that saw no resize (winch.txt TERMRESIZE1.png)"
elif [ "$TRV" = 2 ]; then
  resn TERMRESIZE1 "keyboard shown/hidden 3 times sends the shell few window-size signals, counted only once the trap armed" 0 "the trap never armed in the shell (ARMED lines '${ARMED:-empty}', W lines '${WL:-empty}'), so a zero here would not mean the shell saw no resize (winch.txt TERMRESIZE1.png)"
else
  res TERMRESIZE1 "keyboard shown/hidden 3 times sends the shell few window-size signals, counted only once the trap armed (SIGWINCH lines: $WL, expect <= 6; ARMED $ARMED)" "$TRV" "winch.txt (the trap's own file, copied off the device) TERMRESIZE1.png"
fi
res TERMRESIZE1-CTL "the TERMRESIZE1 verdict refuses a zero when the trap never armed, passes a zero when it did, and reds a storm" $([ "$(termresize_ok 1 0)" = 1 ] && [ "$(termresize_ok 1 3)" = 1 ] && [ "$(termresize_ok 1 6)" = 1 ] && [ "$(termresize_ok 1 7)" = 0 ] && [ "$(termresize_ok 0 0)" = 2 ] && [ "$(termresize_ok 0 4)" = 2 ] && [ "$(termresize_ok '' 3)" = 2 ] && [ "$(termresize_ok 1 '')" = 2 ] && echo 1 || echo 0) "armed and no resize -> 1; armed and 3 -> 1; armed and 6 (the bound) -> 1; armed and 7 -> 0; never armed and no resize -> 2; a count with no proof of arming -> 2; an empty ARMED reading -> 2; an empty count reading -> 2"
# touch focus. Open terminal, then tap panes and watch the focus marker in the terminal header and the IME target.
fresh clear
txt "alpha"; adb shell input keycombination $CTRL 68; sleep 2   # Ctrl+` focuses the terminal
xy=$(tap_text th 'Terminal [0-9]/[0-9]') ; HX=${xy% *}; HY=${xy#* }
res TT0 "terminal header found (xy=$xy)" $([ -n "$xy" ] && echo 1 || echo 0) "th.xml"
TH=($(termhdr tt1pre)); raw tt1pre; B0=$(borderblue tt1pre ${TH[1]} ${TH[2]} ${TH[3]})
adb shell input tap $HX $((HY-300)); sleep 1.5; TH=($(termhdr tt1)); G1=${TH[0]}; raw tt1; B1=$(borderblue tt1 ${TH[1]} ${TH[2]} ${TH[3]}); shot TT1
res TT1 "with the terminal fullscreen a tap on its surface keeps focus on it (header node $G1, expect 1; blue border samples before $B0 after $B1 of 40, expect >=4 both)" $([ "$G1" = 1 ] && [ "${B0:-0}" -ge 4 ] && [ "${B1:-0}" -ge 4 ] && echo 1 || echo 0) "TT1.png tt1.xml tt1pre.raw tt1.raw"
xy=$(tap_text tt1x '^Close terminal$') && adb shell input tap $xy; sleep 1.5   # the header x closes the fullscreen terminal, editor returns
# ONE READING, AND THAT IS RIGHT HERE: this is a single focus tap with no keyboard to move the editor's bottom edge
# between the reading and the tap, so a per-attempt derivation would re-read the same screen.
if editor_point tt1bpoint; then
  adb shell input tap $EP_X $EP_Y; sleep 1.5; TH=($(termhdr tt1b)); G1B=${TH[0]}; shot TT1b-editor-tap
  T1B_EV="tap ${EP_X},${EP_Y} derived from ${EP_EV}"
else
  G1B=""; T1B_EV="no tap was made: $EDITOR_POINT_WHY"
fi
adb shell input keycombination $CTRL 68; sleep 2   # reopen the terminal for the TT2/TT3 focus rows
if [ -z "$G1B" ]; then
  resn TT1b "after closing the terminal, tapping the editor moves focus to it (terminal header nodes none, expect 0)" 0 "$T1B_EV"
else
  res TT1b "after closing the terminal, tapping the editor moves focus to it (terminal header nodes $G1B, expect 0; $T1B_EV)" $([ "$G1B" = 0 ] && echo 1 || echo 0) "TT1b-editor-tap.png tt1b.xml tt1bpoint.xml"
fi
adb shell dumpsys input_method | grep -q 'mInputShown=true' && alive && { adb shell input keyevent 4; sleep 1; }   # the soft keyboard squeezes the editor away: hide it first
# THE TT2 PRECONDITION TAP IS DERIVED TOO, AND ANCHORED UNDER THE TAB STRIP. With the terminal panel open the panel takes
# the bottom of the editor column, so the column's midpoint can fall inside the panel - in a squeezed landscape window it
# would - while just below the tab strip is inside the editor whatever is below it. A precondition that taps a constant
# reds TT2 on a geometry change, and the row that reds would not be the row that is wrong.
if editor_point tt2point top; then
  adb shell input tap $EP_X $EP_Y; sleep 1.5; T2_EV="tap ${EP_X},${EP_Y} derived from ${EP_EV}"
else
  T2_EV="no precondition tap was made: $EDITOR_POINT_WHY"
fi
xy=$(tap_text tt2h 'Terminal [0-9]/[0-9]'); HX=${xy% *}; HY=${xy#* }   # locate the header after the layout settled
TH=($(termhdr tt2pre)); raw tt2pre; PB=($(panebounds tt2pre))
# BOTH BORDER READS CONSUME THEIR STATUS. borderleft exits 2 for a raw it could not open or that is shorter than its
# header, so a bare assignment would kill the script under set -e or leave the string UNREAD in a variable the branch
# below compares as a number. An empty B2P is carried to the verdict, which abstains rather than choosing.
B2P=""; if ! B2P=$(borderleft tt2pre ${TH[1]} ${TH[2]}); then B2P=""; fi
for k in 1 2 3; do [ -z "$B2P" ] && break; [ "${B2P:-0}" -le 3 ] && break; adb shell input keyevent 136; sleep 1; raw tt2pre; if ! B2P=$(borderleft tt2pre ${TH[1]} ${TH[2]}); then B2P=""; fi; done   # F6 cycles focus to the editor when the tap did not take it
adb shell input tap $HX $((HY+150)); sleep 1.5; TH=($(termhdr tt2)); G2=${TH[0]}; raw tt2; PB=($(panebounds tt2)); B2=$(borderleft tt2 ${TH[1]} ${TH[2]}); shot TT2
if [ -z "$B2P" ]; then
  # A CAPTURE THAT FAILED IS NOT A PRECONDITION THAT FAILED. The default 9 that used to sit in the comparison sent an empty
  # value down the branch that says the editor never took focus - a failed read blaming the product, which is the defect
  # this ratchet exists to remove. The reason names the raw dump, so a reader can tell which of the two did not happen.
  resn TT2 "tap in the terminal moves focus from the editor to it" 0 "the raw dump taken before the tap (tt2pre.raw) was not written or is shorter than its header, so the terminal border could not be read - a border of 0 here would be the capture and not the pane, and the row abstains instead of reporting a focus it never saw ($T2_EV)"
elif [ "${B2P:-9}" -gt 3 ]; then resn TT2 "the editor never took focus before the tap (terminal border pixels $B2P of 40, expect <=3): the precondition failed, the row cannot judge" 0 "TT2.png tt2pre.raw $T2_EV"
else res TT2 "tap in the terminal moves focus from the editor to it (blue pixels on the terminal pane left border below its header with the editor focused $B2P of 40, expect <=3; after the tap $B2, expect >=8; header node $G2, expect 1)" $([ "$G2" = 1 ] && [ "${B2P:-9}" -le 3 ] && [ "${B2:-0}" -ge 8 ] && echo 1 || echo 0) "TT2.png tt2.xml tt2pre.raw tt2.raw $T2_EV"; fi
adb shell dumpsys input_method > "$OUT/ime-term.txt"; grep -E "^ *mServedView=|mInputShown|mCurFocusedWindow" "$OUT/ime-term.txt" | head -5 > "$OUT/TT3-ime.txt"
SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-term.txt")
res TT3 "after tapping the terminal the IME is attached to the terminal view, not the editor (${SV:-no mServedView})" $(echo "$SV" | grep -qi "TerminalPane" && echo 1 || echo 0) "TT3-ime.txt"
xy=$(tap_text tt4x '^Close terminal$') && adb shell input tap $xy; sleep 1.5   # close the terminal so the editor is the only surface
# The IME re-attaches asynchronously after the terminal panel closes. On 04a6c640c the served view was the editor;
# on 67d9c6f56, with the same product code, it was still a detached ImeBridge (bounds 0,0-3,3) when the row read it
# 1.5 s after the close. So tap and read, bounded, and print how long it took and the last read: the assert is
# unchanged (the served view must be the editor) and a view that never becomes the editor is still a FAIL.
# PER ATTEMPT, the same reasoning as TT5: the tap that attaches the IME has to land on the editor the loop is looking at
# now, and if the keyboard comes up mid-loop the editor's bottom edge has moved since the previous reading.
# AN ANCHOR THAT IS NOT THERE YET IS A TRANSITION, NOT A VERDICT ON THE ROW. editor_point reads the status bar's span and
# the tab node out of one dump and gives up after three reads a second apart, and this loop used to take that first
# exhausted budget as the end of the row: three seconds after a terminal close, on a runner whose layout had not settled,
# TT4 wrote NO-SIGNAL having made no tap at all. The gap was real - the dump carried neither reading - but the row had
# seven more attempts it never spent. The point is derived again on every attempt now, and the row reports the no-anchor
# gap only when its own eight attempts are spent: the same bound the served-view read has, and 24s of settling instead of
# 3. The assert is unchanged - a view that never becomes the editor is still a FAIL, and a row that never found its
# anchor is still NO-SIGNAL, with the cause named.
# no-signal allowed: TT4 token=no-anchor-node - the row taps a point it derives from two readings in one dump, the status bar's "Ln n, Col n"
# span and the tab strip's file node, and a dump taken while the terminal is closing can carry neither: when its eight
# attempts find no anchor the row makes no tap, so whether the IME attaches to the editor was never exercised.
# Allowance until 2026-12-27
T4W=0; T4WHY=""; EP_EV=""; EP_X=""; EP_Y=""
for i in $(seq 1 8); do
  sleep 1; adb shell dumpsys input_method > "$OUT/ime-ed.txt"; SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-ed.txt")
  echo "$SV" | grep -qiE "KpEditor|CodeEditor" && { T4W=$i; T4WHY=""; break; }
  if ! editor_point tt4point; then T4WHY="$EDITOR_POINT_WHY"; continue; fi
  T4WHY=""; adb shell input tap $EP_X $EP_Y
done
SV=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-ed.txt" 2>/dev/null)
if [ -n "$T4WHY" ]; then
  resn TT4 "with the terminal hidden, tapping the editor attaches the IME to the editor (${SV:-none}; attached on read ${T4W:-0} of 8)" 0 "no-anchor-node: no tap was made: $T4WHY"
elif [ ! -s "$OUT/ime-ed.txt" ] || ! grep -q 'mServedView' "$OUT/ime-ed.txt"; then
  resn TT4 "with the terminal hidden, tapping the editor attaches the IME to the editor (${SV:-none}; attached on read ${T4W:-0} of 8)" 0 "not measured: the dumpsys input_method read holds no mServedView field at all, so an empty served view would be a failed read and not an editor without the IME (ime-ed.txt tt4point.xml)"
else
  # THE EVIDENCE NAMES THE FILES THIS PATH ACTUALLY WROTE. The loop breaks the moment the served view is the editor, so a
  # keyboard that was already attached on read 1 never calls editor_point and never writes tt4point.xml - and this row
  # cited it anyway, which the certified-dump guard reads as a PASS standing on a file that is not there (run
  # 51444792330: TT4 measured PASS and cited a dump its no-tap branch never wrote). The tap is named when one was made
  # and the dump is cited when it exists; when neither happened the row says the IME was already attached, which is what
  # it measured.
  T4E="ime-ed.txt"
  [ -s "$OUT/tt4point.xml" ] && T4E="$T4E tt4point.xml"
  if [ -n "${EP_X:-}" ]; then
    res TT4 "with the terminal hidden, tapping the editor attaches the IME to the editor (${SV:-none}; attached on read ${T4W:-0} of 8; tap ${EP_X},${EP_Y} derived from ${EP_EV:-none})" $(echo "$SV" | grep -qiE "KpEditor|CodeEditor" && echo 1 || echo 0) "$T4E"
  else
    res TT4 "with the terminal hidden, the IME is attached to the editor (${SV:-none}; attached on read ${T4W:-0} of 8, no tap was made because the served view was the editor on that read, so no anchor dump exists and none is cited)" $(echo "$SV" | grep -qiE "KpEditor|CodeEditor" && echo 1 || echo 0) "$T4E"
  fi
fi
# TT5 MEASURES A TAP, SO IT MAKES ITS OWN TAP AND READS AFTER IT. TT4's loop writes ime-ed.txt BEFORE its tap
# (`sleep; dumpsys; if served==editor then break; tap`), and closing the terminal hands the editor the IME without
# raising the keyboard, so a build whose close already serves the editor breaks the loop on read 1 with
# mInputShown=false and this row then counted the terminal close instead of a tap. Run 50458056024's qa_touch leg
# read `attached on read 1 of 8` (TT4 PASS) and `mInputShown=true count 0` (TT5 FAIL) out of that one dump, and a
# reproduction on 2026-12-19 (emulator-5560, portrait and 2400x1080 landscape, a557b3-style build) showed the
# keyboard up after one tap in both geometries - the red belonged to the reading point, not to the app. The keyboard
# is read here, in its own file, after this row's own tap, bounded to five attempts like TT4, and the last read is
# printed with the served view.
# THE POINT IS DERIVED PER ATTEMPT: the keyboard appearing moves the editor's bottom edge, and a point derived from the
# screen before it appeared is the right point for the tap that brings it up, not for the next attempt.
T5W=0; IMS=0; T5WHY=""; EP_EV=""; EP_X=""; EP_Y=""
for i in $(seq 1 5); do
  if ! editor_point tt5point; then T5WHY="$EDITOR_POINT_WHY"; break; fi
  adb shell input tap $EP_X $EP_Y; sleep 1
  adb shell dumpsys input_method > "$OUT/ime-ed-shown.txt"
  IMS=$(grep -c "mInputShown=true" "$OUT/ime-ed-shown.txt"); T5W=$i
  [ "$IMS" -ge 1 ] && break
done
SV5=$(grep -m1 -E '^ *mServedView=' "$OUT/ime-ed-shown.txt" 2>/dev/null)
if [ -n "$T5WHY" ]; then
  resn TT5 "soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count $IMS after tap $T5W of 5; served ${SV5:-none})" 0 "no tap was made: $T5WHY"
elif [ ! -s "$OUT/ime-ed-shown.txt" ] || ! grep -q 'mInputShown' "$OUT/ime-ed-shown.txt"; then
  resn TT5 "soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count $IMS after tap $T5W of 5; served ${SV5:-none})" 0 "not measured: the dumpsys input_method read holds no mInputShown field at all, so a count of 0 would be a failed read rather than a keyboard that stayed down (ime-ed-shown.txt tt5point.xml)"
else
  res TT5 "soft keyboard appears on tapping the editor (needs hw.keyboard=no; mInputShown=true count $IMS after tap $T5W of 5; tap ${EP_X},${EP_Y} derived from ${EP_EV}; served ${SV5:-none})" $([ "$IMS" -ge 1 ] && echo 1 || echo 0) "ime-ed-shown.txt tt5point.xml"
fi
# terminal switch keeps focus in the terminal (review finding on a1fa2467)
adb shell input keycombination $CTRL $SHIFT 68; sleep 2; adb shell input keycombination $CTRL 92 2>/dev/null; sleep 0.5
adb shell input keycombination $CTRL 93; sleep 1.5; TH=($(termhdr tt6)); G6=${TH[0]}; raw tt6; B6=$(borderblue tt6 ${TH[1]} ${TH[2]} ${TH[3]})
res TT6 "new terminal then Ctrl+PgUp keeps focus on the terminal (header node $G6, expect 1; blue border $B6 of 40, expect >=4)" $([ "$G6" = 1 ] && [ "${B6:-0}" -ge 4 ] && echo 1 || echo 0) "tt6.xml tt6.raw"
# ===== GATE: basic touch behaviour on a phone (user report on s4). Every APK sent to the user must pass these. =====
fresh clear
adb shell wm size > "$OUT/wmsize.txt"; WH=$(grep -o '[0-9]*x[0-9]*' "$OUT/wmsize.txt" | tail -1); SW=${WH%x*}; SH=${WH#*x}
for i in 1 2 3 4 5 6; do line "row $i text"; done
xy=$(tap_text g0 'untitled'); TX=${xy% *}; TY=${xy#* }
ET=$(grep -o 'class="io.github.rosemoe.sora.widget.CodeEditor"[^>]*bounds="\[[0-9]*,[0-9]*\]' "$OUT/g0.xml" | grep -o '\[[0-9]*,[0-9]*\]$' | tr -d '[]' | cut -d, -f2)
if [ -n "$ET" ]; then ETSRC="the editor node's own top edge ($ET)"; else ET=$((TY+70)); ETSRC=""; fi
EX1=$(editor_x_from g0) || EX1=$((SW/2))
# GT1: a tap on the first text line puts the caret on line 1.
# THREE THINGS THIS ROW COULD NOT DO, none of them a question about the build.
# (1) IT DID NOT PROVE THE TAP LANDED. It tapped and then read the status line, so a tap that never reached the editor
#     inherited whatever caret the screen already showed and the verdict described a screen nobody had touched. That is
#     ACCEPT-ESC-TAP's defect (merged_flip_rows.sh:486, tapped=no -> FAIL), and it is why this row belongs to the
#     swallowed-action family (todo-01MAJ56TSQ197B45P1GFR88KJB) rather than to a docs note.
# (2) THE CARET IS MOVED OFF LINE 1 BEFORE THE TAP. It goes to line 3 and the status is read BEFORE the tap, so "Ln 1"
#     afterwards is a change the tap caused rather than a state that was already on screen. A screen that will not leave
#     line 1 is a setup this row could not establish, and it says so instead of passing.
# (3) THE VERDICT MEASURES THE CLAIM. The claim is the LINE. The column is read as a live reading (a number, not the
#     absence of a status line) and is NOT asserted, because where a tap puts the caret inside a line depends on the
#     glyph it landed next to. The prose below says so, so nothing claims a position the guard cannot see.
# AND THE TARGET IS READ, NOT GUESSED: without the editor's own top edge the tap would go to a number derived from the
# tab strip, which is not where the first text line is.
adb shell input keyevent $(keycode_of down) $(keycode_of down); sleep 1
# NON-EMPTINESS IS THIS ROW'S SIGNAL, NOT A LAZY TEST. The app clears cursorText to "" on a doc-less
# editor (MainActivity.kt:2363), so a non-empty status line is what proves that the editor has a document here. If that
# behaviour changes, revisit this row; do not "tighten" it into a value comparison on its own.
S0=$(status g1); for k in 1 2 3 4 5 6; do [ -n "$S0" ] && break; sleep 1; S0=$(status g1); done
adb shell input tap ${EX1:-$((SW/2))} $((ET+30)); sleep 1; S1=$(status g2); for k in 1 2 3 4 5 6; do [ -n "$S1" ] && break; sleep 1; S1=$(status g2); done
if [ -z "$ETSRC" ]; then
  resnc GT1 "the editor's own node is not on the captured screen, so this row has no first text line to tap and the tap would land on a number derived from the tab strip" "g0.xml"
elif ! echo "$S0" | grep -qE 'Ln [2-9]'; then
  resnc GT1 "the caret could not be moved off line 1 before the tap (read '$S0'), so a tap that lands and a tap that never arrives would read the same" "g1.xml"
elif [ "$S1" = "$S0" ]; then
  resnc GT1 "the tap on the first text line did not reach its target: the caret read '$S0' before the tap and '$S1' after it, so nothing moved and this row judged no tap" "g1.xml g2.xml"
else
  res GT1 "tap on the first text line moves the caret to line 1 (the line is asserted, the column is read and not asserted; before the tap '$S0', after '$S1')" $(echo "$S1" | grep -qE 'Ln 1, Col [0-9]+' && echo 1 || echo 0) "g0.xml g1.xml g2.xml"
fi
# GT2 editor drag scroll: open a long file, swipe, the screen must change
seq 1 300 | sed 's/^/long line number /' > /tmp/long.txt; adb push /tmp/long.txt /sdcard/Download/long.txt >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/long.txt >/dev/null 2>&1
viewi long.txt gt2; sleep 5; H0=$(sha); adb shell input swipe $((SW/2)) $((SH/2)) $((SW/2)) $((SH/5)) 300; sleep 1; H1=$(sha); shot GT2-scrolled; texts gt2b >/dev/null; CE2=$(grep -c 'class="io.github.rosemoe.sora.widget.CodeEditor"' "$OUT/gt2b.xml")
# THE EDITOR DRAWS ITS TEXT ON A CANVAS, so the scroll offset is not in the dump and the whole-screen hash is the only
# reading there is - the claim says so instead of implying a measured scroll. What the dump can still do is prove the row
# was looking at the editor: a drag that closed it, or a gesture that never landed (an identical screen), is NO-SIGNAL
# about scrolling rather than a verdict, the rule R01B-SCROLL already follows.
if [ "${CE2:-0}" -lt 1 ]; then
  resn GT2 "finger drag scrolls the editor (canvas: the whole-screen hash is the reading)" 0 "no CodeEditor node in gt2b.xml after the drag, so the editor had left the screen and this row cannot say it scrolled"
elif [ "$H0" = "$H1" ]; then
  resn GT2 "finger drag scrolls the editor (canvas: the whole-screen hash is the reading)" 0 "the screen is byte-identical after the drag ($H0), so the gesture never reached the editor"
else
  res GT2 "finger drag scrolls the editor (canvas: the whole-screen hash is the reading)" 1 "screen $H0 -> $H1 across the drag, editor still on screen (CodeEditor nodes $CE2 in gt2b.xml); GT2-scrolled.png"
fi
# GT3 tab switching by touch
fresh clear; txt "tab one"; ctrl n; txt "tab two"; sleep 1
xy=$(tap_text g3 'untitled'); [ -n "$xy" ] && { adb shell input tap $xy; sleep 1; }
texts g3b >/dev/null; shot GT3
# THE ACTIVE TAB IS THE EDITOR BUFFER: after Ctrl+N and typing 'tab two' the second tab is active (buffer 'tab two');
# tapping the first tab must switch the editor to 'tab one'. The Code editor node's text is the whole document, so the
# buffer text in g3b.xml is the machine signal - no screenshot judgement needed.
G3BUF=$(python3 - "$OUT/g3b.xml" <<'PYX'
import re, html, sys
x = open(sys.argv[1], errors='ignore').read()
m = re.search(r'<node[^>]*content-desc="Code editor"[^>]*>', x)
if not m: print("none"); sys.exit(0)
t = re.search(r' text="([^"]*)"', m.group(0))
print(repr(html.unescape(t.group(1))) if t else "none")
PYX
)
res GT3 "tapping the first tab switches to it (editor buffer after tap: $G3BUF, expect 'tab one')" $(echo "$G3BUF" | grep -q "'tab one'" && echo 1 || echo 0) "g3b.xml GT3.png (editor buffer text read from the Code editor node)"
# GT4 soft keyboard opens on editor tap and stays for terminal tap
xy=$(tap_text g4 'untitled'); EX4=$(editor_x_from g4) || EX4=$((SW/2)); adb shell input tap ${EX4:-$((SW/2))} $((${xy#* }+120)); sleep 2
adb shell dumpsys input_method > "$OUT/gt4-im.txt" 2>&1 || true; K1=$(grep -c "mInputShown=true" "$OUT/gt4-im.txt"); shot GT4-keyboard
if grep -q 'mInputShown' "$OUT/gt4-im.txt"; then
res GT4 "tapping the editor opens the soft keyboard (mInputShown count $K1)" $([ "$K1" -ge 1 ] && echo 1 || echo 0) "gt4-im.txt (dumpsys input_method as this row read it) GT4-keyboard.png"
else
resn GT4 "tapping the editor opens the soft keyboard (mInputShown count $K1)" 0 "not measured: the dumpsys input_method read holds no mInputShown field at all, so a count of 0 would be a failed read rather than a keyboard that stayed down (gt4-im.txt GT4-keyboard.png)"
fi
# GT5 terminal is a real shell (not a stub prompt): arithmetic and redirection must work
if editor_point gt5cpre top; then adb shell input tap $EP_X $EP_Y; sleep 1; fi
TH=($(termhdr gt5c0)); C0=${TH[0]}
adb shell input keycombination $CTRL 68; sleep 1.5; TH=($(termhdr gt5c1)); C1=${TH[0]}; raw gt5c1; C1B=$(borderblue gt5c1 ${TH[1]} ${TH[2]} ${TH[3]}); shot GT5c-ctrl-backtick
if [ -s "$OUT/gt5c1.xml" ]; then
res GT5c "Ctrl+backtick opens the terminal focused (header node before $C0 expect 0, after $C1 expect 1; blue border $C1B of 40, expect >=4)" $([ "$C0" = 0 ] && [ "$C1" = 1 ] && [ "${C1B:-0}" -ge 4 ] && echo 1 || echo 0) "GT5c-ctrl-backtick.png gt5c1.xml gt5c1.raw"
BN=$(grep -o "Folders look empty" "$OUT/gt5c1.xml" | wc -l); res GT5d "terminal opened with no project folder shows no all-files banner (nodes $BN, expect 0; the banner appears only with a shared-storage folder open and no access, GAP-FS-DENIED covers that case)" $([ "$BN" = 0 ] && [ "$C1" = 1 ] && echo 1 || echo 0) "gt5c1.xml"
else
resn GT5c "Ctrl+backtick opens the terminal focused (header node before $C0 expect 0, after $C1 expect 1; blue border $C1B of 40, expect >=4)" 0 "not measured: gt5c1.xml $( [ -e "$OUT/gt5c1.xml" ] && echo "holds no bytes" || echo "was never written" ), so neither the header node nor the banner could be read off this screen (GT5c-ctrl-backtick.png)"
resn GT5d "terminal opened with no project folder shows no all-files banner (nodes $BN, expect 0)" 0 "not measured: gt5c1.xml $( [ -e "$OUT/gt5c1.xml" ] && echo "holds no bytes" || echo "was never written" ), and a zero from a dump that does not exist is the absence of a reading rather than the absence of a banner"
fi
adb shell rm -f /sdcard/Download/kp2.txt
xy=$(tap_text g5 'Terminal [0-9]/[0-9]'); adb shell input tap ${xy% *} $((${xy#* }+200)); sleep 2
txt 'echo $((20+22)) > /sdcard/Download/kp2.txt'; key enter; sleep 2
adb shell cat /sdcard/Download/kp2.txt 2>/dev/null > "$OUT/kp2.txt" || true
V=$(tr -d '\r' < "$OUT/kp2.txt")
res GT5 "local terminal runs a real shell: echo \$((20+22)) > file gives '$V' (expect 42)" $([ "$V" = 42 ] && echo 1 || echo 0) "kp2.txt (the file the shell wrote, copied off the device)"
# GT6 terminal drag scroll: fill the terminal, then swipe down inside it; the screen must change
for i in $(seq 1 60); do txt "echo line$i"; key enter; done; sleep 1
xy=$(tap_text g6 'Terminal [0-9]/[0-9]'); HX=${xy% *}; HY=${xy#* }
SY=$((HY+120)); xyb=$(tap_text g6b "Allow all files access") && SY=$((${xyb#* }+60))   # the all-files banner sits under the header: start the swipe below it, inside the pane
T0=$(sha); adb shell input swipe $HX $SY $HX $((SY+380)) 300; sleep 1; T1=$(sha); shot GT6-term-scrolled; texts gt6b >/dev/null; TP6=$(grep -c 'class="app.keyport.ide.TerminalPane"' "$OUT/gt6b.xml")
# The terminal is a canvas too, so the hash is the reading and the claim names it; the dump proves the pane was still
# there and that the gesture landed, and says NO-SIGNAL when either fails.
if [ "${TP6:-0}" -lt 1 ]; then
  resn GT6 "finger drag scrolls terminal history (canvas: the whole-screen hash is the reading)" 0 "no TerminalPane node in gt6b.xml after the drag, so the terminal had left the screen and this row cannot say it scrolled"
elif [ "$T0" = "$T1" ]; then
  resn GT6 "finger drag scrolls terminal history (canvas: the whole-screen hash is the reading)" 0 "the screen is byte-identical after the drag ($T0), so the gesture never reached the terminal"
else
  res GT6 "finger drag scrolls terminal history (canvas: the whole-screen hash is the reading)" 1 "screen $T0 -> $T1 across the drag, terminal still on screen (TerminalPane nodes $TP6 in gt6b.xml); GT6-term-scrolled.png"
fi
# GT7 tap in the terminal gives it focus and the keyboard
adb shell input tap $HX $((HY+200)); sleep 1.5; TH=($(termhdr g7)); G7=${TH[0]}; raw g7; B7=$(borderblue g7 ${TH[1]} ${TH[2]} ${TH[3]})
res GT7 "tapping the terminal focuses it (header node $G7, expect 1; blue border $B7 of 40, expect >=4)" $([ "$G7" = 1 ] && [ "${B7:-0}" -ge 4 ] && echo 1 || echo 0) "g7.xml g7.raw"
shot GT8-font
resm GT8 "terminal font and size readable (judge GT8-font.png: monospace, same scale as editor, no clipped glyphs)" 1 "GT8-font.png"
# ===== GATE: first-launch human flow =====
fresh clear
shot HF0-first-launch; texts hf0 >/dev/null
res HF0 "first launch shows the welcome shortcuts (Ctrl+P text present)" $(grep -q 'Ctrl+P' "$OUT/hf0.xml" && echo 1 || echo 0) "hf0.xml HF0-first-launch.png"
txt "hello"; S=$(status hf1)
res HF1 "typing on first launch reaches the editor (status '$S')" $(echo "$S" | grep -q 'Col 6' && echo 1 || echo 0) "hf1.xml"
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
S2=$(status hf2); shot HF2-landscape
res HF2 "rotate to landscape keeps text and the status bar ('$S2')" $(echo "$S2" | grep -q 'Col 6' && echo 1 || echo 0) "hf2.xml HF2-landscape.png"
adb shell settings put system user_rotation 0; sleep 3; S3=$(status hf3)
res HF3 "rotate back keeps text ('$S3')" $(echo "$S3" | grep -q 'Col 6' && echo 1 || echo 0) "hf3.xml"
xy=$(tap_text h4 'Terminal [0-9]/[0-9]'); [ -z "$xy" ] && { ctrl j; sleep 3; xy=$(tap_text h4b 'Terminal [0-9]/[0-9]'); }
adb shell input tap ${xy% *} $((${xy#* }+150)); sleep 2
adb shell rm -f /sdcard/Download/ls.txt; txt 'ls /system > /sdcard/Download/ls.txt'; key enter; sleep 2
adb shell cat /sdcard/Download/ls.txt 2>/dev/null > "$OUT/ls.txt" || true
L=$(wc -c < "$OUT/ls.txt" | tr -d '\r ')
LB=$(grep -c '^bin$' "$OUT/ls.txt" || true)
if [ ! -s "$OUT/ls.txt" ]; then
resn HF4 "'ls' lists a directory in the terminal: ls /system > file has bytes '${L:-0}' and the line 'bin' (${LB:-0})" 0 "not measured: 'adb shell cat /sdcard/Download/ls.txt' $( [ -e "$OUT/ls.txt" ] && echo "wrote no bytes into ls.txt" || echo "never created ls.txt" ), so neither the byte count nor the 'bin' line was read off the shell's own file"
else
res HF4 "'ls' lists a directory in the terminal: ls /system > file has bytes '${L:-0}' and the line 'bin' (${LB:-0}); the shared Download dir is not used because an app without storage permission sees none of its files" $([ "${L:-0}" -gt 0 ] 2>/dev/null && [ "${LB:-0}" -ge 1 ] 2>/dev/null && echo 1 || echo 0) "ls.txt (the listing the shell wrote, copied off the device)"
fi
txt "clear"; key enter; sleep 1.5; shot HF5-clear
resm HF5 "'clear' empties the terminal, no 'Unknown command' (judge HF5-clear.png)" 1 "HF5-clear.png"
adb shell input keycombination $CTRL 68; sleep 1; ctrl p; sleep 1.5; texts hf6 >/dev/null; shot HF6-palette
res HF6 "Ctrl+P opens the palette after the terminal was used (input row present)" $(grep -qE 'text="(&gt;|>|)[^"]*"' "$OUT/hf6.xml" && grep -q 'EditText\|text="[^"]*"' "$OUT/hf6.xml" && echo 1 || echo 0) "HF6-palette.png (weak, judge image)"
# ===== MB: on-screen menu bar (every shortcut needs a touch option in a proper place) =====
# MB1: the bar scrolls horizontally, so one dump is only what fits on a 1080-wide screen. Swipe ALONG the bar's own
# y, which the dump reports, and judge the union of the dumps: 11 groups is the whole set. The row used to swipe at
# y=165, which is under the bar (the bar sits at y=74), so both dumps were identical, it could only ever report 9/11,
# and it had to call that NO-SIGNAL in portrait - a row that could not see its subject. It is a hard verdict now.
fresh clear; sleep 1
MBEXP=File,Settings,Edit,Search,View,Go,Code,Run,Terminal,Git,Remote
dump mb1 >/dev/null
MBY=$(python3 tools/qa/menubar_seen.py --expect "$MBEXP" --bar-y "$OUT/mb1.xml")
MBD="$OUT/mb1.xml"; MBS=0; MBV=; MBR=1
for i in 1 2 3 4 5 6; do
  MBV=$(python3 tools/qa/menubar_seen.py --expect "$MBEXP" $MBD); MBR=$?
  [ "$MBR" = 0 ] && break
  [ -n "$MBY" ] || break
  screen_size && adb shell input swipe $((SCREEN_W*9/10)) "$MBY" $((SCREEN_W/5)) "$MBY" 300; sleep 1; MBS=$((MBS+1))
  dump mb1_$i >/dev/null; MBD="$MBD $OUT/mb1_$i.xml"
done
[ -n "$MBY" ] && { screen_size && adb shell input swipe $((SCREEN_W/5)) "$MBY" $((SCREEN_W*9/10)) "$MBY" 300; sleep 1; }   # back, so MB2 can tap File
cat $MBD > "$OUT/mb1u.xml" 2>/dev/null
res MB1 "top menu bar shows all menu groups across its scroll ($MBV; $MBS swipes along the bar's own y=${MBY:-unknown}, union of $(echo $MBD | wc -w) dumps)" $([ "$MBR" = 0 ] && [ -n "$MBY" ] && echo 1 || echo 0) "mb1.xml, union in mb1u.xml"
# MB2: File menu lists commands with their shortcuts; tapping New File adds a tab
# A TAP THAT NEVER LANDED IS NOT A MENU THAT DID NOT OPEN. This row called `tapt` and threw its exit status away twice: if
# the File item was not on the bar, or New File was not in the menu, the counts came back zero and the row reported a
# product fact about a menu no finger had touched. tapt's status is kept now, and a lost tap abstains naming it - the two
# shapes are told apart by which tap failed, and the dumps travel with the sentence either way.
MB2TAP=0; tapt mb2a '^File$' && MB2TAP=1; sleep 1; shot MB2-file-menu
texts mb2b >/dev/null
SV=$(grep -c 'text="Save"' "$OUT/mb2b.xml"); SC=$(grep -c 'text="Ctrl+S"' "$OUT/mb2b.xml")
T0=$(grep -c 'text="untitled' "$OUT/mb2b.xml")
MB2NEW=0; [ "$MB2TAP" = 1 ] && { tapt mb2c '^New File$' && MB2NEW=1; }; sleep 1.5
texts mb2d >/dev/null; T1=$(grep -c 'text="untitled' "$OUT/mb2d.xml")
if [ "$MB2TAP" != 1 ]; then
  resn MB2 "not measured: no node matching ^File\$ was on the bar to tap" 0 "mb2a.xml; no menu was opened, so a lost tap and a File group that is not there look the same from here, and this row will not call either one a menu defect"
elif [ "$MB2NEW" != 1 ]; then
  resn MB2 "not measured: the File menu opened but had no New File entry to tap" 0 "mb2b.xml mb2c.xml; the menu opened (Save node $SV, Ctrl+S label $SC) but nothing matching ^New File\$ was in it, so no tab was asked for and the tab count $T0 -> $T1 says nothing about New File"
else
res MB2 "File menu opens with shortcut labels (Save node $SV, Ctrl+S label $SC) and New File adds a tab (untitled tabs $T0 -> $T1)" $([ "$SV" -ge 1 ] && [ "$SC" -ge 1 ] && [ "$T1" -gt "$T0" ] && echo 1 || echo 0) "mb2b.xml mb2d.xml MB2-file-menu.png"
fi
# MB3: terminal controls on the terminal pane header: + new, x close, panel hides when none left
# The Terminal group is past the right edge of a portrait bar, so the bar is swiped along its own y first; if the
# group never comes into view the row reds on that instead of reporting the panel as "none".
MY=$(barmenu Terminal mb3bar); MBAR=$?; MBOK=0; [ "$MBAR" = 0 ] && tapt mb3a '^Terminal$' && MBOK=1; sleep 1; [ "$MBOK" = 1 ] && tapt mb3b '^New Terminal$'; sleep 3
texts mb3c >/dev/null; H0=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3c.xml" | head -1)
xy=$(tap_text mb3d '^New terminal$'); T1P=0; [ -n "$xy" ] && { adb shell input tap $xy; T1P=1; }; sleep 2
texts mb3e >/dev/null; H1=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3e.xml" | head -1)
bar_home "$MY"
res MB3-OPEN "Terminal menu > New Terminal opens the panel ('${H0:-none}') and the header + adds one ('${H1:-none}', + tapped $T1P); bar swiped along y=${MY:-unknown} and the Terminal menu opened=$MBOK" $(term_menu_ok "$H0" "$H1" "$T1P" "$MBOK" && echo 1 || echo 0) "mb3e.xml"
xy=$(tap_text mb3f '^Close terminal$'); T2P=0; [ -n "$xy" ] && { adb shell input tap $xy; T2P=1; }; sleep 2
texts mb3g >/dev/null; H2=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3g.xml" | head -1)
xy=$(tap_text mb3h '^Close terminal$'); T3P=0; [ -n "$xy" ] && { adb shell input tap $xy; T3P=1; }; sleep 2
texts mb3i >/dev/null; H3=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/mb3i.xml" | head -1); shot MB3-closed
res MB3-CLOSE "header x closes terminals down to a hidden panel (after 1st x '${H2:-none}', after 2nd x '${H3:-none}'; x taps $T2P/$T3P, expect 1/1)" $(term_close_ok "$H2" "$H3" "$T2P" "$T3P" && echo 1 || echo 0) "MB3-closed.png"

# ===== NAV: keyboard focus cycles through every part, each part also on-screen (F6) =====
fresh clear; sleep 1
adb shell input keycombination $CTRL 68; sleep 2
TH=($(termhdr nav1a)); NV0=${TH[0]}; raw nav1a
P0=""; if ! P0=$(borderblue nav1a ${TH[1]} ${TH[2]} ${TH[3]}); then P0=""; fi
adb shell input keyevent 136; sleep 1
raw nav1b; P1=""; if ! P1=$(borderblue nav1b ${TH[1]} ${TH[2]} ${TH[3]}); then P1=""; fi
adb shell input keyevent 136; sleep 1; raw nav1c; P2=""; if ! P2=$(borderblue nav1c ${TH[1]} ${TH[2]} ${TH[3]}); then P2=""; fi
P3=0; if [ "${P2:-0}" -le 3 ]; then adb shell input keyevent 136; sleep 1; raw nav1d; if ! P3=$(borderblue nav1d ${TH[1]} ${TH[2]} ${TH[3]}); then P3=""; fi; fi
# THE VERDICT IS ONLY REACHED WHEN ALL FOUR CAPTURES ARE READINGS. A raw dump that was not written leaves its variable
# empty, and an empty value in the comparison below would be a lost focus this row never saw; the guard names which dump
# and abstains instead. The reading is otherwise unchanged, including the "0 after a successful capture" that means the
# border is genuinely absent.
if [ -z "$P0" ] || [ -z "$P1" ] || [ -z "$P2" ]; then
  resn NAV1 "F6 moves focus out of the terminal and cycles back to it within 3 presses" 0 "a raw dump this row reads was not written or is shorter than its header (nav1a '${P0:-unread}', nav1b '${P1:-unread}', nav1c '${P2:-unread}'), so a border of 0 here would be the capture and not the pane - the row abstains rather than reporting a focus it never saw"
else
  res NAV1 "F6 moves focus out of the terminal (blue border $P0 -> $P1, expect >=4 then <=3) and cycles back to it within 3 presses ($P2/$P3; header node $NV0, expect 1)" $([ "$NV0" = 1 ] && [ "${P0:-0}" -ge 4 ] && [ "${P1:-9}" -le 3 ] && { [ "${P2:-0}" -ge 4 ] || [ "${P3:-0}" -ge 4 ]; } && echo 1 || echo 0) "nav1a.xml nav1a.raw nav1b.raw nav1c.raw"
fi
# NAV2: the View menu's part-navigation entry, found by bounded scrolling instead of by hoping it is above the
# fold. Portrait used to report NO-SIGNAL when the entry sat below one swipe, which let a skip hide a real
# question; the search is bounded at 4 swipes and portrait and landscape now fail alike. No red control exists
# on any build we hold, so this row is a guard: it never counts as proof of anything.
fresh clear; sleep 1
NAV2OPEN=0; tapt nav2a '^View$' && NAV2OPEN=1
NAV2SW=0; NAV2DUMP=nav2b.xml; NAV2NODES=0   # THE CELL NAMES FILES AS THEY APPEAR ON DISK: evidence_token_check resolves a name against the run's own artifact, so "nav2b" without its extension resolves to nothing
if [ "$NAV2OPEN" = 1 ]; then
  sleep 1; texts nav2b >/dev/null; cp "$OUT/nav2b.xml" "$OUT/nav2u.xml"
  # The popup's own entries, not every node in the dump. A count of all nodes is always dozens, so the
  # "the menu did not open" branch below could never fire, and a menu that never opened would have been
  # reported as "not found after 4 swipes" - safe in direction, but the evidence would have been a lie.
  # These labels are the View menu's own and cannot appear on the editor screen.
  NAV2NODES=$(grep -o 'text="[^"]*"' "$OUT/nav2b.xml" | sed 's/text="//;s/"$//' | grep -cE '^(Toggle Sidebar|Explorer Panel|Search Panel|Git Panel|Run Panel|Devices Panel|Toggle Terminal|Show / Hide Terminal Panel|Cycle Color Theme|Focus Next Part)$')
  while [ "$NAV2SW" -lt 4 ] && ! { grep -q 'text="Focus Next Part"' "$OUT/nav2u.xml" && grep -q 'F6' "$OUT/nav2u.xml"; }; do
    NAV2SW=$((NAV2SW+1))
    if BOX=$(menu_box nav2b); then
      read -r BX1 BY1 BX2 BY2 <<< "$BOX"
      adb shell input swipe $(( (BX1+BX2)/2 )) $(( BY2-40 )) $(( (BX1+BX2)/2 )) $(( BY1+40 )) 300; sleep 1
    else
      # KEPT AS A CONSTANT, WITH ITS REASON: this drag has to start inside the View menu, and without the menu's own
      # bounds there is nothing to derive it from. It is the fallback for a dump that does not carry the entries; the
      # branch above is the normal path.
      adb shell input swipe 800 900 800 400 300; sleep 1
    fi
    texts "nav2s$NAV2SW" >/dev/null; cat "$OUT/nav2s$NAV2SW.xml" >> "$OUT/nav2u.xml"; NAV2DUMP="$NAV2DUMP nav2s$NAV2SW.xml"
  done
  NAV2GEO=$(adb shell wm size | grep -oE '[0-9]+x[0-9]+' | tail -1)
  if grep -q 'text="Focus Next Part"' "$OUT/nav2u.xml" && grep -q 'F6' "$OUT/nav2u.xml"; then
    res NAV2 "NO-CONTROL guard: the View menu lists part navigation with its shortcut (Focus Next Part, F6), found by bounded scrolling" 1 "found in $NAV2DUMP after $NAV2SW swipes at $NAV2GEO; no red control on any build we hold, so this is a guard and not proof of anything"
  elif [ "${NAV2NODES:-0}" -lt 2 ]; then
    resn NAV2 "NO-CONTROL guard: the View menu lists part navigation with its shortcut (Focus Next Part, F6)" 0 "the View menu did not open: the first dump holds ${NAV2NODES:-0} of the View menu's own entries, expected several, dumps $NAV2DUMP"
  else
    res NAV2 "NO-CONTROL guard: the View menu lists part navigation with its shortcut (Focus Next Part, F6), found by bounded scrolling" 0 "not found after $NAV2SW swipes at $NAV2GEO, dumps $NAV2DUMP"
  fi
else
  resn NAV2 "NO-CONTROL guard: the View menu lists part navigation with its shortcut (Focus Next Part, F6)" 0 "the View menu did not open: the View item was not tappable, see nav2a.xml"
fi
adb shell input keyevent 111; sleep 1
# NAV3: the right-most dropdown (Remote) stays inside the screen (no node past the screen's right edge)
fresh clear; sleep 1
BY=$(bar_y nav3pre); screen_size && adb shell input swipe $((SCREEN_W*9/10)) "${BY:-165}" $((SCREEN_W/10)) "${BY:-165}" 300; sleep 1
NAV3T=0; tapt nav3a '^Remote$' && NAV3T=1; sleep 1
texts nav3b >/dev/null
NAV3R=$(grep -o 'bounds="\[[0-9]*,[0-9]*\]\[[0-9]*,[0-9]*\]"' "$OUT/nav3b.xml" | sed 's/.*\]\[\([0-9]*\),.*/\1/' | sort -n | tail -1)
NAV3W=$(grep -o 'bounds="\[0,0\]\[[0-9]*,[0-9]*\]"' "$OUT/nav3b.xml" | head -1 | sed 's/.*\]\[\([0-9]*\),.*/\1/')
if [ "$NAV3T" != 1 ]; then
  resn NAV3 "not measured: the Remote menu was not on the bar to tap" 0 "nav3a.xml nav3b.xml; no node matching ^Remote\$ was on the bar, so no dropdown was opened and an empty reading here is not an overflow"
else
res NAV3 "Remote dropdown stays inside the screen (max node right edge ${NAV3R:-?} <= screen width ${NAV3W:-?})" $([ -n "$NAV3R" ] && [ -n "$NAV3W" ] && [ "$NAV3R" -le "$NAV3W" ] && echo 1 || echo 0) "nav3b.xml"
fi
adb shell input keyevent 111; sleep 1
# ===== SET: GUI settings screen from the Settings menu =====
fresh clear; sleep 1
tapt set1a '^Settings$'; sleep 1
SET1T=0; tapt set1b '^Open Settings$' && SET1T=1; sleep 1.5
texts set1c >/dev/null
if [ "$SET1T" != 1 ]; then
  resn SET1 "not measured: the Settings menu had no Open Settings entry to tap" 0 "set1c.xml; the tap never landed, so a screen without the settings rows is not the settings screen failing to open"
else
res SET1 "Settings menu opens the GUI settings screen (Font size / Theme / Word wrap rows)" $(grep -q 'text="Font size"' "$OUT/set1c.xml" && grep -q 'text="Appearance"' "$OUT/set1c.xml" && grep -q 'text="Word wrap"' "$OUT/set1c.xml" && echo 1 || echo 0) "set1c.xml"
fi
tapt set1d '^quietlight$'; sleep 1.5
shot SET-after-tap; adb shell ls -la /data/data/app.keyport.ide/files/ > "$OUT/set-files.txt" 2>&1; adb shell cat /data/data/app.keyport.ide/files/settings.json > "$OUT/set-json.txt" 2>/dev/null || true
SET2T=0; tapt set1x '^×$' && SET2T=1; sleep 1
texts set1e >/dev/null; TH=$(grep -c 'quietlight' "$OUT/set1e.xml")
# THE ONE ROW HERE THAT COULD HIDE A DEFECT INSTEAD OF INVENTING ONE. quietlight is visible both in the picker and in the
# settings list, so a close tap that missed leaves the picker up, leaves quietlight on screen, and the old expression read
# that as "the theme was applied". A lost tap is a NO-SIGNAL now, and the reading below is only taken when the picker was
# actually closed.
if [ "$SET2T" != 1 ]; then
  resn SET2 "not measured: the picker's close control was not on screen to tap" 0 "set1e.xml; the picker was not closed, so quietlight in the dump may be the picker's own row and this row will not call that an applied theme"
else
res SET2 "tapping a theme in the picker applies it (quietlight visible after closing settings)" $([ "$TH" -ge 1 ] && echo 1 || echo 0) "set1e.xml"
fi
# THE PERSISTENCE READING IS TAKEN AFTER THE PICKER CLOSES. The capture above is taken with the picker still open, so it
# says what the file held at the tap; this one is taken once the panel is gone, which is when a write-on-close lands. Both
# are kept: the second is what the row judges, the first is there to tell "written late" from "never written".
adb shell cat /data/data/app.keyport.ide/files/settings.json 2>/dev/null | tr -d '\r' > "$OUT/set-json-after-close.txt" || true
JS=$(grep -c quietlight "$OUT/set-json-after-close.txt" || true)
# THREE STATES, AND ONLY TWO OF THEM ARE ABOUT THE HARNESS. A file that is not there could not be read: that is NO-SIGNAL.
# A file that IS there and is empty, or does not start with '{', is a reading - the app wrote a settings file that cannot
# carry the theme - and the old condition folded it into "could not be read", so the one outcome a broken writer
# produces would have been reported as the harness's failure. That is the same defect as an abstention that absorbs a
# product FAIL, one layer down from the rows that had it.
if [ ! -s "$OUT/set-json-after-close.txt" ]; then
  resn SET3 "the theme change persists to settings.json on disk, read after the picker closed" 0 "settings.json could not be read off the device after the picker closed (set-json-after-close.txt is $(wc -c < "$OUT/set-json-after-close.txt" 2>/dev/null || echo 0) bytes), so this row cannot say whether the theme persisted - set-files.txt lists what the app's files dir held"
elif ! head -c 1 "$OUT/set-json-after-close.txt" | grep -q '{'; then
  res SET3 "the theme change persists to settings.json on disk (the file it wrote is not JSON: '$(head -c 80 "$OUT/set-json-after-close.txt" | tr '\n' ' ')' of $(wc -c < "$OUT/set-json-after-close.txt") bytes)" 0 "set-json-after-close.txt was read after the picker closed and does not start with '{', so the settings file the app wrote cannot carry the theme at all; set-json.txt is the same file with the picker open, set-files.txt lists the dir"
else
  res SET3 "the theme change persists to settings.json on disk (quietlight matches $JS)" $([ "$JS" -ge 1 ] && echo 1 || echo 0) "set-json-after-close.txt (read after the picker closed) set-json.txt (the same file read with the picker open, for comparison)"
fi
tapt set1f '^Settings$'; sleep 1
tapt set1g '^Open Settings$'; sleep 1.5
tapt set1h '^darcula$'; sleep 1
tapt set1i '^×$'; sleep 1
# ===== LINK: the phone-link room (pairing UI, shared project, multi-device access levels) =====
fresh clear; sleep 1
cshift p; sleep 1.5
txt "Remote: Pair Devices"; sleep 1
key enter; sleep 1.5
shot LINKUI-access
texts linkacc >/dev/null
res LINK0 "pairing asks which mode joining devices get: Terminal or Project (same screen as host)" $(grep -q 'text="Terminal: guest types' "$OUT/linkacc.xml" && grep -q 'text="Project (same screen as host)' "$OUT/linkacc.xml" && echo 1 || echo 0) "LINKUI-access.png"
LK0T=0; tapt linkpick '^Terminal: guest' && LK0T=1; sleep 2   # palette rows are touch-selectable
shot LINKUI-room
texts linkroom >/dev/null
if [ "$LK0T" != 1 ]; then
  resn LINK0b "not measured: the palette had no 'Terminal: guest' row to tap" 0 "linkroom.xml; the palette row was not there, so a screen without a room code is not the room failing to open"
else
res LINK0b "the room opens with its 6-digit code on screen" $(grep -qE 'text="Room code: [0-9]{6}' "$OUT/linkroom.xml" && echo 1 || echo 0) "LINKUI-room.png"
fi
adb shell am start -n app.keyport.ide/.LinkTerminalActivity >/dev/null 2>&1; sleep 2
shot LINKUI-client
texts linkcli >/dev/null
res LINK0c "the terminal phone app shows its pairing screen (code field + Link button)" $(grep -q 'text="KeyPort Terminal"' "$OUT/linkcli.xml" && grep -q 'text="LINK"' "$OUT/linkcli.xml" && echo 1 || echo 0) "LINKUI-client.png"
res LINK8 "client pairing offers 3 connection types, remote marked as coming with the server" $(grep -q 'text="Same Wi-Fi network"' "$OUT/linkcli.xml" && grep -q 'text="USB cable (USB tethering)"' "$OUT/linkcli.xml" && grep -q 'Remote server (coming with the KeyPort server)' "$OUT/linkcli.xml" && echo 1 || echo 0) "LINKUI-client.png"
adb shell am start -n app.keyport.ide/.LinkTerminalActivity >/dev/null 2>&1; sleep 2   # make sure the client screen is in front
tapt linkusb '^USB cable'; sleep 1
txt "123456"; sleep 0.5
LK9T=0; tapt linkusbbtn '^LINK$' && LK9T=1; sleep 2
texts linkusb >/dev/null; shot LINKUI-usb
if [ "$LK9T" != 1 ]; then
  resn LINK9 "not measured: the LINK screen's USB mode control was not on screen to tap" 0 "linkusb.xml; the tap never landed, so a screen without the USB explanation is not the explanation missing"
else
res LINK9 "USB mode waits for the cable and explains USB tethering" $(grep -q 'USB tethering' "$OUT/linkusb.xml" && echo 1 || echo 0) "LINKUI-usb.png"
fi
adb shell input keyevent 4; sleep 1
# USB mode no longer crashes the app, so the client screen stays up: bring the editor to the front explicitly before the palette
adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 2
cshift p; sleep 1.5
txt "Remote: Link Self-Test"; sleep 1
LMARK=$(logmark)
key enter
# THE SELF-TEST DECIDES WHEN IT IS DONE, NOT THE CLOCK. The app runs its areas in sequence and every wait inside it has
# its own 6-second deadline, so a stalled area pushes everything behind it past any fixed sleep. Run 49984135673 is the
# case: the fixed 20-second sleep cut the capture at 05:48:39.127, exactly twenty seconds after the first line, while the
# third stall was still being logged - and LINK5 and LINK7 were then written FAIL for areas the app had not reached. The
# wait is now on the self-test's own output: it is done when no area has logged a line for LINK_SETTLE seconds, and the
# ceiling says out loud that it was cut instead of letting the cut pass as a verdict.
LINK_SETTLE=15; LINK_CEIL=90
link_seen() { logcount 'link-\(selftest\|share\|multi\|revoke\|crypto\|mirror\|lockout\)' "$LMARK"; }
LKLAST=-1; LKSTILL=0; LINKCUT=1
for _i in $(seq 1 $LINK_CEIL); do
  sleep 1
  LKNOW=$(link_seen)
  if [ "$LKNOW" = "$LKLAST" ]; then LKSTILL=$((LKSTILL + 1)); else LKSTILL=0; LKLAST=$LKNOW; fi
  [ "$LKSTILL" -ge "$LINK_SETTLE" ] && { LINKCUT=0; break; }
done
# THE LINE THAT SAYS WHAT STOPPED IT, when something did: the app logs "link-selftest FAILED: <reason>" and then stops,
# so that reason is why the areas behind it never reported. Read from the capture, not inferred from a count.
LINKABORT=$(tail -n "+$(( LMARK + 1 ))" "$OUT/logcat-full.txt" 2>/dev/null | grep -m1 'link-selftest FAILED' | sed 's/.*link-selftest FAILED: *//' | tr -d '\r')
# The LINK rows judge on these counts, so they read the capture, not `adb logcat -d`: the main ring buffer rotates
# in seconds under GMS spam on this image (19,116 lines in 40s in gate 47824214907), and a count taken from it can
# lose the very 'link-selftest ok' line it is counting. A row whose verdict is "this line exists" cannot read a
# source that can evict it. $OUT/logcat-full.txt is the streaming capture and keeps everything.
LKRAN=$(logcount 'link-selftest' "$LMARK")   # did the self-test run at all: the guard every LINK row shares
LK=$(logcount 'link-selftest ok' "$LMARK")
LK2=$(logcount 'link-share ok' "$LMARK")
LK3=$(logcount 'link-multi ok' "$LMARK")
{ echo "--- link selftest"; grep -i 'link' "$OUT/logcat-full.txt"; } >> "$OUT/keyport-logcat.txt" 2>&1
LK4=$(logcount 'link-multi ok' "$LMARK")
LK5=$(logcount 'link-crypto ok' "$LMARK")
LK6=$(logcount 'link-revoke ok' "$LMARK")
LK7=$(logcount 'link-lockout ok' "$LMARK")
LK10=$(logcount 'link-mirror ok' "$LMARK")
# WHETHER AN AREA REPORTED AT ALL IS A DIFFERENT FACT FROM WHETHER IT SUCCEEDED. An area that logged neither its ok line
# nor its own FAILED line was never asked: the self-test aborted in front of it, or the capture was cut. That row
# measured nothing, so it is NO-SIGNAL naming what stopped the run, and only an area that reported and did not succeed
# is FAIL.
lkr() { logcount "link-$1 FAILED" "$LMARK"; }
linkrow() { # id feature area ok-count [extra-evidence]
  local rep extra=${5:-}; rep=$(( ${4:-0} + $(lkr "$3") ))
  if [ "${rep:-0}" -ge 1 ] 2>/dev/null; then
    resl "$1" "$2" "${4:-0}" "$LKRAN" "keyport-logcat.txt: link-$3 ok x${4:-0}, link-$3 FAILED x$(lkr "$3"), link-selftest x$LKRAN${extra:+; $extra}" "$rep"
  else
    resl "$1" "$2" 0 "$LKRAN" "NO-SIGNAL: subcheck-never-reached; keyport-logcat.txt: the self-test never reported link-$3 (no ok line and no FAILED line for it): $(if [ -n "$LINKABORT" ]; then printf 'the app stopped at "%s"' "$LINKABORT"; elif [ "$LINKCUT" = 1 ]; then printf 'the capture was cut at the %s-second wait ceiling' "$LINK_CEIL"; else printf 'the self-test ended without reaching it'; fi); link-selftest x$LKRAN, link-$3 x0" 0
  fi
}
linkrow LINK1 "pairing self-test: wrong code rejected, right code links, host streams a screen frame (loopback)" selftest "$LK"
linkrow LINK2 "linked device drives the host's own terminal session in the host's project directory (echo marker + pwd)" share "$LK2"
linkrow LINK3 "room takes a second device; terminal-only refused project files, promoted to full it reads them (access enforced on host)" multi "$LK3"
linkrow LINK4 "access changes apply to live sessions: promoted device reads files, demoted device refused again" multi "$LK4"
linkrow LINK5 "transport is protected: a wrong HMAC proof after pairing is rejected (no plain-TCP session)" crypto "$LK5"
linkrow LINK6 "kick revokes: the room code rotates and the kicked device cannot rejoin on the old code" revoke "$LK6"
# THE IMAGE IS EVIDENCE, SO IT HAS TO BE THIS RUN'S IMAGE. link-mirror.jpg lives in the app's external files dir and is not
# removed by the app, so a pull of it succeeds even when this run's mirror phase wrote nothing - the row would attach last
# run's picture of the host window to a run that never produced one, under a name that says it did. The file is deleted
# before the phase and the pull's status travels with the row, so a missing image reads as a missing image.
adb shell rm -f /sdcard/Android/data/app.keyport.ide/files/link-mirror.jpg >/dev/null 2>&1
LINK10P=0; adb pull /sdcard/Android/data/app.keyport.ide/files/link-mirror.jpg "$OUT/LINK10-guest-view.jpg" >/dev/null 2>&1 && LINK10P=1
linkrow LINK10 "Project mode: a promoted guest is told its level, receives a JPEG of the host window, its touch and key frames are accepted, demotion re-routes it to the terminal screen" mirror "$LK10" "mirror jpeg pulled x$LINK10P (0 = no image of this run exists; the row's verdict is the log line, the image is evidence)"
linkrow LINK7 "pairing is attempt-limited: five wrong codes lock new joins for a minute even with the right code" lockout "$LK7"
# ===== QP: quick open with a folder open and a query typed (screenshot for review) =====
fresh; sleep 2
ctrl p; sleep 1.5
txt "qa_touch"; sleep 1.5
shot QP-folder-query
texts qpfq >/dev/null
adb shell input keyevent 111; sleep 1
res QP1 "Ctrl+P with a folder open shows matching project files for a typed query" $(grep -q 'text="qa_touch' "$OUT/qpfq.xml" && echo 1 || echo 0) "QP-folder-query.png"
# ===== DIRTY1: hot-exit restore must not invent an unsaved change (user report) =====
fresh clear
cshift p; sleep 1.5; txt "Open Keyboard Shortcuts (JSON)"; sleep 1; key enter; sleep 2
texts dy1 >/dev/null; K1=$(grep -c 'keybindings.json' "$OUT/dy1.xml"); D1=$(grep -c '●' "$OUT/dy1.xml"); shot DIRTY1-opened
sleep 6   # let the 5 s hot-exit tick save the tab set
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null
for i in $(seq 1 20); do sleep 1; texts dy2 >/dev/null; grep -q 'keybindings.json' "$OUT/dy2.xml" && break; done
sleep 2; texts dy2 >/dev/null; K2=$(grep -c 'keybindings.json' "$OUT/dy2.xml"); D2=$(grep -c '●' "$OUT/dy2.xml"); shot DIRTY1-restored
res DIRTY1 "hot-exit restore: keybindings.json reopened after a restart with no edits shows no unsaved dot (tab before $K1 / after $K2, dots after restart $D2, expect 0; dots before $D1)" $([ "$K1" -ge 1 ] && [ "$K2" -ge 1 ] && [ "$D2" = 0 ] && echo 1 || echo 0) "DIRTY1-opened.png DIRTY1-restored.png dy2.xml"
# ===== AB: VS Code-style activity bar and side panels =====
fresh clear; fresh; sleep 1
adb shell input keycombination $CTRL 30; sleep 1.5   # Ctrl+B
# THE SIDEBAR IS PROVEN BEFORE ANY ROW READS IT. Ctrl+B is a toggle and a row that reads a panel the chord did not open
# is judging a screen the harness never put up: run 51444792330's sb1.xml carries the activity bar's own labels ("Files",
# "Devices") and no sidebar node at all, which is why SB1 passed while the hint it counts was 0 and SB2 could never pass.
# The sidebar's own header always renders - `ws?.name ?: "No folder"` (MainActivity.kt:2665) - so that is the marker, and
# it is independent of the hint SB2 is about. Pressed only while the header is absent; a bounded wait, then the rows that
# need it say the sidebar never came up instead of judging its contents.
SIDE_UP=0
for k in 1 2 3 4; do
  [ "$(grep -c 'text="No folder' "$OUT/ab1.xml" 2>/dev/null || true)" -ge 1 ] && { SIDE_UP=1; break; }
  adb shell input keycombination $CTRL 30; sleep 2; texts ab1 >/dev/null
done
SIDE_NOTE="the sidebar was never proven on screen (4 Ctrl+B presses, no 'No folder' header node in ab1.xml), so the panel this row judges was never opened"
if ! texts ab1 >/dev/null; then SIDE_UP=0; SIDE_NOTE="the display could not be read at all: $(dump_reason)"; fi; shot AB-bar
if [ "$SIDE_UP" = 1 ]; then
res AB1 "Ctrl+B opens the sidebar with the activity bar (Files, Search, Git, Run, Devices, Settings)" $(grep -q 'text="Files"' "$OUT/ab1.xml" && grep -q 'text="Search"' "$OUT/ab1.xml" && grep -q 'text="Git"' "$OUT/ab1.xml" && grep -q 'text="Run"' "$OUT/ab1.xml" && grep -q 'text="Devices"' "$OUT/ab1.xml" && echo 1 || echo 0) "AB-bar.png"
else
  resn AB1 "not measured: $SIDE_NOTE" 0 "ab1.xml; the sidebar is the missing state, not the product"
fi
AB2T=0; tapt abdev '^Devices$' && AB2T=1; sleep 1
AB2_D=1; texts ab2 >/dev/null || AB2_D=0; shot AB-devices
if [ "$AB2T" != 1 ]; then
  resn AB2 "not measured: the activity bar had no Devices section to tap" 0 "ab2.xml; the tap never landed, so the panel named here is whatever was on screen before it"
elif [ "$AB2_D" = 1 ] && [ -s "$OUT/ab2.xml" ]; then
AB2N=$(grep -o 'text="Pair devices (room code)..."' "$OUT/ab2.xml" | wc -l)
res AB2 "Devices panel shows the room controls (Pair devices row: $AB2N node(s), expect 1+; the app named $(panel_named "$OUT/logcat-full.txt") after the section was tapped, expect panel=devices)" $([ "${AB2N:-0}" -ge 1 ] && echo 1 || echo 0) "ab2.xml; AB-devices.png"
else
  resn AB2 "not measured: the display could not be read: $(dump_reason)" 0 "ab2.xml; no dump"
fi
tapt abgit '^Git$'; sleep 1; shot AB-git
AB3T=0; tapt abrun '^Run$' && AB3T=1; sleep 1; shot AB-run
AB3_D=1; texts ab3 >/dev/null || AB3_D=0
if [ "$AB3T" != 1 ]; then
  resn AB3 "not measured: the activity bar had no Run section to tap" 0 "ab3.xml; the tap never landed, so the panel named here is whatever was on screen before it"
elif [ "$AB3_D" = 1 ] && [ -s "$OUT/ab3.xml" ]; then
AB3N=$(grep -o 'text="Run current file"' "$OUT/ab3.xml" | wc -l)
res AB3 "Run panel lists run actions (Run current file: $AB3N node(s), expect 1+; the app named $(panel_named "$OUT/logcat-full.txt") after the section was tapped, expect panel=run)" $([ "${AB3N:-0}" -ge 1 ] && echo 1 || echo 0) "ab3.xml; AB-run.png, AB-git.png"
else
  resn AB3 "not measured: the display could not be read: $(dump_reason)" 0 "ab3.xml; no dump"
fi
AB3R=$(grep -c 'text="Run current file"' "$OUT/ab3.xml")
adb shell input keycombination $CTRL 30; sleep 1   # Ctrl+B hides
AB4_D=1; texts ab4 >/dev/null || AB4_D=0
if [ "$AB4_D" = 1 ] && [ -s "$OUT/ab4.xml" ]; then
AB4R=$(grep -o 'text="Run current file"' "$OUT/ab4.xml" | wc -l)
res AB4 "Ctrl+B again hides the sidebar panel (Run panel's own row before $AB3R, expect 1+; after $AB4R, expect 0; the icon rail always stays; the app named $(panel_named "$OUT/logcat-full.txt") after the chord, expect panel=none while the sidebar is shut)" $([ "${AB3R:-0}" -ge 1 ] && [ "${AB4R:-9}" = 0 ] && echo 1 || echo 0) "ab3.xml ab4.xml"
else
  resn AB4 "not measured: the display could not be read: $(dump_reason)" 0 "ab4.xml; no dump"
fi
adb shell input keycombination $CTRL $SHIFT 33; sleep 1.5   # Ctrl+Shift+E
texts ab5 >/dev/null
res AB5 "Ctrl+Shift+E opens the Explorer panel (or the folder picker when no project is set)" $(grep -q 'text="Files"' "$OUT/ab5.xml" || grep -q 'USE THIS FOLDER' "$OUT/ab5.xml" && echo 1 || echo 0) "ab5.xml"

# ===== SB: sidebar icons, tap the open section to close, Welcome rows run their command =====
fresh clear; sleep 1
adb shell input keycombination $CTRL 30; sleep 1.5   # Ctrl+B
# THE SIDEBAR IS PROVEN BEFORE ANY ROW READS IT. Ctrl+B is a toggle and a row that reads a panel the chord did not open
# is judging a screen the harness never put up: run 51444792330's sb1.xml carries the activity bar's own labels ("Files",
# "Devices") and no sidebar node at all, which is why SB1 passed while the hint it counts was 0 and SB2 could never pass.
# The sidebar's own header always renders - `ws?.name ?: "No folder"` (MainActivity.kt:2665) - so that is the marker, and
# it is independent of the hint SB2 is about. Pressed only while the header is absent; a bounded wait, then the rows that
# need it say the sidebar never came up instead of judging its contents.
SIDE_UP=0
for k in 1 2 3 4; do
  [ "$(grep -c 'text="No folder' "$OUT/sb1.xml" 2>/dev/null || true)" -ge 1 ] && { SIDE_UP=1; break; }
  adb shell input keycombination $CTRL 30; sleep 2; texts sb1 >/dev/null
done
SIDE_NOTE="the sidebar was never proven on screen (4 Ctrl+B presses, no 'No folder' header node in sb1.xml), so the panel this row judges was never opened"
if ! texts sb1 >/dev/null; then SIDE_UP=0; SIDE_NOTE="the display could not be read at all: $(dump_reason)"; fi; shot SB-open
if [ "$SIDE_UP" = 1 ]; then
res SB1 "the sidebar has no separate Hide button (Hide text count $(grep -o 'text="Hide"' "$OUT/sb1.xml" | wc -l), expect 0) and still shows the section entries" $(grep -q 'text="Hide"' "$OUT/sb1.xml" && echo 0 || (grep -q 'text="Files"' "$OUT/sb1.xml" && grep -q 'text="Devices"' "$OUT/sb1.xml" && echo 1 || echo 0)) "SB-open.png sb1.xml"
else
  resn SB1 "not measured: $SIDE_NOTE" 0 "sb1.xml; the sidebar is the missing state, not the product"
fi
SB1H=$(grep -o 'Ctrl+Shift+O to open a folder' "$OUT/sb1.xml" | wc -l)
SB2T=0; tapt sbfiles '^Files$' && SB2T=1; sleep 1.5
texts sb2 >/dev/null; shot SB-closed
if [ "$SIDE_UP" = 1 ] && [ "$SB2T" != 1 ]; then
  resn SB2 "not measured: the open section's box was not on screen to tap" 0 "sb2.xml; the close tap never landed, so the sidebar still showing its hint is a tap that missed, not a sidebar that will not close"
elif [ "$SIDE_UP" = 1 ] && [ -s "$OUT/sb2.xml" ]; then
SB2H=$(grep -o 'Ctrl+Shift+O to open a folder' "$OUT/sb2.xml" | wc -l)
res SB2 "tapping the box of the section that is open (Files) closes the sidebar (Explorer panel hint nodes before $SB1H, expect 1+; after $SB2H, expect 0; the app named $(panel_named "$OUT/logcat-full.txt") after the tap, expect panel=none while the sidebar is shut)" $([ "${SB1H:-0}" -ge 1 ] && [ "${SB2H:-9}" = 0 ] && echo 1 || echo 0) "SB-closed.png sb1.xml sb2.xml"
else
  resn SB2 "not measured: $SIDE_NOTE" 0 "sb2.xml; the sidebar is the missing state, not the product"
fi
fresh clear; sleep 1
WR1T=0; tapt wsb1 '^Command palette' && WR1T=1; sleep 1.5
txt "Open Keyboard Shortcuts"; sleep 1
texts wsb2 >/dev/null; shot WELROW1
if [ "$WR1T" != 1 ]; then
  resn WELROW1 "not measured: the Welcome screen's 'Command palette' row was not on screen to tap" 0 "wsb2.xml; the row was not there to tap, so an empty query result is not the palette failing to open"
else
res WELROW1 "tapping the Welcome row 'Command palette' opens the command palette (typed query lists a command)" $(grep -q 'Open Keyboard Shortcuts' "$OUT/wsb2.xml" && echo 1 || echo 0) "WELROW1.png"
fi
adb shell input keyevent 111; sleep 1

printf 'dump stats: %s\n' "$(dump_stats)" | tee "$OUT/dump-stats-summary.txt"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
