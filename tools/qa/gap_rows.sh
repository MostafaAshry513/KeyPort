#!/usr/bin/env bash
# KeyPort gap rows: the five behaviours Mostafa found wrong on his Infinix that the rows never covered (2026-12-04).
# Landscape phone, keyboard states as each row needs them. Every row states the DESIRED behaviour, so a row that is
# red today is the reproduction of his report, not a harness fault. Frames are required evidence for each row.
# Usage: gap_rows.sh app-debug.apk outdir
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/screen.inc.sh"   # tapt_effect(): the tap, and the screen read that proves it landed
. "$(dirname "$0")/lib/skipaf.inc.sh"   # skipaf(): the app's all-files prompt, dismissed and read back
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/exit_chain.inc.sh"   # exit_chain: flush the rows the ledger is missing, sweep the evidence, restore the geometry - one handler
. "$(dirname "$0")/lib/logcount.inc.sh"   # count_read(): the capture's status decides whether there was a read
. "$(dirname "$0")/lib/count.inc.sh"   # dcnt(): occurrence count, or nothing when the file was not written
# THE CAPTURE'S STATUS DECIDES WHETHER THERE IS A READING; THE FILE'S CONTENTS DECIDE THE COUNT, ZERO INCLUDED. count_read()
# refuses an empty file by default (a dump with no node is not a reading), and this row wants the other answer: a grant that did
# not take effect makes `run-as cat` SUCCEED and print nothing, and that must stay the red it is. So the flag names the choice
# where the choice is made, and only adb failing or grep failing to count makes this row abstain.
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/unrun_rows.inc.sh"   # unrun_rows_flush(): every declared id the ledger is missing, when the script stops
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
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
UNRUN_WHY="the script exited before this row ran"
# EVERY DECLARED ID GETS A ROW, EVEN WHEN THE SCRIPT STOPS: run 51894428011 counted 32 declared ids this script never
# wrote. The flush reads the declarations from this file, so it cannot fall behind them, and it is chained with the
# geometry restore so neither handler replaces the other.
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # K[] and keycode_of(): the one keycode map, not a copy
. "$(dirname "$0")/lib/device_select.inc.sh"   # device_select_require(): one device, or this leg measures nothing
. "$(dirname "$0")/lib/row_evidence.inc.sh"   # row_evidence_missing(): a cited file this run did not finish writing is a missing token
. "$(dirname "$0")/lib/safpick.inc.sh"   # picker_list_bounds()/picker_labels(): the tree's own list bounds, not a fixed swipe
. "$(dirname "$0")/lib/tree_pick.inc.sh"   # tree_pick(): tap a file in the tree, scrolling its own list until the node is on screen
. "$(dirname "$0")/lib/fgsnap.inc.sh"   # fgsnap/fg_wait: the foreground probe, one copy, and it never reads a dump it did not just take
device_select_require
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
line()  { txt "$1"; key enter; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# A COUNT ON A DUMP THAT WAS NOT WRITTEN IS NOT A ZERO. `grep -o ... | wc -l` answers 0 for a missing file exactly as it
# does for a screen with no matching node, and the rows below compare the number - so "the panel has no Close settings" and
# "the dump never arrived" would reach a verdict as the same 0. This counter says nothing when the file is absent, and each
# row that compares its answer abstains by name in that case instead of judging a screen it never read.
# texts() RETURNS NON-ZERO WHEN THE DISPLAY COULD NOT BE READ, and prints nothing then, so a caller can tell "no such node"
# from "nothing was ever read". The output shape is the one the rows already grep: one unescaped value per line.
texts() { local _x; _x=$(dump "$1") || return 1; printf '%s\n' "$_x" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$' || true; return 0; }
alive() { adb shell pidof $PKG >/dev/null; }
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/term_verified.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/vline_retry.inc.sh"   # vline_retry: one bounded retry for a typed line, with both attempts named
. "$(cd "$(dirname "$0")" && pwd)/lib/shell_assert.inc.sh"   # shell_assert: the header and pane prove a shell, not an empty input line
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"   # fresh(): the cold start, bounded by time and able to fail   # row_flatten(), res(), resm(): the cells, flattened at assembly
. "$(cd "$(dirname "$0")" && pwd)/lib/panel.inc.sh"   # ensure_panel: Ctrl+J is a toggle, so the terminal is read before the chord is pressed
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own wo
# THE DUMP IS CERTIFIED, NOT ASSUMED. This script defined its own dump() inline - `uiautomator dump /sdcard/u.xml` with the
# status thrown away, then `cat` of whatever was on the device - so a uiautomator run that failed re-read the previous file
# and wrote it under the new name, and no row could tell that from a screen that had not changed. dev B measured run
# 51444792330 at 525 dumps and 244 distinct md5s: 1 of this script's 73 dumps fell in the largest repeated group, the
# widest spread of screens in the suite, which makes this the script best placed to show the helper's proof working on real
# displays rather than passing on identical files. lib/dump.inc.sh removes the device file before every attempt, empties the
# local one first, and refuses a file older than the request, an empty or non-hierarchy file, or a device that cannot
# report its clock.
. "$(dirname "$0")/lib/dump.inc.sh"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
for _fn in ensure_panel ensure_hidden; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so lib/panel.inc.sh was not sourced" >&2; exit 3; }
done
# resn: a row that cannot yet tell old code from new. Tallied with MANUAL, never PASS; evidence starts with NO-SIGNAL.
# resn is resm under a second name: same verdict column (MANUAL unless the app died or crashed);
# the only difference is that the evidence is prefixed NO-SIGNAL. It is not a stronger or weaker row.
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  # A ROW MAY NOT STAND ON A FILE THIS RUN NEVER WROTE. row_cells' res applies that rule, but this writer is a
  # local copy and never called it; the row keeps its reason and gains the names it could not stand on, so the
  # cell says which file and why the verdict changed. Read at the write, so a rewritten argument is what is read.
  local why="$4"
  if ! row_evidence_missing "$4"; then
    why="$4 [HARNESS: the evidence names ${ROW_EVIDENCE_MISSING}, which this run did not write or left empty; not a product finding, so this row is NO-SIGNAL]"
  fi
  row_flatten "$1"; local i=$ROWCELL; row_flatten "$2"; local f=$ROWCELL; row_flatten "NO-SIGNAL: $why"; local e=$ROWCELL; echo "| $i | $f | $r | $e |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close; }

# THE EVIDENCE ARM, ON EVERY ROW THIS FILE WRITES, IN ONE PLACE. Fifteen of this script's cells name a .png and the file
# that defines the arm was never sourced here, so row_evidence_missing - which turns "written, but not a complete PNG"
# into a missing token - never ran on a GAP row: a screencap cut off mid-write passed as evidence. Fifteen call sites is
# fifteen chances to forget the next one, so the wrapper is one: a PASS whose cell cites a file this run did not finish
# writing is NO-SIGNAL, and its reason is the cell's own token.
# IT IS NOT A WRAPPER AROUND THE LIBRARY'S res(). The first version of this file shadowed res() with its own definition,
# and a local definition after the source WINS: the library's res - the one that carries the evidence gate - stopped
# running in this script altogether, so the patch that was meant to make the arm fire took the arm's caller out of the
# path. emitter_shadow_check named it. So the emitter here has its own name, the library's res is untouched, and the
# fifteen rows below call resg instead.
resg() { # id feature ok evidence : the library's res, plus "a PASS cannot stand on a file this run did not finish writing"
  if [ "$3" = 1 ] && ! row_evidence_missing "$4"; then
    resn "$1" "$2" 0 "not measured: the evidence cell cites ${ROW_EVIDENCE_MISSING}"
    return
  fi
  res "$1" "$2" "$3" "$4"
}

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
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
imeup() { adb shell dumpsys input_method 2>/dev/null | grep -q 'mInputShown=true'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
geo() { echo "" >> "$OUT/results.md"; echo "geometry $1: $(adb shell wm size | tr -d '\r\n') | $(adb shell wm density | tr -d '\r\n') | rotation=$(adb shell settings get system user_rotation | tr -d '\r\n')" >> "$OUT/results.md"; }
# raw pixel sampling: no image library on the runner, so read the RGBA buffer screencap writes without -p
raw() { adb exec-out screencap > "$OUT/$1.raw"; }
px() { python3 - "$OUT/$1.raw" "$2" "$3" <<'PYX'
import struct,sys
p=sys.argv[1]; x=int(sys.argv[2]); y=int(sys.argv[3])
d=open(p,'rb').read()
w,h,f=struct.unpack('<III', d[:12])
o=12+(y*w+x)*4
print('%02x%02x%02x' % (d[o],d[o+1],d[o+2]))
PYX
}
# differ $1.raw $2.raw -> prints the fraction of sampled pixels that differ (coarse, every 16th pixel)
diffraw() { python3 - "$OUT/$1.raw" "$OUT/$2.raw" <<'PYX'
import struct,sys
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
geo start

# ---- GAP-WELCOME-CLOSE: closing the Welcome tab must leave an empty editor, no new tab, no respawn ----------
# Verdict settled by Mostafa 2026-12-04: empty editor, no auto-created tab, no respawn. The respawn was a race, not a
# design: restoreSession()'s background load landed on the UI thread after the user had already closed Welcome, found
# docs empty, and called startDoc(). closeActive() now records that a tab was closed and that callback consults it, so
# the row asserts both halves - the launch's own Welcome appears, and the closed one does not come back.
fresh clear
texts w1 >/dev/null; WT=$(dcnt "$OUT/w1.xml" 'text="Welcome"')
ctrl w; sleep 2; shot gap-welcome-close; texts w2 >/dev/null
W2=$(dcnt "$OUT/w2.xml" 'text="Welcome"'); U2=$(dcnt "$OUT/w2.xml" 'text="untitled' i); S2=$(status w2)
sleep 4; texts w3 >/dev/null
W3=$(dcnt "$OUT/w3.xml" 'text="Welcome"'); U3=$(dcnt "$OUT/w3.xml" 'text="untitled' i); S3=$(status w3)
# THE ABSENCE HALF NEEDS ITS OWN READ, AND THE PRESENCE HALF CANNOT COVER IT. This verdict asserts Welcome x0 in two later
# dumps (w2.xml, w3.xml) while its presence floor is read from the FIRST one (w1.xml): if w1 was written and w2 or w3 was
# not, WT=1 and every absence count is 0, so the row passes on two dumps that were never taken. Each of the three is
# checked as a read; a missing one is NO-SIGNAL naming it.
WCMISS=""
for _w in w1 w2 w3; do [ -s "$OUT/$_w.xml" ] || WCMISS="${WCMISS}${WCMISS:+, }$_w.xml"; done
if [ -n "$WCMISS" ]; then
  resn GAP-WELCOME-CLOSE "THE PAIR, BOTH WAYS: a start with nothing to restore shows Welcome, Ctrl+W on it leaves an empty editor with nothing respawning right after and 4 s later" 0 "not measured: ${WCMISS} was not written by this run, so the zero counts this row asserts (Welcome x$W2/$W3, untitled x$U2/$U3) would be a dump that was never taken rather than a tab that did not come back; the dumps it did write are named in the cell"
else
resg GAP-WELCOME-CLOSE "THE PAIR, BOTH WAYS. A start with nothing to restore shows Welcome ($WT, expect 1+): that is the launch's own tab, and the guard must not suppress it. Ctrl+W on it must then leave an empty editor with nothing respawning: right after (Welcome x$W2, untitled x$U2, status '$S2') and 4 s later (Welcome x$W3, untitled x$U3, status '$S3'), the second reading taken after restoreSession's background callback lands - which is exactly where the closed tab used to come back, because that callback called startDoc() whenever docs was empty" $([ "$WT" -ge 1 ] && [ "$U2" = 0 ] && [ "$W2" = 0 ] && [ "$U3" = 0 ] && [ "$W3" = 0 ] && echo 1 || echo 0) "w1.xml w2.xml w3.xml gap-welcome-close.png"
fi

# ---- GAP-SETTINGS-FULLSCREEN: the settings page must cover the window ------------------------------------
# Ctrl+, is "Open Settings (JSON)" (MainActivity.kt:340), a settings.json tab, NOT the Settings screen. The screen is the
# palette command "Open Settings" (settings.ui), as ux1_rows.sh does. Setup guard: a 'Close settings' node must exist.
# Layout signal: on a full-screen page the pixel at one height is the same colour across the whole width; with the 55%
# panel the left part is the editor. Header text is not used: the rail and the menu bar also say 'Settings' at x0 12.
fresh clear; sleep 2; ctrl w; sleep 1
raw th-ed0; EB0=$(px th-ed0 300 300); SB0=$(px th-ed0 200 1000)
palcmd "Settings: Open Settings"; sleep 3; shot gap-settings; texts s1 >/dev/null
CS=$(dcnt "$OUT/s1.xml" 'Close settings'); raw s1px
# 16 samples in the left strip (x 200..500) and 16 in the right strip (x 1800..2200), at four heights chosen between the setting
# rows (label rows sit at about y 405, 507, 622, 744, 870; theme chips at 250-327), away from the status bar; a full-screen page paints the same colour in both strips.
SAMP_Y="450 560 690 820"; SAMP_L="200 300 400 500"; SAMP_R="1800 1900 2000 2200"
RC=""; LC=""; for y in $SAMP_Y; do for x in $SAMP_R; do RC="$RC $(px s1px $x $y)"; done; for x in $SAMP_L; do LC="$LC $(px s1px $x $y)"; done; done
PAN=$(printf '%s\n' $RC | sort | uniq -c | sort -rn | head -1 | awk '{print $2}')
SAME=$(printf '%s\n' $LC | grep -c "^$PAN$")
# A FAILED READ IS NOT A PANEL WITHOUT CLOSE SETTINGS. s1.xml is written by the dump that follows the palette command; when
# that dump does not land, the count above is empty rather than zero, and this row says so instead of judging the page.
if [ -z "$CS" ]; then
  resn GAP-SETTINGS-FULLSCREEN "the palette's Settings page opens and covers the window" 0 "not measured: s1.xml was not written by the dump after the palette command, so there is no Close-settings count and the page was never read"
else
resg GAP-SETTINGS-FULLSCREEN "palette 'Settings: Open Settings' opens the Settings screen (Close settings nodes $CS, expect 1+, else setup failed); the page must cover the window: $SAME of 16 samples in the left strip (x 200-500) have the panel colour $PAN (expect >= 14; the 55% panel leaves the editor on the left, so about 0)" $([ "${CS:-0}" -ge 1 ] && [ "${SAME:-0}" -ge 14 ] && echo 1 || echo 0) "s1.xml s1px.raw gap-settings.png"
fi

# ---- GAP-THEME-APPWIDE: a theme change must repaint the settings page too --------------------------------
# Settings colours are hard-coded (0xFF252629 / 0xFF393B40 / 0xFFDFE1E5 in SettingsScreen), so the panel pixel stays put.
# The panel pixel is sampled at (2200,300), inside the panel in both layouts; the editor pixel is sampled with the
# page closed (a full-screen page covers the editor), before the first open (EB0) and after the theme change (EA).
[ "${CS:-0}" -ge 1 ] || { palcmd "Settings: Open Settings"; sleep 3; texts s2 >/dev/null; CS=$(dcnt "$OUT/s2.xml" 'Close settings'); }
raw th-before; PB=$(px th-before 2200 300)
calt t; sleep 2; shot gap-theme-after; raw th-after; PA=$(px th-after 2200 300)
key esc; sleep 2; raw th-ed1; EA=$(px th-ed1 300 300); SB1=$(px th-ed1 200 1000)
# THE SECOND READ CAN FAIL TOO, AND IT DECIDES THIS ROW. CS is re-read after the palette opens Settings; if that dump did not
# land the count is empty, and "the panel has no Close settings" must not be the answer the row gives for a screen it never read.
if [ -z "$CS" ]; then
  resn GAP-THEME-APPWIDE "Ctrl+Alt+T repaints the settings page as well as the editor" 0 "not measured: s2.xml was not written by the dump after the palette command, so there is no Close-settings count and the settings panel was never read"
else
resg GAP-THEME-APPWIDE "with the Settings screen open (Close settings nodes $CS, expect 1+), Ctrl+Alt+T must repaint both surfaces: settings pixel $PB -> $PA (must change), and after closing the page the editor body pixel (300,300) $EB0 -> $EA (must change) and the status-bar pixel (200,1000) $SB0 -> $SB1 (must change; the status bar is shared chrome, the 'theme editor-only' report keeps it grey). A page that keeps its colour is the 'theme editor-only' report" $([ "${CS:-0}" -ge 1 ] && [ "$PB" != "$PA" ] && [ "$EB0" != "$EA" ] && [ "$SB0" != "$SB1" ] && echo 1 || echo 0) "th-before.raw th-after.raw th-ed0.raw th-ed1.raw gap-theme-after.png"
fi
key esc; sleep 1

# ---- GAP-SPLIT-NONTEXT: split must not leave empty panes on a non-text tab -------------------------------
fresh clear; texts sp0 >/dev/null
adb shell input keycombination $CTRL 73; sleep 2; shot gap-split-welcome; texts sp1 >/dev/null
ST=$(dcnt "$OUT/sp1.xml" 'Start typing\|Open file by name'); SL=$(dcnt "$OUT/sp1.xml" 'text="Welcome"')
# A FAILED READ IS NOT A MEASUREMENT: the counts this row compares are empty, not zero, when their dump did not land.
if [ -z "ST" ]; then
  resn GAP-SPLIT-NONTEXT "Ctrl+backslash splits the Welcome tab without empty panes" 0 "not measured: sp1.xml was not written by the dump after the split, so the Welcome content and tab counts are empty and the panes were never read"
else
resg GAP-SPLIT-NONTEXT "fresh install on the Welcome tab, Ctrl+backslash must split without empty panes: the Welcome content is drawn ($ST nodes of 'Start typing'/'Open file by name', expect 2+, one per pane; Welcome tab nodes $SL) - today the panes come up empty on a non-text tab" $([ "$ST" -ge 2 ] && echo 1 || echo 0) "sp0.xml sp1.xml gap-split-welcome.png"
fi
adb shell input keycombination $CTRL 73; sleep 1

# ---- GAP-FLING: a fast fling must not rebound -----------------------------------------------------------
U=fl$RANDOM; printf 'def f():\n    return 1\n\n' > /tmp/fl.py
for i in $(seq 1 200); do echo "line_$i = $i" >> /tmp/fl.py; done
# THE FOLDER'S NAME IS THE FIXTURE'S, NOT THE APP'S. The drawer's root row renders the name of the folder that was opened
# - on a device with KpFlow open the row reads text="KpFlow" - so `kpproj` appears in these dumps only because this
# fixture opens /sdcard/Documents/$PROJ. Every read below derives the marker from PROJ, so renaming the fixture folder
# changes one line instead of turning rows NO-SIGNAL for a reason that has nothing to do with the app.
PROJ=kpproj
adb shell mkdir -p /sdcard/Documents/$PROJ; adb push /tmp/fl.py /sdcard/Documents/$PROJ/fl.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/$PROJ/fl.py >/dev/null 2>&1
fresh clear
# THE COUNT BEFORE THE CHORD. A result=path: line read as the LAST line in the log can belong to an open earlier in the
# same run - the terminal leg's folder was measured answering for this one - so the row needs a line that is newer than
# its own tap. openfile.inc.sh takes the same count for the same reason (:69, :128).
PO_RET0=$(adb logcat -d -s KeyPort 2>/dev/null | grep -c 'folder.picker return result=path:' || true)
for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder "$PROJ" safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
  # A PROMPT THAT IS UP IS A SCREEN THE ROW IS NOT MEASURING. The app raises "Allow all files access?" right after a
  # grant, and a dump taken through it reads the dialog as if it were the tree; lib/skipaf.inc.sh exists for exactly
  # that prompt - dismiss it and read it back before anything below is measured.
  skipaf || echo "skipaf: ${SKIPAF_WHY:-the all-files prompt was not dismissed}" >&2
  texts o$try >/dev/null 2>&1; grep -q 'fl\.py' "$OUT/o$try.xml" && break
done
# THE FILE IS FOUND BY SCROLLING (lib/tree_pick.inc.sh), NOT BY HOPING fl.py IS ABOVE THE FOLD: on 2026-12-25 the
# tree's dump stopped before the file the rows needed while it was on the device the whole time.
FLTWHY=""; tree_pick fl.py 8 || FLTWHY="the tree tap never reached fl.py: $TREE_WHY"
sleep 4
# setup guard: fl.py must be the active tab, shown in the tab strip, with its first lines on screen
texts fl0 >/dev/null; FT=$(dcnt "$OUT/fl0.xml" 'text="fl.py"'); FL=$(dcnt "$OUT/fl0.xml" 'line_1 = 1\|def f')
adb shell input tap 1200 400; sleep 2      # focus the editor (this raises the keyboard)
adb shell input keyevent 4; sleep 2        # keyboard down: with it up the lower half of the screen is the keyboard, not the editor
texts fl0b >/dev/null; TR=$(grep -o "text=\"$PROJ\"" "$OUT/fl0b.xml" | wc -l); [ "$TR" -ge 1 ] && { ctrl b; sleep 1; }   # file tree closed: it narrows the editor
FI=$(imeup && echo up || echo down)
raw fl-before
adb shell input swipe 1400 800 1400 250 60
# time series: a frame every 0.4 s for 6 s. A fling glides for a while (frames keep changing), then must stop and stay put.
# A rebound shows as a change AFTER the view has stopped (two identical frames in a row), or as the last frames differing.
for i in $(seq 0 14); do raw fl-t$i; sleep 0.4; done
MOVED=$(diffraw fl-before fl-t0); shot gap-fling
SETTLE=-1; for i in $(seq 1 14); do d=$(diffraw fl-t$((i-1)) fl-t$i); if [ "$d" = "0.0000" ] || python3 -c "import sys; sys.exit(0 if float('$d')<=0.0005 else 1)"; then SETTLE=$i; break; fi; done
LATE=0; if [ "$SETTLE" -ge 0 ]; then for i in $(seq $((SETTLE+1)) 14); do d=$(diffraw fl-t$((SETTLE)) fl-t$i); python3 -c "import sys; sys.exit(0 if float('$d')>0.002 else 1)" && LATE=$((LATE+1)); done; fi
FLOGS=$(grep -c 'scroll-reversal' "$OUT/logcat-full.txt" 2>/dev/null)
# Asserted, with no mutation control, and why: a fling is a gesture the app does not branch on, so there
# is no switch to turn off and no patch under mutations/ for it. What keeps the row honest instead is the
# two no-verdict branches below - a setup that never opened fl.py and a swipe that never moved the view
# both write NO-SIGNAL rather than a FAIL or a PASS, so the verdict only lands on the claim the row makes:
# the view glided, came to rest, and did not move again after it rested.
if [ "${FI:-}" != down ] || [ "${FT:-0}" -lt 1 ] || [ "${FL:-0}" -lt 1 ]; then
  resn GAP-FLING "setup failed: fl.py is not the active tab with its first lines on screen and the keyboard down (tab nodes ${FT:-0}, first lines ${FL:-0}, expect 1+ each; keyboard ${FI:-none}, expect down), so no verdict" 0 "fl0.xml fl0b.xml gap-fling.png${FLTWHY:+; $FLTWHY}"
elif [ "$(python3 -c "print(1 if float('${MOVED:-0}')>0.02 else 0)")" != 1 ]; then
  resn GAP-FLING "the fling never moved the view: frame right after vs before is ${MOVED:-0} of sampled pixels (expect > 0.02), so nothing was exercised and this run says nothing" 0 "fl-before.raw fl-t0.raw gap-fling.png"
else
  res GAP-FLING "fl.py is the active tab (tab nodes $FT, first lines on screen $FL, expect 1+ each; keyboard $FI, expect down; else setup failed); a fast fling (swipe 550 px in 60 ms inside the editor) must move the view (frame right after vs before: $MOVED of sampled pixels, expect > 0.02), must come to rest (first rest at frame $SETTLE of 14, expect 1..13) and then stay put ($LATE later frames differ from the resting frame by > 0.002, expect 0 - a rebound after the stop shows here); logcat 'scroll-reversal' lines: $FLOGS, expect 0 (only a build that logs a scrollY direction change during a fling, such as the kp-fling-probe build, makes this count mean something; on any other build it is 0 and proves nothing, so the row verdict rests on the time series, and it is not part of the flag)" $(python3 -c "print(1 if 1<=${SETTLE:--1}<=13 and ${LATE:-1}==0 else 0)") "fl-before.raw fl-t0.raw fl-t7.raw fl-t14.raw gap-fling.png"
fi

# ---- GAP-FLING-TWICE: a touch must never scroll the view back to the caret line -----------------------------
# The probe run (build 47331781154) shows the fault: every swipe in the editor ends with a jump of thousands of pixels
# back to scroll offset 240, the caret line at the top, with no ensurePositionVisible or ensureSelectionVisible call
# near it - it happens in the swipe's own drag path. A plain tap after the fling has come to rest does not jump.
# So the assertion is positional, not a pixel-fraction: fling far away from the caret line, then tap a fixed point and
# read which line the caret lands on from the status bar. With ~50 px rows the caret line sits at Ln 1-20 after a
# snap back to offset 240, and at Ln 60+ when the view stayed where the flings left it, so the row asks for Ln 40+.
# That number comes from the app, not from a pixel constant. REST and TAPD are the supporting evidence: REST compares the
# view at rest with the view before the flings (a snap-back makes them alike), TAPD is the tap on a resting view.
# PEAK is the largest difference seen during the glide, which proves the swipe moved the view at all; without it the row
# says nothing (NO-SIGNAL), it never reports PASS.
texts ft-tab >/dev/null; FT2=$(dcnt "$OUT/ft-tab.xml" 'text="fl.py"')
# A tap focuses the editor and raises the keyboard, which changes most of the screen: hide it again after every tap so
# both frames of a pair are in the same keyboard state.
hideime() { imeup && { adb shell input keyevent 4; sleep 1.2; }; }
peak() { python3 - "$OUT" "$1" "$2" <<'PYX'
import struct,sys,glob,os
out,ref,pref=sys.argv[1],sys.argv[2],sys.argv[3]
a=open(os.path.join(out,ref+'.raw'),'rb').read(); best=0.0
for p in sorted(glob.glob(os.path.join(out,pref+'*.raw'))):
    b=open(p,'rb').read()
    if len(a)!=len(b): print('1.0'); raise SystemExit
    n=d=0
    for i in range(12, len(a)-4, 4*16):
        n+=1
        if abs(a[i]-b[i])>6: d+=1
    best=max(best, d/max(n,1))
print('%.4f' % best)
PYX
}
settle() { local p=$1 i d; raw ${p}0; for i in $(seq 1 14); do sleep 0.4; raw $p$i; d=$(diffraw ${p}$((i-1)) ${p}$i); python3 -c "import sys; sys.exit(0 if float('$d')<=0.0005 else 1)" && { echo $i; return; }; done; echo -1; }
adb shell input keycombination $CTRL 122; sleep 1.5   # Ctrl+Home: caret and view to the top
hideime
raw ft-b0; adb shell input tap 1400 500; sleep 1.2; hideime; raw ft-b1; BASE=$(diffraw ft-b0 ft-b1)
texts ft-b1s >/dev/null; LNA=$(grep -o -m1 -E 'Ln [0-9]+' "$OUT/ft-b1s.xml" | head -1 | tr -dc '0-9')
adb shell input swipe 1400 900 1400 200 50; S1=$(settle ft-s1)
adb shell input swipe 1400 900 1400 200 50; S2=$(settle ft-s2)
adb shell input swipe 1400 900 1400 200 50; S3=$(settle ft-s3)
raw ft-m1; REST=$(diffraw ft-b1 ft-m1)
P1=$(peak ft-b1 ft-s1); P2=$(peak ft-b1 ft-s2); P3=$(peak ft-b1 ft-s3)
PEAK=$(python3 -c "print('%.4f' % max(float('$P1'),float('$P2'),float('$P3')))")
raw ft-a0; adb shell input tap 1400 500; sleep 1.2; hideime; raw ft-a1; TAPD=$(diffraw ft-a0 ft-a1)
texts ft-a1s >/dev/null; LNT=$(grep -o -m1 -E 'Ln [0-9]+' "$OUT/ft-a1s.xml" | head -1 | tr -dc '0-9')
# second form: a touch that lands while the view is still gliding must not throw it back either
adb shell input swipe 1400 900 1400 300 50; sleep 0.3; adb shell input swipe 1400 900 1400 300 50; sleep 0.3; adb shell input swipe 1400 900 1400 300 50
S4=$(settle ft-s4); shot gap-fling-twice
LOGJ=$(grep -c 'probe scroll t=240 old=[0-9]\{4,\}' "$OUT/logcat-full.txt" 2>/dev/null)
if [ "${FT2:-0}" -lt 1 ]; then
  resn GAP-FLING-TWICE "fl.py is not the active tab (tab nodes $FT2, expect 1+); the setup failed, so no verdict" 0 "ft-tab.xml${FLTWHY:+; $FLTWHY}"
elif [ "$(python3 -c "print(1 if float('$PEAK')>=0.05 else 0)")" != 1 ]; then
  resn GAP-FLING-TWICE "the swipes never moved the view: the largest frame difference during the glide is $PEAK of sampled pixels (expect >= 0.05). Nothing was exercised, so this run says nothing" 0 "ft-b1.raw ft-s1*.raw ft-s2*.raw ft-s3*.raw"
elif [ "$(python3 -c "print(1 if float('$BASE')<=0.20 else 0)")" != 1 ]; then
  resn GAP-FLING-TWICE "the baseline tap itself moved the view: frame difference $BASE of sampled pixels on a stationary view (expect <= 0.20; v6 measured 0.7254 here because the tap raised the keyboard). The allowance cannot be taken from a tap that scrolled, so this run says nothing" 0 "ft-b0.raw ft-b1.raw"
else
  res GAP-FLING-TWICE "the swipes moved the view (largest frame difference during the glide $PEAK of sampled pixels, expect >= 0.05) and came to rest (frame $S1, $S2, $S3 of 14 each, expect 1..13): after three flings away from the caret line a tap at a fixed point must land on the line that is visible there, so the status bar must read Ln 40 or more (Ln $LNA before the flings, Ln $LNT after the tap; a view that jumped back to the caret line at the top makes the tap land around Ln 15, which is the report); the tap itself must not scroll the view (frame difference $TAPD, expect <= max(0.05, baseline tap on a stationary view $BASE + 0.02)), the view at rest should differ from the view before the flings ($REST of sampled pixels; a snap-back makes them alike); three flings 0.3 s apart come to rest (frame $S4 of 14, expect 1..13); on a probe build the log must hold no 'scroll t=240 old=NNNN' snap lines ($LOGJ, expect 0; 0 on a non-probe build proves nothing, the caret line decides)" $(python3 -c "print(1 if 1<=$S1<=13 and 1<=$S2<=13 and 1<=$S3<=13 and 1<=$S4<=13 and float('$TAPD')<=max(0.05,float('$BASE')+0.02) and ${LNT:-0}>=40 and $LOGJ==0 else 0)") "ft-b0.raw ft-b1.raw ft-s10.raw ft-s20.raw ft-s30.raw ft-s40.raw ft-m1.raw ft-a0.raw ft-a1.raw ft-b1s.xml ft-a1s.xml gap-fling-twice.png"
fi

# ---- GAP-FLING-MIDGLIDE: a touch that lands while the view is still gliding must not throw it back to the caret line ----
# Owner's run of v9 on main (47333751906): GAP-FLING-TWICE PASSED (tap landed on Ln 195), so resting taps and spaced flings
# do not reproduce. The probe saw the jump at the START of a swipe/tap (a new touch) that begins while the previous fling
# is still running. This row makes exactly that: a swipe, then a tap GAP seconds later (inside the glide), for several GAP.
# Verdict from the app: after Ctrl+Home the caret is on Ln 1; after a fling of ~700 px at speed the view is thousands of
# px down; a tap at a fixed point then lands on a line far from the top (Ln 40+). A snap back to offset 240 lands it near Ln 15.
midglide() { local gap=$1 tag=$2 ln
  adb shell input keycombination $CTRL 122; sleep 1.2; for d in 1 2 3 4 5; do key down; done; hideime
  adb shell input swipe 1400 900 1400 200 50; sleep $gap; adb shell input tap 1400 500; sleep 1.5; hideime
  texts $tag >/dev/null; ln=$(grep -o -m1 -E 'Ln [0-9]+' "$OUT/$tag.xml" | head -1 | tr -dc '0-9'); echo ${ln:-0}; }
MG1=$(midglide 0.10 mg1); MG2=$(midglide 0.20 mg2); MG3=$(midglide 0.30 mg3)
# a second swipe in the glide, then a tap after both have settled
adb shell input keycombination $CTRL 122; sleep 1.2; for d in 1 2 3 4 5; do key down; done; hideime
adb shell input swipe 1400 900 1400 200 50; sleep 0.2; adb shell input swipe 1400 900 1400 200 50; sleep 4; adb shell input tap 1400 500; sleep 1.5; hideime
texts mg4 >/dev/null; MG4=$(grep -o -m1 -E 'Ln [0-9]+' "$OUT/mg4.xml" | head -1 | tr -dc '0-9'); MG4=${MG4:-0}; shot gap-fling-midglide
if [ "${FT2:-0}" -lt 1 ]; then
  resn GAP-FLING-MIDGLIDE "fl.py is not the active tab (tab nodes $FT2, expect 1+); setup failed, no verdict" 0 "ft-tab.xml"
else
  # THE VERDICT IS ONE NAMED VALUE, DECLARED WHERE THE ROW READS IT. It used to be a python3 -c inline in the third
  # argument, so the nearest ${NAME:-0} above the res line was FT2 - the branch condition - and the index reported this
  # row as hanging on FT2 while its verdict was computed from MG1..MG4. The row was right and the attribution was
  # wrong; declaring MGOK here makes the cell name the number the row actually decides on, and keeps the two in one
  # place. Its default is the guard the provenance reader looks for.
  MGOK=$(python3 -c "print(1 if min($MG1+22,$MG2,$MG3,$MG4)>=40 else 0)"); MGOK=${MGOK:-0}
  res GAP-FLING-MIDGLIDE "after Ctrl+Home and five Down presses (caret on Ln 6, the line the probe's jumps to offset 240 were logged with: 6 rows x 60 px - 2 top rows = 240; v10 had the caret on Ln 1 and passed on main) a swipe and then a tap 0.10 s, 0.20 s and 0.30 s later (inside the glide) must land on a line far from the top, as the view was scrolled thousands of px: Ln $MG1, $MG2, $MG3 (MG2, MG3 expect >= 40; MG1 is the tap 0.10 s into the glide, the view has barely left the top then, so it only needs >= 18; the snap signature is Ln 13-15); two swipes 0.2 s apart and a tap after rest: Ln $MG4 (expect >= 40). A snap back to the caret line at scroll offset 240 lands the tap near Ln 15, which is the report; guard only: never red on main (a tap is not a drag), the assertion is GAP-FLING-DRAG" "$MGOK" "mg1.xml mg2.xml mg3.xml mg4.xml gap-fling-midglide.png"
fi

# ---- GAP-FLING-DRAG: a slow drag after a fling must not snap the view back to the caret row ---------------
# Owner's probe (run 47340443003, build 47336949604): 13 scroller writes from EditorAutoCompletion.updateCompletionWindowPosition:336
# < onEditorScroll:214 < EditorTouchEventHandler.onScroll:992, each a startScroll to offset 240 (the caret row, Ln 6), then
# computeScroll copies it ("jump from=3994 to=240"). The writes fire on every USER_DRAG move event while the caret row is above
# the viewport and the completion window is NOT even open. v9-v12 never saw it: a tap or a second fling after the snap hides it,
# because the gesture carries the view away again. A DRAG of a few rows has no such cover: before the snap the view sits
# thousands of px down; after it the view is at offset 240 plus the drag. One tap at the very end (taps move the caret, so only
# one) must land far from the top. No tap happens before the drag, so the caret stays on Ln 6, above the viewport.
dragrow() { local dur=$1 tag=$2 ln mv
  adb shell input keycombination $CTRL 122; sleep 1.2; for d in 1 2 3 4 5; do key down; done; hideime; raw $tag-a0
  adb shell input swipe 1400 900 1400 200 50; sleep 0.2; adb shell input swipe 1400 900 1400 200 50; sleep 4; raw $tag-a1; mv=$(diffraw $tag-a0 $tag-a1)
  adb shell input swipe 1400 700 1400 600 $dur; sleep 1.2; raw $tag-a2
  adb shell input tap 1400 500; sleep 1.5; hideime
  texts $tag >/dev/null; ln=$(grep -o -m1 -E 'Ln [0-9]+' "$OUT/$tag.xml" | head -1 | tr -dc '0-9'); echo "${ln:-0} $mv"; }
set -- $(dragrow 300 fd1); FD1=$1; FM1=$2
set -- $(dragrow 800 fd2); FD2=$1; FM2=$2
shot gap-fling-drag
if [ "${FT2:-0}" -lt 1 ]; then
  resn GAP-FLING-DRAG "fl.py is not the active tab (tab nodes $FT2, expect 1+); setup failed, no verdict" 0 "ft-tab.xml"
elif [ "$(python3 -c "print(1 if min(float('$FM1'),float('$FM2'))>=0.05 else 0)")" != 1 ]; then
  resn GAP-FLING-DRAG "the setup flings never moved the view (frame difference $FM1 and $FM2, expect >= 0.05 each): nothing was exercised" 0 "fd1-a0.raw fd1-a1.raw fd2-a0.raw fd2-a1.raw"
else
  res GAP-FLING-DRAG "caret on Ln 6 (Ctrl+Home, five Down), view flung thousands of px down (frame difference $FM1 and $FM2, expect >= 0.05); then a 100 px drag over 300 ms and over 800 ms (no tap before it, so the caret stays above the viewport); the one tap that follows lands on Ln $FD1 and Ln $FD2, expect >= 40 each. A drag that snaps the view to the caret row (offset 240) lands the tap near Ln 10-15, which is the owner's probe. Must be RED on main (probe: 13 writes from EditorAutoCompletion:336) and green on the merge" $([ "${FD1:-0}" -ge 40 ] && [ "${FD2:-0}" -ge 40 ] && echo 1 || echo 0) "fd1.xml fd2.xml fd1-a0.raw fd1-a1.raw fd2-a0.raw fd2-a1.raw gap-fling-drag.png"
fi

# ---- GAP-APK-ABI: the 32-bit build (his Infinix Smart 5 is ARMv7; the first build would not install) ---------
# Static check on the exact APK, no device: every native lib present for arm64-v8a, armeabi-v7a and x86_64, ELF class and
# machine match the folder, busybox and the Python runtime present per ABI. Packaging only: runtime on ARMv7 stays MANUAL.
AC="$(dirname "$0")/apk_check.py"
if [ -f "$AC" ] && command -v python3 >/dev/null; then
  python3 "$AC" "$APK" > "$OUT/apk-check.txt" 2>&1
  AF=$(grep '|FAIL|' "$OUT/apk-check.txt" | grep -vc '^DBG1|'); AP=$(grep -c '|PASS|' "$OUT/apk-check.txt"); A1=$(grep -c '^ABI1|PASS|' "$OUT/apk-check.txt")
  res GAP-APK-ABI "apk_check.py on the exact APK: $AP checks PASS, $AF FAIL (expect 0), ABI1 (arm64-v8a + armeabi-v7a + x86_64 all present) PASS count $A1 (expect 1). Packaging only, never runtime: the app running on a real ARMv7 phone stays MANUAL" $([ "$AF" = 0 ] && [ "$A1" = 1 ] && [ "$AP" -ge 8 ] && echo 1 || echo 0) "apk-check.txt"
else
  resn GAP-APK-ABI "apk_check.py on the exact APK" 0 "apk_check.py not found next to this script ($AC), so no verdict"
fi

# ---- GAP-LINE-JOIN: Backspace at column 1 joins the line with the previous one ----------------------------
# Status bar is app-derived: Ln drops by one and the column lands at the end of the previous line. No red control exists for
# this row yet (the editor core joins lines), so it is a guard, not a reproduction of a reported bug.
hideime; adb shell input keycombination $CTRL 122; sleep 1.2; key down; sleep 0.5
texts lj0 >/dev/null; LJ0=$(grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' "$OUT/lj0.xml" | head -1)
adb shell input keyevent 67; sleep 1.2; hideime
texts lj1 >/dev/null; LJ1=$(grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' "$OUT/lj1.xml" | head -1)
LN0=$(echo "$LJ0" | sed -E 's/Ln ([0-9]+).*/\1/'); LN1=$(echo "$LJ1" | sed -E 's/Ln ([0-9]+).*/\1/'); CL0=$(echo "$LJ0" | sed -E 's/.*Col ([0-9]+)/\1/'); CL1=$(echo "$LJ1" | sed -E 's/.*Col ([0-9]+)/\1/')
resg GAP-LINE-JOIN "caret at the start of a line ($LJ0, expect Col 1); Backspace there gives '$LJ1': the line number must drop by one (expect $((${LN0:-0}-1))) and the column must be past 1 when the previous line is not empty (Col $CL1, expect 9: line 1 of fl.py is 'def f():', 8 characters). No red control: a guard" $([ "${CL0:-0}" = 1 ] && [ "${LN1:-0}" = "$((${LN0:-0}-1))" ] && [ "${CL1:-0}" = 9 ] && echo 1 || echo 0) "lj0.xml lj1.xml"

# ---- GAP-PTY-IME: showing and hiding the keyboard must not send a newline to the shell -------------------
# v11/v12 counted PS1 ticks and read 0 -> 0 even after a real Enter (ash does not run $(...) in PS1), so it never had a signal.
# New counter is shell-independent: `cat > FILE` copies every byte the PTY delivers. We type 'ctl' Enter (POSITIVE CONTROL: it must
# appear), toggle the keyboard (tap, Back, tap, Back), type 'end' Enter, Ctrl+D. A stray newline from the toggle is an EMPTY line
# in the file. Expected file: exactly 'ctl' then 'end'. If 'ctl'/'end' are missing the path is broken: NO-SIGNAL.
PF=/data/data/$PKG/files/kp_in
adb shell "run-as $PKG rm -f files/kp_in" 2>/dev/null
fresh clear; ctrl j; sleep 6
tapterm() { imeup || adb shell input tap 1200 700; }
line "cat > $PF"; sleep 2
line ctl; sleep 1.5
tapterm; sleep 2; U1=$(imeup && echo up || echo down)
adb shell input keyevent 4; sleep 2; U2=$(imeup && echo up || echo down)
adb shell input tap 1200 700; sleep 2; U3=$(imeup && echo up || echo down)
adb shell input keyevent 4; sleep 2; U4=$(imeup && echo up || echo down)
tapterm; sleep 2; line end; sleep 1.5; adb shell input keycombination 113 32; sleep 1.5; shot gap-pty-ime
PIN=$(adb shell "run-as $PKG cat files/kp_in" 2>/dev/null | tr -d '\r'); printf '%s' "$PIN" | od -c > "$OUT/pty-in.txt"; PHEX=$(printf '%s' "$PIN" | tr '\n' '|' | cut -c1-80); PCT=$(printf '%s' "$PIN" | grep -c .); PBL=$(printf '%s\n' "$PIN" | grep -c '^$')
PCTL=$(printf '%s' "$PIN" | grep -c '^ctl$'); PEND=$(printf '%s' "$PIN" | grep -c '^end$')
if [ "$PCTL" != 1 ] || [ "$PEND" != 1 ]; then
  resn GAP-PTY-IME "positive control failed: typed 'ctl' and 'end' must both reach cat's file (ctl x$PCTL, end x$PEND, expect 1 each; file content '$PHEX', $PCT non-empty lines), so the toggle result says nothing (keyboard $U1/$U2/$U3/$U4)" 0 "gap-pty-ime.png; pty-in.txt"
else
  # printf '%s\n' adds one blank when the file has no final newline, so count blanks only between the two typed words
  PMID=$(printf '%s\n' "$PIN" | sed -n '/^ctl$/,/^end$/p' | grep -c '^$')
  res GAP-PTY-IME "positive control green (ctl x$PCTL, end x$PEND reached the PTY); keyboard up/down/up/down = $U1/$U2/$U3/$U4, expect up/down/up/down; empty lines between 'ctl' and 'end' = $PMID, expect 0 (each one is a newline the toggle sent to the shell). Not an assertion until it is red on a build with the bug" $([ "$U1" = up ] && [ "$U2" = down ] && [ "$U3" = up ] && [ "$U4" = down ] && [ "$PMID" = 0 ] && echo 1 || echo 0) "gap-pty-ime.png; pty-in.txt"
fi

# RETRY_PASS IS INITIALISED ABOVE ITS FIRST USE, NOT BELOW IT. It was initialised 174 lines after the GAP-TERM-BASIC block
# increments it, so a retry there counted into an unset variable and the summary line printed a total that had never been
# added to - a number in the ledger that no arithmetic produced. The other retry counters still start where their own
# block starts; this one starts here because its first writer is here.
RETRY_PASS=0
# ---- GAP-TERM-BASIC: the shell exists, runs commands, and the scrollback scrolls (his Nov 29 terminal report) --
# He found: no bash (ash only), no re-focus by touch, no scroll. The shell writes proofs into the app's own files dir.
tapterm() { imeup || adb shell input tap 1200 700; }; tapterm; sleep 2
# THE SHELL IS ASSERTED BEFORE ANYTHING IS TYPED INTO IT, AND AN EMPTY INPUT LINE IS NOT THE TEST. Gate 49368943197 lost the
# app's busybox shell to the OS (signal 9) and this row found out from two empty files and wrote FAIL for a fault of the
# device. idle_wait alone does not catch that state: the toy prompt "keyport$ " strips to the empty string, so a dead pane
# reads idle. shell_assert reads the header and the pane node instead, both proven in this repo's own recordings (see
# lib/shell_assert.inc.sh), and keeps idle_wait as the readiness condition after them.
shell_assert tb-shell 3; TBSH=$?
if [ "$TBSH" != 0 ]; then
  shot gap-term-basic
  resn GAP-TERM-BASIC "the shell ran a command line typed through the keyboard, the scrollback scrolls, a touch focuses the terminal" 0 "${SHELL_TOKEN:-none}; cause: $SHELL_CAUSE; the terminal header read '$SHELL_HDR' and the pane node '$SHELL_PANE' in $SHELL_DUMP.xml, so nothing was typed and the shell was not measured; $SHELL_DUMP.xml gap-term-basic.png"
else
  adb shell "run-as $PKG rm -f files/kp_sh files/kp_ok" 2>/dev/null
  TB_LINE='echo hi > /data/data/'$PKG'/files/kp_sh; ls /system > /dev/null && echo OK > /data/data/'$PKG'/files/kp_ok'
  if vline_retry "$TB_LINE" 'ctrl c'; then sleep 3; TB_RETRY="$VR_NOTE"
  else
    shot gap-term-basic
    resn GAP-TERM-BASIC "the shell ran a command line typed through the keyboard, the scrollback scrolls, a touch focuses the terminal" 0 "$(vr_token_for_cell); cause: input did not match, so the shell line was never issued$VR_NOTE; kp-sh.txt kp-ok.txt gap-term-basic.png"
    TB_SKIP=1
  fi
fi
if [ "${TBSH:-1}" = 0 ] && [ "${TB_SKIP:-0}" = 0 ]; then
  [ -z "${TB_RETRY:-}" ] || RETRY_PASS=$((RETRY_PASS+1))
  TB_NOTE=""; [ -z "${TB_RETRY:-}" ] || TB_NOTE=" $TB_RETRY."
  [ -z "${TB_RETRY:-}" ] || echo "GAP-TERM-BASIC: $TB_RETRY" >> "$OUT/fs-read-input.txt"
  SH=$(adb shell "run-as $PKG cat files/kp_sh" 2>/dev/null | tee "$OUT/kp-sh.txt" | tr -d '\r\n\000'); OKS=$(adb shell "run-as $PKG cat files/kp_ok" 2>/dev/null | tee "$OUT/kp-ok.txt" | tr -d '\r\n')
  hideime; line "seq 1 400"; sleep 3; hideime
  raw tb0; adb shell input swipe 1400 300 1400 900 80; sleep 1; raw tb1; TBD=$(diffraw tb0 tb1)
  adb shell input tap 1200 700; sleep 2; TBI=$(imeup && echo up || echo down); adb shell input keyevent 4; sleep 1.5; shot gap-term-basic
  res GAP-TERM-BASIC "the shell ran a command line typed through the keyboard (echo wrote '$SH', expect hi; ls ran: '$OKS', expect OK); after 400 lines of output a downward swipe moves the scrollback (frame difference $TBD, expect >= 0.05); a touch on the terminal focuses it and raises the keyboard ($TBI, expect up). Font face is not asserted here (visual, MANUAL)$TB_NOTE" $([ "$SH" = hi ] && [ "$OKS" = OK ] && python3 -c "import sys; sys.exit(0 if float('$TBD')>=0.05 else 1)" && [ "$TBI" = up ] && echo 1 || echo 0) "gap-term-basic.png; kp-sh.txt kp-ok.txt"
fi

# ---- state-changing rows last: they leave the app on Welcome or the terminal, so no later row may depend on fl.py being open ----
# ---- GAP-WELCOME-RELAUNCH-*: Mostafa's rule (15:57): Welcome shows again after a restart unless "Don't show this again" was saved;
# once saved it never shows on relaunch until he re-enables it in Settings. Three cases on one install, each its own row.
relaunch() { adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; }
wnodes() { texts $1 >/dev/null; dcnt "$OUT/$1.xml" 'text="Welcome"'; }
fresh clear; sleep 2; WA0=$(wnodes wr-a0); ctrl w; sleep 2; relaunch; WA1=$(wnodes wr-a1); shot gap-welcome-relaunch-a
if [ "${WA0:-0}" -lt 1 ]; then resn GAP-WELCOME-RELAUNCH-CLOSED "fresh install showed no Welcome tab (nodes $WA0, expect 1+): setup failed" 0 "wr-a0.xml"
else res GAP-WELCOME-RELAUNCH-CLOSED "case 1: Welcome shown on first launch (nodes $WA0), closed with Ctrl+W WITHOUT 'Don't show this again', app force-stopped and relaunched with data kept: Welcome nodes $WA1, expect 1+ (nothing in this case persists anything: only 'Don't show this again' writes showWelcome=false, MainActivity.kt:1446, and while showWelcome is true the Welcome tab is the first tab of a start with nothing to restore, 4630-4634)" $([ "${WA1:-0}" -ge 1 ] && echo 1 || echo 0) "wr-a0.xml wr-a1.xml gap-welcome-relaunch-a.png"; fi
fresh clear; sleep 2; tapt_effect wr-b0 "Don't show this again"; sleep 1.5; relaunch; WB1=$(wnodes wr-b1)
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 6; WB2=$(wnodes wr-b2); shot gap-welcome-relaunch-b
resg GAP-WELCOME-RELAUNCH-NEVER "case 2: 'Don't show this again' tapped on a fresh install, then two relaunches with data kept: Welcome nodes $WB1 and $WB2, expect 0 and 0, app alive" $([ "$WB1" = 0 ] && [ "$WB2" = 0 ] && alive && echo 1 || echo 0) "wr-b1.xml wr-b2.xml gap-welcome-relaunch-b.png"
# THE COMMAND IS NAMED IN FULL, AND ITS EFFECT IS READ BACK BEFORE THE RELAUNCH. The query used to be 'Show Welcome',
# which two commands answer: 'Settings: Show Welcome on launch (toggle)' flips the pref, and 'File: Show Welcome' opens a
# tab and flips nothing. Once the palette ranked (dea0eba) the second took the top row by 5 points, so Enter ran it, the
# pref stayed false from case 2, and the relaunch correctly showed no Welcome - run 48684064791's FAIL, whose wr-c0 dump
# carries the tab that wrong command opened. A row that presses Enter on a top row it never names cannot tell a broken
# product from a broken setup, so this one names its command and asserts the pref it needs before it reads the relaunch.
# tools/qa/palcmd_check.py guards the query itself against the next ranking change.
palcmd "Settings: Show Welcome on launch (toggle)"; sleep 2; texts wr-c0 >/dev/null; WTOAST=$(dcnt "$OUT/wr-c0.xml" 'Welcome on')
WSET=$(adb shell "run-as $PKG cat files/settings.json" 2>/dev/null | grep -c '"showWelcome": *true')
relaunch; WC1=$(wnodes wr-c1); shot gap-welcome-relaunch-c
# WHICH FAILURE IS THIS? A pref that is still false has two causes and they are not the same verdict: the palette never
# took the query (nothing ran, so the row says setup failed and NO-SIGNAL), or the command ran and the product did not
# persist it (that is the bug this row exists for, and it is RED). The dump taken right after Enter separates them: a
# query still in the field means the palette did not close on it.
PALLEFT=$(dcnt "$OUT/wr-c0.xml" 'Settings: Show Welcome on launch')
# THE ONE NAME IN THIS SCRIPT THAT WAS READ OFF THE DEVICE RATHER THAN WRITTEN BY THE RUN, and it says so instead of
# relying on a skip: the pref was read with `run-as $PKG cat files/settings.json`, so no file under $OUT carries it and a
# host existence check on it would be a false red. Declared for these two rows only, then cleared.
ROW_DEVICE_FILES="files/settings.json"
if [ "${PALLEFT:-0}" -ge 1 ]; then
  resn GAP-WELCOME-RELAUNCH-REENABLE "setup failed: the palette was still showing the typed query 'Settings: Show Welcome on launch (toggle)' in wr-c0 (nodes $PALLEFT), so Enter did not run a command and this relaunch says nothing about Welcome (Welcome nodes $WC1, files/settings.json showWelcome=$WSET)" 0 "wr-c0.xml wr-c1.xml gap-welcome-relaunch-c.png; run-as files/settings.json showWelcome=$WSET"
else
  if [ -z "$WTOAST" ]; then
    resn GAP-WELCOME-RELAUNCH-REENABLE "case 3: the palette closes on the full command name and the pref persists across a relaunch" 0 "not measured: wr-c0.xml was not written by the dump after the palette command, so the toast count is empty and the palette's own state was never read"
  else
  res GAP-WELCOME-RELAUNCH-REENABLE "case 3: after case 2, the palette closed on the full command name 'Settings: Show Welcome on launch (toggle)' (no trace of the query in wr-c0; toast nodes $WTOAST, informational: a toast is gone before the dump), files/settings.json then says showWelcome=$WSET of 1, and the verdict reads that number as well as the tab - a command that ran and left the pref false reds here, which is the bug this row exists for - then one relaunch: Welcome nodes $WC1, expect 1+ - a launch with showWelcome true shows the Welcome tab (Settings.kt:157 default true, MainActivity.kt:1193 reads it, 4630-4634 makes it the first tab of a start with nothing to restore, 5055 drops a restored Welcome only when it is false)" $([ "${WSET:-0}" -ge 1 ] && [ "${WC1:-0}" -ge 1 ] && echo 1 || echo 0) "wr-c0.xml wr-c1.xml gap-welcome-relaunch-c.png; run-as files/settings.json showWelcome=$WSET"
  fi
unset ROW_DEVICE_FILES
fi

# ---- GAP-FS-*: all-files access for the terminal (Mostafa chose it 16:08: the shell must read /sdcard project files) ---------
# Five rows, each red on today's build: the manifest has no MANAGE_EXTERNAL_STORAGE, no prompt, and the shell sees an empty folder.
# 1 MANIFEST (static)  2 PROMPT (no grant: the app explains and opens the system All-files-access screen)
# 3 READ (granted: ls shows and cat reads a file another uid wrote)  4 DENIED (no grant: terminal still opens, says so, no crash)
# 5 REVOKE (grant then revoke at runtime: shell loses access again and the app does not crash)
FSD=/sdcard/Documents/$PROJ; FSF=fsprobe_$RANDOM.txt; printf 'fsprobe-content\n' > /tmp/$FSF
adb push /tmp/$FSF $FSD/$FSF >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://$FSD/$FSF >/dev/null 2>&1
FSM=$(python3 - "$APK" "$OUT/apk-permissions.txt" <<'PYX'
import subprocess,sys,shutil,glob,os
# WHERE THE TOOLCHAIN IS, IN FOUR PLACES RATHER THAN TWO. The box carries aapt2 at
# /root/android-sdk/build-tools/34.0.0/aapt2 with neither ANDROID_HOME nor ANDROID_SDK_ROOT set for this script, so both
# globs were empty and the row reported -1 for a tool that was on the machine. The third place is the SDK root beside the
# adb the script already found - platform-tools sits next to build-tools in every SDK layout - which needs no hardcoded
# path and follows whichever adb the harness is using.
roots=[]
for v in ("ANDROID_HOME","ANDROID_SDK_ROOT","ANDROID_SDK"):
    if os.environ.get(v):
        roots.append(os.path.join(os.environ[v],"build-tools","*"))
_adb=shutil.which("adb") or ""
if _adb:
    roots.append(os.path.join(os.path.dirname(os.path.dirname(os.path.realpath(_adb))),"build-tools","*"))
bt=[]
for g in roots:
    bt += glob.glob(g)
a2=next((os.path.join(b,"aapt2") for b in reversed(sorted(bt)) if os.path.exists(os.path.join(b,"aapt2"))),shutil.which("aapt2"))
o=subprocess.run([a2,"dump","permissions",sys.argv[1]],capture_output=True,text=True).stdout if a2 else ""
open(sys.argv[2],"w").write(o if a2 else "aapt2 not found\n")
print(o.count("MANAGE_EXTERNAL_STORAGE") if a2 else -1)
PYX
)
# A CELL THAT SAYS "no verdict" AND THEN SUPPLIES ONE IS THE ROW READING ITS OWN PROSE AS A NUMBER. -1 means aapt2 was
# never found, so the manifest was never read; that is the harness, and it is a NO-SIGNAL that names the places the
# lookup tried. FAIL is kept for aapt2 having run and the permission being absent, which is a fact about the APK.
if [ "${FSM:--1}" -lt 0 ]; then
  resn "GAP-FS-MANIFEST" "the APK declares android.permission.MANAGE_EXTERNAL_STORAGE" "" "aapt2 was not found, so the manifest was never read: the lookup tried the build-tools under ANDROID_HOME, ANDROID_SDK_ROOT and ANDROID_SDK, the build-tools beside $(command -v adb 2>/dev/null || echo 'the adb on PATH'), and then PATH itself; apk-permissions.txt records which of those ran"
else
  res GAP-FS-MANIFEST "the APK declares android.permission.MANAGE_EXTERNAL_STORAGE ($FSM mentions, expect 1+)" $([ "$FSM" -ge 1 ] && echo 1 || echo 0) "apk-permissions.txt"
fi
# Owner's design (kp-allfiles b56ae28): a native dialog on folder pick, once per install, only when not granted. Title
# "Allow all files access?", buttons "Allow" (system All-files-access screen for this package) and "Not now". Banner in the
# terminal panel until granted: "Folders look empty: the terminal needs All files access (permission)." with a tappable
# "Allow all files access". Palette: "Settings: Grant all-files access (terminal reads /sdcard)".
topact() { fgsnap focus | grep -m1 -E 'mResumedActivity|topResumedActivity' | tr -d '\r'; }
dismiss_anr anrw 4; saf_open_folder "$PROJ" safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE deny >/dev/null 2>&1
# pickfolder WAS A NAME NOTHING DEFINED. Three call sites (here and the two in PROMPT-ONCE below) called it, the shell
# printed "command not found" and the row measured the error - so three rows in the walk wrote NO-SIGNAL about a picker
# that never opened. The script already sources lib/saf_folder.inc.sh, whose saf_open_folder() is the whole route with the
# read-back; the stale name is pointed at it rather than invented again.
fresh clear; sleep 2; saf_open_folder "$PROJ" gapfs || true; texts fs-p0 >/dev/null
FST=$(dcnt "$OUT/fs-p0.xml" 'Allow all files access?'); FSMS=$(dcnt "$OUT/fs-p0.xml" 'read and write files across shared storage' i); FSDC=$(dcnt "$OUT/fs-p0.xml" 'keeps working in the folder you picked' i); FSOLD=$(dcnt "$OUT/fs-p0.xml" 'terminal can read and run the files'); FSNN=$(dcnt "$OUT/fs-p0.xml" 'Not now' i); shot gap-fs-prompt
adb shell wm size 1080x2400 >/dev/null 2>&1; sleep 4; texts fs-pp >/dev/null; shot gap-fs-prompt-port; PPM=$(dcnt "$OUT/fs-pp.xml" 'read and write files across shared storage' i); PPN=$(dcnt "$OUT/fs-pp.xml" 'Not now' i); PPA=$(dcnt "$OUT/fs-pp.xml" 'text="Allow"\|text="ALLOW"'); PPSZ=$(adb shell wm size | tr -d '\r\n'); PPWIN=$(grep -o 'bounds="\[0,0\]\[[0-9]*,[0-9]*\]"' "$OUT/fs-pp.xml" | head -1); adb shell wm size 2400x1080 >/dev/null 2>&1; sleep 3
# wm size IS THE DISPLAY, NOT THE WINDOW THE SHOT WAS TAKEN IN. The window is the display minus the status bar, the nav
# bar and the keyboard's inset, so calling this "the window while shot" told a reader the screenshot was smaller than it
# is. Both numbers are named now: the display override this row set, and the app's own root node as the dump reports it.
resm GAP-FS-PROMPT-PORT "portrait view of the same prompt after rotating from landscape (display size at shot: $PPSZ, expect Override size: 1080x2400 - this is the display, not the content the shot shows: the app is edge-to-edge, so its window is the full display - the app's own root node reads ${PPWIN:-none} in fs-pp.xml - and the status bar, nav bar and keyboard take their space out of the content inside it; message nodes $PPM, Not now nodes $PPN, Allow nodes $PPA, each expect 1): judge gap-fs-prompt-port.png for title, whole message and both buttons with no clipping or scroll; the dialog is then rotated back to landscape for the Allow tap" 1 "fs-pp.xml gap-fs-prompt-port.png"
tapt_effect fs-p1 '^[Aa][Ll][Ll][Oo][Ww]$' >/dev/null 2>&1; sleep 3; FSTOP=$(topact); FSSET=$(echo "$FSTOP" | grep -ci 'com\.android\.settings/'); adb shell input keyevent 4; sleep 2; FSBACK=$(topact | grep -c "$PKG")
resg GAP-FS-PROMPT "no grant, folder picked: the dialog 'Allow all files access?' shows (title nodes $FST, expect 1; message says it covers 'read and write files across shared storage': $FSMS, expect 1; decline sentence 'keeps working in the folder you picked': $FSDC, expect 1; old text 'terminal can read and run the files': $FSOLD, expect 0; 'Not now' button: $FSNN, expect 1); tapping Allow opens the system screen (resumed activity matches settings: $FSSET, expect 1; was: $FSTOP); Back returns to KeyPort ($FSBACK, expect 1). Judge gap-fs-prompt.png for layout in landscape" $([ "$FST" = 1 ] && [ "$FSMS" = 1 ] && [ "$FSDC" = 1 ] && [ "$FSOLD" = 0 ] && [ "$FSNN" = 1 ] && [ "$FSSET" = 1 ] && [ "$FSBACK" = 1 ] && echo 1 || echo 0) "fs-p0.xml gap-fs-prompt.png"
# PROMPT-ONCE: dismiss with Not now, pick the same folder again: no second dialog (pref allfiles_asked).
fresh clear; sleep 2; saf_open_folder "$PROJ" gapo0 || true; tapt_effect fs-o0 '^[Nn][Oo][Tt] [Nn][Oo][Ww]$' >/dev/null 2>&1; sleep 2; FSO0=$(texts fs-o0b | grep -c 'Allow all files access?')
saf_open_folder "$PROJ" gapo1 || true; texts fs-o1 >/dev/null; FSO1=$(dcnt "$OUT/fs-o1.xml" 'Allow all files access?')
resg GAP-FS-PROMPT-ONCE "first pick showed no leftover dialog after Not now ($FSO0, expect 0); picking the folder again shows no second dialog (title nodes $FSO1, expect 0, the app asks once)" $([ "$FSO0" = 0 ] && [ "$FSO1" = 0 ] && echo 1 || echo 0) "fs-o0.xml fs-o1.xml"
# 4 DENIED: Not now was chosen above, so there is no grant. The terminal opens and the banner explains the empty folder.
# THE PRESS READS THE PANEL FIRST. Ctrl+J is a pure toggle (MainActivity.togglePanel, :2678): a press made while the panel is
# already up closes it, and then every reading from here to the end of the drawer/overlap stretch describes a screen with no
# terminal - a harness fault wearing a product verdict on GAP-FS-DENIED. ensure_panel presses only when the panel is proven
# down. When it cannot prove one, nothing is pressed, the row the press served says so, and the stretch stops rather than
# judging rows that would have nothing to read.
ensure_panel gap-fs-denied 4 || {
  resn GAP-FS-DENIED "no grant: the terminal opens (header node 1+), the banner says 'read and write shared storage' and its link opens the system screen" "" "the terminal panel could not be brought up, so no terminal was opened and the rows that read one here were not measured: ${PANEL_WHY:-see panel.txt}"
  printf 'stopped at GAP-FS-DENIED (nosignal): the terminal panel state could not be proven, so nothing was pressed and the terminal rows below it were not measured\n' > "$OUT/stop.txt"
  exit 4
}
texts fs-d0 >/dev/null
FSALIVE=$(alive && echo 1 || echo 0); FSTERM=$(dcnt "$OUT/fs-d0.xml" 'Terminal [0-9]/[0-9]'); FSBAN=$(dcnt "$OUT/fs-d0.xml" 'read and write shared storage'); FSBOLD=$(dcnt "$OUT/fs-d0.xml" 'the terminal needs All files access (permission)'); FSLNK=$(dcnt "$OUT/fs-d0.xml" 'text="Allow all files access"'); shot gap-fs-denied
tapt_effect fs-d1 '^Allow all files access$' >/dev/null 2>&1; sleep 3; FSDS=$(topact | grep -ci settings); adb shell input keyevent 4; sleep 2
# A FAILED READ IS NOT A MEASUREMENT: the counts this row compares are empty, not zero, when their dump did not land.
if [ -z "FSTERM" ]; then
  resn GAP-FS-DENIED "without the all-files grant the terminal opens, the banner shows and the app stays alive" 0 "not measured: fs-d0.xml was not written by the dump this row reads, so the header, banner and link counts are empty and the screen was never read"
else
resg GAP-FS-DENIED "no grant: the terminal opens (header nodes $FSTERM, expect 1+), the app is alive ($FSALIVE, expect 1), the banner says 'read and write shared storage' ($FSBAN, expect 1), the old 'the terminal needs All files access (permission)' is gone ($FSBOLD, expect 0), and the link matched anchored case-sensitive as exactly 'Allow all files access' ($FSLNK, expect 1) is tappable and opens the system screen ($FSDS, expect 1)" $([ "${FSTERM:-0}" -ge 1 ] && [ "$FSALIVE" = 1 ] && [ "$FSBAN" = 1 ] && [ "$FSBOLD" = 0 ] && [ "$FSLNK" = 1 ] && [ "$FSDS" = 1 ] && echo 1 || echo 0) "fs-d0.xml gap-fs-denied.png"
fi
# THE DRAWER IS PROVEN, NOT ASSUMED. In portrait the explorer is a drawer; in landscape it is docked, which is why
# GAP-FS-LAND-PANES finds the project row from the same denied state and this block did not. Run 51444792330's fs-dp.xml
# holds the terminal's banner, the Allow link and the header and no tree node at all, and gd-0.xml - dumped right after
# `tapt gd-f '^Files$'` below - holds no sidebar node, so that tap opened nothing. Ctrl+B is the app's own tree toggle (the
# Welcome status line prints "Ctrl+B tree") and it is pressed only while the project row is missing, because a toggle
# pressed on an open drawer would close it. A drawer that never appears makes the rows that need it NO-SIGNAL, not FAIL.
# THE KEYBOARD IS PUT DOWN BEFORE THE PORTRAIT DUMP, BECAUSE THE BANNER IS DRAWN IN WHAT IS LEFT ABOVE IT. Run 82c9ccfe's
# fs-dp.xml was taken with the IME up: the content area ended at y=1517 of 2400, so the sentence the rows below measure had
# that strip to wrap in rather than the display, and no node in the dump held its words at all. A dump that describes the
# keyboard is not a measurement of the portrait layout.
adb shell wm size 1080x2400 >/dev/null 2>&1; sleep 4; hideime; sleep 1; texts fs-dp >/dev/null
# THE SIDEBAR OPENS ON WHATEVER SECTION WAS LAST ACTIVE, AND THE RAIL IS A TOGGLE. Ctrl+B is "View: Toggle Sidebar"
# (MainActivity.kt:522) and it flips `sidebar` without choosing a section, so from a document tab it reopens on Search, Git
# or Run as easily as on Files - the box pressed it and got "Find in files". And tapping the ACTIVE rail item CLOSES the
# sidebar (:2441: `if (sidebar && sidePanel == p) toggleSidebar() else showSidePanel(p)`), so "press Ctrl+B then always tap
# Files" would shut the panel it just opened. A row that presses the chord and then reads the folder list is therefore
# reading a view it never checked: the section is named from the panel body's own words here, the Files label is tapped
# only when the list is not already on screen, and a body that never shows the project row says what it did show.
side_showing() { # dump name -> a short list of what the panel body holds, for the cell
  local f="$OUT/$1.xml"
  [ -s "$f" ] || { echo "the dump $1.xml was not written"; return; }
  grep -o 'text="[^"]*"' "$f" | sed 's/text="//;s/"$//' | grep -vE '^(Files|Search|Git|Run|Devices|Welcome)$' | grep -v '^$' | head -6 | tr '\n' '/'
}
rail_tap() { # label, dump name -> taps that rail label's own box; 1 with RAIL_WHY when the label is not in the dump
  RAIL_WHY=""
  local b
  b=$(python3 - "$OUT/$2.xml" "$1" <<'PYX'
import re,sys
try: x=open(sys.argv[1],errors='ignore').read()
except OSError: print(''); raise SystemExit
lab=sys.argv[2]
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n)
    if not t or t.group(1)!=lab: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b: print(*b.groups()); break
else: print('')
PYX
)
  if [ -z "$b" ]; then RAIL_WHY="no rail label '$1' in $2.xml"; return 1; fi
  set -- $b
  adb shell input tap $(( ($1+$3)/2 )) $(( ($2+$4)/2 )); sleep 2; return 0
}
DRW_UP=0
for k in 1 2 3 4; do
  [ "$(grep -o "text=\"$PROJ\"" "$OUT/fs-dp.xml" 2>/dev/null | wc -l)" -ge 1 ] && { DRW_UP=1; break; }
  adb shell input keycombination $CTRL 30; sleep 2; hideime; texts fs-dp >/dev/null
done
# THE FOUR PRESSES ABOVE CANNOT FIX A WRONG SECTION, and pressing the chord again would close the panel: the loop is done,
# so the section is read and the Files label is tapped once if the list is not there.
SIDE_WHY=""
if [ "$DRW_UP" != 1 ]; then
  SIDE_WHY="the panel body held no '$PROJ' row after 4 Ctrl+B presses; what it did show: $(side_showing fs-dp)"
  if rail_tap 'Files' fs-dp; then
    texts fs-dp >/dev/null
    grep -q "text=\"$PROJ\"" "$OUT/fs-dp.xml" 2>/dev/null && DRW_UP=1
  else
    SIDE_WHY="$SIDE_WHY; $RAIL_WHY"
  fi
fi
shot gap-fs-denied-port; DPSZ=$(adb shell wm size | tr -d '\r\n'); DPB=$(dcnt "$OUT/fs-dp.xml" 'read and write shared storage'); DPL=$(dcnt "$OUT/fs-dp.xml" 'text="Allow all files access"')
DPWIN=$(grep -o 'bounds="\[0,0\]\[[0-9]*,[0-9]*\]"' "$OUT/fs-dp.xml" | head -1)
resm GAP-FS-DENIED-PORT "portrait view of the denied banner (display size at shot: $DPSZ, expect Override size: 1080x2400 - the display, not the content: the app is edge-to-edge and its own root node reads ${DPWIN:-none} in fs-dp.xml, with the status bar and nav bar taking their space out of the content inside it; banner nodes $DPB, link nodes $DPL, each expect 1): judge gap-fs-denied-port.png for whether the banner wraps or clips; restored to landscape afterwards" 1 "fs-dp.xml gap-fs-denied-port.png"
# GAP-FS-PORT-OVERLAP: portrait, explorer drawer open over a terminal that shows its header and the all-files banner. All bounds come from the UI dump.
bx() { python3 - "$1" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2]); hits=[]
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):   # the quote-aware node match: a bare one stops at the first '>' and a node's text can hold one
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if t and b and pat.search(t.group(1)): hits.append(b.groups())
print(len(hits), *(hits[0] if hits else (0,0,0,0)))
PYX
}
rootw() { python3 - "$1" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x); print(b.group(3), b.group(4))
PYX
}
HDRP='^Terminal [0-9]/[0-9]'
read HC HL HT HR HB <<<"$(bx "$OUT/fs-dp.xml" "$HDRP")"
read BC BL BT BR BB <<<"$(bx "$OUT/fs-dp.xml" '^Folders look empty: allow All files access to read and write shared storage\.$')"
read LC LL LT LR LB <<<"$(bx "$OUT/fs-dp.xml" '^Allow all files access$')"
read KC KL KT KR KB <<<"$(bx "$OUT/fs-dp.xml" "^$PROJ")"
read SW SH <<<"$(rootw "$OUT/fs-dp.xml")"
# THE BANNER'S GATE DOES NOT INCLUDE THE TREE. The banner sentence and the Allow link are drawn in the terminal pane as
# well as in the drawer, so a row about the sentence's wrap has both nodes to read with the drawer shut; gating it on
# the root row is what made it red on a state it never needed. The rows that do need the drawer say so, and gate on DRW_UP.
PO_PRE_D=$([ "$HC" = 1 ] && [ "$BC" = 1 ] && [ "$LC" = 1 ] && echo 1 || echo 0)
# PO_TOP, PO_VIS AND PO_LNK BELOW KEEP THE FOUR-TERM GATE, and this line is why it exists: they are GAP-FS-PORT-OVERLAP's
# components and they compare the root row's position against the header and the banner, so they need all four nodes. They
# only run inside the DRW_UP branch, where all four are true. PO_PRE_D above is for the banner row alone, whose subject is
# on screen with the drawer shut. Renaming this assignment and leaving those three reads on it is the bug this commit had
# in its first cut: three components read an unset variable, and OVERLAP would have gone red for a reason nothing measured.
PO_PRE=$([ "$HC" = 1 ] && [ "$BC" = 1 ] && [ "$LC" = 1 ] && [ "$KC" = 1 ] && echo 1 || echo 0)
DRW_NOTE="the explorer drawer was never proven open in portrait: Ctrl+B is View: Toggle Sidebar (MainActivity.kt:522) and reopens the last active section rather than Files, and the floating drawer is composed only when sidebar && screenWidthDp < 600 && !welcomePanelUp() (MainActivity.kt:2173ff), so with Welcome up it cannot appear at all; last dump fs-dp.xml after 4 Ctrl+B presses and one Files tap: root row $PROJ $KC, header $HC, banner $BC, link $LC${SIDE_WHY:+; $SIDE_WHY}"
PO_TOP=$([ "$PO_PRE" = 1 ] && [ "$KT" -ge "$HB" ] && [ "$KT" -ge "$BB" ] && echo 1 || echo 0)
PO_VIS=$([ "$PO_PRE" = 1 ] && [ "$BL" -ge 0 ] && [ "$BR" -le "$SW" ] && [ "$HL" -ge 0 ] && [ "$HR" -le "$SW" ] && echo 1 || echo 0)
PO_LNK=$([ "$PO_PRE" = 1 ] && [ "$LB" -le "$KT" ] && [ "$LL" -ge 0 ] && [ "$LR" -le "$SW" ] && echo 1 || echo 0)
tapt_effect po-l '^Allow all files access$' >/dev/null 2>&1; sleep 3; PO_SET=$(topact | grep -ci settings); adb shell input keyevent 4; sleep 3
read LBC LBL LBT LBR LBB <<<"$(bx "$OUT/fs-d0.xml" '^Folders look empty: allow All files access to read and write shared storage\.$')"
# THE STATE IS PROVEN BEFORE THE VERDICT, AND THE TWO OUTCOMES ARE TOLD APART. On 82c9ccfe the gate came out 0 because the
# dump held no banner node at all, and PO_WRAP carried that 0 into the verdict column: the row wrote a FAIL whose prose
# asserted the two-line wrap it had just failed to find. A gate folded into the verdict cannot say "I did not have the
# state", and 0 then means both "the sentence does not wrap" and "there was no sentence", which are opposite claims about
# the product. The gate is read on its own now: the row states the verdict only when every fact its comparison rests on is
# in the dump, and otherwise says NO-SIGNAL with all of them in the cell.
# THE BANNER HAS ITS OWN RULE, AND THIS ROW NOW ASSERTS EVERY TERM OF IT. AllFilesAccess.bannerVisible(sdk, granted,
# fsPath, imeUp) = needsBanner(sdk >= 30, !granted, fsPath != null) && !imeUp (AllFilesAccess.kt:16-17), with the app's own
# comment saying the sentence shows only while the keyboard is down because the pane has about four rows with it up. That
# is the whole explanation of run 82c9ccfe: the keyboard was up in that dump, the app therefore never drew the sentence,
# and this row measured a frame without its subject and called the absence a wrap. Six later samples read zero for the same
# reason, including the one that pressed ESC instead of BACK. So the four terms are read here and named when one fails:
# the grant denied, a project picked (the app's own folder.picker line), the keyboard down, and the panel open (the header
# node this row already gates on).
PO_GRANT=$(adb shell appops get $PKG MANAGE_EXTERNAL_STORAGE 2>/dev/null | tr -d '\r')
PO_DENIED=$(printf '%s' "$PO_GRANT" | grep -qi 'deny' && echo 1 || echo 0)
# THE LINE THAT ANSWERS IS THE FIRST ONE AFTER THIS ROW'S OWN TAP, not the last one in the file, and the path has to END
# in the project folder rather than merely mention it somewhere in the string.
PO_PICK=$(grep -o 'folder.picker return result=path:[^ ]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -n "+$(( ${PO_RET0:-0} + 1 ))" | head -1)
PO_PICKOK=$(printf '%s' "$PO_PICK" | grep -q "/$PROJ\$" && echo 1 || echo 0)
PO_IME=$(imeup && echo up || echo down)
PO_STATE=$([ "$PO_PRE_D" = 1 ] && [ "$PO_DENIED" = 1 ] && [ "$PO_PICKOK" = 1 ] && [ "$PO_IME" = down ] && [ "$BL" -ge 0 ] && [ "$BR" -le "$SW" ] && [ "$BT" -ge 0 ] && [ "$BB" -le "$SH" ] && [ $((BB-BT)) -gt 0 ] && [ $((BR-BL)) -gt 0 ] && echo 1 || echo 0)
PO_LREF=$([ "$LBC" = 1 ] && [ $((LBB-LBT)) -gt 0 ] && echo 1 || echo 0)
# THE CAPTURE IS THE FIRST THING THIS ROW'S WHY SHOULD SAY WHEN IT WROTE NOTHING. `PO_RET0` is a grep with `|| true` and it
# is the offset the pick line is taken from; with no capture the offset is 0, the pick is empty, and the why below would
# list four product terms for a banner that was never measured. Same sentence the rows that already carry it use.
PO_CAP_WHY=$(logcap_why)
PO_WHY="${PO_CAP_WHY:+$PO_CAP_WHY; }the four terms of the banner's own rule - all-files access denied (appops get $PKG MANAGE_EXTERNAL_STORAGE reads '${PO_GRANT:-nothing}', $PO_DENIED expect 1), a project picked (the app's last folder.picker line '${PO_PICK:-none}', $PO_PICKOK expect 1), keyboard $PO_IME (expect down), panel open (terminal header nodes $HC, expect 1) - and the portrait dump itself: banner sentence nodes $BC, Allow link nodes $LC (each expect 1; the banner node is the sentence itself, so its count is the words being on screen); banner box [$BL,$BT][$BR,$BB] (expect inside the ${SW}x${SH} display, both sides non-zero); landscape single-line reference nodes $LBC, box [$LBL,$LBT][$LBR,$LBB] (expect 1 node, non-zero height)"
if [ "$PO_STATE" = 1 ] && [ "$PO_LREF" = 1 ]; then
PO_WRAP=$([ $((BB-BT)) -ge $(( (LBB-LBT)*2 - 2 )) ] && echo 1 || echo 0)
resg GAP-FS-PORT-BANNER-WRAP "portrait ${SW}x${SH} with the keyboard down: the banner sentence's own node is $((BB-BT)) px high (nodes $BC, box [$BL,$BT][$BR,$BB]) against the landscape single-line banner measured in this run, $((LBB-LBT)) px (nodes $LBC, box [$LBL,$LBT][$LBR,$LBB]): portrait must be at least 2 x landscape - 2 px, which is $(( (LBB-LBT)*2 - 2 )) px, and it is $((BB-BT)) px (expect 1). Landscape single-line bounds must equal the ship's. The verdict on the last words 'shared storage.' being visible is the frame gap-fs-denied-port.png" $PO_WRAP "fs-dp.xml fs-d0.xml gap-fs-denied-port.png"
else
resn GAP-FS-PORT-BANNER-WRAP "not measured: this row compares the portrait banner sentence's own height with a landscape single-line banner from the same run, and one of the facts that comparison rests on was not in the dump - $PO_WHY" 0 "fs-dp.xml fs-d0.xml"
fi
# guard 1: no terminal showing, drawer open: the drawer top is not pushed down
texts po-r >/dev/null; read KC2 x <<<"$(bx "$OUT/po-r.xml" "^$PROJ")"
[ "$KC2" = 1 ] && { adb shell input tap $((SW-30)) $((SH-300)); sleep 2; }
ctrl j; sleep 3; texts gd-pre >/dev/null; grep -q "text=\"$PROJ\"" "$OUT/gd-pre.xml" 2>/dev/null || { rail_tap 'Files' gd-pre; sleep 1; }; sleep 1; texts gd-0 >/dev/null; read GC0 GL0 GT0 GR0 GB0 <<<"$(bx "$OUT/gd-0.xml" "^$PROJ")"; read GH0 x <<<"$(bx "$OUT/gd-0.xml" "$HDRP")"
adb shell input tap $((SW-30)) $((SH-300)); sleep 2; fresh; sleep 4; texts gd-1 >/dev/null; read GH1 x <<<"$(bx "$OUT/gd-1.xml" "$HDRP")"; [ "$GH1" = 1 ] || { ctrl j; sleep 4; }
GDOK=$([ "$GC0" = 1 ] && [ "$GH0" = 0 ] && [ "$GT0" -lt "$HB" ] && echo 1 || echo 0)
if [ "$DRW_UP" = 1 ]; then
resg GAP-FS-PORT-NOTERM "portrait, no terminal showing (header nodes $GH0, expect 0), drawer open (root row $PROJ nodes $GC0, expect 1): its top $GT0 is above where the terminal header ends ($HB), so the drawer is not pushed down when no terminal shows ($GDOK, expect 1). Same numbers on the ship and the fix" "$GDOK" "NO-CONTROL: green on the ship as well; gd-0.xml"
else
  resn GAP-FS-PORT-NOTERM "not measured: $DRW_NOTE" 0 "fs-dp.xml; the drawer is the missing state, not the product"
fi
# guard 2: landscape, panel and terminal side by side
adb shell wm size 2400x1080 >/dev/null 2>&1; sleep 4
texts gl-0 >/dev/null; read LH_C x <<<"$(bx "$OUT/gl-0.xml" "$HDRP")"; [ "$LH_C" = 1 ] || { sleep 4; texts gl-0 >/dev/null; }
read LK_C x <<<"$(bx "$OUT/gl-0.xml" "^$PROJ")"; [ "$LK_C" = 1 ] || { tapt_effect gl-f '^Files$' >/dev/null 2>&1; sleep 3; texts gl-0 >/dev/null; }
read LK_C LK_L LK_T LK_R LK_B <<<"$(bx "$OUT/gl-0.xml" "^$PROJ")"; read LH_C LH_L LH_T LH_R LH_B <<<"$(bx "$OUT/gl-0.xml" "$HDRP")"
LOK=$([ "$LK_C" = 1 ] && [ "$LH_C" = 1 ] && [ "$LK_R" -le "$LH_L" ] && echo 1 || echo 0)
resg GAP-FS-LAND-PANES "landscape 2400x1080, explorer and terminal side by side (not a drawer): root row $PROJ bounds [$LK_L,$LK_T][$LK_R,$LK_B], terminal header bounds [$LH_L,$LH_T][$LH_R,$LH_B]; root row $PROJ right <= header left ($LOK, expect 1). QA compares these eight numbers with the ship run, they must match to 0 px" "$LOK" "NO-CONTROL: green on the ship as well; gl-0.xml"
# drawer behaviour, portrait again: fl.py inside the drawer opens the file and closes the drawer; Files reopens; a tap outside closes
adb shell wm size 1080x2400 >/dev/null 2>&1; sleep 4
texts po-r2 >/dev/null; read KC3 x <<<"$(bx "$OUT/po-r2.xml" "^$PROJ")"; [ "$KC3" = 1 ] || { tapt_effect po-f '^Files$' >/dev/null 2>&1; sleep 2; }
TPFL=""; tree_pick fl.py 8 || TPFL="$TREE_WHY"; sleep 3; texts po-o >/dev/null; PO_OPEN=$(dcnt "$OUT/po-o.xml" 'text="fl.py"'); read PKC x <<<"$(bx "$OUT/po-o.xml" "^$PROJ")"
tapt_effect po-f2 '^Files$' >/dev/null 2>&1; sleep 2; texts po-d >/dev/null; read DK x <<<"$(bx "$OUT/po-d.xml" "^$PROJ")"
adb shell input tap $((SW-30)) $((SH-300)); sleep 2; texts po-c >/dev/null; read CK x <<<"$(bx "$OUT/po-c.xml" "^$PROJ")"
PO_DRW=$([ -n "$PO_OPEN" ] && [ "$PO_OPEN" -ge 1 ] && [ "$DK" = 1 ] && [ "$CK" = 0 ] && echo 1 || echo 0)
PO_ALL=$([ "$PO_TOP" = 1 ] && [ "$PO_VIS" = 1 ] && [ "$PO_LNK" = 1 ] && [ "$PO_SET" = 1 ] && [ "$PO_DRW" = 1 ] && echo 1 || echo 0)
# A DRAWER ROW THAT WAS NEVER ON SCREEN IS NOT A DRAWER THAT DOES NOT OPEN FILES. The file lives in the drawer's own list,
# which is a list like any other: a dump carries only what is on screen. tree_pick names the miss, and the row then
# abstains through the same DRW_NOTE path a missing drawer uses - instead of counting zero fl.py nodes and calling it the
# product.
if [ -n "$TPFL" ]; then
  DRW_UP=0
  DRW_NOTE="${DRW_NOTE:+$DRW_NOTE; }the drawer's own list never showed fl.py: $TPFL"
fi
if [ "$DRW_UP" = 1 ]; then
resg GAP-FS-PORT-OVERLAP "portrait ${SW}x${SH}, explorer drawer open, terminal header and all-files banner on screen. Nodes first (each expect 1, a missing node is a FAIL): header $HC, banner full sentence $BC, Allow link $LC, root row $PROJ $KC. Then (all from the UI dump): drawer top node root row $PROJ top $KT >= header bottom $HB and >= banner bottom $BB ($PO_TOP, expect 1; red on the ship); header and banner inside the screen width 0..$SW (banner $BL..$BR, header $HL..$HR; $PO_VIS, expect 1); link bottom $LB <= root row $PROJ top $KT and inside the width ($PO_LNK, expect 1); tapping the exact link with the drawer open opens the system screen ($PO_SET, expect 1); drawer still works: tapping fl.py opens it (tab nodes $PO_OPEN, expect 1+) and closes the drawer (root row $PROJ after $PKC), reopening via Files shows it ($DK, expect 1), a tap outside closes it (root row $PROJ nodes $CK, expect 0): $PO_DRW" $PO_ALL "fs-dp.xml gap-fs-denied-port.png po-c.xml"
else
  resn GAP-FS-PORT-OVERLAP "not measured: $DRW_NOTE" 0 "fs-dp.xml; the drawer is the missing state, not the product"
fi
# font scale 1.3 in portrait: the same chrome must stay whole with the drawer open
adb shell settings put system font_scale 1.3; fresh; sleep 5
texts f3-0 >/dev/null; read F3P x <<<"$(bx "$OUT/f3-0.xml" "$HDRP")"; [ "$F3P" = 1 ] || { ctrl j; sleep 4; }
tapt_effect f3-f '^Files$' >/dev/null 2>&1; sleep 3; texts fs-f13 >/dev/null; shot gap-fs-denied-port-f13
read F3H1 F3HL F3HT F3HR F3HB <<<"$(bx "$OUT/fs-f13.xml" "$HDRP")"
read F3B1 F3BL F3BT F3BR F3BB <<<"$(bx "$OUT/fs-f13.xml" '^Folders look empty: allow All files access to read and write shared storage\.$')"
read F3L1 F3LL F3LT F3LR F3LB <<<"$(bx "$OUT/fs-f13.xml" '^Allow all files access$')"
read F3K1 F3KL F3KT F3KR F3KB <<<"$(bx "$OUT/fs-f13.xml" "^$PROJ")"
F3OK=$([ "$F3H1" = 1 ] && [ "$F3B1" = 1 ] && [ "$F3L1" = 1 ] && [ "$F3K1" = 1 ] && [ "$F3KT" -ge "$F3HB" ] && [ "$F3KT" -ge "$F3BB" ] && [ "$F3KT" -ge "$F3LB" ] && [ "$F3BL" -ge 0 ] && [ "$F3BR" -le "$SW" ] && [ "$F3LR" -le "$SW" ] && echo 1 || echo 0)
if [ "$DRW_UP" = 1 ]; then
resg GAP-FS-PORT-F13 "portrait at font scale 1.3, drawer open: nodes header $F3H1, banner $F3B1, link $F3L1, root row $PROJ $F3K1 (each expect 1); root row $PROJ top $F3KT >= header bottom $F3HB, banner bottom $F3BB and link bottom $F3LB; banner $F3BL..$F3BR and link ..$F3LR inside 0..$SW ($F3OK, expect 1). Judge gap-fs-denied-port-f13.png for the last words 'shared storage.' and the whole link" $F3OK "fs-f13.xml gap-fs-denied-port-f13.png"
else
  resn GAP-FS-PORT-F13 "not measured: $DRW_NOTE" 0 "fs-dp.xml; the drawer is the missing state, not the product"
fi
adb shell settings put system font_scale 1.0; sleep 1
adb shell wm size 2400x1080 >/dev/null 2>&1; sleep 3
fresh; sleep 3
# PALETTE: the touch-reachable path. With no grant the palette command opens the same system screen.
cshift p; sleep 1; txt "Grant all-files access"; sleep 1; texts fs-pal >/dev/null; FSPN=$(dcnt "$OUT/fs-pal.xml" 'read and write /sdcard'); FSPO=$(dcnt "$OUT/fs-pal.xml" '(terminal reads /sdcard)'); key enter; sleep 3; FSPS=$(topact | tee "$OUT/fs-pal-top.txt" | grep -ci settings); adb shell input keyevent 4; sleep 2
resg GAP-FS-PALETTE "palette command 'Settings: Grant all-files access (read and write /sdcard, terminal and files)' lists the new wording ('read and write /sdcard' nodes $FSPN, expect 1), the old '(terminal reads /sdcard)' is gone ($FSPO, expect 0), Enter opens the system All-files-access screen (resumed activity matches settings: $FSPS, expect 1), Back returns, app alive ($(alive && echo 1 || echo 0), expect 1)" $([ "$FSPN" = 1 ] && [ "$FSPO" = 0 ] && [ "$FSPS" = 1 ] && alive && echo 1 || echo 0) "fs-pal.xml fs-pal-top.txt"
# 3 READ: grant, then the shell must see and read the file the harness pushed (owned by another uid).
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE allow; sleep 1
fresh; ctrl j; sleep 5; hideime
adb shell "run-as $PKG rm -f files/fs_ls files/fs_cat" 2>/dev/null
# SAME APK, DIFFERENT TEST RESULT. On build 48980478214 the gate 48981350234 listed and read the probe;
# solo 48988210479 ran `s` instead of `ls` while cat successfully read it. That was a false storage FAIL.
# The pane's echo is the control for EACH actual command. Verify before Enter, not with a second typed echo
# that could arrive even while the command did not. Keep each line short enough for the terminal to show it.
# ONE RETRY, AND IT SHOWS. Run 49376692343 typed "ls ..." and the terminal's input line held "sl ..." - a swapped key
# on the injection path - and tv_type's refusal to send on top of foreign text left the row with one attempt and a
# NO-SIGNAL. vline_retry discards the partial line and types the same line once more, names both attempts in the cell and
# counts the row in the summary; two mismatches stay NO-SIGNAL. It runs before Enter, so the row's own measurement still
# happens once, on a line the terminal held. See lib/vline_retry.inc.sh for why the discard is required.
FS_INPUT_OK=1; FS_INPUT_NOTE=""; FSCAT=0; FS_RETRY_CELL=""
for leg in ls cat; do
  case "$leg" in
    ls) FS_WANT="ls $FSD > /data/data/$PKG/files/fs_ls 2>&1" ;;
    cat) FS_WANT="cat $FSD/$FSF > /data/data/$PKG/files/fs_cat 2>&1" ;;
  esac
  if vline_retry "$FS_WANT" 'ctrl c'; then
    sleep 3
    [ -z "$VR_NOTE" ] || FS_RETRY_CELL="$FS_RETRY_CELL $leg: $VR_NOTE."
  else
    FS_INPUT_OK=0; FS_INPUT_NOTE="$VR_NOTE"
    ctrl c  # discard the unsubmitted partial command before the revoke path uses this terminal
  fi
  printf '%s attempts=%s sent=%s\n' "$leg" "$VR_COUNT" "$FS_WANT" >> "$OUT/fs-read-input.txt"
  printf '  attempt sentence: %s\n' "${VR_NOTE:-<the first attempt delivered the line>}" >> "$OUT/fs-read-input.txt"
  [ ! -f "$OUT/tvterm.xml" ] || mv "$OUT/tvterm.xml" "$OUT/fs-read-$leg.xml"
  [ "$FS_INPUT_OK" = 1 ] || break
done
if [ "$FS_INPUT_OK" = 1 ]; then
  # The two captures ARE this row's evidence, so they are copied out here under stable names: the files under files/ are
  # emptied later in the run and the artifact kept nothing to diagnose a red with (gate 47810249365 named files/fs_ls and
  # files/fs_cat and both were empty). The message states the measured numbers and quotes what ls said, nothing else: the
  # old text asserted "both are 0" beside a cat that read the file.
  # THE CAPTURE'S STATUS DECIDES WHETHER THERE IS A READING; THE FILE'S CONTENTS DECIDE THE COUNT, ZERO INCLUDED. Both counts
  # came from `grep -c ... || true` over captures taken with `... > file 2>&1 || true`, so a capture that could not be taken
  # read as "found 0, expect 1" - a red accusing the app of not listing a file, from an instrument that never looked - and
  # `2>&1` put adb's error text INSIDE the capture the row then quotes as what ls said. An empty capture is NOT the same
  # thing: a grant that did not take effect makes `run-as cat` succeed and print nothing, and that must stay the red it is.
  # See count_read()'s --empty-is-zero: only adb failing, or grep failing to count, makes this row abstain.
  FSWHY=""
  if ! adb shell "run-as $PKG cat files/fs_ls" > "$OUT/fs_ls.txt" 2>/dev/null; then FSWHY="the ls capture could not be taken (adb exited non-zero)"; fi
  if ! adb shell "run-as $PKG cat files/fs_cat" > "$OUT/fs_cat.txt" 2>/dev/null; then FSWHY="${FSWHY:+$FSWHY; }the cat capture could not be taken (adb exited non-zero)"; fi
  if count_read --empty-is-zero "$OUT/fs_ls.txt" "$FSF"; then FSLS=$LC_N; else FSLS=0; FSWHY="${FSWHY:+$FSWHY; }the ls count could not be taken ($LC_WHY)"; fi
  if count_read --empty-is-zero "$OUT/fs_cat.txt" 'fsprobe-content'; then FSCAT=$LC_N; else FSCAT=0; FSWHY="${FSWHY:+$FSWHY; }the cat count could not be taken ($LC_WHY)"; fi
  # THE EXCERPT IS READ, AND ITS FAILURE IS THE CAPTURE'S FAILURE. `tr < file` with no status prints an empty excerpt
  # for a capture that is not there, which reads in the cell as "ls said nothing" - a claim about the screen made from a
  # file that was never read. The excerpt is taken only when the captures were, and the abstention below already carries
  # the reason when they were not.
  FSLSH=""
  [ -n "$FSWHY" ] || FSLSH=$(tr '\n' ' ' < "$OUT/fs_ls.txt" | cut -c1-120)
  if [ -n "$FSWHY" ]; then
    resn GAP-FS-READ "after all-files access is granted: ls in the project folder lists $FSF and cat reads its content" 0 "a read failed ($FSWHY), so whether the grant took effect was not measured; fs_ls.txt (the output of run-as cat files/fs_ls) fs_cat.txt (the output of run-as cat files/fs_cat)"
  else
  res GAP-FS-READ "after all-files access is granted: ls in the project folder lists $FSF (found $FSLS, expect 1) and cat reads its content (found $FSCAT, expect 1); ls said: '${FSLSH}'$FS_RETRY_CELL" $([ "${FSLS:-0}" = 1 ] && [ "${FSCAT:-0}" = 1 ] && echo 1 || echo 0) "fs_ls.txt fs_cat.txt; fs-read-input.txt; fs-read-ls.xml fs-read-cat.xml"
  fi
  # A ROW THAT NEEDED THE RETRY IS COUNTED, NOT HIDDEN: the summary prints the count even when it is zero, so a run whose
  # summary carries no number is a run from a script that could not count, not a run with no retries.
  [ -z "$FS_RETRY_CELL" ] || RETRY_PASS=$((RETRY_PASS+1))
else
  resn GAP-FS-READ "terminal input did not match on $VR_COUNT attempt(s); storage was not measured" 0 "$(vr_token_for_cell); $FS_INPUT_NOTE; fs-read-input.txt; fs-read-ls.xml fs-read-cat.xml when captured"
fi
# 3b BANNER-GRANTED: access granted and the folder open (READ above proves the folder is readable): the terminal shows no banner and no Allow link. Waits for the terminal header first so a missing node cannot pass by timing.
FSBH=0; for k in 1 2 3 4 5 6; do texts fsb >/dev/null; FSBH=$(dcnt "$OUT/fsb.xml" 'Terminal [0-9]/[0-9]'); [ "$FSBH" -ge 1 ] && break; sleep 1; done
FSBN=$(dcnt "$OUT/fsb.xml" 'Folders look empty\|read and write shared storage\|the terminal needs All files access (permission)\|Allow all files access')
FSBOK=$([ "$FSBH" -ge 1 ] && [ "$FSBN" = 0 ] && [ "$FSCAT" = 1 ] && echo 1 || echo 0)
FSBD="access granted, project folder open and readable (cat $FSCAT, expect 1): the terminal header is up ($FSBH, expect 1+) and no all-files banner or Allow link shows (nodes $FSBN, expect 0)"
# NO-CONTROL: green on the old APK 47361405797 too (it only showed the banner while access was missing), so it cannot tell old from new. Tallied MANUAL, never PASS; a failure is still FAIL.
if [ "$FS_INPUT_OK" != 1 ]; then
  resn GAP-FS-BANNER-GRANTED "$FSBD" 0 "its readable-folder precondition was not measured; see GAP-FS-READ"
else
  res GAP-FS-BANNER-GRANTED "$FSBD" "$FSBOK" "NO-CONTROL: green on the old APK as well; fsb.xml"
fi
# 5 REVOKE: take the grant away while the app is running: the shell loses access, and nothing crashes.
# THE CONTROL IS IN THE SAME TYPED LINE AS THE READ, SEMICOLON-JOINED, because a second typed line can be lost to the
# same focus loss that loses the first: a control on its own line cannot vouch for the line it is meant to guard. The
# echo writes inside the app's own files dir, which the revoke does not touch, so a line that ran leaves its token
# there whatever the sdcard read did.
# THE CONTROL IS A WITNESS, NOT A VERDICT TERM, and the reason is the delete three lines down: fs_cat2 is removed
# immediately before the typed line, so the shell's own redirection creates it and only that line can write it. A
# non-empty fs_cat2 is therefore proof that the line executed, and its content decides every world but the empty one.
# A control that could fail the row would have power only over the empty world, and there it would throw away a
# refused read whose echo was lost - a false NO-SIGNAL on a real measurement, worse than the defect this fixes.
# THREE WORLDS, THREE VERDICTS. GAP-FS-READ read 'fsprobe-content' out of this same file twenty lines up and nothing
# between there and here truncates it, so a cat that ran to completion cannot leave fs_cat2 empty: probe content means
# the revoke did not take (FAIL), an error message and no probe content means it did (PASS), and an empty file means
# the read produced nothing (NO-SIGNAL) - the control token then says whether the line ran at all, which is how a
# reader tells a lost keystroke from a cat that died before it wrote. Empty is not neutral: stderr is merged into the
# same file, so a permission failure that happened leaves a message there.
# THE DEVICE WC IS THE TERM AND THE TRANSPORT BYTES ARE NOT, ON PURPOSE. If wc fails while the transport read returned
# bytes, this row goes to NO-SIGNAL rather than judging on the smaller number: the alternative is to widen the term to
# "bytes arrived and no probe content" and accept a read whose device side is unverified. That is the safe direction
# and it is a choice, not an oversight - fs-cat2.read.txt carries both numbers side by side, so a reader can see that
# it happened and why the run was called unmeasured.
# A CRASH OR A DEAD PROCESS IS A FAIL, NOT AN UNMEASURED RUN. The row claims the app survives the revoke, so a run
# that cannot say whether the read was refused can still red the thing it did see - and it must, or a revoke that
# kills the process would land in the NO-SIGNAL branch and stop the gate with the wrong story.
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE deny; sleep 3
alive || adb shell am start -n $PKG/.MainActivity >/dev/null
sleep 3; hideime; adb shell "run-as $PKG rm -f files/fs_cat2 files/fs_ctl2" 2>/dev/null
# THE REVOKE RESTARTS THE APP, AND A FRESH PROCESS HAS NO SHELL UNTIL THE TERMINAL IS OPENED. Gate 49382005346's own
# numbers: fs-revoke-pid.txt 12179, while the two shells this run started are pids 8408 and 10376 ("term: shell started
# ok=true" twice, "term: preparing shell" twice). The line was typed into a process that had never started a shell, so
# the control token could not appear and the row went NO-SIGNAL without saying why. It says why now, and it types only
# into a pane that shows a prompt, the way GAP-TERM-BASIC does.
shell_assert rev-shell 3; FSRVSH=$?
FSRVNOTE=""
if [ "$FSRVSH" != 0 ]; then
  adb shell pidof $PKG > "$OUT/fs-revoke-pid.txt" 2>&1
  FSRVP=$(tr -d ' \r\n' < "$OUT/fs-revoke-pid.txt")
  case "$FSRVP" in
    '')       FSRVPT="no pid: the process was restarted or is gone" ;;
    *[!0-9]*) FSRVPT="pidof did not return a pid (see fs-revoke-pid.txt)" ;;
    *)        FSRVPT="pid $FSRVP" ;;
  esac
  shot gap-fs-revoke-noshell
  resn GAP-FS-REVOKE "the revoke was not measured: nothing was typed, because the terminal pane showed no shell prompt" 0 "${SHELL_TOKEN:-none}; cause: $SHELL_CAUSE; the terminal header read '$SHELL_HDR' and the pane node '$SHELL_PANE' in $SHELL_DUMP.xml; the app after the revoke is $FSRVPT, and a revoke can restart it - a process that has never opened the terminal has no shell to read with; $SHELL_DUMP.xml gap-fs-revoke-noshell.png fs-revoke-pid.txt"
  FSRVSKIP=1
else
  FSRVSKIP=0
  FSRVLINE="cat $FSD/$FSF > /data/data/$PKG/files/fs_cat2 2>&1; echo KREV-CTL > /data/data/$PKG/files/fs_ctl2"
  if vline_retry "$FSRVLINE" 'ctrl c'; then FSRVIN=1; [ -z "$VR_NOTE" ] || FSRVNOTE=" $VR_NOTE."; sleep 3
  else FSRVIN=0; FSRVNOTE=" $VR_NOTE"; sleep 1; fi
fi
if [ "$FSRVSKIP" = 0 ]; then
FSREVC=$(adb shell "run-as $PKG cat files/fs_cat2" 2>/dev/null); FSREVRC=$?
printf '%s' "$FSREVC" > "$OUT/fs-cat2.txt"
FSREVZ=$(adb shell "run-as $PKG wc -c files/fs_cat2" 2>/dev/null | awk 'NR==1{print $1}' | tr -dc '0-9')
printf 'read_exit=%s bytes=%s device_wc=%s\n' "$FSREVRC" "${#FSREVC}" "${FSREVZ:-none}" > "$OUT/fs-cat2.read.txt"
FSCTL=$(adb shell "run-as $PKG cat files/fs_ctl2" 2>/dev/null | tee "$OUT/fs-ctl2.txt" | grep -c KREV-CTL || true)
adb shell pidof $PKG > "$OUT/fs-revoke-pid.txt" 2>&1
FSPID=$(tr -d ' \r\n' < "$OUT/fs-revoke-pid.txt")
# NOTHING FROM THE DEVICE GOES INTO A CELL UNLESS IT IS A PID. An adb error line interpolated here would carry a pipe
# into a pipe-delimited row and shift every column for both readers, so anything that is not all digits is reported as
# unread and the raw line stays in fs-revoke-pid.txt where a reader can see what it was.
case "$FSPID" in
  '')       FSPIDT="no pid: the process was restarted or is gone" ;;
  *[!0-9]*) FSPIDT="pidof did not return a pid (see fs-revoke-pid.txt)" ;;
  *)        FSPIDT="same process, pid $FSPID" ;;
esac
FSA2=$(alive && echo 1 || echo 0)
FSREVH=$(printf '%s' "$FSREVC" | grep -c fsprobe-content || true)
FSREVS=$(printf '%s' "$FSREVC" | tr '\n|' '  ' | cut -c1-120)   # pipes stripped: this text goes into a pipe-delimited cell, and one pipe from the device would shift every column for both readers
FSREVD="grant revoked at runtime: fs-cat2 holds ${FSREVZ:-no} byte(s) (read exit $FSREVRC) and $FSREVH line(s) of the probe content (expect 0); it said '${FSREVS}' (a permission error is the expected reading); the same typed line left the control token $FSCTL time(s) (1 the line ran, 0 it never did); the app is alive afterwards ($FSA2, expect 1, $FSPIDT; the system may restart the process on revoke, a restart is not a failure, a crash dialog is)$FSRVNOTE"
# THE REVOKE ROW BELOW CAN LEGITIMATELY MEASURE NOTHING, AND THE GATE HAS TO BE ABLE TO SEE THAT. An empty fs-cat2
# with no control token after the revoke is not a reading of the revoke - run 48708627795 came back with device wc
# none and the control token 0 times, and the row refused rather than read it. The same gap is the entry's
# (tools/qa/gate_entry.json: rows.no_signal_ids GAP-FS-REVOKE, review_by 2026-12-18), and
# tools/qa/allowance_entry_check.py reds if the two files stop naming the same id or the same date. The aggregate
# counts this line as ALLOW; without it the gate reds on a NO-SIGNAL row that is already recorded and dated.
# no-signal allowed: GAP-FS-REVOKE token=control-token-missing - after the revoke the row reads fs-cat2 back, and when
# the ledger holds zero bytes and the control token arrived 0 times there is no reading of the revoke to take: the row
# says so and measures nothing. The token names THAT refusal, which is the one the renewal below is about and the one
# run 50623144088 spent - its own cell begins with this token, and the gate entry records it. The no-terminal-node
# refusal earlier in the row is a different cause and is not covered here. Until this line the token named the other
# branch: 0aedcb12 gave the empty-fs-cat2 branch its own cause and left the declaration's token pointing at the refusal
# this row does not reach in practice, which the entry then had no way to agree with.
# Allowance until 2027-01-07
# RENEWED 2026-12-17, review_by 2026-12-18 -> 2027-01-07, and not closed, because nothing this row can read tells a
# refusal from a command that never ran. TWO RUNS ABSTAINED, FOR TWO DIFFERENT REASONS, AND THIS RECORD USED TO GIVE ONE
# OF THEM FOR BOTH. Run 48708627795 abstained on the empty-fs-cat2 branch the token above names: device wc none, the
# ledger holding zero bytes in fs-cat2, and the control token arriving 0 times. Run 50028258994 abstained as NO-SIGNAL
# no-terminal-node, which never reached those reads at all: the terminal header and the pane node were both empty in
# rev-shell-3.xml and the app had restarted to pid 11945, so the command was typed into nothing and the file reads never
# ran. Both shapes mean "not measured" and the allowance covers both; neither run exercised the other's branch. Closing it needs a verified
# terminal readback, an execution marker captured independently of the line under test, and a pre-revoke successful read
# of the same file - none of which this harness has, and the work sits behind the ANR arm extraction. What changed since
# 2026-12-12 changed how the refusal is WORDED, not what is observed: 61687793 names why the row refused, 7d4f718e names
# the cause its token carries, 7f9797a0 gives the empty-fs-cat2 branch its own cause. The separate dated allowance to
# 2026-12-31 that this paragraph used to point at belonged to ACCEPT-STICKY-ROWS-TALL and has been deleted, not renewed:
# its cause was fixed, so it was covering a witness that now arrives.
FSREVE="fs-cat2.txt fs-cat2.read.txt fs-ctl2.txt fs-revoke-pid.txt"
if [ "$FSA2" = 0 ] || crashed "${ROWLOG:-}"; then
  res GAP-FS-REVOKE "the revoke did not leave the app alive: $FSREVD" 0 "$FSREVE"
elif [ "$FSRVIN" != 1 ]; then
  resn GAP-FS-REVOKE "the revoke was not measured: the typed line never reached the terminal" 0 "$(vr_token_for_cell); cause: input did not match, so the read was never issued$FSRVNOTE; fs-cat2.txt fs-cat2.read.txt fs-ctl2.txt fs-revoke-pid.txt"
elif [ "${FSREVH:-0}" -ge 1 ]; then
  res GAP-FS-REVOKE "$FSREVD" 0 "$FSREVE"
elif [ "${FSREVZ:-0}" -ge 1 ]; then
  res GAP-FS-REVOKE "$FSREVD" 1 "$FSREVE"
  # A revoke row that needed the retry is counted like the read row: the input path was flaky and the cell says so.
  [ -z "$FSRVNOTE" ] || RETRY_PASS=$((RETRY_PASS+1))
else
  resn GAP-FS-REVOKE "the revoke was not measured: fs-cat2 is empty, so this run says nothing about it; $FSREVD" 0 \
    "control-token-missing; fs-cat2 is empty (device wc ${FSREVZ:-none}, transport ${#FSREVC} bytes) and the control token arrived $FSCTL time(s); $FSREVE"
fi
fi   # end of the branch that types at all: FSRVSKIP=1 already wrote its NO-SIGNAL above
adb shell appops set $PKG MANAGE_EXTERNAL_STORAGE default >/dev/null 2>&1; adb shell rm -f $FSD/$FSF

echo "geo end: $(adb shell wm size | tr -d '\r' | tr '\n' ' ')" >> "$OUT/geo.txt"
restorewm
cat "$OUT/results.md"
P=$(grep -c '| PASS |' "$OUT/results.md"); M=$(grep -c '| MANUAL |' "$OUT/results.md"); F=$(grep -c '| FAIL |' "$OUT/results.md")
echo "gap_rows: $((P+M+F)) rows, $P PASS / $M MANUAL / $F FAIL, ${RETRY_PASS:-0} rows passed on retry" | tee -a "$OUT/results.md"
kill $LCPID 2>/dev/null
# THE RUN'S OWN REFUSALS COME FROM THE SHARED TAIL, AND THIS SCRIPT KEPT NONE OF THEM. It carried its own summary tail -
# a row count and `[ "$F" -eq 0 ]` - so a NO-SIGNAL row left the exit at 0 and the solo job went green over a run that
# measured nothing: the gate's aggregate could see the row and this job's colour could not. The tail is sourced in a
# subshell because it ends in `exit 0`. The FAIL exit this script also carried is gone: a FAIL row is a result the
# aggregate counts, the workflow's row gate reds the job on it, and a script that exits 1 on its own FAIL cannot serve a
# mutation leg - control_assert asks for a red row and reads the ledger, and a member that kills its job before the assert
# runs rules on nothing. One of seven scripts that carried their own FAIL test.
( . "$(cd "$(dirname "$0")" && pwd)/lib/exit_tail.inc.sh" ) || exit $?
exit 0
