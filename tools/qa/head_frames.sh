#!/usr/bin/env bash
# What the pane shows when it first paints, and how far behind it the tail lands.
# Usage: head_frames.sh <apk> [out-dir]   (the split QA convention: script APK out-dir)
#
# Two clocks, kept apart on purpose:
#   * the video is variable frame rate, so a frame exists only when the screen changed and frame
#     numbers are not a clock. This script reports *change points* with their ffprobe pts and never
#     "ms after the keypress". pts.csv is the only time axis taken from the video.
#   * wall-clock timing comes from the KPPreview lines in logcat, read with `logcat -v epoch`:
#     t=open, t=head (parse time, block count), t=headpost, t=tail, t=fullpost.
#
# Output in $OUT: results.md, changes.txt, pts.csv, every change-*.png, head.mp4,
# sheet-first-40-frames.png, kppreview-epoch.log (the KPPreview lines only) and logcat-full.txt.
set -u
APK=$1; OUT=${2:-head-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
CTRL=113; SHIFT=59; V=50
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [comma]=55 [period]=56 [slash]=76 [grave]=68 [tab]=61 [enter]=66 [esc]=111 [del]=67 [equals]=70 [minus]=69 [bsl]=73 [1]=8 [2]=9 [up]=19 [down]=20)
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
res()   { # id feature ok evidence
  local r=PASS; [ "$3" = 1 ] || r=FAIL
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
meas()  { # id what evidence : a measurement, never PASS
  echo "| $1 | $2 | MEASURE | $3 |" >> "$OUT/results.md"; echo "$1 MEASURE $3"; }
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
tapt() { local xy i w; for i in $(seq 1 20); do xy=$(tap_text "$1" "$2")
    if grep -q "isn't responding\|has stopped" "$OUT/$1.xml" 2>/dev/null; then w=$(tap_text "$1w" '^Wait$') && adb shell input tap $w; sleep 1; continue; fi
    [ -n "$xy" ] && { adb shell input tap $xy; return 0; }; sleep 0.3; done; return 1; }
waitnode(){ local i; for i in $(seq 1 20); do tap_text "$1" "$2" >/dev/null && return 0; sleep 0.3; done; return 1; }
viewdoc() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; tapt "vd-$1" "^$1\$" || tapt "vd2-$1" "$1"; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 4; }

adb install -r -t "$APK" >/dev/null || { echo "| INSTALL | the APK installs | FAIL | adb install failed for $APK |" >> "$OUT/results.md"; exit 1; }
# The file this script was handed, hashed here: the anchor step's line is a glob over the download dir
# and named the debug APK on a run that installed the release one, so this line is the authoritative one.
printf 'Tested APK (the file this script installed): %s %s bytes sha256 %s\n' "$(basename "$APK")" "$(stat -c%s "$APK" 2>/dev/null || echo '?')" "$(sha256sum "$APK" | cut -d' ' -f1)" >> "$OUT/results.md"
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
# Landscape, the orientation the user codes in, and no soft keyboard over the pane.
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2
adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >/dev/null 2>&1

# The same 330 KB markdown the preview rows open: a real document, not a page of lorem ipsum.
python3 - <<'PYX'
import random
random.seed(7)
out=["# Preview Title\n"]
out.append("\n## Breaks\n\nsoft break line one of one paragraph\nsoft break line two of the same paragraph\nsoft break line three of the same paragraph\n\nhard break line one  \nhard break line two after a hard break\n\nbackslash hard break line one\\\nbackslash hard break line two after a backslash break\n")
out.append("```kotlin\n" + "".join("val codeLine%03d = %d\n" % (n, n) for n in range(1, 121)) + "```\n")
i=0
while sum(map(len,out))<330000:
    i+=1
    out.append("\n## Section %d\n\nSome **bold** and *italic* text with `code` and a [link](http://x.test/%d) and ~~strike~~ words to fill the line number %d.\n\n- item one %d\n- item two with **bold**\n  - nested item\n1. first\n2. second\n\n```kotlin\nfun f%d(x: Int) = x * %d\n```\n\n| a | b |\n|---|---|\n| %d | **%d** |\n"%(i,i,i,i,i,i,i,i))
open('/tmp/big.md','w').write(''.join(out))
PYX
BIG=$(stat -c%s /tmp/big.md)
adb push /tmp/big.md /sdcard/Download/big.md >/dev/null
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/big.md >/dev/null 2>&1
sleep 3
adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1
viewdoc big.md
waitnode pv0 'big\.md' && res H0 "the 330 KB file is open as a tab, so the keypress has a document to preview ($BIG bytes)" 1 "pv0.xml" \
                     || res H0 "the 330 KB file is open as a tab, so the keypress has a document to preview ($BIG bytes)" 0 "pv0.xml"
sleep 2

# --- the two clocks -------------------------------------------------------------------------
# KPPreview lines with epoch seconds: the wall-clock half of the measurement. Filtered into its own
# file so the artifact carries exactly what the timing was read from.
adb logcat -c
( adb logcat -v epoch | grep --line-buffered 'KPPreview' > "$OUT/kppreview-epoch.log" ) &
GREPPID=$!
( adb logcat -v threadtime > "$OUT/logcat-full.txt" ) &
LCPID=$!
sleep 2

adb shell rm -f /sdcard/head.mp4
( adb shell screenrecord --time-limit 8 --bit-rate 12000000 /sdcard/head.mp4 ) &
REC=$!
sleep 1.2
adb shell input keycombination $CTRL $SHIFT $V
wait $REC 2>/dev/null || true
sleep 1
adb pull /sdcard/head.mp4 "$OUT/head.mp4" >/dev/null 2>&1
sleep 2
kill $GREPPID $LCPID 2>/dev/null || true
wait $GREPPID $LCPID 2>/dev/null || true

ffmpeg -loglevel error -y -i "$OUT/head.mp4" -vsync 0 "$OUT/frame-%04d.png"
# one pts per frame in frame order: with VFR this is the only honest time axis in the file
ffprobe -v error -select_streams v:0 -show_entries frame=pts_time -of csv=p=0 "$OUT/head.mp4" > "$OUT/pts.csv"
python3 - "$OUT" <<'PY'
import sys, os, subprocess
out = sys.argv[1]
pts = [l.strip() for l in open(os.path.join(out, "pts.csv")) if l.strip()]
frames = sorted(f for f in os.listdir(out) if f.startswith("frame-") and f.endswith(".png"))
def sig(name):
    r = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", os.path.join(out, name),
                        "-vf", "scale=48:48,format=gray", "-f", "rawvideo", "-"], capture_output=True)
    return r.stdout
sigs = [sig(f) for f in frames]
def delta(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / max(1, len(a))
# Every change point above the threshold is reported. No minimum gap: a minimum gap of 3 frames
# swallowed the second of two paints 14 ms apart, which is exactly the pair this row exists to show
# (the plain-text placeholder, then the parsed head), and it put the FIRST PAINT label on the placeholder.
picked = [i for i in range(1, len(frames)) if delta(sigs[i - 1], sigs[i]) > 3.0]
report = ["frames %d, pts %s .. %ss" % (len(frames), pts[0] if pts else "?", pts[-1] if pts else "?")]
for n, i in enumerate(picked):
    t = pts[i] if i < len(pts) else "?"
    name = "change-%02d-frame%04d-pts%ss.png" % (n + 1, i + 1, t.replace(".", "_"))
    os.rename(os.path.join(out, frames[i]), os.path.join(out, name))
    report.append("change %2d  frame %4d  pts %8ss  %s" % (n + 1, i + 1, t, name))
if len(picked) >= 2:
    t0, t1 = float(pts[picked[0]]), float(pts[picked[1]])
    report.append("gap from change 1 to change 2: %.3fs of video, %d frames" % (t1 - t0, picked[1] - picked[0]))
report.append("which change point is the parsed render is read off the saved frames, not asserted here")
open(os.path.join(out, "changes.txt"), "w").write("\n".join(report) + "\n")
print("\n".join(report))
PY
ffmpeg -loglevel error -y -i "$OUT/head.mp4" -vf "select='lt(n,40)',scale=240:-1,tile=5x8" -frames:v 1 "$OUT/sheet-first-40-frames.png"

# --- the wall-clock half: the app's own KPPreview lines, epoch seconds ----------------------
python3 - "$OUT" <<'PY'
import sys, os, re
out = sys.argv[1]
lines = [l.strip() for l in open(os.path.join(out, "kppreview-epoch.log"), errors="replace") if "KPPreview" in l]
def val(pat):
    for l in lines:
        m = re.search(pat, l)
        if m: return l, m
    return None, None
def epoch(l):
    m = re.match(r"^\s*([0-9]+(?:\.[0-9]+)?)", l)
    return float(m.group(1)) if m else None
want = [("open", r"t=open bytes:(\d+)"), ("head", r"t=head:(\d+) queued:(\d+) blocks:(\d+) bytes:(\d+)"),
        ("headpost", r"t=headpost items:(\d+)"), ("tail", r"t=tail:(\d+) items:(\d+)"),
        ("fullpost", r"t=fullpost items:(\d+)")]
found = {}
for name, pat in want:
    l, m = val(pat)
    if l: found[name] = (l, m)
rows = []
if not found:
    rows.append("| H1 | the KPPreview lines are in logcat for this keypress | FAIL | no KPPreview line in kppreview-epoch.log; the trace build was not the one installed, or the pane never opened |")
else:
    order = [k for k in ("open", "head", "headpost", "tail", "fullpost") if k in found]
    e = {k: epoch(found[k][0]) for k in order}
    seq_ok = all(e[a] is not None and e[b] is not None and e[a] <= e[b] for a, b in zip(order, order[1:]))
    missing = [k for k in ("open", "head", "headpost", "tail", "fullpost") if k not in found]
    ev = "; ".join("%s at %.3f" % (k, e[k]) for k in order if e[k] is not None)
    rows.append("| H1 | the KPPreview lines exist and are in order: t=open, t=head, t=headpost, t=tail, t=fullpost | %s | %s%s |" % (
        "PASS" if (seq_ok and not missing) else "FAIL", ev, ("; missing " + ",".join(missing)) if missing else ""))
    if "open" in found and "headpost" in found:
        rows.append("| H2 | wall clock, keypress to the head reaching the UI (first paint) | MEASURE | %.0f ms |" % ((e["headpost"] - e["open"]) * 1000))
    if "open" in found and "fullpost" in found:
        rows.append("| H3 | wall clock, keypress to the whole document reaching the UI | MEASURE | %.0f ms |" % ((e["fullpost"] - e["open"]) * 1000))
    if "head" in found:
        m = found["head"][1]
        rows.append("| H4 | the head parse itself: parse ms, time queued behind the executor, blocks, bytes | MEASURE | parse %s ms, queued %s ms, blocks %s, bytes %s |" % (m.group(1), m.group(2), m.group(3), m.group(4)))
    if "tail" in found:
        m = found["tail"][1]
        rows.append("| H5 | the tail parse, on top of the head | MEASURE | %s ms, %s items |" % (m.group(1), m.group(2)))
open(os.path.join(out, "results.md"), "a").write("\n".join(rows) + "\n")
print("\n".join(rows))
PY

# the frame half, as rows: numbers only, never "ms after the keypress"
FRAMES=$(head -1 "$OUT/changes.txt" 2>/dev/null)
NCH=$(grep -c '^change ' "$OUT/changes.txt" 2>/dev/null || echo 0)
if [ -s "$OUT/head.mp4" ] && [ -s "$OUT/changes.txt" ]; then
  meas HF1 "the video decodes and every frame has a pts, so the change points have a time axis" "$FRAMES"
  meas HF2 "change points in the clip: every one above threshold, with its frame and pts, and the gap between the first two" "$(tr '\n' ' ' < "$OUT/changes.txt" | cut -c1-600)"
  res HF3 "the keypress produced a change on screen (the pane painted something)" $([ "$NCH" -ge 1 ] && echo 1 || echo 0) "$NCH change points in changes.txt; frames in change-*.png"
else
  res HF1 "the video decodes and the change points were found" 0 "head.mp4 or changes.txt missing or empty"
fi
shot hf-last
echo "artifacts in $OUT: results.md changes.txt pts.csv change-*.png head.mp4 sheet-first-40-frames.png kppreview-epoch.log logcat-full.txt"
