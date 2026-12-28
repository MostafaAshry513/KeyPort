#!/usr/bin/env bash
# KeyPort preview scale measure. MEASUREMENT ONLY: no gate row, no matrix entry, no PASS/FAIL verdict.
# How long the preview takes to show parsed markdown at two document sizes, on two APKs in the same job.
# Usage: preview_scale.sh <after-apk> <before-apk> [out-dir]
#
# A run that cannot establish its starting point has no result to report, and this file now says so with an exit
# code. It did not always: run 47617171102 installed neither APK, wrote BOOT FAIL and INSTALL FAIL, had every one
# of its 14 after-samples hit the poll cap, and still finished SUCCESS, so a comparison between two
# timeouts looked like a comparison between two builds. Two rules, and they are the point of the file:
#   1. PREFLIGHT, IDENTITY, BOOT, INSTALL and OPEN are prerequisites. Any of them FAIL, or no sample being
#      verified at all, writes a RESULT row saying there is no comparison and exits nonzero. A run whose
#      prerequisite failed must never return success.
#   2. A sample is a MEASURE only when the rendered title was actually seen, or the end of the document was
#      reached. A poll that hits its cap is a TIMEOUT row with no millisecond figure, and it never enters
#      samples.tsv or the medians.
# The red control for this file is a run with a deliberately broken before-APK path: it must exit nonzero, and it
# now fails at PREFLIGHT in seconds instead of after half an hour of polling.
#
# Why the criterion is a dump and not a log line: main prints no preview timing at all, so any number that
# exists on both builds has to come from the screen. The pane is showing the parsed model when a node's text
# is the rendered heading exactly ("Scale Large Title"), which no stand-in can produce - main draws the raw
# first lines dimmed ("# Scale Large Title" with the hash), the split build draws "Rendering preview...".
# Where the build prints KPPreview stage lines they are recorded beside the dump number, and they are the
# breakdown, not the comparison.
#
# Two fixtures: about 700 KB (the size the bench uses) opened ten times, and about 4.5 MB opened four times,
# because the claim under test is that the head path keeps first content flat as the document grows.
APK_A=$1; APK_B=$2; OUT=${3:-scale-out}; PKG=app.keyport.ide
# Knobs for the single-sample probe: one size, one open, a generous poll budget, and only the side under test.
# The scale defaults are the full run - two fixtures, ten and four opens, 90 polls per open.
SIDES=${SIDES:-after}; SPECS=${SPECS:-small:1}; POLLS=${POLLS:-240}   # probe defaults: one sample, one size, ~4x the poll budget
. "$(dirname "$0")/lib_cell.sh"
mkdir -p "$OUT"; : > "$OUT/results.md"; : > "$OUT/samples.tsv"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
anr_suppress "$OUT" setup || true
printf '| Step | What it shows | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
CTRL=113; SHIFT=59
declare -A K=([v]=50 [esc]=111 [end]=123)
cshift(){ adb shell input keycombination $CTRL $SHIFT ${K[$1]}; }
key()   { adb shell input keyevent "${K[$1]}"; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
pane()  { texts "$1" | grep -qx "$2"; }
alive() { adb shell pidof $PKG >/dev/null; }
# THE CRASH READER IS THE LIBRARY'S (lib/anr.inc.sh), AND IT READS A WINDOW. This file carried its own copy, and the
# copy was the last reader in tools/qa that matched the bare string "ANR in <pkg>" anywhere in a log: any line quoting
# those words - a dumpsys capture, another process's message about this app - red a sample the framework never called
# unresponsive. The library's reader requires the framework's own tag, unions in the native-crash shape this copy did
# not read, and takes the log's length at the sample's start so one sample's crash cannot be charged to the next. The
# per-side filename and the side argument went with the copy: the log is $OUT/logcat-full.txt, truncated at each side's
# start, and a sample names the line it may read from.
row() { echo "| $1 | $2 | $3 | $(cell "$4") |" >> "$OUT/results.md"; echo "$1 $3 $4"; }
# A prerequisite row, unlike an ordinary one, decides the run's exit code. See rule 1 in the header.
PREREQ_FAIL=0
prereq() { row "$1" "$2" "$3" "$4"; [ "$3" = FAIL ] && PREREQ_FAIL=1; return 0; }
# Preflight, before anything touches the device: both APKs have to exist as files. This is what makes the red
# control cheap - a broken path fails here in seconds rather than after the other side has been measured.
# It sits after row()/prereq() because it writes rows through them, and before every adb call in this file.
for _pair in "after:$APK_A" "before:$APK_B"; do
  _side=${_pair%%:*}; _apk=${_pair#*:}
  if [ -f "$_apk" ] && [ -s "$_apk" ]; then
    prereq PREFLIGHT "$_side APK path is a readable file: $_apk" PASS "$(stat -c%s "$_apk" 2>/dev/null) bytes"
  else
    prereq PREFLIGHT "$_side APK path is a readable file: $_apk" FAIL "missing or empty, so nothing can be measured"
  fi
done
if [ "$PREREQ_FAIL" = 1 ]; then
  row RESULT "no comparison: an APK path is missing, so no build was measured" FAIL "preflight failed; exiting nonzero"
  echo "preview_scale: preflight failed, no measurement, exiting nonzero" >&2
  exit 1
fi
# The device is touched for the first time here, after both APK paths are known to be real files.
adb wait-for-device
adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
ms()  { python3 -c "print(int(round(($2-$1)*1000)))"; }
tap_text() {
  # THE READ IS THE LIBRARY'S, SO A NULL-ROOT DUMP IS RETRIED (main's code-only backlog, item 2). A bare
  # `uiautomator dump` + `exec-out cat` leaves yesterday's file in place when the dump fails, and the row then reads a screen
  # that is not on the device; dump() deletes the device file before every attempt and retries DUMP_ATTEMPTS times.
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
tapt() { local xy; xy=$(tap_text "$1" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
waitnode(){ local i; for i in $(seq 1 30); do tap_text "$1" "$2" >/dev/null && return 0; sleep 0.5; done; return 1; }
viewdoc() { adb shell am start -a android.intent.action.VIEW_DOWNLOADS >/dev/null 2>&1; sleep 4; tapt "vd-$1" "^$1\$" || tapt "vd2-$1" "$1"; sleep 2; tapt vchoose '^KeyPort$'; tapt vonce '^Just once$'; sleep 4; }

# The two fixtures. Same shape as the preview rows' big.md, sized to the two numbers under discussion, each
# with its own rendered title and an end marker so the end-of-document jump is readable.
python3 - <<'PYX'
def doc(title, target, endmark):
    out=["# %s\n" % title]
    out.append("\n## Breaks\n\nsoft break line one of one paragraph\nsoft break line two of the same paragraph\n")
    out.append("```kotlin\n" + "".join("val codeLine%03d = %d\n" % (n, n) for n in range(1, 121)) + "```\n")
    i=0
    while sum(map(len,out)) < target:
        i+=1
        out.append("\n## Section %d\n\nSome **bold** and *italic* text with `code` and a [link](http://x.test/%d) and ~~strike~~ words to fill the line number %d.\n\n- item one %d\n- item two with **bold**\n  - nested item\n1. first\n2. second\n\n```kotlin\nfun f%d(x: Int) = x * %d\n```\n\n| a | b |\n|---|---|\n| %d | **%d** |\n"%(i,i,i,i,i,i,i,i))
    out.append("\n%s\n" % endmark)
    return ''.join(out)
open('/tmp/scale_small.md','w').write(doc('Scale Small Title', 700000, 'SCALE-SMALL-END'))
open('/tmp/scale_large.md','w').write(doc('Scale Large Title', 4500000, 'SCALE-LARGE-END'))
PYX
SMALL_B=$(stat -c%s /tmp/scale_small.md); LARGE_B=$(stat -c%s /tmp/scale_large.md)
row DOC "the two fixtures as generated: $SMALL_B bytes and $LARGE_B bytes" INFO "/tmp/scale_small.md /tmp/scale_large.md"
for f in scale_small.md scale_large.md; do fixture_push /tmp/$f $f; adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$f >/dev/null 2>&1; done
sleep 3

# One open: press Ctrl+Shift+V, poll until the rendered title is on screen, then END until the end marker is.
# Every poll writes its own dump, so the sample carries the poll count and the dump cost it paid.
measure() {   # side doc idx title endmark
  local side=$1 doc=$2 idx=$3 title=$4 endmark=$5
  local tag="$side-$doc-$idx" cold=warm
  [ "$idx" = 1 ] && cold=cold
  adb logcat -c
  # THE WINDOW THIS SAMPLE MAY CALL ITS OWN: the log's length when the sample started. Taken before t0 so it costs the
  # measurement nothing, and passed to the library's crashed(), which refuses to read without one.
  local win; win=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0)
  ( adb logcat -v threadtime | grep --line-buffered 'KPPreview' > "$OUT/$tag.kp.log" ) &
  local lp=$!
  local t0 t1 got=0 polls=0 i
  t0=$(date +%s.%N); cshift v
  # Cold open only: what the pane shows before any parse finishes. The stand-in question (a large file must
  # never be blank) is answered by this dump and screenshot, and the sample's title_ms carries the cost of
  # taking them, so it is marked and the warm samples stay clean.
  local first_raw=0 first_rp=0 fpcap=0
  if [ "$cold" = cold ]; then
    fpcap=1
    shot "$tag-first"
    dump "$tag-first" >/dev/null
    grep -q 'text="# Scale' "$OUT/$tag-first.xml" && first_raw=1
    grep -q 'Rendering preview' "$OUT/$tag-first.xml" && first_rp=1
  fi
  for i in $(seq 1 "$POLLS"); do
    polls=$i
    if pane "$tag" "$title"; then got=1; break; fi
  done
  t1=$(date +%s.%N)
  local title_ms; title_ms=$(ms "$t0" "$t1")
  # End: the model is complete when the document's last line is reachable. Pressed again each round because a
  # press inside the head window lands on a list that is still growing.
  local end_ok=0 end_ms=0 e0 e1 ep=0
  e0=$(date +%s.%N)
  for i in $(seq 1 25); do
    ep=$i
    key end
    if pane "$tag-end" "$endmark"; then end_ok=1; break; fi
  done
  e1=$(date +%s.%N); end_ms=$(ms "$e0" "$e1")
  shot "$tag-final"
  kill $lp 2>/dev/null || true; wait $lp 2>/dev/null || true
  local stages; stages=$(sed 's/.*KPPreview //' "$OUT/$tag.kp.log" 2>/dev/null | tr '\n' ';' | cut -c1-400)
  [ -z "$stages" ] && stages='no KPPreview lines (build prints none)'
  local why=''
  alive || why=' app not running;'
  crashed "$win" && why="$why $(crash_note);"
  # Rule 2: a measurement only when the rendered title was seen, or the end of the document was reached.
  if [ "$got" = 1 ] || [ "$end_ok" = 1 ]; then
    row "S$idx" "$side $doc open $idx ($cold): rendered title on screen" MEASURE \
      "title_ms=$title_ms polls=$polls end_ms=$end_ms end_ok=$end_ok end_polls=$ep first_paint_capture=$fpcap standin_raw_lines=$first_raw standin_rendering_label=$first_rp stages=$stages$why"
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$side" "$doc" "$idx" "$cold" "$title_ms" "$polls" "$end_ms" "$end_ok" >> "$OUT/samples.tsv"
  else
    row "S$idx" "$side $doc open $idx ($cold): the rendered title never appeared within the poll cap" TIMEOUT \
      "title_ms=not measured polls=$polls (cap) end_ms=$end_ms end_ok=$end_ok first_paint_capture=$fpcap standin_raw_lines=$first_raw standin_rendering_label=$first_rp stages=$stages$why"
  fi
  # Close the pane and wait for it to be gone, so the next open starts from the editor.
  for i in $(seq 1 10); do key esc; pane "$tag-close" "$title" || break; done
  sleep 0.5
}

run_side() {   # side apk
  local side=$1 apk=$2 f
  adb install -r -t "$apk" >/dev/null || { prereq INSTALL "$side APK installs" FAIL "adb install failed for $apk"; return 1; }
  local ver sha sz
  ver=$(adb shell dumpsys package $PKG | grep -m1 versionCode | tr -d ' \r')
  sz=$(stat -c%s "$apk" 2>/dev/null || echo '?'); sha=$(sha256sum "$apk" | cut -d' ' -f1)
  prereq IDENTITY "$side APK: $(basename "$apk") $sz bytes sha256 ${sha:0:16} $ver" INFO "$apk"
  adb root >/dev/null 2>&1; sleep 2; adb wait-for-device
  adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
  adb shell wm size 1604x720; adb shell wm density 280; sleep 4
  for f in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$f"; done; sleep 2
  adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
  adb shell pm grant $PKG android.permission.POST_NOTIFICATIONS >/dev/null 2>&1
  adb logcat -c; adb logcat -v threadtime > "$OUT/logcat-full.txt" &   # truncated per side: a sample's window starts at 0
  echo $! > "$OUT/lc-$side.pid"
  # small: ten opens; large: four. The app is cleared once per fixture, so open 1 is the cold one.
  local doc name n i
  for spec in $SPECS; do
    doc=${spec%%:*}; n=${spec##*:}
    if [ "$doc" = small ]; then name=scale_small.md; title='Scale Small Title'; endmark='SCALE-SMALL-END'
    else name=scale_large.md; title='Scale Large Title'; endmark='SCALE-LARGE-END'; fi
    adb shell pm clear $PKG >/dev/null; adb shell am force-stop $PKG; sleep 1
    adb shell am start -n $PKG/.MainActivity >/dev/null
    local up=0
    for i in $(seq 1 60); do texts boot | grep -qE 'Ln [0-9]+, Col' && { up=1; break; }; sleep 0.5; done
    prereq BOOT "$side $doc: the editor is up before opening ($name)" "$([ "$up" = 1 ] && echo PASS || echo FAIL)" "boot.xml"
    viewdoc "$name"
    # A fixture that never opens has no samples. Recording that as a prerequisite stops ten opens from spending
    # three minutes each on a pane that was never there, and stops the run from reporting success afterwards.
    if waitnode "tab-$side-$doc" '^scale_(small|large)\.md$'; then
      prereq OPEN "$side $doc: the document tab is open before the samples" PASS "tab-$side-$doc.xml"
    else
      prereq OPEN "$side $doc: the document tab is open before the samples" FAIL "the tab never appeared in the dump"
      continue
    fi
    sleep 2
    for i in $(seq 1 "$n"); do measure "$side" "$doc" "$i" "$title" "$endmark"; done
  done
  kill "$(cat "$OUT/lc-$side.pid")" 2>/dev/null || true
}

case " $SIDES " in *" after "*)  run_side after  "$APK_A" || true;; esac   # its own prerequisite rows carry the failure; the gate below decides the exit
case " $SIDES " in *" before "*) run_side before "$APK_B" || true;; esac

# Rule 1 again, now for the device side: if any prerequisite failed, or no sample was verified, there is no
# comparison and the medians are not computed. The results file says that in one row rather than leaving a table
# of timeouts that reads like a result.
if [ "$PREREQ_FAIL" = 1 ]; then
  row RESULT "no comparison: a prerequisite row failed, so the medians were not computed" FAIL "see the FAIL rows above; exiting nonzero"
  echo "preview_scale: prerequisite failed, no comparison, exiting nonzero" >&2
  exit 1
fi
if [ ! -s "$OUT/samples.tsv" ]; then
  row RESULT "no comparison: every open hit the poll cap, so no sample was verified" FAIL "samples.tsv is empty; exiting nonzero"
  echo "preview_scale: no verified sample, no comparison, exiting nonzero" >&2
  exit 1
fi

# The summary: per side and size, the median of the ten (or four) samples, with the poll cost beside it so a
# reader can see the resolution the number was measured at.
python3 - "$OUT" <<'PYX'
import statistics, sys, os
out = sys.argv[1]
rows = [l.rstrip('\n').split('\t') for l in open(os.path.join(out, 'samples.tsv')) if l.strip()]
by = {}
for side, doc, idx, cold, title_ms, polls, end_ms, end_ok in rows:
    by.setdefault((side, doc), []).append((int(title_ms), int(polls), int(end_ms), int(end_ok), cold))
lines = []
for (side, doc), v in sorted(by.items()):
    t = [x[0] for x in v]; p = [x[1] for x in v]; e = [x[2] for x in v]
    lines.append('| SUM | %s %s: title_ms median=%d min=%d max=%d (n=%d), dump polls median=%d, end_ms median=%d, end reached %d/%d | MEASURE | samples.tsv |'
                 % (side, doc, statistics.median(t), min(t), max(t), len(t), statistics.median(p),
                    statistics.median(e), sum(x[3] for x in v), len(v)))
for (side, doc) in sorted(by):
    cold = [x[0] for x in by[(side, doc)] if x[4] == 'cold']
    warm = [x[0] for x in by[(side, doc)] if x[4] == 'warm']
    lines.append('| SPLIT | %s %s: cold title_ms=%s, warm title_ms median=%s | MEASURE | samples.tsv |'
                 % (side, doc, cold[0] if cold else '?', statistics.median(warm) if warm else '?'))
with open(os.path.join(out, 'results.md'), 'a') as f:
    for l in lines: f.write(l + '\n')
print('\n'.join(lines))
PYX
