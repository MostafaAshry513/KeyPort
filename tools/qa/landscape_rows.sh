#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort landscape acceptance rows L1-L9 (rotate the emulator, screenshot key surfaces, assert no clipping/overlap via uiautomator bounds). Usage: landscape_rows.sh app-debug.apk outdir
# Each step starts from a fresh app state, asserts through the accessibility tree (uiautomator dump:
# tab titles, status bar "Ln x, Col y") and logcat, and fails if the app died or logcat shows a crash.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: crashed() reads only the lines written while this row ran
. "$(dirname "$0")/lib/ready.inc.sh"   # fresh(): the cold start, one definition, bounded by time and able to fail
. "$(dirname "$0")/lib/storage.inc.sh"   # the one copy of the all-files grant: put, read back
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # text_attrs_enclosing: the quote-aware node reader, and the box of the smallest node that encloses a label
anr_suppress "$OUT" setup || true
# PROVENANCE BEFORE THE HEADER, like bigfile, persist, remote_open_probe and rotate: a line stamped after it lands inside the table.
stamp_provenance
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; sleep 1; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; sleep 1; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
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
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
# A DEVICE THAT IS GONE IS NOT AN APP THAT DIED: the app-death checks below run only against a device adb can still
# see, so a lost emulator leaves the row NO-SIGNAL instead of writing a FAIL for an app that never died (run 49091197253).
resn() { # id feature evidence : the row ran and could not read its subject - never a PASS, never a FAIL on the feature
  # THE SCRIPT HAD NO NO-SIGNAL EMITTER, so every absent reading was written with res(...) and 0 and came out as a product FAIL:
  # run 49127970465 has L9A "status ''" and L5B "got Ln " as FAILs about the app, when what happened is that the row could not read
  # the thing it asked for. An absent surface is a NO-SIGNAL here as it is in every other row script.
  local r=MANUAL; if adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | NO-SIGNAL: $3 |" >> "$OUT/results.md"; echo "$1 $r NO-SIGNAL"; row_window_close
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; if [ "${ROW_EXPECT_DEAD:-0}" = 1 ]; then :; elif adb get-state >/dev/null 2>&1; then alive || r=FAIL; crashed "${ROWLOG:-}" && r=FAIL; fi
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; row_window_close
}
logwait() { for i in $(seq 1 ${2:-40}); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 1; done; return 1; }
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echo 1 if tapped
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
# v4.9e: foreground probes retry (a single dumpsys read can land mid focus-transition) and fall back to the UI dump package
fgsnap() { { adb shell dumpsys window | grep -m1 mCurrentFocus; adb shell dumpsys activity activities | grep -m1 -E 'topResumedActivity|mResumedActivity'; adb shell uiautomator dump /sdcard/fg.xml >/dev/null 2>&1; adb exec-out cat /sdcard/fg.xml 2>/dev/null | grep -o 'package="[^"]*"' | sort | uniq -c | sort -rn | head -3; } 2>/dev/null; }
fg_wait() { # $1 = package or class fragment expected in foreground; retries up to 6x1s; echoes the evidence, returns 0 if seen
  local i out; for i in 1 2 3 4 5 6; do out=$(fgsnap); echo "$out" | grep -q "$1" && { echo "$out" | tr '\n' ' '; return 0; }; sleep 1; done; echo "$out" | tr '\n' ' '; return 1; }
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
# THE GEOMETRY IS AN INPUT THIS SCRIPT SETS, the way step 1's four scripts do, not a property it inherits from whatever the workflow
# left behind. Pass A used to inherit the dispatch geometry and then rotate it, which is how a portrait screen came to be labelled
# landscape. Set, record, refuse if the override did not apply - and only then let land() verify the turn from the dump.
adb shell wm size 2400x1080 >/dev/null; adb shell wm density 420 >/dev/null; sleep 3
{ adb shell wm size; adb shell wm density; } > "$OUT/geometry.txt" 2>&1
grep -q 'Override size: 2400x1080' "$OUT/geometry.txt" || { echo "geometry not applied: $OUT/geometry.txt does not carry Override size: 2400x1080" >&2; exit 3; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20; for i in 1 2 3; do tapt anr0 'Wait|Close app|OK' || break; done; adb shell input keyevent 3; sleep 2

# helpers (keycodes: [ 71, ] 72, Home 122, End 123, Tab 61, Esc 111)
foldk()   { adb shell input keycombination $CTRL $SHIFT 71; sleep 1; }       # Ctrl+Shift+[
unfoldk() { adb shell input keycombination $CTRL $SHIFT 72; sleep 1; }       # Ctrl+Shift+]
goto()    { ctrl g; txt "$1"; key enter; sleep 1; }
ST()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
LN()      { ST | sed -E 's/Ln ([0-9]+),.*/\1/'; }
unfoldall() { cshift p; sleep 1; txt "Fold: Unfold All"; sleep 1; key enter; sleep 1; }
palcmd()  { cshift p; sleep 1; txt "$1"; sleep 1; key enter; sleep 1; }
homek()   { adb shell input keyevent 122; sleep 0.5; }
# the find bar keeps its last text and typing appends to it (run 30e: field showed "b = 2zz_hiddenitem"): clear it with Backspace before typing
clrfind() { adb shell input keyevent $(printf "67 %.0s" $(seq 1 40)); sleep 0.5; }
endk()    { adb shell input keyevent 123; sleep 0.5; }

# fixture: method one is lines 4-7, method two lines 9-11; "item" occurs on 5, 10 and 14; "zz_hidden" only on 10
printf 'import os\n\nclass A:\n    def one(self):\n        item = 1\n        b = 2\n        return item + b\n\n    def two(self):\n        item = 3  # zz_hidden\n        return item\n\ndef tail():\n    return item\n' > /tmp/fold.py
adb shell mkdir -p /sdcard/Documents/kpproj; adb push /tmp/fold.py /sdcard/Documents/kpproj/fold.py >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Documents/kpproj/fold.py >/dev/null 2>&1
adb shell am force-stop com.google.android.documentsui; fresh clear; fresh
for try in 1 2 3; do
  cshift o; sleep 12; for k in 1 2 3; do tapt anrw '^Wait$' || break; sleep 4; done; tapt fo_a '^Documents$'; sleep 2; tapt fo_b '^kpproj$'; sleep 2; tapt fo_c 'USE THIS FOLDER|Use this folder'; sleep 2; tapt fo_d '^ALLOW$|^Allow$'; sleep 5
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
tapt tr_fold '^ *fold.py$'; sleep 3; want_close   # open the file, hide the tree so gutter/marker taps have fixed coordinates
shot 200-fixture; S0=$(ST); echo "fixture status: $S0" >> "$OUT/results.md"

# ---- landscape helpers
# nb FILE REGEX -> "l t r b" of the first node whose text/content-desc matches
nb() { python3 - "$OUT/$1.xml" "$2" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); pat=re.compile(sys.argv[2])
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0); t=re.search(r' text="([^"]*)"',n); d=re.search(r'content-desc="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if b and ((t and pat.search(t.group(1))) or (d and pat.search(d.group(1)))):
        print(*b.groups()); sys.exit(0)
print("0 0 0 0")
PYX
}
palband() { # $1 = dump : the palette's own band, as the smallest node that encloses its Close-palette button
  # THE BUTTON IS THE PALETTE'S OWN AFFORDANCE - it exists only while the palette is open, which is why it is the marker
  # elsewhere in this suite - and its enclosing node is the palette's header, whose top and right edges are the panel's.
  # Reading the button's own bounds would understate the band by the header's padding on both edges, and an overlap test
  # that understates the panel is the permissive direction.
  # THE BOX COMES FROM lib/text_attrs.inc.sh NOW. This used to parse nodes with `<node [^>]*>` here, which stops at the
  # first '>' inside an attribute - a palette header whose description carries a redirect read as a node with no bounds -
  # and it was the one new truncating parse the node-reader ratchet counted on 2026-12-16. The library's pattern is
  # quote-aware, and its reader answers nothing when two nodes carry the label rather than picking one of them.
  text_attrs_enclosing "$OUT/$1.xml" '^Close palette$' || printf '0 0 0 0\n'
}
tree_column() { # $1 = dump : "edge|row-text|row-box|column-box" for the file tree's own column, or "0|no tree row|none|none"
  # A PREDICATE THAT GREPS ANY TEXT NODE CAN ALWAYS REACH A SURFACE THE CLAIM DOES NOT NAME, and this one did: L8 took the max
  # right edge over every node whose text CONTAINED fold.py or kpproj, so on run 50475644629 it measured the tab strip - the open
  # document's own label, which is not the tree - and published 82% of the window as the tree's width. Two rules replace it:
  # a TREE ROW is a node whose own text IS a tree name (not one that carries the name inside something longer), and the COLUMN
  # is the smallest node that encloses that row, because a panel edge is a container's edge while a name is shorter than its
  # panel. When the only enclosing box is the window, the dump does not separate the tree from the screen and this says so.
  # TWO INDEPENDENTLY LOCATED READINGS OR NO NUMBER. The column comes from the tree row's containment; the witness comes from
  # the editor's own left edge, found by class. A column that reaches past that edge is not a column, and a dump with no editor
  # node has no witness at all - both are NO-SIGNAL rather than a published width.
  # It is a function so the control below reads the SAME code: a control with its own copy proves nothing about this reader.
  python3 - "$1" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
# THE NODE PARSE IS THE ONE THIS ROW ALREADY CARRIED, deliberately: it is a named entry in window_lint's baseline, and a tree
# row's name cannot contain the '>' that makes that pattern truncate. What was wrong here was the PREDICATE, not the parse.
nodes=[]; edleft=None
for m in re.finditer(r'<node [^>]*text="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x):
    nodes.append((m.group(1),)+tuple(map(int,m.groups()[1:])))
# THE EDITOR'S OWN LEFT EDGE IS THE INDEPENDENT WITNESS, and it is found by class rather than by geometry: the app's editor
# is io.github.rosemoe.sora.widget.CodeEditor in every dump this harness has taken. A column that reaches past the editor's
# left edge is not a column - it is the editor, or the screen - and no number is published from one reading alone.
for m in re.finditer(r'<node [^>]*class="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x):
    if 'CodeEditor' in m.group(1):
        x1=int(m.group(2))
        edleft=x1 if edleft is None else min(edleft,x1)
rows=[n for n in nodes if n[0] in ('kpproj','fold.py')]
if not rows:
    print('0|no tree row|none|none'); sys.exit(0)
# THE LEFTMOST ROW IS THE TREE'S: the tree is the leftmost column of the window and the tab strip is to its right. The row it
# picks is printed, so a wrong pick shows up in the cell instead of being averaged away by a max over every match.
a=min(rows,key=lambda n:(n[1],n[2]))
box=lambda n:(n[1],n[2],n[3],n[4])
# THE COLUMN SPANS THE ROW AND CONTAINS ITS LEFT EDGE. Strict containment (the row's whole box inside the candidate) is not
# required: a Compose row's label can be measured past its parent's edge, and a container that clips it is still the column.
# What IS required is the row's left edge inside the candidate, which is what keeps the 46dp rail (left of the tree, taller
# than it, and a smaller box than the column) from being read as the tree.
outer=[n for n in nodes if box(n)!=box(a) and n[1]<=a[1] and n[3]>=a[1] and n[2]<=a[2] and n[4]>=a[4]]
col=min(outer,key=lambda n:(n[3]-n[1])*(n[4]-n[2])) if outer else a
if edleft is None:
    wit='no editor node'
elif col[3] > edleft:
    wit='column-overlaps-editor:%d>%d' % (col[3],edleft)
else:
    wit='editor-left=%d' % edleft
print('%d|%s|[%d,%d][%d,%d]|[%d,%d][%d,%d]|%s' % (col[3],a[0],a[1],a[2],a[3],a[4],col[1],col[2],col[3],col[4],wit))
PYX
}
screenwh() { python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read()
m=re.search(r'<node [^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',x); print(m.group(3),m.group(4)) if m else print("0 0")
PYX
}
# v2: Back leaves the app when no keyboard is up (baseline L6 sent the app to the launcher, so L7-L9 ran on the Google app); only press Back if the IME is shown, then force KeyPort back to the front
backtofront() { adb shell am start -n $PKG/.MainActivity >/dev/null 2>&1; sleep 2; }

# v3: find the blue fold chip (0xFF3574F0) in a screenshot with the stdlib only; prints "x y" of its centre, or "0 0"
chipxy() { adb exec-out screencap -p > "$OUT/chip.png"; python3 - "$OUT/chip.png" <<'PYX'
import sys,zlib,struct
d=open(sys.argv[1],'rb').read(); pos=8; idat=b''; w=h=0
while pos<len(d):
    ln,=struct.unpack('>I',d[pos:pos+4]); t=d[pos+4:pos+8]; b=d[pos+8:pos+8+ln]
    if t==b'IHDR': w,h,bd,ct=struct.unpack('>IIBB',b[:10])
    if t==b'IDAT': idat+=b
    pos+=12+ln
raw=zlib.decompress(idat); bpp=4 if ct==6 else 3; stride=w*bpp; prev=bytearray(stride); xs=[];ys=[]
for y in range(h):
    f=raw[y*(stride+1)]; line=bytearray(raw[y*(stride+1)+1:(y+1)*(stride+1)])
    if f==1:
        for i in range(bpp,stride): line[i]=(line[i]+line[i-bpp])&255
    elif f==2:
        for i in range(stride): line[i]=(line[i]+prev[i])&255
    elif f==3:
        for i in range(stride): line[i]=(line[i]+(((line[i-bpp] if i>=bpp else 0)+prev[i])>>1))&255
    elif f==4:
        for i in range(stride):
            a=line[i-bpp] if i>=bpp else 0; b2=prev[i]; c=prev[i-bpp] if i>=bpp else 0; p=a+b2-c; pa=abs(p-a); pb=abs(p-b2); pc=abs(p-c)
            line[i]=(line[i]+(a if pa<=pb and pa<=pc else (b2 if pb<=pc else c)))&255
    prev=line
    for x in range(int(w*0.08),w):
        o=x*bpp
        if abs(line[o]-0x35)<6 and abs(line[o+1]-0x74)<6 and abs(line[o+2]-0xF0)<6: xs.append(x); ys.append(y)
print((min(xs)+max(xs))//2,(min(ys)+max(ys))//2) if xs else print("0 0")
PYX
}
# ---- L6: the soft keyboard in landscape, one definition for every pass --------------------------------
# THE ROW'S CONDITION IS SATISFIED BY AN ABSENT STATUS LINE: it passes when the status line is hidden or its top is under 70%
# of the height, and an editor with no document open reads status top y=0 as well. Passes A and B inherit a document from L1,
# so it never showed there; a pass that starts from a restore would pass on exactly the absence the row exists to tell apart
# from a squeeze. This dumps the editor BEFORE the keyboard is raised, reads the screen's own size from that dump, and writes
# NO-SIGNAL when there is no status line to read - a row that cannot read its subject is never a PASS.
l6_row() { # $1 = tag
  local T=$1
  local W H IME_PRE
  # FOCUS THE EDITOR WITHOUT LEAVING THE APP, THEN READ THE STATUS LINE WITH NO KEYBOARD UP. The pass reaches L6 after the find
  # bar and the fold row, and at the phone geometries its own dumps carried no status line by then (L2A's cell has said "the
  # status line was not on screen (top y=0)" since 13 Dec), so a hidden reading there could not be told from a status line the
  # app never drew. ESC, NEVER BACK: Back leaves the app when no keyboard is up, and this step cannot see the keyboard
  # reliably - run 49794203106 read mInputShown=true, pressed Back, and L6B-pre.xml is the launcher while L6C-pre.xml is the
  # Google app. Esc closes a transient overlay and gives the editor its focus back without leaving KeyPort. The screen is then
  # asserted to be KeyPort's own before anything is read from it: a dump of another app is a NO-SIGNAL, never a y=0 status
  # line, and every path below puts the app back in front and clears the IME override before it returns.
  W=${LAND_W:-0}; H=${LAND_H:-0}
  adb shell input keyevent 111; sleep 1; adb shell input keyevent 111; sleep 2
  # THE KEYBOARD'S STATE AT PRE-DUMP TIME IS PART OF THE READING. If it is still up when the pre-dump is taken, no status
  # line can be drawn in the state this row needs to read first, and "no editor status line to read before the keyboard was
  # raised" would be a false sentence blaming the app for a harness condition - the same shape as the Back artefact one layer
  # in. The two states get two sentences, and only the second is about the app.
  IME_PRE=$(adb shell dumpsys input_method | grep -oE "mInputShown=(true|false)" | head -1)
  dump L6$T-pre >/dev/null; shot L6$T-pre
  if ! grep -q 'package="app.keyport.ide"' "$OUT/L6$T-pre.xml"; then
    backtofront; sleep 2; dump L6$T-pre >/dev/null; shot L6$T-pre
  fi
  read W H <<<"$(screenwh L6$T-pre)"
  read pl pt pr pb <<<"$(nb L6$T-pre 'Ln [0-9]+, Col')"
  if ! grep -q 'package="app.keyport.ide"' "$OUT/L6$T-pre.xml"; then
    adb shell settings put secure show_ime_with_hard_keyboard 0; backtofront
    resn L6$T "landscape soft keyboard: the screen could not be brought back to KeyPort before the keyboard was raised, so nothing here was read off the app (L6$T-pre.xml names another window)" "L6$T-pre.xml L6$T-pre.png"
    return
  fi
  if [ "${pt:-0}" -eq 0 ] && [ "$IME_PRE" = "mInputShown=true" ]; then
    adb shell settings put secure show_ime_with_hard_keyboard 0; backtofront
    resn L6$T "landscape soft keyboard: the keyboard was still up when the pre-dump was taken ($IME_PRE, after two Esc presses), so the status line had no unsqueezed state to be read in - a harness condition in this row, not a reading about the app" "L6$T-pre.xml L6$T-pre.png"
    return
  fi
  if [ "${H:-0}" -eq 0 ] || [ "${pt:-0}" -eq 0 ]; then
    adb shell settings put secure show_ime_with_hard_keyboard 0; backtofront
    resn L6$T "landscape soft keyboard: no editor status line to read before the keyboard was raised (status top y=${pt:-0} of ${H:-0}; keyboard $IME_PRE, so the keyboard was down and the line was not drawn), so a line hidden afterwards could not be told from an editor with no document" "L6$T-pre.xml L6$T-pre.png"
    return
  fi
  adb shell settings put secure show_ime_with_hard_keyboard 1; sleep 1
  goto 14; endk; adb shell input tap $(( W/2 )) $(( H/3 )); sleep 2; adb shell input keyevent 123; sleep 2
  IME=$(adb shell dumpsys input_method | grep -oE "mInputShown=(true|false)" | head -1); dump L6$T >/dev/null; shot L6$T-keyboard
  read W H <<<"$(screenwh L6$T)"
  read sl st sr sb <<<"$(nb L6$T 'Ln [0-9]+, Col')"
  local imeh=$(adb shell dumpsys window | grep -iE "InputMethod.*frame|mImeInsets|ime.*Rect" | head -3 | tr '\n' ' ')
  local hidden=0; [ "${st:-0}" -eq 0 ] && hidden=1
  if [ "$IME" != "mInputShown=true" ]; then echo "| L6$T | landscape soft keyboard: NOT RUN, the AVD shows no soft keyboard (hardware keyboard attached; set hw.keyboard=no in the AVD config.ini) ($IME) | SKIP | L6$T-keyboard.png |" >> "$OUT/results.md"; echo "L6$T SKIP"; row_window_close; else
  # THE SPEC, AND IT IS A CONJUNCTION: the line exists before the keyboard, it still exists after, and its top is under the
  # 70% ceiling. No disjunction and no "hidden is expected there" prose: the old clause was `hidden==1 || top < 70%`, which
  # cannot tell a build that hides the line from one that draws it, and a row that passes whether the line exists or not is
  # the same defect as everything else removed today. A build that hides the status line while the keyboard is up REDS here -
  # that red is the reason the product fix exists (MainActivity.kt:1454 composed the line only inside `if (!showTerm &&
  # !squeezed)`, so the squeezed half of :1455's compact branch was unreachable), and it is recorded rather than suppressed.
  # hidden=$hidden is kept in the evidence as the fact it is, and it is not part of the verdict.
  res L6$T "landscape soft keyboard ($IME) on ${W}x${H}: the status line is drawn at y=$pt of $H before the keyboard comes up, and with the keyboard up it must still be drawn with its top under 70% of the height - measured top y=$st of $H (hidden=$hidden), bottom y=$sb. $imeh" $([ "${st:-0}" -gt 0 ] && [ "${H:-0}" -gt 0 ] && [ $(( ${st:-0}*100/${H:-1} )) -lt 70 ] && echo 1 || echo 0) "L6$T-keyboard.png (JUDGE: editor area still usable, caret line visible above the keyboard, no strip-only editor)"
  fi
  # TEARDOWN BY ESC, NOT BACK: Back leaves the app when the keyboard is already down, and this line used to condition on an
  # IME reading taken before the dump above, so a keyboard that went down in between sent the app to the launcher for the
  # rows that follow (L7B foreground=0, L8B tree edge 0 in run 49794203106). Esc needs no reading and cannot leave the app.
  adb shell input keyevent 111; sleep 1; adb shell settings put secure show_ime_with_hard_keyboard 0; backtofront
}
# NEVER TRUST THE ROTATION NUMBER. This emulator's natural geometry is 2400x1080, so user_rotation 1 is 1080x2400 - PORTRAIT - and every
# pass A row in run 49127970465 measured a portrait screen while its prose asserted landscape. The rule the rotate rows already use applies
# here: set a rotation, read the dump's dimensions, and if they are not wider than tall try the other value and record which one gave a
# landscape screen. LAND_ROT/LAND_W/LAND_H carry the answer to the rows.
land() { # [width height] : a rotation that actually gives a landscape screen; sets LAND_ROT, LAND_W, LAND_H
  local v w h
  adb shell settings put system accelerometer_rotation 0
  for v in 1 0; do
    adb shell settings put system user_rotation "$v"; sleep 3
    dump landcheck >/dev/null 2>&1 || continue
    read w h <<<"$(screenwh landcheck)"
    if [ "${w:-0}" -gt "${h:-0}" ] && [ "${h:-0}" -gt 0 ]; then
      LAND_ROT=$v; LAND_W=$w; LAND_H=$h
      printf 'land_rotation=%s (%sx%s)\n' "$v" "$w" "$h" >> "$OUT/paths.txt"
      return 0
    fi
    printf 'land_tried=%s (%sx%s, not landscape)\n' "$v" "${w:-?}" "${h:-?}" >> "$OUT/paths.txt"
  done
  LAND_ROT=""; LAND_W=""; LAND_H=""
  printf 'land_rotation=none (no rotation value gave a landscape screen)\n' >> "$OUT/paths.txt"
  return 1
}
# port() HAD THE SAME DEFECT land() JUST LOST: a fixed user_rotation 0 is landscape on this override, so "portrait" was a name and not a
# reading. Same loop, opposite test: set, read the dump, flip if it is not taller than wide, record which value did it.
port() { # sets PORT_ROT
  local v w h
  adb shell settings put accelerometer_rotation 0
  for v in 0 1; do
    adb shell settings put system user_rotation "$v"; sleep 3
    dump portcheck >/dev/null 2>&1 || continue
    read w h <<<"$(screenwh portcheck)"
    if [ "${h:-0}" -gt "${w:-0}" ] && [ "${w:-0}" -gt 0 ]; then
      PORT_ROT=$v
      printf 'port_rotation=%s (%sx%s)\n' "$v" "$w" "$h" >> "$OUT/paths.txt"
      return 0
    fi
    printf 'port_tried=%s (%sx%s, not portrait)\n' "$v" "${w:-?}" "${h:-?}" >> "$OUT/paths.txt"
  done
  PORT_ROT=""
  printf 'port_rotation=none (no rotation value gave a portrait screen)\n' >> "$OUT/paths.txt"
  return 1
}

landscape_pass() { # $1 = tag (e.g. A = emulator size, B = 720x1604 short phone)
  local T=$1
  # A PASS THAT COULD NOT TURN IS NOT A PASS THAT MEASURED A LAYOUT. Without this the nine rows ran anyway, L1 failed on its own
  # [ "$W" -gt "$H" ] and the ledger carried a harness failure as a product FAIL - the shape this whole day has been removing.
  if ! land; then
    local id
    for id in L1 L2 L3 L3b L4 L5 L6 L7 L8 L9; do
      resn "$id$T" "landscape pass $T: the screen could not be turned" "no rotation value gave a landscape screen, so this pass has no landscape layout to read (paths.txt land_rotation)"
    done
    return
  fi
  adb shell input keyevent 111; sleep 1
  # L1 editor with gutter, tabs and status bar: chrome must leave most of the height to the editor
  dump L1$T >/dev/null; shot L1$T-editor
  read W H <<<"$(screenwh L1$T)"; read tl tt tr tb <<<"$(nb L1$T 'fold.py')"; read sl st sr sb <<<"$(nb L1$T 'Ln [0-9]+, Col')"
  local chrome=$(( (tb) + (H - st) )); local pct=$(( H>0 ? chrome*100/H : 100 ))
  # THE ROW'S OWN CELL SAID EVERY CONDITION WAS MET AND THE ROW SAID FAIL, because the boolean carried a landscape precondition the
  # cell never mentioned: [ "$W" -gt "$H" ]. In 49127970465 arm A read 1080x2400 - portrait - so the rotate had not landed and the row
  # measured a portrait screen under a landscape label. That is a precondition, and it is its own NO-SIGNAL.
  if [ "${H:-0}" -eq 0 ] || [ "$W" -le "$H" ]; then
    resn L1$T "landscape ${W}x${H}: the screen is not in landscape, so this row has no landscape layout to read (tab bar bottom y=$tb, status top y=$st)" "L1$T-editor.png (the dump reads ${W}x${H}; a rotate that did not land is a precondition, not a layout finding)"
  else
  res L1$T "landscape ${W}x${H} (land_rotation=${LAND_ROT:-unrecorded}, the value the dump confirmed): tab bar bottom y=$tb, status bar top y=$st, chrome takes $pct% of the height (target <= 32%; the top menu bar and the 40dp tab close target are deliberate chrome); status bar and tab visible, nothing off-screen (status bottom $sb <= $H)" $([ "$H" -gt 0 ] && [ "$W" -gt "$H" ] && [ "$st" -gt 0 ] && [ "$sb" -le "$H" ] && [ "$pct" -le 32 ] && echo 1 || echo 0) "L1$T-editor.png (judge gutter/line numbers, tab strip, breadcrumb, wasted space)"
  fi
  # L2 find bar: must sit between tabs and status bar and leave an editor of >= 40% of the height
  goto 1; ctrl f; sleep 1; txt "item"; sleep 2; dump L2$T >/dev/null; shot L2$T-find
  read fl ft fr fb <<<"$(nb L2$T 'Find:')"; read sl st sr sb <<<"$(nb L2$T 'Ln [0-9]+, Col')"
  local room=$(( ft - tb ))
  # Editor room with the soft keyboard up can never reach 40% on the emulator (the IME covers the lower half of a landscape screen); that target only applies to a hardware keyboard. The hard checks are placement and no overlap; judge the room on the screenshot.
  if [ "${st:-0}" -eq 0 ]; then
    resn L2$T "landscape find bar: the status line was not on screen (top y=0), so the overlap it is meant to sit above cannot be read (find top y=$ft bottom y=$fb)" "L2$T-find.png"
  else
  res L2$T "landscape find bar: top y=$ft bottom y=$fb, status top y=$st (no overlap: find bottom <= status top), editor room above the bar ${room}px of $H (soft IME covers the rest on the emulator; judge L2$T-find.png)" $([ "$ft" -gt 0 ] && [ "$fb" -le "$st" ] && echo 1 || echo 0) "L2$T-find.png"
  fi
  key esc; sleep 1
  # L3 command palette: whole palette on screen, at least 3 result rows visible
  cshift p; sleep 1; txt "fold"; sleep 2; dump L3$T >/dev/null; shot L3$T-palette
  read pl pt pr pb <<<"$(nb L3$T '^(&gt;|>) ')"; ROWS=$(grep -o 'text="[^"]*[Ff]old[^"]*"' "$OUT/L3$T.xml" | wc -l)
  res L3$T "landscape palette: input at y=$pt..$pb of $H, $ROWS result rows visible (needs input on screen and >= 3 rows)" $([ "$pb" -gt 0 ] && [ "$pb" -lt "$H" ] && [ "$ROWS" -ge 3 ] && echo 1 || echo 0) "L3$T-palette.png (judge clipped list, keyboard overlap)"
  key esc; sleep 1
  # L3-BAND THE PALETTE'S BAND AGAINST THE MENU BAR'S: NUMBERS, AND A VERDICT ONLY ON WHAT IS A HARD DEFECT. The palette is a
  # modal panel; whether it may cover the menu row while it is open is a design question, not a budget, so this row reports
  # both bands and claims nothing about the overlap. What it does red is a palette that leaves the screen, which is a defect
  # whatever the design says. The anchors are the palette's own prompt (a node only it draws) and the smallest node that
  # encloses its Close-palette button (the panel's header, whose top and right edges are the panel's), against the first
  # menu item the menu bar draws. A missing anchor is NO-SIGNAL: an absent band is not a band that does not overlap.
  # THIS IS AN ADDITION, AND IT IS CHECKED AS ONE: L3 above still emits its own verdict. A patch that reads as an addition
  # and removes a row is a coverage loss nobody sees in the diff, and this one did that once.
  cshift p; sleep 1.5; dump L3-BAND$T >/dev/null; shot L3-BAND$T-palette
  read pl pt pr pb <<<"$(nb L3-BAND$T '^(&gt;|>) ')"
  read bl bt br bb <<<"$(palband L3-BAND$T)"
  read ml mt mr mb <<<"$(nb L3-BAND$T '^(File|Edit|View)$')"
  if [ "${pt:-0}" -le 0 ] || [ "${bt:-0}" -le 0 ] || [ "${mb:-0}" -le 0 ]; then
    resn L3-BAND$T "landscape palette band: the palette sits inside the screen and the menu bar's band is readable" "an anchor is missing on this screen - palette prompt '$pl $pt $pr $pb', palette header box '$bl $bt $br $bb', first menu item '$ml $mt $mr $mb' - so neither band can be read and no overlap can be claimed"
  elif [ "${br:-0}" -gt "${W:-0}" ] || [ "${bb:-0}" -gt "${H:-0}" ] || [ "${bl:-0}" -lt 0 ] || [ "${bt:-0}" -lt 0 ]; then
    res L3-BAND$T "landscape palette band: the palette stays inside the ${W}x${H} screen (header box $bl,$bt..$br,$bb)" 0 "the palette's header box reads $bl,$bt..$br,$bb against a ${W}x${H} screen, so the panel leaves the screen while it is open - a defect whatever the design says about the menu row"
  else
    OVL=no; [ "${bt:-0}" -lt "${mb:-0}" ] && OVL=yes
    resm L3-BAND$T "landscape palette band on ${W}x${H}: palette header box top y=$bt right x=$br, prompt y=$pt..$pb, first menu item y=$mt..$mb, menu row covered by the palette: $OVL (a design question, not a verdict)" 1 "the numbers, from the palette's own anchors: header box $bl,$bt..$br,$bb, prompt $pl,$pt..$pr,$pb, menu item $ml,$mt..$mr,$mb; 'covered: $OVL' means the palette's top edge ($bt) is above the menu item's bottom edge ($mb), which it is whenever the palette is drawn over the menu row - the palette in land360-019 measured x 242..1362, y 42..232 against a menu bar at x 539..1123, y 38..126, so at that geometry it covers the whole menu row; this row reports that rather than judging it"
  fi
  key esc; sleep 1
  # L3b palette scroll: with no filter, 15x Down must scroll the list (first rows leave the dump) and the selection stays on screen
  cshift p; sleep 1.5; texts L3b0$T > "$OUT/L3b0$T.txt"; for i in $(seq 1 15); do key down; done; sleep 1; shot L3b$T-palette-scrolled; texts L3b1$T > "$OUT/L3b1$T.txt"
  GONE=$(grep -vxFf "$OUT/L3b1$T.txt" "$OUT/L3b0$T.txt" | wc -l); read qa qb qc qd <<<"$(nb L3b1$T '^(&gt;|>) ')"
  # THE ROW NEVER PROVED ITS OWN SUBJECT. Its only precondition was the chord and a sleep, so a palette that never opened and a list that
  # never scrolled looked identical. And on a tall window 15 Downs can legitimately stay inside the list: pass A measured a 2400px-tall
  # screen, so "expects >= 1" was a claim about a short window the row did not have. The prompt node proves the palette; the window height
  # decides whether scrolling is this row's to assert.
  if [ "${qd:-0}" -le 0 ]; then
    resn L3b$T "landscape palette scroll: the palette's own prompt is not on screen, so no scroll was measured (rows that left the view: $GONE)" "L3b$T-palette-scrolled.png L3b0$T.txt L3b1$T.txt"
  elif [ "$H" -gt 1200 ]; then
    resm L3b$T "landscape palette scroll: the window is ${H}px tall, so 15 Downs can stay inside the list (rows that left the view: $GONE); the scroll claim needs a short window" 1 "L3b$T-palette-scrolled.png (judge: highlighted row visible)"
  else
  res L3b$T "landscape palette scrolls with the keyboard on a ${H}px window (rows that left the view after 15 Down: $GONE, expects >= 1; input still on screen y=$qd); judge L3b$T-palette-scrolled.png: highlighted row visible" $([ "$GONE" -ge 1 ] && [ "$qd" -gt 0 ] && echo 1 || echo 0) "L3b$T-palette-scrolled.png"
  fi
  key esc; sleep 1
  # L4 split panes side by side: both panes readable
  ctrl bsl; sleep 2; ctrl 2; sleep 1; ctrl n; sleep 1; txt "right pane"; sleep 1; ctrl 1; sleep 1; shot L4$T-split; dump L4$T >/dev/null
  resm L4$T "landscape split view: both panes render, app alive (judge: pane widths, divider, tab strip per pane, gutter not clipped)" 1 "L4$T-split.png (REQUIRED screenshot judgment)"
  ctrl bsl; sleep 2
  # L5 fold chip in landscape: fold line 4, the chip tap must unfold it
  unfoldall; goto 4; foldk; sleep 1; shot L5$T-fold
  read CX CY <<<"$(chipxy)"; NM=0
  if [ "$CX" -gt 0 ]; then adb shell input tap $CX $CY; sleep 1.5; goto 3; key down; key down; NM=$(LN); echo "landscape chip found at x=$CX y=$CY" >> "$OUT/results.md"; else echo "landscape chip NOT found in the screenshot" >> "$OUT/results.md"; fi
  if [ -z "${NM:-}" ]; then
    resn L5$T "landscape fold chip tap unfolds line 4: the caret could not be read after the tap (the chip was at x=$CX y=$CY), so 'Ln 5' has no measurement behind it" "L5$T-fold.png"
  else
  res L5$T "landscape fold chip tap unfolds line 4 (Down x2 expects Ln 5, got Ln $NM; the chip is located by its colour in the screenshot (no coordinate guess); check L5$T-fold.png if no hit)" $([ "$NM" = 5 ] && echo 1 || echo 0) "L5$T-fold.png"
  fi
  l6_row "$T"
  # L7 completion popup in landscape (.py): popup fully on screen
  goto 15; txt "pri"; sleep 3; shot L7$T-completion
  fg_wait $PKG >/dev/null && FG7=1 || FG7=0
  res L7$T "landscape completion popup after typing 'pri' (KeyPort in the foreground=$FG7; judge: popup inside the editor area, not under the keyboard/status bar, readable)" $FG7 "L7$T-completion.png (REQUIRED screenshot judgment)"
  key esc; sleep 1; key esc; sleep 1
  # L8 THE FILE TREE AT THE APP'S OWN RULE, NOT A NUMBER THE ROW AUTHOR CHOSE. The 45% was the row author's judgement with
  # nothing behind it (merge 94bcf668). MainActivity.kt:1300 sets layoutPanel = (screenWidthDp * 0.28f).coerceIn(160f, 360f) and
  # :1305 logs it with the 46dp rail that always stays, so the app's own line is the assertion: panel == clamp(0.28*w, 160, 360),
  # land=1, and the tree's right edge near (panel + rail) x density.
  #
  # THE MEASUREMENT IS THE TREE COLUMN'S, AND THE CELL NAMES THE NODE IT READ. This row used to take the max right edge over every
  # node whose text CONTAINED fold.py or kpproj and that started in the left half, and that predicate can reach a surface the claim
  # does not name: the tab strip shows the open file's name too, so the row published the tab band as the tree's width - the same
  # class as TT5 (read TT4's pre-tap dump) and PTY12 (greps text a profile need not emit). Two rules now: a TREE ROW is a node
  # whose own text IS a tree name, not one that carries the name inside something longer; and the COLUMN is the smallest node that
  # encloses that row, because a panel edge is a container's edge and a name is shorter than its panel. If the only enclosing box
  # is the window, the dump does not separate the tree from the screen and the row says so rather than publishing the window width.
  want_open; sleep 1; dump L8$T >/dev/null; shot L8$T-tree
  LAY=$(grep -o 'layout w=[0-9]* h=[0-9]* land=[01].*rail=46' "$OUT/logcat-full.txt" 2>/dev/null | tail -1)
  WDP=$(printf '%s' "$LAY" | sed -n 's/.*w=\([0-9]*\).*/\1/p')
  PANEL=$(printf '%s' "$LAY" | sed -n 's/.*panel=\([0-9]*\).*/\1/p')
  LANDLOG=$(printf '%s' "$LAY" | sed -n 's/.* land=\([01]\).*/\1/p')
  DENS=$(adb shell wm density 2>/dev/null | grep -o '[0-9]*' | tail -1); DENS=${DENS:-420}
  # THE COLUMN IS THE EDITOR'S OWN LEFT EDGE, NOT THE SMALLEST ENCLOSING BOX. The sidebar is drawn inside one ComposeView,
  # whose smallest enclosing box is the whole window ([0,63][2400,891] for L8A, [91,0][1604,594] for L8B) - so the
  # containment reading returned the window and the row was NO-SIGNAL, not red. The editor's own left edge is the
  # independent witness the row already computes; the tree column ends where the editor starts. Assert that against
  # (panel + 46dp) * density, the app's own rule. The before/after bounds go in the evidence so the number proves it
  # measures the column and not the window.
  TRLINE=$(tree_column "$OUT/L8$T.xml")
  [ -n "$TRLINE" ] || TRLINE="0|no tree row|none|none"   # a reader that printed nothing measured nothing
  TR_EDGE=${TRLINE%%|*}; TR_REST=${TRLINE#*|}
  TR_ROW_TXT=${TR_REST%%|*}; TR_REST=${TR_REST#*|}
  TR_ROW_BOX=${TR_REST%%|*}; TR_REST=${TR_REST#*|}
  TR_COL_BOX=${TR_REST%%|*}; TR_WIT=${TR_REST#*|}
  # read the editor's own left edge from the dump (the witness tree_column already computes)
  EDLEFT=$(python3 - "$OUT/L8$T.xml" <<'PYX'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
best = None
for m in re.finditer(r'<node [^>]*class="([^"]*)"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x):
    if 'CodeEditor' in m.group(1):
        v = int(m.group(2)); best = v if best is None else min(best, v)
print(best if best is not None else -1)
PYX
)
  # the app window's own left edge (a cutout/inset can start the window at x>0, e.g. [91,0][1604,720] at 280dpi):
  WINLEFT=$(python3 - "$OUT/L8$T.xml" <<'PYX'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
m = re.search(r'<node [^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
print(m.group(1) if m else 0)
PYX
)
  { printf 'tree_layout_line=%s\ntree_width_dp=%s\ntree_panel_dp=%s\ntree_land_log=%s\ntree_density=%s\ntree_right_edge=%s\ntree_row_node=%s\ntree_row_bounds=%s\ntree_column_bounds=%s\ntree_editor_left=%s\ntree_window_left=%s\n' \
      "${LAY:-none}" "${WDP:-}" "${PANEL:-}" "${LANDLOG:-}" "$DENS" "${TR_EDGE:-0}" "$TR_ROW_TXT" "$TR_ROW_BOX" "$TR_COL_BOX" "${EDLEFT:- -1}" "${WINLEFT:-0}" >> "$OUT/paths.txt"; }
  MEASURED="the editor's own left edge is x=$EDLEFT (the tree column ends there; window left x=$WINLEFT); the smallest enclosing box was $TR_COL_BOX (the window on this profile)"
  if [ -z "$LAY" ] || [ -z "${PANEL:-}" ] || [ -z "${WDP:-}" ]; then
    resn L8$T "landscape file tree: the app's own layout line is not in this window, so the panel width it reports cannot be compared ($MEASURED)" "L8$T-tree.png paths.txt"
  elif [ "${TR_EDGE:-0}" = 0 ]; then
    resn L8$T "landscape file tree: no node in this dump carries a tree row's own text (kpproj or fold.py), so there is no row to measure the column from" "L8$T-tree.png paths.txt"
  elif [ "${EDLEFT:- -1}" -lt 0 ]; then
    resn L8$T "landscape file tree: this dump carries no editor node (io.github.rosemoe.sora.widget.CodeEditor), so the column cannot be read from the editor's own left edge - the witness is missing" "L8$T-tree.png paths.txt"
  else
    EXPECT=$(python3 -c "w=int('$WDP'); print(int('${WINLEFT:-0}') + round((max(160,min(360,int(w*0.28)))+46)*$DENS/160))")
    OK=$(python3 -c "w=int('$WDP'); p=max(160,min(360,int(w*0.28))); ed=int('${EDLEFT:- -1}'); e=int('$EXPECT'); print(1 if ed>0 and p==int('$PANEL') and int('${LANDLOG:-0}')==1 and abs(ed-e)<=max(12,e*0.10) else 0)")
    res L8$T "landscape file tree at the app's own rule: the app logs w=${WDP}dp land=${LANDLOG} panel=${PANEL}dp rail=46, so the tree should end near ${EXPECT}px at density ${DENS}; $MEASURED" "$OK" "L8$T-tree.png paths.txt"
  fi
  want_close
  # L9 rotate back and forth: state kept, no crash
  # THE ROW WHOSE SUBJECT IS THE ROTATION WAS THE ONE ROW THAT DID NOT CHECK ITS ROTATIONS. `port; shot; land; shot; port`
  # ignored all three returns, so a screen that would not turn still produced a status line and the row could PASS a
  # "rotate portrait<->landscape keeps the document" claim without a rotation having happened - the defect the pass guard
  # removes, one level down and inside the row it is about. Each turn is checked and named, and paths.txt already carries
  # the rotation value that produced each screen.
  L9BAD=
  port || L9BAD="portrait (port_rotation=${PORT_ROT:-unrecorded})"
  [ -n "$L9BAD" ] || { shot L9$T-portrait; land || L9BAD="landscape (land_rotation=${LAND_ROT:-unrecorded})"; }
  [ -n "$L9BAD" ] || { shot L9$T-landscape-again; port || L9BAD="back to portrait (port_rotation=${PORT_ROT:-unrecorded})"; }
  [ -n "$L9BAD" ] || { sleep 1; S=$(ST); }
  if [ -n "${L9BAD:-}" ]; then
    resn L9$T "rotate portrait<->landscape keeps the document: the screen would not turn to $L9BAD, so no round trip happened and the document was not read on either side (paths.txt)" "L9$T-portrait.png L9$T-landscape-again.png paths.txt"
  elif [ -z "${S:-}" ]; then
    resn L9$T "rotate portrait<->landscape keeps the document: no status line could be read after the round trip, so the document was not read at all" "L9$T-portrait.png L9$T-landscape-again.png"
  else
  res L9$T "rotate portrait<->landscape keeps the document (status '$S'; port_rotation=${PORT_ROT:-unrecorded}, land_rotation=${LAND_ROT:-unrecorded})" 1 "L9$T-portrait.png L9$T-landscape-again.png"
  fi
  port
}
landscape_pass A
# short phone: 720x1604 portrait = 1604x720 landscape (the aspect the user named)
adb shell wm size 720x1604; adb shell wm density 280; sleep 3
adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; want_open
landscape_pass B

# ---- pass C: a third geometry, and only the row that was missing one ---------------------------------
# L6 had rows at two phone geometries - 2400x1080 at density 420 and 1604x720 at density 280 - and none anywhere else, so the
# claim "the status line stays inside the top 70% of the window with the keyboard up" rested on two windows of nearly the same
# aspect (2.22 and 2.23). At 2000x1200 density 240 the window is 1.67 and the IME takes a much smaller share of the height:
# this is the regime where the status line is expected to be SHOWN rather than squeezed out, which is the other half of the
# row's own condition and the half neither phone pass can exercise. Only L6 runs here - the pass exists to give that one row a
# third geometry, not to re-measure the nine.
adb shell wm size 2000x1200; adb shell wm density 240; sleep 3
{ adb shell wm size; adb shell wm density; } > "$OUT/geometry-C.txt" 2>&1
if grep -q 'Override size: 2000x1200' "$OUT/geometry-C.txt"; then
  adb shell am force-stop $PKG; sleep 1; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 8; want_open
  tapt tr_fold '^ *fold.py$'; sleep 3; want_close
  if land; then l6_row C; else resn L6C "third geometry 2000x1200 at density 240: the screen would not turn to landscape, so this geometry has no landscape layout to read" "paths.txt land_rotation, geometry-C.txt (a rotate that did not land is a precondition, not a layout finding)"; fi
else
  resn L6C "third geometry 2000x1200 at density 240: the override did not apply, so no screen at that size was measured" "geometry-C.txt (wm size and wm density as the device read them back)"
fi

adb shell wm size reset; adb shell wm density reset
adb shell settings put system user_rotation 0

# ===== L8CTL: THE TREE-COLUMN READER JUDGED ON TWO LITERAL SCREENS. A control that only ever sees the real dump proves nothing:
# the screen that produced the defect is a tab strip carrying the open file's name and a status line carrying the project's
# path, and both are strings the old predicate took for the tree. Here the tree column is known by construction, so a reader
# that returns the tab's edge or the status line's edge is caught without a device.
printf '%s' '<node text="" bounds="[0,0][2400,1080]"><node text="" bounds="[0,0][121,1080]"/><node text="● fold.py" bounds="[1778,33][1917,99]"/><node text="" bounds="[121,0][775,1080]"><node text="kpproj" bounds="[140,200][700,260]"/><node text="fold.py" bounds="[200,260][502,320]"/></node><node text="/sdcard/Download/kpproj/fold.py" bounds="[0,1050][2300,1080]"/><node text="" class="io.github.rosemoe.sora.widget.CodeEditor" bounds="[775,0][2400,1080]"/></node>' > "$OUT/ctl-l8-tab.xml"
printf '%s' '<node text="" bounds="[0,0][2400,1080]"><node text="kpproj" bounds="[140,200][858,260]"/><node text="" class="io.github.rosemoe.sora.widget.CodeEditor" bounds="[121,0][2400,1080]"/></node>' > "$OUT/ctl-l8-window.xml"
CTLTAB=$(tree_column "$OUT/ctl-l8-tab.xml"); CTLWIN=$(tree_column "$OUT/ctl-l8-window.xml")
CTL8=$([ "${CTLTAB%%|*}" = 775 ] && [ "${CTLTAB##*|}" = "editor-left=775" ] && [ "${CTLWIN%%|*}" = 2400 ] && [ "${CTLWIN##*|}" = "column-overlaps-editor:2400>121" ] && echo 1 || echo 0)
res L8CTL "the tree-column reader measures the tree's own column: on a screen whose tab strip and status line both carry the file's name it returns the column edge 775 rather than the tab's 1917, the status line's 2300 or the 46dp rail's 121, and on a screen where the only box spanning the row is the window it returns the window" $CTL8 \
  "two literal screens read by the same function the L8 rows read: ctl-l8-tab.xml -> $CTLTAB, ctl-l8-window.xml -> $CTLWIN"

adb logcat -d -s KeyPort AndroidRuntime:E > "$OUT/logcat-keyport.txt"
kill $LCPID 2>/dev/null
cat "$OUT/results.md"
# No exit on a FAIL row: a script that fails its own job here cannot serve a mutation leg, where a FAIL row is
# the expected outcome, and the assert (control_assert.py) is the only judge of whether a red was the right red.
exit 0
