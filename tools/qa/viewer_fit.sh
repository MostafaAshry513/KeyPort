#!/usr/bin/env bash
# BDFIT capture: opens the read-only big viewer on big12.txt in the landscape phone the other geometry tests use,
# at font_scale 1.0, 1.3 and 1.5, dumps the UI and runs tools/qa/viewer_fit.py on each dump.
# viewer_fit.py was UNPROVEN (its selectors came from BigViewer.kt, not from a dump); this script is what proves or
# breaks it. Usage: viewer_fit.sh app-debug.apk outdir
APK=$1; OUT=${2:-viewer-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"; : > "$OUT/bdfit.txt"
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression: put, read back, ledger
anr_suppress "$OUT" setup || true
printf '| Row | What it shows | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([o]=43 [g]=35)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
alive() { adb shell pidof $PKG >/dev/null; }
crashed(){
  grep -A3 "FATAL EXCEPTION" "$OUT/logcat-full.txt" | grep -q "Process: $PKG" && return 0
  grep -q "ANR in $PKG" "$OUT/logcat-full.txt" && return 0
  grep -q "Cmdline: $PKG\$" "$OUT/logcat-full.txt" && return 0
  return 1; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
res() { local r=PASS; [ "$3" = 1 ] || r=FAIL
  alive || { r=FAIL; set -- "$1" "$2" 0 "app not running; $4"; }
  crashed && { r=FAIL; set -- "$1" "$2" 0 "crash in logcat; $4"; }
  echo "| $1 | $2 | $r | $4 |" >> "$OUT/results.md"; echo "$1 $r $4"; }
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
fresh() { adb shell am force-stop $PKG; [ "$1" = clear ] && adb shell pm clear $PKG >/dev/null; sleep 1
  adb shell am start -n $PKG/.MainActivity >/dev/null
  for i in $(seq 1 30); do sleep 1; dump boot; grep -q 'Ln [0-9]*, Col' "$OUT/boot.xml" && break
    grep -q "isn't responding" "$OUT/boot.xml" && { tapt anr 'Wait|Close app|OK'; adb shell am start -n $PKG/.MainActivity >/dev/null; }; done; sleep 1; }
# The picker is driven from the dump, never from fixed coordinates: the filename is tapped wherever it lands, and a
# swipe toward the top of the list (landscape, 720 px tall) brings later entries into view.
saf_open() { # name
  adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/$1 >/dev/null 2>&1; sleep 2
  adb shell am force-stop com.google.android.documentsui; fresh; ctrl o; sleep 5
  local n=0 ok=0
  while [ $n -lt 6 ]; do tapt "saf_${1}_$n" "^$1\$" && { ok=1; break; }; adb shell input swipe 800 620 800 200 300; sleep 1; n=$((n+1)); done
  if [ $ok = 0 ]; then tapt "saf_${1}_b" 'Show roots|Open drawer|Navigate up'; tapt "saf_${1}_c" '^Downloads$'; n=0
    while [ $n -lt 6 ]; do tapt "saf_${1}_d$n" "^$1\$" && { ok=1; break; }; adb shell input swipe 800 620 800 200 300; sleep 1; n=$((n+1)); done; fi
  sleep 8
  return $((1-ok)); }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
# Landscape: the same pinned phone the diff-pane geometry rows use (802x360 dp at xhdpi).
adb shell settings put system accelerometer_rotation 0; adb shell settings put system user_rotation 1; sleep 3
adb shell wm size 1604x720; adb shell wm density 280; sleep 4
export KP_DENSITY=280   # viewer_fit.py: the footer's 8 dp padding is 8 x density / 160 px
for ime in $(adb shell ime list -s | tr -d '\r'); do adb shell ime disable "$ime"; done; sleep 2
# big12.txt: 400000 lines, the same fixture R01 uses for the read-only viewer.
python3 -c "open('/tmp/big12.txt','w').write(''.join('line of text %d abcdefghijklmnop\n'%i for i in range(400000)))"
adb push /tmp/big12.txt /sdcard/Download/big12.txt >/dev/null || { echo '| FIXTURE | big12.txt pushed | FAIL | adb push failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
echo '| FIXTURE | big12.txt is on the device | PASS | 12 MB, 400000 lines |' >> "$OUT/results.md"

for fs in 1.0 1.3 1.5; do
  adb shell settings put system font_scale $fs; sleep 4
  fresh clear
  if ! saf_open big12.txt; then
    res "BDFIT-fs$fs" "the big viewer opened on big12.txt at font_scale $fs" 0 "picker never handed the file to the app"
    dump "vf-$fs"; shot "vf-$fs"; continue
  fi
  sleep 4; dump "vf-$fs"; shot "vf-$fs"
  V=$(grep -c 'read-only viewer' "$OUT/vf-$fs.xml"); R=$(grep -c 'line of text 0' "$OUT/vf-$fs.xml")
  res "BDFIT-fs$fs" "the big viewer shows big12.txt at font_scale $fs" $([ "$V" -gt 0 ] && [ "$R" -gt 0 ] && echo 1 || echo 0) "viewer nodes $V, first-line nodes $R"
  echo "== fs$fs: $(adb shell wm density | tr -d '\r') $(adb shell settings get system font_scale | tr -d '\r')" >> "$OUT/bdfit.txt"
  python3 tools/qa/viewer_fit.py "$OUT/vf-$fs.xml" "fs$fs" >> "$OUT/bdfit.txt" 2>&1
  VRES=$(tail -1 "$OUT/bdfit.txt")
  case "$VRES" in *'-> PASS'*) ok=1;; *) ok=0;; esac
  res "BDFIT-fs$fs" "the last row clears the footer at font_scale $fs (viewer_fit.py)" $ok "$VRES"
done

adb shell settings put system font_scale 1.0; sleep 2
echo '--- bdfit.txt ---' >> "$OUT/results.md"
sed 's/^/    /' "$OUT/bdfit.txt" >> "$OUT/results.md"
kill $LCPID 2>/dev/null
echo "viewer_fit: done"; cat "$OUT/bdfit.txt"
