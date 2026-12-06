#!/usr/bin/env bash
# KeyPort markdown preview rows (PV*): opens a large .md through the Files app, checks the preview pane and measures frames.
# Usage: preview_rows.sh app-debug.apk out-dir. Run once per APK to compare builds.
# v5.0: fixed sleeps replaced with adaptive polling (input helpers send keys with no sleep; every read
# waits for the condition it asserts). A row now costs the time the app actually needs, not a guess.
# v5.1: root before the logcat capture (a later `adb root` kills the stream), framestats worst frame,
# a stand-in screenshot burst, and a live app before PV7 (run 47534434224 lost the after-pass logs).
# v5.2: rows for the lazy rewrite: peak PSS across the five cycles, the scroll keys through the
# controller, End/Home, close-during-render, a 120-line code block for the slice seams, small-file
# first content against the 330 KB one.
# v5.6: head-parse rows: a document under the head (PV16), End pressed inside the tail window (PV17), and the
# jump that window can cause (PV17j, NO-SIGNAL when the dump does not land inside the window).
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
# v5.1: root BEFORE the capture starts. `adb root` restarts adbd and silently kills a running
# `adb logcat` stream, so the old order lost every app log from install onwards on the pass that
# rooted the device (the after pass of run 47534434224): a dead app then looked like a bare
# "app not running" with no stack trace.
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; }
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
calt()  { adb shell input keycombination $CTRL $ALT ${K[$1]}; }
alt()   { adb shell input keycombination $ALT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }   # single-quoted for the device shell: ( ) & ; < > are literal
line()  { txt "$1"; key enter; }                                  # type and submit
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
tree_open() { texts tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl\+Shift\+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
# v5 (from kp-qa-work): on phone widths a file opened from the tree closes the floating tree by itself, so
# Ctrl+B is a plain toggle and pressing it blindly inverts the state. Press it only when the tree is not in the wanted state.
want_open()  { tree_open || { ctrl b; sleep 1; }; return 0; }
want_close() { tree_open && { ctrl b; sleep 1; }; return 0; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }    # editor status bar
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){ # v4.6: only the app itself (Process: PKG in FATAL EXCEPTION, ANR in PKG, native crash with Cmdline PKG); child/helper processes are logged as informational
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
helper_crashes(){ grep -E "Fatal signal|FATAL EXCEPTION" "$OUT/logcat-full.txt" | wc -l; }
sha()   { adb exec-out screencap -p | sha1sum | cut -c1-12; }
res() { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
resm() { # id feature ok evidence : NOT an assertion. Needs a human/screenshot judgement; only fails on crash/death. Never counts as Verified.
  local r=MANUAL; alive || r=FAIL; crashed && r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"
}
logwait() { local n=$(( ${2:-40} * 3 )); for i in $(seq 1 $n); do grep -q "$1" "$OUT/logcat-full.txt" && return 0; sleep 0.3; done; return 1; }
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
# v5.0: tapt retries the dump until the node exists (each dump is a ~1s adb round trip, so the loop self-paces),
# instead of the caller sleeping a fixed guess before a single-shot tap.
tapt() { local xy i w; for i in $(seq 1 20); do xy=$(tap_text "$1" "$2")
    # a "Files isn't responding" dialog sits on top of the picker on a slow runner: the target node is still in the dump, but a tap goes to the dialog's scrim and the chain stalls for minutes (shard D, run 47161032593: 6 min per failed chain). Press Wait, then retry.
    if grep -q "isn't responding\|has stopped" "$OUT/$1.xml" 2>/dev/null; then w=$(tap_text "$1w" '^Wait$') && adb shell input tap $w; sleep 1; continue; fi
    [ -n "$xy" ] && { adb shell input tap $xy; return 0; }; sleep 0.3; done; return 1; }
# v5.0: adaptive state waits
ST()      { texts "st$RANDOM" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
LN()      { ST | sed -E 's/Ln ([0-9]+),.*/\1/'; }
waitln()  { # echo the status line number, waiting up to ${2:-8}s for it to become $1; returns 1 on timeout
  local want=$1 n=$(( ${2:-8} * 2 )) i v; for i in $(seq 1 $n); do v=$(LN); [ "$v" = "$want" ] && { echo "$v"; return 0; }; sleep 0.5; done; echo "$v"; return 1; }
waitst()  { # echo the status, waiting up to ${2:-8}s for it to differ from $1 (a reaction to input)
  local before=$1 n=$(( ${2:-8} * 2 )) i v; for i in $(seq 1 $n); do v=$(ST); [ -n "$v" ] && [ "$v" != "$before" ] && { echo "$v"; return 0; }; sleep 0.5; done; echo "$v"; return 1; }
stableln(){ # echo the line number once two consecutive reads agree (paste/undo settling)
  local i v prev; for i in 1 2 3 4 5 6 7 8; do v=$(LN); [ -n "$v" ] && [ "$v" = "$prev" ] && { echo "$v"; return 0; }; prev=$v; sleep 0.5; done; echo "$v"; return 1; }
foldc()   { grep -ac 'fold-changed' "$OUT/logcat-full.txt" 2>/dev/null || echo 0; }
waitfold(){ # wait for one more fold-changed log line than $1
  local c=$1 i; for i in $(seq 1 24); do [ "$(foldc)" -gt "$c" ] && return 0; sleep 0.3; done; return 1; }
anrwait() { # dismiss an ANR dialog by its Wait button ONLY (never Close app/OK - that kills the run, sharding-gate shard A)
  local xy; texts anrd >/dev/null; grep -q "isn't responding\|has stopped" "$OUT/anrd.xml" || return 1
  xy=$(tap_text anrw '^Wait$') && adb shell input tap $xy; sleep 1; return 0; }
refocus() { anrwait && { adb shell input tap 540 900; sleep 0.3; }; return 0; }   # tap only after a dialog was dismissed: a blind tap in landscape (FOLD8) hit the Settings rail and opened settings.json, which then stole FOLD10 (sharding gate 47153594924)
waitnode(){ # wait until dump $1 has a node matching $2 (ERE on text/content-desc)
  local i; for i in $(seq 1 20); do tap_text "$1" "$2" >/dev/null && return 0; sleep 0.3; done; return 1; }
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 0.3
  adb shell am start -n $PKG/.MainActivity >/dev/null
  local anr=0 i xy
  for i in $(seq 1 60); do texts boot | grep -qE 'Ln [0-9]+, Col' && fg_wait "$PKG" >/dev/null && { [ "$anr" = 0 ] && return 0; break; }
    grep -q "isn't responding\|has stopped" "$OUT/boot.xml" && { anr=1; xy=$(tap_text anr '^Wait$') && adb shell input tap $xy; adb shell am start -n $PKG/.MainActivity >/dev/null; }; sleep 0.5; done
  [ "$anr" = 1 ] && { adb shell am force-stop $PKG; sleep 0.3; adb shell am start -n $PKG/.MainActivity >/dev/null
    for i in $(seq 1 60); do texts boot2 | grep -qE 'Ln [0-9]+, Col' && fg_wait "$PKG" >/dev/null && return 0; sleep 0.5; done; }
  return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
# a few hundred KB of ordinary markdown: headings, paragraphs with inline styles, lists, code, a table
python3 - <<'PYX'
import random
random.seed(7)
out=["# Preview Title\n"]
# v5.1: soft and hard breaks at the top of the document, so the first screenshot can judge them
# (the rest of the document is one source line per paragraph and exercises neither).
out.append("\n## Breaks\n\nsoft break line one of one paragraph\nsoft break line two of the same paragraph\nsoft break line three of the same paragraph\n\nhard break line one  \nhard break line two after a hard break\n\nbackslash hard break line one\\\nbackslash hard break line two after a backslash break\n")
# v5.2: a long code block, so the 40-line slices are actually drawn and their seams can be seen
out.append("```kotlin\n" + "".join("val codeLine%03d = %d\n" % (n, n) for n in range(1, 121)) + "```\n")
i=0
while sum(map(len,out))<330000:
    i+=1
    out.append("\n## Section %d\n\nSome **bold** and *italic* text with `code` and a [link](http://x.test/%d) and ~~strike~~ words to fill the line number %d.\n\n- item one %d\n- item two with **bold**\n  - nested item\n1. first\n2. second\n\n```kotlin\nfun f%d(x: Int) = x * %d\n```\n\n| a | b |\n|---|---|\n| %d | **%d** |\n"%(i,i,i,i,i,i,i,i))
open('/tmp/big.md','w').write(''.join(out))
open('/tmp/small.md','w').write("# Small Title\n\nhello **world**\n")
open('/tmp/head.md','w').write("# Head Small Title\n" + "".join("\nhead-block-%02d with **bold** and `code`\n"%n for n in range(1,40)))
# v5.6: a ~700 KB document with a unique end marker: the tail window of a small document is too short for one dump
# to land inside it, so the End-during-the-tail row needs the bigger fixture to have a measurable window.
j=0; tl=["# Tail Title\n"]
while sum(map(len,tl))<700000:
    j+=1
    tl.append("\n## Tail Section %d\n\nParagraph %d with **bold** text and `code` and a [link](http://x.test/t%d).\n"%(j,j,j))
tl.append("\nEND-OF-DOCUMENT-MARKER\n")
open('/tmp/tail.md','w').write(''.join(tl))

PYX
ls -l /tmp/big.md | awk '{print "big.md bytes",$5}' >> "$OUT/results.md"
# v5.3: the break row is only readable if the document itself still carries the markers. Check the
# bytes here, so a lost trailing space says "the document lost them" instead of blaming the renderer.
HB2=$(grep -c 'hard break line one  $' /tmp/big.md); HB1=$(grep -c 'backslash hard break line one\\$' /tmp/big.md)
echo "| DOC | the generated file itself: lines ending in two spaces: $HB2, lines ending in a backslash: $HB1 (each should be 1) | INFO | /tmp/big.md |" >> "$OUT/results.md"
for f in big.md small.md head.md tail.md; do adb push /tmp/$f /sdcard/Download/$f >/dev/null; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
sleep 3
viewdoc() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; tapt "vd-$1" "^$1\$" || tapt "vd2-$1" "$1"; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 4; }
pane() { texts "$1" | grep -qx "$2"; }                 # exact node text: the rendered heading has no '#', the editor source does
waitpane() { local i; for i in $(seq 1 ${3:-40}); do pane "$1" "$2" && return 0; sleep 0.5; done; return 1; }
gone() { local i; for i in $(seq 1 12); do pane "$1" "$2" || return 0; sleep 0.5; done; return 1; }
gfx() { adb shell dumpsys gfxinfo $PKG | grep -E "Total frames rendered|Janky frames|50th percentile|90th percentile|95th percentile|99th percentile|Number Missed Vsync|Number Slow UI thread" | tr '\n' ';'; }
# v5.1: the percentiles hide the single huge frame; framestats gives it in ms per frame.
framemax() { adb shell dumpsys gfxinfo $PKG framestats > "$OUT/framestats-$1.txt" 2>/dev/null
  python3 - "$OUT/framestats-$1.txt" <<'PYX'
import sys
L=open(sys.argv[1],errors='ignore').read().splitlines()
try:
    i=L.index('---PROFILEDATA---'); j=L.index('---PROFILEDATA---',i+1)
except ValueError:
    print('frames=? worst_frame_ms=? over_16ms=?'); sys.exit(0)
h=[x.strip() for x in L[i+1].split(',')]
R=[r.split(',') for r in L[i+2:j] if r.strip()]
if 'IntendedVsync' not in h or 'FrameCompleted' not in h:
    print('frames=? worst_frame_ms=? over_16ms=?'); sys.exit(0)
a=h.index('IntendedVsync'); b=h.index('FrameCompleted')
d=[(int(r[b])-int(r[a]))/1e6 for r in R if len(r)>max(a,b)]
print('frames=%d worst_frame_ms=%.0f over_16ms=%d' % (len(d), max(d) if d else 0, sum(1 for x in d if x>16.7)))
PYX
}
# v5.6 helpers for the head-parse rows (PV16, PV17, PV17j). The preview always takes the head path
# (MdPreview.HEAD_BLOCKS = 60 blocks), so a document under 60 blocks is parsed twice: once for the head, then
# parseTail re-reads the head and finds no tail.
logmark() { adb shell log -t KPTEST "$1" >/dev/null 2>&1; }
mkline()  { grep -n "KPTEST *: *$1\$" "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -d: -f1; }
aftermark(){ awk -v L="$(mkline "$1")" 'L!="" && NR>L' "$OUT/logcat-full.txt"; }
rawshot() { adb exec-out screencap > "$OUT/$1.raw"; }
mkseq()   { grep -o 'text="[^"]*"' "$OUT/$1.xml" | sed 's/text="//;s/"$//' | grep -o 'head-block-[0-9][0-9]' | tr '\n' ' '; }
# topblock dump-name : "position|text" of the topmost visible document block. Raw source ("## Tail Section 12") and
# the rendered heading ("Tail Section 12") answer the same position, so the identity survives the tail replacing the
# pending block, and a real jump to another part of the document changes it. Positions are document order within the
# fixture: a section heading is 2n-1, its paragraph 2n, head-block-NN is NN, the end marker is 999999.
topblock() {
  python3 - "$OUT/$1.xml" <<'PYX'
import re,sys
x=open(sys.argv[1],errors='ignore').read(); rows=[]
for m in re.finditer(r'<node [^>]*>',x):
    n=m.group(0)
    t=re.search(r' text="([^"]*)"',n); b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not (t and b): continue
    s=t.group(1); pos=None
    for pat,fn in ((r'Tail Section (\d+)',lambda g:2*int(g)-1),(r'Paragraph (\d+)',lambda g:2*int(g)),
                   (r'head-block-(\d+)',lambda g:int(g)),(r'END-OF-DOCUMENT-MARKER',lambda g:999999),
                   (r'Head Small Title',lambda g:0)):
        mm=re.search(pat,s)
        if mm: pos=fn(mm.group(1) if mm.groups() else 0); break
    if pos is not None:
        rows.append((int(b.group(2)),pos,re.search(r'(Tail Section \d+|Paragraph \d+|head-block-\d+|END-OF-DOCUMENT-MARKER|Head Small Title)',s).group(1)))
rows.sort()
print('%d|%s'%(rows[0][1],rows[0][2]) if rows else 'none|none')
PYX
}

adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1
viewdoc big.md
waitnode pv0 'big.md' && res PV0 "big.md opened as a tab" 1 "pv0.xml" || res PV0 "big.md opened as a tab" 0 "pv0.xml"
sleep 2
# PV1: open with Ctrl+Shift+V. New build: the stand-in (Rendering preview...) may show first, then the full render.
adb shell dumpsys gfxinfo $PKG reset >/dev/null
T0=$(date +%s.%N); cshift v
# v5.1: two quick screenshots right after the key, to catch the stand-in if it draws at all
B0=$(date +%s.%N); shot PV1-burst1; shot PV1-burst2; B1=$(date +%s.%N)
BURST_S=$(python3 -c "print(round($B1-$B0,1))")
SEEN_PH=0; FULL=0; for i in $(seq 1 60); do texts pv1 >/dev/null; grep -q 'Rendering preview' "$OUT/pv1.xml" && SEEN_PH=1; if grep -q 'text="Section 1[0-9]*"' "$OUT/pv1.xml" || grep -q 'text="Preview Title"' "$OUT/pv1.xml"; then [ "$SEEN_PH" = 0 ] && PRE=1; fi; grep -q 'text="Preview Title"' "$OUT/pv1.xml" && ! grep -q 'Rendering preview' "$OUT/pv1.xml" && { FULL=1; break; }; sleep 0.5; done
T1=$(date +%s.%N); shot PV1-open
OPEN_S=$(python3 -c "print(round($T1-$T0,1))")
res PV1 "Ctrl+Shift+V opens the full preview of the 330 KB file (stand-in seen: $SEEN_PH, full render reached: $FULL, key to full render about ${OPEN_S}s incl. ${BURST_S}s of burst shots and 1s dump polling)" $([ "$FULL" = 1 ] && echo 1 || echo 0) "PV1-open.png pv1.xml"
G1=$(gfx); echo "gfx after open: $G1" > "$OUT/gfx-open.txt"; echo "| PV1g | frame stats after opening (informational) | MEASURE | $G1 |" >> "$OUT/results.md"
G1F=$(framemax open); echo "| PV1f | worst frame after opening, from framestats (informational) | MEASURE | $G1F |" >> "$OUT/results.md"
# scroll the preview with the keyboard, stats for a scroll over the large model
adb shell dumpsys gfxinfo $PKG reset >/dev/null
for i in 1 2 3 4 5 6; do adb shell input keyevent 93; done; sleep 2   # PAGE_DOWN
G2=$(gfx); echo "gfx after scroll: $G2" > "$OUT/gfx-scroll.txt"; echo "| PV1s | frame stats while paging the preview (informational) | MEASURE | $G2 |" >> "$OUT/results.md"
G2F=$(framemax scroll); echo "| PV1t | worst frame while paging, from framestats (informational) | MEASURE | $G2F |" >> "$OUT/results.md"
# PV2: Esc closes, Q closes, Ctrl+V closes, no self reopen
key esc; gone pv2 'Preview Title'; E=$?; sleep 4; pane pv2b 'Preview Title' && R=1 || R=0
res PV2 "Esc closes the preview and it does not reopen by itself after 4s (still open: $R)" $([ "$E" = 0 ] && [ "$R" = 0 ] && echo 1 || echo 0) "pv2.xml pv2b.xml"
cshift v; waitpane pv3 'Preview Title' 40; adb shell input keyevent 45; gone pv3b 'Preview Title'; Qc=$?
res PV3 "Q closes the preview" $([ "$Qc" = 0 ] && echo 1 || echo 0) "pv3b.xml"
cshift v; waitpane pv4 'Preview Title' 40; ctrl v; gone pv4b 'Preview Title'; Vc=$?
res PV4 "Ctrl+V closes the preview" $([ "$Vc" = 0 ] && echo 1 || echo 0) "pv4b.xml"
# PV5: the close button
cshift v; waitpane pv5 'Preview Title' 40; xy=$(tap_text pv5c '^Close preview$') && adb shell input tap $xy; gone pv5b 'Preview Title'; Cc=$?
res PV5 "the on-screen close button closes the preview" $([ "$Cc" = 0 ] && echo 1 || echo 0) "pv5b.xml"
# PV6: open and close 5 times quickly: ends closed, no crash, still closed after a pause (a late render must not reopen it)
# v5.2: sample the process PSS after each cycle; the old shape died here at a 192 MB heap limit
PEAK=0; PSSES=""
for i in 1 2 3 4 5; do cshift v; sleep 0.3; key esc
  P=$(adb shell dumpsys meminfo $PKG | awk '/TOTAL PSS/ {print $3; exit}')
  case "$P" in ''|*[!0-9]*) P=0 ;; esac
  PSSES="$PSSES $P"
  [ "$P" -gt "$PEAK" ] && PEAK=$P
done
CLIMB=$(echo "$PSSES" | awk '{if (NF>=2) print $NF-$1; else print "?"}')
sleep 6; pane pv6 'Preview Title' && R6=1 || R6=0
res PV6 "5 quick open/close cycles end closed and stay closed (open: $R6)" $([ "$R6" = 0 ] && echo 1 || echo 0) "pv6.xml"
echo "| PV6m | process PSS across the five open/close cycles: per cycle, peak, and first-to-last climb (informational; the old shape died at 190MB/192MB of a 192 MB heap limit) | MEASURE | per_cycle_kb=${PSSES# } peak_pss_kb=$PEAK climb_kb=$CLIMB oom_in_log=$(grep -ac OutOfMemoryError "$OUT/logcat-full.txt") |" >> "$OUT/results.md"
# v5.4: a 20-cycle curve, for a leak too slow to show in five cycles
PEAK20=0; PSSES20=""
for i in $(seq 1 20); do cshift v; sleep 0.25; key esc
  P=$(adb shell dumpsys meminfo $PKG | awk '/TOTAL PSS/ {print $3; exit}')
  case "$P" in ''|*[!0-9]*) P=0 ;; esac
  PSSES20="$PSSES20 $P"
  [ "$P" -gt "$PEAK20" ] && PEAK20=$P
done
CLIMB20=$(echo "$PSSES20" | awk '{if (NF>=2) print $NF-$1; else print "?"}')
echo "| PV6b | process PSS across 20 open/close cycles (informational, same session as PV6m) | MEASURE | per_cycle_kb=${PSSES20# } peak_pss_kb=$PEAK20 climb_kb=$CLIMB20 oom_in_log=$(grep -ac OutOfMemoryError "$OUT/logcat-full.txt") |" >> "$OUT/results.md"
# PV6c (v5.5): the leak judgement row. 40 open/close cycles, a 1.5 s settle after each close so GC has run before PSS is read
# (the 20-cycle PV6b is a +-15 MB sawtooth, and first-to-last of a sawtooth says nothing). Reports what the rule needs:
# OOM count, mean of the first and of the second half, their difference, the least-squares slope in KB per cycle, std dev,
# and the series. LEAK-SUSPECT when OOM > 0, or the half-mean rise exceeds one std dev, or the slope exceeds 1024 KB/cycle.
# One suspect series among several flat ones is noise; judge across runs, never first-to-last. Zero samples (app dead) are counted.
PSSES40=""
for i in $(seq 1 40); do cshift v; sleep 0.25; key esc; sleep 1.5
  P=$(adb shell dumpsys meminfo $PKG | awk '/TOTAL PSS/ {print $3; exit}')
  case "$P" in ''|*[!0-9]*) P=0 ;; esac
  PSSES40="$PSSES40 $P"
done
OOM40=$(grep -ac OutOfMemoryError "$OUT/logcat-full.txt")
STAT40=$(echo "$PSSES40" | awk -v oom="$OOM40" '{n=NF; z=0; for(i=1;i<=NF;i++){y[i]=$i; if($i==0)z++}
  h=int(n/2); for(i=1;i<=h;i++)a+=y[i]; for(i=h+1;i<=n;i++)b+=y[i]; a/=h; b/=(n-h); d=b-a
  for(i=1;i<=n;i++){mx+=i; my+=y[i]}; mx/=n; my/=n
  for(i=1;i<=n;i++){sxy+=(i-mx)*(y[i]-my); sxx+=(i-mx)^2; v+=(y[i]-my)^2}; sl=sxy/sxx; sd=sqrt(v/n)
  sus=(oom>0||d>sd||sl>1024||z>0)?"LEAK-SUSPECT":"flat"
  printf "cycles=%d zero_samples=%d first_half_mean_kb=%.0f second_half_mean_kb=%.0f half_diff_kb=%.0f slope_kb_per_cycle=%.1f stddev_kb=%.0f verdict_by_rule=%s", n,z,a,b,d,sl,sd,sus}')
echo "| PV6c | leak judgement over 40 open/close cycles after settle (MEASURE, never PASS; one LEAK-SUSPECT among flat runs is noise) | MEASURE | oom_in_log=$OOM40 $STAT40 per_cycle_kb=${PSSES40# } |" >> "$OUT/results.md"
# PV7: the palette entry reaches the preview
# v5.1: the 330 KB preview can leave the app dead after the PV6 cycles (an OOM in the before build).
# A dead app must not silently turn PV7/PV8 into "the keys did nothing": restart it and reopen the
# file, and say so in the results.
ensure_app() {
  alive && return 0
  echo "| note | app was not running after the PV6 cycles; restarted for PV7-PV8 | INFO | restart |" >> "$OUT/results.md"
  fresh || return 1
  waitnode eb 'big\.md' && return 0
  viewdoc big.md; waitnode eb2 'big\.md'
}
ensure_app
cshift p; sleep 1; txt "Markdown: Preview"; sleep 1; key enter; waitpane pv7 'Preview Title' 40 && P7=1 || P7=0; shot PV7-palette
res PV7 "palette 'Markdown: Preview' opens the preview" $([ "$P7" = 1 ] && echo 1 || echo 0) "PV7-palette.png"
key esc; gone pv7b 'Preview Title' >/dev/null
# PV8: opening a second time after close shows the pane again (state not stuck)
cshift v; waitpane pv8 'Preview Title' 40 && P8=1 || P8=0
res PV8 "second Ctrl+Shift+V after a close opens the preview again" $([ "$P8" = 1 ] && echo 1 || echo 0) "pv8.xml"
key esc
# v5.2: the scroll keys now go through the lazy list's controller, so they are the likeliest break
cshift v; waitpane pv10a 'Preview Title' 40
S0=$(sha)
key j; sleep 0.8; S1=$(sha); [ "$S0" != "$S1" ] && J=1 || J=0
key k; sleep 0.8; S2=$(sha); [ "$S1" != "$S2" ] && K=1 || K=0
adb shell input keyevent 93; adb shell input keyevent 93; sleep 0.8; S3=$(sha); [ "$S2" != "$S3" ] && PD=1 || PD=0
adb shell input keyevent 92; adb shell input keyevent 92; sleep 0.8; S4=$(sha); [ "$S3" != "$S4" ] && PU=1 || PU=0
res PV10 "J, K, page down and page up each move the pane (screen changed: J=$J K=$K pgdn=$PD pgup=$PU)" $([ "$J$K$PD$PU" = 1111 ] && echo 1 || echo 0) "pv10a.xml screens 1-4"
adb shell input keyevent 123; sleep 1.5; pane pv10e 'Preview Title' && EN=1 || EN=0
adb shell input keyevent 122; sleep 1.5; pane pv10h 'Preview Title' && HM=1 || HM=0
res PV11 "End leaves the top of the document and Home returns to it (title shown after End: $EN, after Home: $HM)" $([ "$EN" = 0 ] && [ "$HM" = 1 ] && echo 1 || echo 0) "pv10e.xml pv10h.xml"
key esc
# v5.2: closing while the model is still being built must leave the pane closed
cshift v; sleep 0.2; key esc; sleep 5; pane pv12 'Preview Title' && R12=1 || R12=0
res PV12 "close during the render leaves the pane closed (still open after 5s: $R12)" $([ "$R12" = 0 ] && echo 1 || echo 0) "pv12.xml"
# v5.2: the 120-line code block is sliced every 40 lines; screenshots for the seam check
cshift v; waitpane pv13 'Preview Title' 40
adb shell input keyevent 93; adb shell input keyevent 93; sleep 1; shot PV13-code1
adb shell input keyevent 93; sleep 1; shot PV13-code2
resm PV13 "40-line code slices drawn on the device (screenshots for the seam check)" 1 "PV13-code1.png PV13-code2.png"
key esc
# v5.2: first content on a small file against the 330 KB one (PV1): the cost must not track length
viewdoc small.md; waitnode pv14 'small\.md'
T0=$(date +%s.%N); cshift v
F14=0; for i in $(seq 1 40); do texts pv14b >/dev/null; grep -q 'text="Small Title"' "$OUT/pv14b.xml" && { F14=1; break; }; sleep 0.5; done
T1=$(date +%s.%N); SMALL_S=$(python3 -c "print(round($T1-$T0,1))")
res PV14 "small file reaches content (reached: $F14, key to content about ${SMALL_S}s; compare PV1 at ${OPEN_S}s on the 330 KB file)" $([ "$F14" = 1 ] && echo 1 || echo 0) "pv14b.xml"
key esc
# v5.6 PV16: a document under HEAD_BLOCKS (60) is the whole document in the head, so parseTail re-reads it and the
# tail is empty: correct, but two passes where one would do. The row records the pass count (one head line, one tail
# line) so a change that turns it into three passes shows up as a number, proves the model still holds the whole
# document (first and last block both reachable), and records the top-of-document render signature so the same row on
# the one-pass build in this run is a one-line diff of two strings. NO-SIGNAL when the build prints no KPPreview
# parse lines: then the pass count and the empty tail cannot be read, and the row records the signature only.
viewdoc head.md; waitnode pv16 'head\.md'
logmark pv16-open
cshift v; waitpane pv16a 'Head Small Title' 40
logwait 't=tail:' 20
sleep 1
AFTER16=$(aftermark pv16-open)
NH16=$(echo "$AFTER16" | grep -c 't=head:')
NT16=$(echo "$AFTER16" | grep -c 't=tail:')
HB16=$(echo "$AFTER16" | grep -o 'blocks:[0-9]*' | tail -1 | cut -d: -f2)
TI16=$(echo "$AFTER16" | grep -o 'items:[0-9]*' | tail -1 | cut -d: -f2)
adb shell input keyevent 122; sleep 1; dump pv16h; shot PV16-home
SEQ16=$(mkseq pv16h); SIG16=$(printf '%s' "$SEQ16" | sha1sum | cut -c1-12); TOP16=$(topblock pv16h)
adb shell input keyevent 123; sleep 1.5; dump pv16e
grep -q 'head-block-39' "$OUT/pv16e.xml" && L39=1 || L39=0
grep -q 'head-block-01' "$OUT/pv16h.xml" && F01=1 || F01=0
grep -q 'Rendering preview' "$OUT/pv16e.xml" && PH16=1 || PH16=0
D16=0; [ "$NH16" = 1 ] && [ "$NT16" = 1 ] && [ "$TI16" = "$HB16" ] && [ "$L39" = 1 ] && [ "$F01" = 1 ] && [ "$PH16" = 0 ] && D16=1
EV16="passes head=$NH16 tail=$NT16 head_blocks=$HB16 tail_items=$TI16; first block after Home: $F01 (top $TOP16); last block reachable: $L39; stand-in left: $PH16; render_sig=$SIG16 seq=${SEQ16% }"
if [ "$NH16" = 0 ] || [ "$NT16" = 0 ]; then
  echo "| PV16 | small document under the head (40 blocks): the whole document in the head, the tail empty, two passes recorded | NO-SIGNAL | no KPPreview parse line, so the pass count and the empty tail cannot be read (not the trace build); $EV16 |" >> "$OUT/results.md"; echo "PV16 NO-SIGNAL $EV16"
else
  res PV16 "small document under the head (40 blocks): the whole document in the head, the tail empty (tail items == head blocks), two passes recorded, first and last block reachable" $D16 "$EV16"
fi
key esc
# v5.6 PV17: End pressed inside the tail window. End scrolls to the last item the model has at that moment (the head
# plus the 30 pending lines); then the tail replaces the pending block with the rest of a ~700 KB document. This row is
# the part that is reliably measurable: the press landed before the tail line, End put the reader past the head, the
# tail completed with no stand-in left, and a second End reaches the document end. NO-SIGNAL when the press landed
# after the tail line: then the chord was not tested in the window.
viewdoc tail.md; waitnode pv17 'tail\.md'
logmark pv17-open
cshift v
logwait 't=headpost' 20
logmark pv17-end; T17A=$(date +%s%N); adb shell input keyevent 123; rawshot pv17-a
logmark pv17-a; dump pv17a; logmark pv17-a2; T17B=$(date +%s%N)
DUMP17=$(( (T17B - T17A) / 1000000 ))
logwait 't=tail:' 40; T17C=$(date +%s%N)
PRESS2TAIL=$(( (T17C - T17A) / 1000000 ))
sleep 1.5; rawshot pv17-b; dump pv17b; shot PV17
E17=$(mkline pv17-end); A2=$(mkline pv17-a2)
TAIL17=$(awk -v L="$E17" 'L!="" && NR>L && /t=tail:/ {print NR; exit}' "$OUT/logcat-full.txt")
INWIN=no; [ -n "$TAIL17" ] && [ "$TAIL17" -gt "$E17" ] && INWIN=yes
TOPA=$(topblock pv17a); TOPB=$(topblock pv17b)
PASTA=${TOPA%%|*}; PASTB=${TOPB%%|*}
PASTHEAD=0; case "$PASTA" in ''|none) PASTHEAD=0 ;; *) [ "$PASTA" -ge 20 ] && PASTHEAD=1 ;; esac
grep -q 'Rendering preview' "$OUT/pv17b.xml" && PH17=1 || PH17=0
adb shell input keyevent 123; waitnode pv17e 'END-OF-DOCUMENT-MARKER' && END17=1 || END17=0
EV17="press_to_tail_ms=$PRESS2TAIL dump_ms=$DUMP17 in_window=$INWIN; top block at the press: $TOPA; after the tail: $TOPB; stand-in after the tail: $PH17; end marker after a second End: $END17"
D17=0; [ "$INWIN" = yes ] && [ "$PASTHEAD" = 1 ] && [ "$PH17" = 0 ] && [ "$END17" = 1 ] && D17=1
if [ "$INWIN" = no ]; then
  echo "| PV17 | End pressed inside the tail window puts the reader past the head, the tail completes and a second End reaches the document end | NO-SIGNAL | the press landed after the tail line, so the window was missed; $EV17 |" >> "$OUT/results.md"; echo "PV17 NO-SIGNAL $EV17"
else
  res PV17 "End pressed inside the tail window puts the reader past the head, the tail completes with no stand-in left, and a second End reaches the document end" $D17 "$EV17"
fi
# v5.6 PV17j: the jump itself. The dump right after the press is the only reading taken while the pending block was
# still on screen; if it landed before the tail line, the block under the reader must be the same one after the tail,
# within two document positions. When the dump landed after the tail (it takes about a second against a window of a
# few hundred ms) the row says NO-SIGNAL and records both times, rather than compare two post-tail dumps and pass by
# luck.
if [ -n "$A2" ] && [ -n "$TAIL17" ] && [ "$TAIL17" -gt "$A2" ]; then
  JDIFF=$(( PASTB > PASTA ? PASTB - PASTA : PASTA - PASTB ))
  [ "$JDIFF" -le 2 ] && JUMP=same || JUMP=moved
  res PV17j "the block under the reader does not jump when the tail lands under an End press (position $PASTA at the press, $PASTB after the tail, allowed 2)" $([ "$JUMP" = same ] && echo 1 || echo 0) "pv17a.xml pv17b.xml; top block at the press: $TOPA, after the tail: $TOPB, delta=$JDIFF, jump: $JUMP; press_to_tail_ms=$PRESS2TAIL dump_ms=$DUMP17"
else
  echo "| PV17j | the block under the reader does not jump when the tail lands under an End press | NO-SIGNAL | no dump inside the tail window (press_to_tail_ms=$PRESS2TAIL dump_ms=$DUMP17); the window is shorter than one dump, so the row cannot tell a jump from the tail landing |" >> "$OUT/results.md"; echo "PV17j NO-SIGNAL"
fi
key esc
# v5.1: heap after the whole run, the OOM evidence lives here
alive && { MI=$(adb shell dumpsys meminfo $PKG | grep -E "Java Heap:|Native Heap:|TOTAL PSS|TOTAL:" | tr -s ' ' | tr '\n' ';'); echo "| PV9 | heap after the run (informational) | MEASURE | $MI |" >> "$OUT/results.md"; } || echo "| PV9 | heap after the run (informational) | MEASURE | app not running |" >> "$OUT/results.md"
echo "| PV15 | preview timing log (informational; only the instrumented trace build prints it) | MEASURE | $(grep -a 'KPPreview' "$OUT/logcat-full.txt" | sed 's/.*KPPreview //' | head -6 | tr '\n' ';') |" >> "$OUT/results.md"
echo "--- main-thread stalls in logcat (Skipped frames / ANR):" >> "$OUT/results.md"; grep -a "Skipped [0-9]* frames\|ANR in $PKG" "$OUT/logcat-full.txt" | cut -c1-160 | head -10 >> "$OUT/results.md"
kill $LCPID 2>/dev/null; cat "$OUT/results.md"
if grep -q "| FAIL |" "$OUT/results.md"; then exit 1; fi
exit 0
