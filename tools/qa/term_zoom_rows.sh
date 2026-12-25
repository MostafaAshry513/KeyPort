#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal zoom row: Ctrl+= makes the terminal bigger AND tells the shell.
# Usage: term_zoom_rows.sh app-debug.apk outdir
#
# What was missing: the pane built its renderer at a hardcoded 14 and nothing changed it, so Ctrl+= made the editor
# bigger and left the terminal alone. The row measures both halves of the fix, because the second one is where a
# bigger terminal goes wrong: `stty size` prints the rows and columns THE SHELL thinks it has, so a pane that grows
# its glyphs without re-reporting leaves the shell drawing to the old width - ls, top and vim wrap in the wrong place.
#
# EXPECT=fix (default): the row must pass. EXPECT=nozoom: the same steps against a build whose setTextSize returns
# immediately (tools/qa/mutations/term-zoom-off.patch), where the row must come back RED.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-tz-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
declare -A K=([enter]=66 [j]=38 [equals]=70)
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
dump()  { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/$1.xml" 2>/dev/null; cat "$OUT/$1.xml"; }
. "$(dirname "$0")/lib/anr.inc.sh"

anr_suppress "$OUT" setup || true

# lib/row_cells.inc.sh CALLS alive() AND THIS DRIVER DEFINED IT NOWHERE - lib_closure_check named it the minute the file
# landed, and the four terminal drivers already carry this body for the same reason: a dead app must read as a dead app and
# never as a product FAIL.
alive() { adb shell pidof $PKG >/dev/null; }   # same body as the four terminal drivers and accept_rows   # SOURCING IS NOT SETUP: without this the ANR dialog can sit over the app and every row reads NO-SIGNAL.
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # the one quote-aware reader of a dump's text
. "$(dirname "$0")/lib/row_window.inc.sh"   # the row window: a row reads only the lines it wrote
# resn() IS THE LIBRARY'S EMITTER, NOT A COPY OF IT. This driver carried its own body, and that body was a fifth copy of a
# row writer the library already owns - it also turned a dead app and a crash into a product FAIL, which is the defect
# caret_rows' resn names from run 48225957126: a FAIL whose own evidence begins NO-SIGNAL is a verdict on a feature nobody
# measured. lib/rows.inc.sh is the emitter, and plain_copies named this file the moment the copy landed.
. "$(dirname "$0")/lib/rows.inc.sh"
# THE READER IS THE LIBRARY'S. A private `<node [^>]*>` match stops at the first '>' inside a quoted attribute,
# and a terminal screen holds shell redirects, so the pane node parsed as if it carried nothing and this row judged the
# pane on an empty read. window_lint named this line; text_attrs_node_text is the quote-aware match, and its sidecar
# records which attribute the text came from instead of implying it.
node_text() { dump "$1" >/dev/null; text_attrs_node_text "$OUT/$1.xml" "$OUT/$1.textsrc.txt" app.keyport.ide.TerminalPane both; }
# The last "rows cols" pair the shell printed. stty reads it from the tty, so this is the shell's own view.
size_pair() { printf '%s\n' "$1" | grep -Eo '^[0-9]+ [0-9]+$' | tail -1; }
zoom_ok() { # before after -> the columns shrank (bigger glyphs, fewer of them) and the rows did not grow
  local r1 c1 r2 c2
  set -- "$1" "$2"
  r1=${1% *}; c1=${1#* }; r2=${2% *}; c2=${2#* }
  [ -n "$r1" ] && [ -n "$r2" ] && [ "$c2" -lt "$c1" ] && [ "$r2" -le "$r1" ] && echo 1 || echo 0
}

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done
ctrl j; sleep 3
line "stty size"; sleep 3
BEFORE=$(size_pair "$(node_text tz-before)")
if [ -z "$BEFORE" ]; then
  row="| TERM-ZOOM | Ctrl+= enlarges the terminal and re-sizes the shell | NO-SIGNAL: the shell never printed a rows/cols pair, so the tty size could not be read | tz-before.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi
ctrl equals; sleep 1; ctrl equals; sleep 3
line "stty size"; sleep 3
AFTER=$(size_pair "$(node_text tz-after)")
res TERM-ZOOM "Ctrl+= twice: the shell's own tty shrank in columns and did not grow in rows (before '${BEFORE}', after '${AFTER:-none}'; a pane that enlarges its glyphs without re-reporting leaves the shell at the old width)" "$(zoom_ok "$BEFORE" "${AFTER:-0 0}")" "tz-before.xml tz-after.xml"

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
if [ "$EXPECT" = nozoom ]; then
  grep -q "| TERM-ZOOM |.*| PASS |" "$OUT/results.md" && { echo "QA CONTROL FAILED: the row passed on a build whose setTextSize does nothing, so it does not measure zoom"; exit 1; }
  echo "EXPECT=nozoom: the row went red on the build without the size change, which is what this leg asks for"; exit 0
fi
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
