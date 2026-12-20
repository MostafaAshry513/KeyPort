#!/usr/bin/env bash
# KeyPort applet rows: the BusyBox applets a session needs actually RUN on the device, not just link.
# Usage: term_applets_rows.sh app-debug.apk outdir
#
# AppletInstallTest proves on the build host that the shipped binary carries the applets and that the install is
# complete. It cannot prove they execute on Android: the binary ships as libbusybox.so inside the APK, the applet
# symlinks live in the app's files directory, and the PATH is the one LocalShell.env builds. A noexec mount, a SELinux
# denial or a PATH without that directory leaves a complete install whose commands do not run - and every one of those
# reads as "the shell is broken" with nothing saying which part.
#
# Three rows, each read off the pane's own accessibility node so the verdict is what the user sees: a file round trip
# through mkdir/cp/mv/rm/ls, a sort|uniq -c pipeline with awk/sed/cut, and sha256sum against a digest computed on the
# host. The predicates are in lib/term_applets.inc.sh and tools/qa/term_applets_selftest.sh runs them device-free.
APK=$1; OUT=${2:-ta-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([j]=38)
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_node(): the quote-aware node reader, one home
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/row_cells.inc.sh"

# alive() IS PART OF row_cells.inc.sh's CONTRACT AND IS NOT IN IT - see term_jobs_rows.sh. Without it every res() and
# resn() here answered 127 and wrote NO-SIGNAL, so this file could not produce a PASS at all.
alive() { adb shell pidof $PKG >/dev/null; }
. "$(dirname "$0")/lib/term_applets.inc.sh"
node_text() { dump "$1" >/dev/null; text_attrs_node "$OUT/$1.xml" "$OUT/$1.textsrc.txt" app.keyport.ide.TerminalPane both; }

# THE PANE PUBLISHES ITS SCREEN IN content-desc, so this reads BOTH text and content-desc: a row reading an attribute the
# pane does not publish is measuring nothing. And an empty read is the other half of that - it is NO-SIGNAL, never a pass.
pane_precondition() { # dump-id -> 0 with the pane's text, 1 and a NO-SIGNAL note when the read is empty
  local t; t=$(node_text "$1" 2>/dev/null) || true
  [ -n "$t" ] && { printf '%s\n' "$t"; return 0; }
  echo "| (precondition) | the terminal pane's text is non-empty | NO-SIGNAL | the pane node read empty from text AND content-desc in $1, so no row below it measured anything |" >> "$OUT/results.md"
  return 1; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done
ctrl j; sleep 3
line "echo applets-ready"; sleep 3

OPEN=$(node_text ta-open)
if [ -z "$OPEN" ] || [ "$(ta_has "$OPEN" 'applets-ready')" = 0 ]; then
  row="| APPLET-CORE | the applets a session needs run on the device | NO-SIGNAL: the TerminalPane node carried no prompt, so no shell answered | ta-open.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi

# The three fixtures are pushed, not typed: typing a pipeline through `input text` is a second thing that can fail.
cat > "$OUT/kp_core.sh" <<'EOF'
d=/sdcard/Download/kpapplet; mkdir -p $d; printf 'x\n' > $d/a.txt; cp $d/a.txt $d/b.txt; mv $d/b.txt $d/c.txt
ls $d | grep -q c.txt && echo APPLET-CORE-OK
rm -rf $d; [ -d $d ] || echo APPLET-GONE
EOF
cat > "$OUT/kp_text.sh" <<'EOF'
printf 'b\na\nb\n' | sort | uniq -c
printf 'one two three\n' | awk '{print $2}' | sed 's/wo/WO/' | cut -c1-3
echo TEXT-OK
EOF
cat > "$OUT/kp_hash.sh" <<'EOF'
printf kp | sha256sum | cut -c1-16
EOF
for f in kp_core.sh kp_text.sh kp_hash.sh; do adb push "$OUT/$f" /sdcard/Download/$f >/dev/null 2>&1; done

line "sh /sdcard/Download/kp_core.sh"; sleep 4
CORE=$(node_text ta-core)
res APPLET-CORE "mkdir/cp/mv/rm/ls on the device: the file survived the round trip and the directory was removed (expect APPLET-CORE-OK and APPLET-GONE)" "$(ta_core_ok "$CORE")" "ta-core.xml"

line "sh /sdcard/Download/kp_text.sh"; sleep 4
TEXT=$(node_text ta-text)
res APPLET-TEXT "sort | uniq -c, awk, sed and cut answer with the right text (expect '2 b', '1 a' and TEXT-OK)" "$(ta_text_ok "$TEXT")" "ta-text.xml"

WANT=$(printf kp | sha256sum | cut -c1-16)
line "sh /sdcard/Download/kp_hash.sh"; sleep 3
HASH=$(node_text ta-hash)
res APPLET-HASH "sha256sum on the device returns the digest of the same bytes on the host (expect ${WANT})" "$(ta_hash_ok "$HASH" "$WANT")" "ta-hash.xml"

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
