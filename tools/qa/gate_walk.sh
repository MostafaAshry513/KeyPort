#!/usr/bin/env bash
# KeyPort gate walk. Gate standard (Mostafa, 2026-12-04): a build is not ready to hand over until a full manual-style
# walk has frames showing each area correct, and every prior feature's rows pass on the SAME build.
# Areas walked: fresh install, first launch, Welcome, tabs, split, settings, theme, scroll/fling, terminal with
# keyboard show/hide, find and clipboard bars, Arabic. Each step writes a frame and a row; a missing frame is a FAIL.
# Step 12 runs gap_rows.sh (the five behaviours he found wrong on his Infinix). Step 13 runs every prior row script
# on the same APK; any FAIL fails the gate.
# Usage: gate_walk.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/exit_chain.inc.sh"
. "$(dirname "$0")/lib/row_sweep.inc.sh"   # row_sweep(): stop what a previous step left running; row_run_bounded(): the ceiling on each nested script   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
# A CANCELLED JOB SENDS TERM BEFORE IT SENDS KILL, AND THIS IS WHERE THAT TERM IS USED. Without it, stopping the walk kills
# the shell and leaves the row script it was waiting on reparented to init with nothing holding its ceiling - 24 minutes of
# tablet_rows.sh pressing the device after a leg released its slot. The handler KILLs the group row_run_bounded started and
# then exits 143, which runs the EXIT chain, so the ledger is still flushed and the geometry still restored.
trap 'row_kill_child; exit 143' TERM INT HUP
APK=$(apk_arg "$@") || exit 2; OUT=${2:-gate-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"; : > "$OUT/frames.txt"
# EVERY adb CALL IN THIS SCRIPT IS BOUNDED, BY ONE FUNCTION, SO THERE IS NO NEXT HANG TO FIND BY EXPERIMENT.
# Five runs hung in this step tonight (50579941679 48m, 50584317662 15m35s, 50585868478 30m09s, 50588583562 3m,
# 50588965711 28m46s), every one with the run object frozen and no log blob ever published. Bounding the calls I guessed
# at moved the hang rather than ending it, so the class is bounded here instead: adb is a function now, every call site
# goes through it, and a call that times out writes a NO-SIGNAL row naming the subcommand and its ceiling and exits.
# logcat is exempt because it is a stream the script starts and kills at exit, not a call that returns.
ADB_T=60
# `timeout ... command adb` DOES NOT WORK: command is a shell builtin, not an executable, so timeout cannot run it and the
# call fails instantly with 127 - which the wrapper below would then report as "adb did not answer", a diagnosis invented
# by the wrapper itself. The real binary is resolved once, here, and the function calls that path.
ADB_BIN=$(command -v adb)
adb() {
  local rc
  case "$1" in
    logcat) "$ADB_BIN" "$@"; return $? ;;
    wait-for-device) timeout 180 "$ADB_BIN" "$@" || rc=$? ;;
    *) timeout "$ADB_T" "$ADB_BIN" "$@" || rc=$? ;;
  esac
  rc=${rc:-0}
  if [ "$rc" -eq 124 ]; then
    echo "adb: 'adb $*' did not answer within its ceiling" >&2
    printf '| GATE-DEVICE | adb answers | NO-SIGNAL: adb %s did not answer within %ss | the call was killed by timeout |\n' "$1" "$ADB_T" >> "$OUT/results.md"
    exit 5
  fi
  return "$rc"
}

. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
device_select_require
. "$(dirname "$0")/lib/welcome.sh"  # the one copy of the "is this still the start document" guard
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
# BOUNDED, AND IT SAYS SO. adb wait-for-device prints nothing while it waits, so an emulator that never answers makes
# this script block forever with no output at all - which is exactly what three runs did tonight (50579941679 at 48m,
# 50584317662 at 15m35s, 50585868478 at 30m09s, none of them ever publishing a log blob, all past the 22m42s this job
# took when it last finished, 50458056024). A wait with no ceiling is not a wait, it is a hang.
if ! adb wait-for-device; then
  WRC=$?
  echo "FATAL: adb wait-for-device failed (rc=$WRC; 124 means it timed out after 180s)" >&2
  printf '| GATE-DEVICE | the emulator answers adb | NO-SIGNAL: adb wait-for-device failed, rc=%s (124 = timed out after 180s) | adb wait-for-device rc=%s |\n' "$WRC" "$WRC" >> "$OUT/results.md"
  exit 4
fi
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
ORIGSIZE=$(adb shell wm size | tr -d '\r'); ORIGDENS=$(adb shell wm density | tr -d '\r')
ORIGSIZE_OVR=$(echo "$ORIGSIZE" | sed -n 's/^Override size: *//p' | tr -d ' ')
ORIGDENS_OVR=$(echo "$ORIGDENS" | sed -n 's/^Override density: *//p' | tr -d ' ')
restorewm() {
  if [ -n "$ORIGSIZE_OVR" ]; then adb shell wm size "$ORIGSIZE_OVR" >/dev/null 2>&1; else adb shell wm size reset >/dev/null 2>&1; fi
  if [ -n "$ORIGDENS_OVR" ]; then adb shell wm density "$ORIGDENS_OVR" >/dev/null 2>&1; else adb shell wm density reset >/dev/null 2>&1; fi
}
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
line()  { txt "$1"; key enter; }
shot()  { timeout 60 adb exec-out screencap -p > "$OUT/$1.png" || echo "shot: screencap did not answer within 60s" >&2; echo "$1.png" >> "$OUT/frames.txt"; }
# THE WALK'S OWN DUMP IS GONE, AND IT WAS THE WORST ONE IN THE TREE. It ran uiautomator, then `adb exec-out cat` on
# /sdcard/u.xml whether or not the dump had written anything - so a refused or timed-out dump handed the row the previous
# screen, with a zero exit status and no marker. On the box's gate_walk run five steps produced two files: e1.xml, w6.xml
# and w6b.xml were byte-identical, w7.xml and f1.xml were byte-identical, and W05, W06, W07 and W11 all counted zero nodes
# on screens they had never reached. The certified dump removes the device file before every attempt, refuses an empty or
# non-hierarchy result, checks the mtime against the request and reports a reason, so the same failure is a NO-SIGNAL that
# names it instead of a stale screen counted as evidence.
#
# THIS IS THE FIRST OF 24, NOT A FIX FOR ONE SCRIPT: 63 scripts on main define their own dump(), 39 of them are converted by
# 0008 and 0009, and this is the first of the remaining batch. gate_walk goes first because every other script runs under it.
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
alive() { adb shell pidof $PKG >/dev/null; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the certified read - device file removed first, empty and stale results refused
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(cd "$(dirname "$0")" && pwd)/lib/panel.inc.sh"   # ensure_panel/ensure_hidden: Ctrl+J is a toggle, so no chord is pressed before the state is read
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done
# A FRAME IS EVIDENCE, NOT A ROW - FOR THE EIGHT STEPS THAT HAVE A ROW OF THEIR OWN. Those eight used to write a MANUAL
# row that passed whenever the PNG existed, while the asserting row beside them already read the dump; they now keep the
# frame through keepframe() and the verdict is the row. A step whose only evidence is a picture still writes its MANUAL
# row through frame(), because there the eye IS the measurement.
FRAME_OK=1
keepframe() { shot "$1"; FRAME_OK=1; [ -s "$OUT/$1.png" ] || { FRAME_OK=0; echo "frame: $1.png is empty, so the frame this row keeps is missing" >&2; }; }
frame() { shot "$1"
  if [ -s "$OUT/$1.png" ]; then resm "$2" "$3 (REQUIRED frame $1.png)" 1 "$1.png"
  else res "$2" "$3 (REQUIRED frame $1.png missing)" 0 "no frame captured"; fi; }
tap_text() { dump "$1" >/dev/null || return 1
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
skipaf() { texts af | grep -q 'Allow all files access?' && { tapt afn '^[Nn][Oo][Tt] [Nn][Oo][Ww]$'; sleep 2; }; return 0; }  # dismiss the app's all-files prompt once, never tap its Allow
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
raw() { timeout 60 adb exec-out screencap > "$OUT/$1.raw" || echo "raw: screencap did not answer within 60s" >&2; }
diffraw() { python3 - "$OUT/$1.raw" "$OUT/$2.raw" <<'PYX'
import sys
a=open(sys.argv[1],'rb').read(); b=open(sys.argv[2],'rb').read()
if len(a)!=len(b): print('1.0'); raise SystemExit
n=0; d=0
for i in range(12, len(a)-4, 4*16):
    n+=1
    if abs(a[i]-b[i])>6: d+=1
print('%.4f' % (d/max(n,1)))
PYX
}

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell wm size 2400x1080 >/dev/null 2>&1; adb shell wm density 420 >/dev/null 2>&1; sleep 3
echo "geometry: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n')" >> "$OUT/results.md"

# ---- node helpers (uiautomator text/content-desc, bounds) and the px sampler used by the node rows ----------
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this resn is a local
  # copy and never called it; the row keeps its reason and gains the names it could not stand on, so the cell says
  # which file and why the verdict changed.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }
px() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
d=open(sys.argv[1],'rb').read(); x=int(sys.argv[2]); y=int(sys.argv[3])
w,h,f=struct.unpack('<III', d[:12]); o=12+(y*w+x)*4
print('%02x%02x%02x' % (d[o],d[o+1],d[o+2]))
PYX
}
nodes() { grep -o "$2" "$OUT/$1.xml" 2>/dev/null | wc -l | tr -d " "; }   # nodes <dump> <regex>: count of matching lines in the uiautomator dump (one node per line group)

# A COUNT IS ONLY A READING WHEN IT SAYS WHAT IT COUNTED. nodes() above takes a bare regex, so a row that wants "is there a
# node whose text is exactly Editor" and a row that wants "does any text contain Editor" write the same kind of call and
# nothing in the call says which question was asked. W07-NODES was read as a miscount for exactly that reason: the row
# asked `grep -o 'text="Editor"'` (an exact attribute) and the reader of its evidence asked whether the dump contained the
# word. Both were right about different questions. These three name the question, so the mechanism and the claim are the
# same thing, and gate_walk_selftest.sh drives them on a dump carrying text="Editor settings" - an exact call must answer 0
# there and a substring call must answer 1.
_node_count() { # <dump> <mode: text|contains|desc> <value>
  python3 - "$OUT/$1.xml" "$2" "$3" <<'PYN'
import html, re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except OSError:
    print(0); raise SystemExit
mode, want = sys.argv[2], sys.argv[3]
n = 0
for node in re.findall(r'<node\b[^>]*>', x):
    t = re.search(r' text="([^"]*)"', node)
    d = re.search(r' content-desc="([^"]*)"', node)
    if mode == 'text':
        got = html.unescape(t.group(1)) if t else None
        if got == want: n += 1
    elif mode == 'contains':
        if t and want in html.unescape(t.group(1)): n += 1
    elif mode == 'match':
        if t and re.search(want, html.unescape(t.group(1))): n += 1
    elif mode == 'desc':
        if d and want in html.unescape(d.group(1)): n += 1
    else:
        # AN EXACT CONTENT-DESC, BECAUSE THREE ROWS ASK ABOUT A SPECIFIC TAB'S OWN CLOSE BUTTON. "Close tab Welcome" as a
        # substring counts a tab named "Close tab Welcome back", and W08 asks for 0 on "Close settings" - where a sheet
        # labelled "Close settings and more" would count as still open. The words were specific before the reader was.
        if d and html.unescape(d.group(1)) == want: n += 1
print(n)
PYN
}
nodes_text()     { _node_count "$1" text "$2"; }       # nodes_text <dump> <exact text>
nodes_contains() { _node_count "$1" contains "$2"; }   # nodes_contains <dump> <substring of text>
nodes_desc()     { _node_count "$1" desc "$2"; }       # nodes_desc <dump> <substring of content-desc>
nodes_match()    { _node_count "$1" match "$2"; }      # nodes_match <dump> <regex the text attribute matches>
nodes_desc_exact() { _node_count "$1" desc_exact "$2"; }  # nodes_desc_exact <dump> <exact content-desc>
offscreen() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); n=0
for m in re.finditer(r'<node [^>]*>',x):
    t=m.group(0)
    if not re.search(r' text="[^"]+"',t): continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t)
    if b and (int(b.group(3))>2400 or int(b.group(4))>1080): n+=1
print(n)
PYX
}
hide() { imeup && { adb shell input keyevent 4; sleep 1.5; }; }
CLOSEB='content-desc="Close tab '
fresh clear; texts w1 >/dev/null
keepframe W01-first-launch W01 "fresh install opens on the Welcome tab with the editor visible, nothing overlapping, no dialog"
# EACH COUNT NAMES ITS QUESTION. The Welcome label is an exact text attribute; the tab's close button is a content-desc
# carrying the tab's name; the status line is a text that CONTAINS 'Ln 1, Col 1'; a dialog is a text that MATCHES an
# alternation. All four were one bare regex before, and nothing in a call said which of the four it was asking.
W1A=$(nodes_text w1 'Open file by name'); W1B=$(nodes_desc_exact w1 'Close tab Welcome'); W1C=$(nodes_contains w1 'Ln 1, Col 1'); W1D=$(nodes_match w1 "isn't responding|has stopped|^Wait$|^Close app$")
res W01-NODES "Welcome content drawn (Open file by name nodes $W1A, expect 1+), Welcome tab has a close button ($W1B, expect 1), status line 'Ln 1, Col 1' ($W1C, expect 1+), no ANR or crash dialog nodes ($W1D, expect 0)" $([ "$W1A" -ge 1 ] && [ "$W1B" = 1 ] && [ "$W1C" -ge 1 ] && [ "$W1D" = 0 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w1.xml W01-first-launch.png"
keepframe W02-welcome W02 "the Welcome panel lists the real shortcuts (open file by name, open folder, palette) and is fully readable"
# THE SIX LABELS ARE EXACT TEXT, so nodes_text: a shortcut row whose label IS that string, not a node whose text happens
# to contain it. 'Go to line' contains nothing else today, and the next label added could.
W2=0; for t in 'Ctrl+P' 'Ctrl+Shift+P' 'Ctrl+G' 'Open file by name' 'Command palette (every command)' 'Go to line'; do [ "$(nodes_text w1 "$t")" -ge 1 ] && W2=$((W2+1)); done; W2O=$(offscreen w1)
res W02-NODES "the Welcome shortcut list has its rows ($W2 of 6 key/label nodes present, expect 6) and no text node runs off the 2400x1080 window ($W2O, expect 0)" $([ "$W2" = 6 ] && [ "$W2O" = 0 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w1.xml W02-welcome.png"
ctrl n; sleep 2; texts w3 >/dev/null; keepframe W03-new-tab W03 "Ctrl+N adds a second tab; the strip shows both names and a close button on each"
# A CLOSE BUTTON IS A CONTENT-DESC ('Close tab <name>') and the tab's own name is an exact text: two attributes, two
# questions, one bare regex answering both before.
W3C=$(nodes_desc w3 'Close tab '); W3W=$(nodes_text w3 'Welcome')
res W03-NODES "after Ctrl+N the strip has two tabs: close buttons $W3C (expect 2), the Welcome tab name still present ($W3W, expect 1+)" $([ "$W3C" = 2 ] && [ "$W3W" -ge 1 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w3.xml W03-new-tab.png"
ctrl w; sleep 2; texts w4 >/dev/null; keepframe W04-tab-close W04 "closing the second tab returns to the previous tab with the editor and status line intact"
# The same content-desc close button, and a status line MATCHED rather than contained: the claim is that a Ln/Col read
# is there, and the numbers are not known in advance.
W4C=$(nodes_desc w4 'Close tab '); W4S=$(nodes_match w4 'Ln [0-9]+, Col')
res W04-NODES "after Ctrl+W one tab is left: close buttons $W4C (expect 1), status line present ($W4S, expect 1+)" $([ "$W4C" = 1 ] && [ "$W4S" -ge 1 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w4.xml W04-tab-close.png"
printf 'def gate():\n    return 1\n\n' > /tmp/gate.py; for i in $(seq 1 40); do echo "gate_$i = $i" >> /tmp/gate.py; done; echo "مرحبا" >> /tmp/gate.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/gate.py /sdcard/Documents/kpproj/gate.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/gate.py >/dev/null 2>&1
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt a '^Documents$'; sleep 2; tapt b '^kpproj$'; sleep 2; tapt c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt d '^ALLOW$|^Allow$'; sleep 5; skipaf
  texts o$try >/dev/null 2>&1; grep -q 'gate\.py' "$OUT/o$try.xml" && break
done
# THE FILE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING gate.py IS ABOVE THE FOLD: on 2026-12-25 the
# tree's dump stopped before the file the rows needed while it was on the device the whole time. A miss here is not a
# quiet no-op - W05 and W06 read the editor - so the two rows that depend on this open say NO-SIGNAL with the reason
# instead of judging a blank screen, which is what the bare tap left them doing.
GWWHY=""; tree_pick gate.py 8 || GWWHY="the tree tap never reached gate.py: $TREE_WHY, so no document was open and the two rows that read the editor were not measured"
sleep 4
if [ -z "$GWWHY" ]; then
adb shell input tap 1200 400; sleep 1; txt "x"; ctrl s; sleep 2; hide; SG=$(status e1)
keepframe W05-file-edit W05 "gate.py opens from the tree, a keystroke reaches the editor and Ctrl+S saves it (status '$SG')"
W5T=$(nodes_desc_exact e1 'Close tab gate.py')   # the tab's own close button, by the name it carries; adb exec-out cat /sdcard/Documents/kpproj/gate.py > "$OUT/dev-gate5.py" 2>/dev/null; W5X=$(grep -c 'x' "$OUT/dev-gate5.py"); W5L=$(wc -l < "$OUT/dev-gate5.py" | tr -d ' ')
res W05-NODES "gate.py is open as a tab (close-button nodes $W5T, expect 1), the status line shows '$SG' (expect Ln/Col), and Ctrl+S wrote the typed x to the device copy ($W5L lines incl. the Arabic fixture line, expect 44; the typed x is the only 'x' and sits in a line that has no x in the fixture: lines with x = $W5X, expect 1)" $([ "$W5T" = 1 ] && [ -n "$SG" ] && [ "$W5L" -ge 44 ] && [ "$W5X" = 1 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "e1.xml dev-gate5.py W05-file-edit.png"
adb shell input keycombination $CTRL 73; sleep 2; texts w6 >/dev/null; keepframe W06-split W06 "Ctrl+backslash splits into two panes that both draw the file, with a status line in the focused pane"
# A pane that draws the file carries a text that CONTAINS the fixture's first line; the status line is a text MATCHING a
# Ln/Col shape. Two panes are counted by the first, which is why a substring is the right reader and a count of editors
# would have been a different question.
W6C=$(nodes_contains w6 'def gate()'); W6S=$(nodes_match w6 'Ln [0-9]+, Col')
adb shell input keycombination $CTRL 73; sleep 2; texts w6b >/dev/null; W6U=$(nodes_contains w6b 'def gate()')
res W06-NODES "split gives two panes that both draw the file (editor nodes whose text CONTAINS the file text $W6C, expect 2 - a substring, deliberately: the drawn text can carry a caret or a fold marker beside it), a status line in the focused pane ($W6S, expect 1+); Ctrl+backslash again merges them back (editor nodes $W6U, expect 1)" $([ "$W6C" = 2 ] && [ "$W6S" -ge 1 ] && [ "$W6U" = 1 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w6.xml w6b.xml W06-split.png"
else
  resn W05-NODES "gate.py opens from the tree, a keystroke reaches the editor and Ctrl+S saves it" 0 "not measured: $GWWHY"
  resn W06-NODES "Ctrl+backslash splits into two panes that both draw the file, and again merges them back" 0 "not measured: $GWWHY"
fi
cshift p; sleep 1; txt "Open Settings"; sleep 1; key enter; sleep 3; texts w7 >/dev/null; keepframe W07-settings W07 "the Settings screen (palette: Open Settings) opens over the window and every section (Appearance, Editor, ...) is readable"
W7C=$(nodes_desc_exact w7 'Close settings'); W7A=$(nodes_text w7 'Appearance'); W7E=$(nodes_text w7 'Editor'); W7O=$(offscreen w7)
res W07-NODES "the Settings screen is open (Close settings nodes $W7C, expect 1), the section titles Appearance ($W7A) and Editor ($W7E) are drawn (expect 1+ each), no text runs off the window ($W7O, expect 0)" $([ "$W7C" = 1 ] && [ "$W7A" -ge 1 ] && [ "$W7E" -ge 1 ] && [ "$W7O" = 0 ] && [ "$FRAME_OK" = 1 ] && echo 1 || echo 0) "w7.xml W07-settings.png"
raw th-before; PB=$(px th-before 2200 300)
calt t; sleep 2; keepframe W08-theme W08 "a theme change repaints the editor AND the settings page, not just the editor"
raw th-after; PA=$(px th-after 2200 300); TMOVED=$(diffraw th-before th-after)
res W08-THEME-PIXELS "the theme change must alter pixels on screen ($TMOVED of sampled pixels, expect > 0.02) AND the settings panel pixel (2200,300) must change colour ($PB -> $PA)" $(python3 -c "print(1 if float('$TMOVED')>0.02 and '$PB'!='$PA' and '$FRAME_OK'=='1' else 0)") "th-before.raw th-after.raw W08-theme.png (the frame this row keeps must exist: FRAME_OK=$FRAME_OK)"
key esc; sleep 2; texts w8 >/dev/null; W8C=$(nodes_desc_exact w8 'Close settings')   # the settings sheet's own close button, by its content-desc
res W08-SETTINGS-CLOSED "Esc closes the Settings screen (Close settings nodes $W8C, expect 0)" $([ "$W8C" = 0 ] && echo 1 || echo 0) "w8.xml"
# W09 fling/drag-back is covered by GAP-FLING-DRAG in the gap_rows job (red on main, green on the fix); no separate walk row.
PF=/data/data/$PKG/files/kp_in
adb shell "run-as $PKG rm -f files/kp_in" 2>/dev/null
if ensure_panel gw-w10 4; then
  line "cat > $PF"; sleep 2; line ctl; sleep 1.5
# the panel is up (ensure_panel above, which presses only when it is down); a tap at (1200,700) with the keyboard up lands on
# the Gboard "g" key and types a stray g
imeup || { adb shell input tap 1200 700; sleep 2; }; U1=$(imeup && echo up || echo down)
frame W10-terminal-ime W10 "the terminal with the keyboard up: prompt and output readable, nothing clipped by the keyboard (borderline: with the keyboard up only about 4 prompt rows are left and the editor is hidden)"
dump w10b >/dev/null; W10H=$(grep -o 'Terminal [0-9]/[0-9]' "$OUT/w10b.xml" | wc -l); W10B=$(grep -o 'Folders look empty\|Allow all files access' "$OUT/w10b.xml" | wc -l)
res W10-BANNER-IME "terminal open, project folder open with access missing, keyboard up ($U1, expect up): the terminal header is up ($W10H, expect 1+) and the all-files banner is hidden so the pane keeps its rows (banner nodes $W10B, expect 0)" $([ "$U1" = up ] && [ "$W10H" -ge 1 ] && [ "$W10B" = 0 ] && echo 1 || echo 0) "w10b.xml W10-terminal-ime.png"
adb shell input keyevent 4; sleep 2; U2=$(imeup && echo up || echo down)
adb shell input tap 1200 700; sleep 2; U3=$(imeup && echo up || echo down)
adb shell input keyevent 4; sleep 2; U4=$(imeup && echo up || echo down)
adb shell input tap 1200 700; sleep 2; line end; sleep 1.5; adb shell input keycombination 113 32; sleep 1.5
PIN=$(adb shell "run-as $PKG cat files/kp_in" 2>/dev/null | tr -d '\r'); printf '%s' "$PIN" | od -c > "$OUT/pty-in.txt"
PHEX=$(printf '%s' "$PIN" | tr '\n' '|' | cut -c1-80); PCTL=$(printf '%s' "$PIN" | grep -c '^ctl$'); PEND=$(printf '%s' "$PIN" | grep -c '^end$')
if [ "$PCTL" != 1 ] || [ "$PEND" != 1 ]; then
  resn W10-PTY-NONEWLINE "positive control failed: typed 'ctl' and 'end' must both reach cat's file (ctl x$PCTL, end x$PEND, expect 1 each; content '$PHEX'), so the keyboard toggle says nothing (keyboard $U1/$U2/$U3/$U4)" 0 "pty-in.txt"
else
  PMID=$(printf '%s\n' "$PIN" | sed -n '/^ctl$/,/^end$/p' | grep -c '^$')
  res W10-PTY-NONEWLINE "positive control green (ctl x$PCTL, end x$PEND reached the PTY through cat); keyboard up/down/up/down = $U1/$U2/$U3/$U4 (expect up/down/up/down); empty lines between ctl and end = $PMID (expect 0, each is a newline the toggle sent to the shell)" $([ "$U1" = up ] && [ "$U2" = down ] && [ "$U3" = up ] && [ "$U4" = down ] && [ "$PMID" = 0 ] && echo 1 || echo 0) "pty-in.txt W10-terminal-ime.png"
fi
else
  # NO CHORD WAS PRESSED AND NOTHING WAS MEASURED. Ctrl+J is a pure toggle (MainActivity.togglePanel, :2678), so a press made
  # while the panel is already up closes it and both rows below would describe a screen with no terminal - a harness fault
  # wearing a product verdict. The helper reads the panel and presses only when it is down; when it cannot prove one, the rows
  # say so and the walk goes on.
  resn W10-BANNER-IME "terminal open, project folder open with access missing, keyboard up (expect up): the terminal header is up (expect 1+) and the all-files banner is hidden so the pane keeps its rows (banner nodes, expect 0)" "" "the terminal panel could not be brought up, so the terminal this row reads was never opened: ${PANEL_WHY:-see panel.txt}"
  resn W10-PTY-NONEWLINE "positive control: typed 'ctl' and 'end' must both reach cat's file (ctl x1, end x1) before the keyboard toggle says anything" "" "the terminal panel could not be brought up, so nothing was typed into a terminal and the keyboard toggle was never measured: ${PANEL_WHY:-see panel.txt}"
fi
tapt cterm '^Close terminal$'; sleep 1; adb shell input tap 1200 400; sleep 1; texts w11a >/dev/null; TM=$(nodes_contains w11a 'Terminal 1/1')   # the terminal's own counter text
res W11-TERMINAL-CLOSED "the terminal panel is closed and focus is in the editor before the find bar opens (terminal header nodes $TM, expect 0); with the terminal focused Ctrl+F belongs to the shell" $([ "$TM" = 0 ] && echo 1 || echo 0) "w11a.xml"
ctrl f; sleep 2; txt "gate_17"; sleep 1; texts f1 >/dev/null
frame W11-find W11 "the find bar takes 'gate_17', highlights the one match and the match count reads 1/1"
FQ=$(nodes f1 'text="gate_17"'); FC=$(nodes f1 '1/1')
res W11-NODES "the find field holds the query (text nodes 'gate_17' $FQ, expect 1+) and the count reads 1/1 (nodes $FC, expect 1; gate_17 occurs once in the fixture)" $([ "$FQ" -ge 1 ] && [ "$FC" -ge 1 ] && echo 1 || echo 0) "f1.xml W11-find.png"
key esc; sleep 1
adb shell input tap 1200 400; sleep 1; hide; ST=$(status w12a); texts w12b >/dev/null; TM2=$(nodes_contains w12b 'Terminal 1/1')   # the same counter, after the row's own steps
res W12-EDITOR-FOCUS "focus is in the gate.py editor: status '$ST' present, terminal header nodes $TM2 (expect 0)" $([ -n "$ST" ] && [ "$TM2" = 0 ] && echo 1 || echo 0) "w12a.xml w12b.xml"
# adb "input text" cannot type Arabic (it types nothing), so the Arabic line is in the pushed fixture; the walk edits and saves through the
# app and the device copy must still hold the exact bytes (round trip), and the frame shows the line rendered. Soft-keyboard Arabic typing stays MANUAL.
adb shell input keycombination $CTRL 123; sleep 1; txt "q"; sleep 1; hide; SA=$(status a2)
frame W12-arabic W12 "the Arabic line from the fixture renders right to left, joined and unclipped near the end of the file (status '$SA')"
ctrl s; sleep 3; adb exec-out cat /sdcard/Documents/kpproj/gate.py > "$OUT/dev-gate.py" 2>/dev/null
AR=$(python3 - "$OUT/dev-gate.py" <<'PYX'
import sys
d=open(sys.argv[1],'rb').read(); w=b'\xd9\x85\xd8\xb1\xd8\xad\xd8\xa8\xd8\xa7'
print(sum(1 for l in d.split(b'\n') if l.strip(b'\r')==w))
PYX
)
texts w12c >/dev/null; ARN=$(nodes_contains w12c 'مرحبا')   # the Arabic fixture word, as a text the editor draws
res W12-ARABIC-SAVED "after an edit and Ctrl+S through the app the device copy of gate.py still holds the Arabic line with exactly the bytes d9 85 d8 b1 d8 ad d8 a8 d8 a7 as its own line ($AR such lines, expect 1) and the editor tree shows the word ($ARN nodes, expect 1+)" $([ "${AR:-0}" = 1 ] && [ "${ARN:-0}" -ge 1 ] && echo 1 || echo 0) "dev-gate.py w12c.xml W12-arabic.png"

# The ledger is the judge, not the exit code: after GATE 20 a script with a FAIL row exits 0, so trusting rc alone
# would turn a red regression green. One function rather than two tests inline, so the judgement can be driven without
# a device - tools/qa/gate_walk_selftest.sh reads it out of this file and the case that matters is a FAIL row on a
# script that exited 0.
reg_verdict() { # FAIL count, exit status -> 0 when that script is green
  [ "${2:-0}" = 0 ] || return 1
  [ "${1:-0}" = 0 ] || return 1
  return 0
}

if [ -z "$GATE_WALK_ONLY" ]; then
# THE ORDER IS PART OF THE MEASUREMENT. gap_rows ends by revoking the all-files grant, and the system may restart the
# process on a revoke. Run 47971703503 ran the regression set after it and got 12 FAIL rows across four scripts that
# are green on their own on the same build and bytes - the scripts inherited a device whose grant was gone. So the
# regression set runs first and the gap run, the one that changes device state, runs last.
SCRIPTS=${GATE_SCRIPTS:-"qa_touch.sh bracket_rows.sh bar_clipboard_rows.sh pal_rail_rows.sh merged_flip_rows.sh pty_rows.sh arabic_ime_rows.sh tablet_rows.sh"}
# THE LOOP MEASURES THE SCRIPTS AT THE GEOMETRY THEIR ENTRIES CERTIFY. Every one of these scripts' entries is a
# portrait claim at the emulator's own size, and this job runs at 2400x1080 density 420 because the walk sets it. Run
# 47980280714 ran all eight here, in landscape, and got 12 FAIL rows that are 0 in the same scripts' solo runs on the
# same build. So the emulator's own size and density are restored before every nested script, and the restore is
# VERIFIED rather than assumed: a read-back that did not take is reported, never silently inherited. The clear and the
# Welcome-tab read-back are here for the same reason - inside this job the scripts' own `fresh clear` did not wipe the
# walk's dark theme or the previous script's document (pal_rail's own boot dump still showed darcula and sp.py with
# 992 characters selected), so the reset this loop depends on is checked, not trusted.
# THE CLEAR HAS TO HAPPEN BEFORE ANYTHING STARTS, AND IT HAS TO BE VERIFIED. In run 48001111046 two of eight
# iterations came back on a restored document - gwboot.xml held sp.py open at "Python Ln 32, Col 4, 1 problems" -
# so the app's prefs had survived the clear. `pm clear` and `am start` are two commands a few hundred milliseconds
# apart, the clear kills the process asynchronously, and the start can land on the process that still holds its
# state. So the clear is checked by its own output and by the package's pid being gone before the app is started,
# and if the Welcome marker is still absent the whole reset is done once more before the row reds.
clr() { local i o; adb shell am force-stop $PKG >/dev/null 2>&1
  o=$(adb shell pm clear $PKG 2>&1 | tr -d '\r\n')
  for i in $(seq 1 20); do adb shell pidof $PKG >/dev/null 2>&1 || break; sleep 0.5; done
  echo "$o"; }
welpoll() { WTRY=0; for i in 1 2 3 4 5 6 7 8; do WTRY=$i
    WM=$(welcome_marker gwboot); local wrc=$?
    # A DUMP THAT WAS NOT WRITTEN IS NOT "the Welcome marker never appeared". Without this, a failed dump walked all eight
    # attempts and ended WEL=no, which is a statement about the app's start screen for a screen nobody read.
    if [ "$wrc" = 2 ]; then WEL="unread ($WM) on attempt $WTRY"; return 2; fi
    if [ "$wrc" = 0 ]; then WEL="yes ($WM) after $WTRY attempt(s)"; return 0; fi
    sleep 1; done; WEL=no; return 1; }
REGRC=0; REGSUM=""; REGPOP=""; RESETBAD=0; RESETSUM=""; CONTAM=0; CONTSUM=""
for s in $SCRIPTS; do
  [ -f "$(dirname "$0")/$s" ] || { REGSUM="$REGSUM $s:MISSING"; REGPOP="$REGPOP ${s%.sh}:NO-SCRIPT"; REGRC=1; continue; }
  adb shell wm size reset >/dev/null 2>&1; adb shell wm density reset >/dev/null 2>&1; sleep 2
  RSZ=$(adb shell wm size | tr -d '\r\n'); RDN=$(adb shell wm density | tr -d '\r\n')
  RB0=""
  CLR=$(clr); case "$CLR" in *Success*) ;; *) RB0="pm clear said '$CLR';";; esac
  adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1
  # A COLD START IS NOT READY IN TWO SECONDS, AND AN IMPATIENT READ-BACK IS WORSE THAN NONE: it reds good runs and
  # teaches everyone to re-run until green. The marker is polled, the attempt count is carried into the row either
  # way, and a marker still absent after the last attempt keeps the red and says what the last dump contained.
  WEL=no; WTRY=0; ROUND=1
  if ! welpoll; then
    ROUND=2; CLR2=$(clr); case "$CLR2" in *Success*) ;; *) RB0="$RB0 second pm clear said '$CLR2';";; esac
    adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; welpoll
  fi
  case "$RSZ" in *Override*) RB="size not reset ($RSZ)";; *) RB="";; esac
  case "$RDN" in *Override*) RB="$RB density not reset ($RDN)";; *) ;; esac
  case "$WEL" in yes*) ;; *) RB="$RB the app did not come back on the Welcome tab after pm clear ($WTRY attempt(s) in round $ROUND; last dump text: $(texts gwboot | grep -v '^$' | head -6 | tr '\n' '/'))";; esac
  [ -n "$RB0" ] && RB="$RB0 $RB"
  if [ -n "$RB" ]; then RESETBAD=1; RESETSUM="$RESETSUM ${s%.sh}:$RB"; else RESETSUM="$RESETSUM ${s%.sh}:ok($WTRY)$([ "$ROUND" = 2 ] && echo '+2nd-clear')"; fi
  # A STEP THAT STARTS ON A DEVICE ANOTHER ROW SCRIPT IS STILL DRIVING IS NOT A MEASUREMENT OF THE APP, SO IT IS NOT RUN.
  # The scripts fork readers and nested helpers, and one that ends by timeout or signal does not always take them with it;
  # the leftovers keep driving the emulator while this script writes its rows. Recording that as contaminated still leaves
  # a number in the ledger that somebody will read and subtract, so the walk stops here instead and names the process by
  # pid and argv. A script that was not run has no rows, and the W14 row says not-run rather than a count of them.
  FOREIGN=$(row_sweep_names)
  if [ -n "$FOREIGN" ]; then
    printf '| GATE-DEVICE | no other row script is driving the device | NO-SIGNAL: %s was not run: another row script was alive on this device when the step started, so a row it wrote would be a reading of that process and not of the app (%s); the regression loop stopped here and the scripts behind it did not run | ps -eo pid=,args= |\n' "$s" "$FOREIGN" >> "$OUT/results.md"
    echo "FATAL: another row script is alive on this device: $FOREIGN" >&2
    CONTAM=1; CONTSUM="$CONTSUM ${s%.sh}:not-run(foreign)"
    break
  fi
  # AND THE STEP IS BOUNDED. A script that hangs took the whole walk with it four times tonight; the ceiling is per script
  # and the state it ended in is named, so a timeout reads as NO-SIGNAL for that script rather than as a FAIL of its
  # subject - reg_verdict already reds a non-zero status, and CONTSUM says which status and why.
  row_run_bounded "$(dirname "$0")/$s" "$APK" "$OUT/reg-${s%.sh}"; rc=$?
  case "$ROW_RUN_STATE" in
    ok) ;;
    *) CONTAM=1; CONTSUM="$CONTSUM ${s%.sh}:${ROW_RUN_STATE}-after-${ROW_RUN_T}s" ;;
  esac
  P=$(grep -c '| PASS |' "$OUT/reg-${s%.sh}/results.md" 2>/dev/null); F=$(grep -c '| FAIL |' "$OUT/reg-${s%.sh}/results.md" 2>/dev/null)
  REGSUM="$REGSUM ${s%.sh}:${P:-0}/${F:-0}"
  # A NESTED RUN IS A SECOND POPULATION, and this is the same comparison every runner now makes for itself: a nested
  # run that wrote 2 rows of its 41 must not pass inside this script either. It is folded into W14's verdict rather
  # than given its own id because in the gate's mode (GATE_WALK_ONLY) W14 is computed by the aggregator, and a new id
  # written only by the inline path would be a row no job writes - the same hole one level up.
  if python3 "$(dirname "$0")/row_population_check.py" --index --script "$(dirname "$0")/$s" --results "$OUT/reg-${s%.sh}/results.md" > "$OUT/reg-${s%.sh}.pop" 2>&1; then
    REGPOP="$REGPOP ${s%.sh}:ok"
  else
    REGPOP="$REGPOP ${s%.sh}:SHORT"; REGRC=1; cat "$OUT/reg-${s%.sh}.pop" >> "$OUT/population-short.log" 2>/dev/null
  fi
  reg_verdict "${F:-0}" "$rc" || REGRC=1
done
res W14-REGRESSION "every prior feature's row script runs on this same build and none reports a FAIL (PASS/FAIL per script:$REGSUM), every nested ledger carries every row its script declares (nested population:$REGPOP), each one started from the emulator's own geometry with a cleared app on the Welcome tab (reset per script:$RESETSUM), and no step ran on a device a previous step was still driving or past its own ceiling (contamination:${CONTSUM:-none})" $([ "$REGRC" = 0 ] && [ "$RESETBAD" = 0 ] && [ "$CONTAM" = 0 ] && echo 1 || echo 0) "reg-*/results.md reg-*.log population-short.log gwboot.xml"

if [ -f "$(dirname "$0")/gap_rows.sh" ]; then
  # THE GAP RUN IS BOUNDED TOO, AND ITS OWN ROW CARRIES THE STATE. W14 above has already been written by the time this
  # runs, so a contamination flag raised here would reach no row - the state is folded into GAPSTATE instead, which W13
  # names in its evidence and in its verdict.
  row_run_bounded "$(dirname "$0")/gap_rows.sh" "$APK" "$OUT/gap"; GRC=$?
  GAPSTATE="$ROW_RUN_STATE"
  GF=$(grep -c '| FAIL |' "$OUT/gap/results.md" 2>/dev/null); GP=$(grep -c '| PASS |' "$OUT/gap/results.md" 2>/dev/null); GM=$(grep -c '| MANUAL |' "$OUT/gap/results.md" 2>/dev/null)
  # gap_rows' last act is the revoke, and a revoke can restart the process, so the app is put back on its feet before
  # this row is judged: restore the grant, relaunch, wait for it. Without this the row called a green nested run
  # (30 rows, 25 PASS / 5 MANUAL / 0 FAIL) a FAIL with "app not running" - run 47971703503.
  adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow >/dev/null 2>&1; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1
  for i in 1 2 3 4 5 6 7 8 9 10; do alive && break; sleep 1; done
  AL=$([ "$(adb shell pidof $PKG 2>/dev/null | tr -d '\r\n ')" != "" ] && echo yes || echo no)
  # A LEDGER THAT WAS NEVER WRITTEN HAS ZERO FAILs. This row's verdict is "${GF:-1}" = 0, so a gap_rows that died before
  # writing its ledger read as a clean nested run - and this is the gate's own verdict about a whole script, which is
  # trusted further than any single product row. The nested ledger is checked as a read first; a missing or empty one is
  # NO-SIGNAL naming it and the nested script's exit code, with gap.log's tail for the next reader.
  if [ ! -s "$OUT/gap/results.md" ]; then
    resn W13-GAP-ROWS "the five real-device findings (Welcome close, settings full screen, theme app-wide, fling rebound, terminal IME newline, split on a non-text tab) all pass: gap_rows exit $GRC" 0 "not measured: gap_rows wrote no ledger at gap/results.md (nested exit $GRC), so the FAIL count this row judges would be a file that was never written; gap.log tail: $(tail -3 "$OUT/gap.log" 2>/dev/null | tr '\n' '|')"
  else
  res W13-GAP-ROWS "the five real-device findings (Welcome close, settings full screen, theme app-wide, fling rebound, terminal IME newline, split on a non-text tab) all pass: gap_rows exit $GRC, $GP PASS / $GM MANUAL / $GF FAIL; the grant its last row revoked is restored and the app relaunched before this row was judged (alive=$AL; how it ended: ${GAPSTATE:-ok} against a ${ROW_RUN_T}s ceiling)" $([ "${GF:-1}" = 0 ] && [ "${GAPSTATE:-ok}" = ok ] && echo 1 || echo 0) "gap/results.md gap.log"
  fi
else
  res W13-GAP-ROWS "gap_rows.sh must sit beside gate_walk.sh; it was not found" 0 "missing gap_rows.sh"
fi
else
  echo "gate_walk: GATE_WALK_ONLY set, gap_rows (W13) and the regression scripts (W14) run as separate parallel jobs; the aggregator job computes W13/W14" >> "$OUT/frames.txt.note"
fi

P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
FR=$(wc -l < "$OUT/frames.txt" | tr -d ' ')
# THE FOOTER COUNTS FROM THE LEDGER, NOT FROM ITS OWN COUNTERS. On 2026-12-29 the b0d4ded6 walk printed
# "15 rows, 10 PASS / 4 MANUAL / 1 FAIL" over a results.md that held 25 rows: ten rows - five NO-SIGNAL and five
# UNRUN - were outside the arithmetic, so the one line a reader skims was the one line that was not the total.
# Every state is printed now, and when the five do not add up to the row count the footer says so instead of
# printing a short total. UNRUN is a MANUAL row whose detail begins "NO-SIGNAL: not run", which is how the EXIT
# trap writes a row the script never reached.
_frows=$(grep '^| ' "$OUT/results.md" 2>/dev/null | grep -v '^| Step' | grep -vc '^| ---' || echo 0)
_fp=0; _ff=0; _fm=0; _fu=0; _fs=0
while IFS= read -r _line; do
  [ -n "$_line" ] || continue
  _v=$(printf '%s' "$_line" | awk -F'|' '{gsub(/^ +| +$/,"",$4); print $4}')
  _d=$(printf '%s' "$_line" | awk -F'|' '{gsub(/^ +| +$/,"",$5); print $5}')
  case "$_v" in
    PASS) _fp=$((_fp+1)) ;;
    FAIL) _ff=$((_ff+1)) ;;
    MANUAL) case "$_d" in "NO-SIGNAL: not run"*) _fu=$((_fu+1)) ;; *) _fm=$((_fm+1)) ;; esac ;;
    NO-SIGNAL*) _fs=$((_fs+1)) ;;
  esac
done <<EOF_ROWS
$(grep '^| ' "$OUT/results.md" 2>/dev/null | grep -v '^| Step' | grep -v '^| ---')
EOF_ROWS
_ftot=$((_fp+_ff+_fm+_fu+_fs))
echo "gate_walk: $_frows rows ($_ftot counted): $_fp PASS / $_ff FAIL / $_fm MANUAL / $_fu UNRUN / $_fs NO-SIGNAL, $FR frames" | tee -a "$OUT/results.md"
if [ "$_ftot" != "$_frows" ]; then
  echo "gate_walk: SUM MISMATCH - results.md holds $_frows rows and this footer counted $_ftot; the difference is a verdict this footer does not know, and the total above is the ledger's, not the sum's" | tee -a "$OUT/results.md"
fi
echo "gate_walk: frames are in $OUT (listed in frames.txt); the MANUAL rows are the walk steps his eye confirms"
kill $LCPID 2>/dev/null
# A FAIL ROW IS A RESULT, NOT THIS SCRIPT'S EXIT. The ledger carries it and the workflow's own row gate reds the job on it;
# a script that exits 1 on its own FAIL cannot serve a mutation leg, because control_assert asks for a red row and reads the
# ledger, and a member that kills its job before the assert runs rules on nothing. One of seven scripts that carried their
# own FAIL test; the rule is lib/exit_tail.inc.sh's.
exit 0
