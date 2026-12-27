#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort terminal touch-scroll rows: a finger on the terminal scrolls its buffer, both ways.
# Usage: term_scroll_rows.sh app-debug.apk outdir
#
# Why this script exists. Touch scrolling has been in the pane since TouchScroll and the GestureDetector in
# TerminalPane.onTouchEvent, and no row anywhere asserted it: a finger that does nothing, or that scrolls once and
# then stops, read as a working terminal. The verdict is the pane's own accessibility node - the VISIBLE region of
# the buffer - so these rows read what the user sees, not a screenshot and not a repaint.
#
# The rows print a numbered block longer than the screen, read the node, swipe, read it again, and swipe back. The
# downward swipe must push the newest line out of the window and bring a numbered line that was not there into it;
# the return swipe must bring the newest line back. A pane that never moved passes neither, and a pane that moved
# once and froze passes the first and fails the second.
#
# The predicates live in tools/qa/lib/term_scroll.inc.sh and are run on their own by tools/qa/term_scroll_selftest.sh
# (device-free, including the near miss where the node returns the whole scrollback instead of the window).
#
# EXPECT=fix (default): both rows must pass.
# EXPECT=noscroll: the same steps against a build with the gesture removed (tools/qa/mutations/touch-scroll-off.patch).
# Both rows must come back RED, which is what makes them able to say anything about the feature.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
APK=$(apk_arg "$@") || exit 2; OUT=${2:-ts-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; sleep 1; }
declare -A K=([enter]=66 [j]=38)
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
line()  { txt "$1"; key enter; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
. "$(dirname "$0")/lib/term_scroll.inc.sh"
# THE WRITER IS NOT COPIED HERE. plain_copies_check counts a local res() against a budget, and this script had one for
# no reason: lib/row_cells.inc.sh carries the same writer the gate's members share, with the pipe sanitiser and the
# evidence check that a local copy would silently lack.
. "$(dirname "$0")/lib/text_attrs.inc.sh"  # text_attrs_node_text(): the quote-aware node reader, one home
. "$(dirname "$0")/lib/rows.inc.sh"        # resn(): the shared no-signal writer text_attrs_row calls
. "$(dirname "$0")/lib/anr.inc.sh"        # crashed(): the crash check the shared writer calls

anr_suppress "$OUT" setup || true   # SOURCING THE LIB IS NOT SETUP: without this the ANR dialog can sit over the app and every row reads NO-SIGNAL.
. "$(dirname "$0")/lib/row_cells.inc.sh"  # res(): the shared writer, not a copy of it

# alive() IS PART OF row_cells.inc.sh's CONTRACT AND IS NOT IN IT. res() and resn() call it to tell a dead app from a
# row that measured nothing, and this driver never defined it, so every one of its rows answered 127 and wrote
# NO-SIGNAL - lib_closure_check named it on 2026-12-20 and it means the file could not produce a PASS at all.
# Same definition as term_chords_rows.sh's, so the whole terminal family answers the question one way.
alive() { adb shell pidof $PKG >/dev/null; }
# The terminal's node text: the pane exposes its visible region under its own class name.
node_text() { # dump-id -> the text of the TerminalPane node, one line per line
  dump "$1" >/dev/null; text_attrs_node_text "$OUT/$1.xml" "$OUT/$1.textsrc.txt" app.keyport.ide.TerminalPane both; return 0
}
bounds() { # dump-id -> "x1 y1 x2 y2" of the terminal node
  dump "$1" >/dev/null; text_attrs_bounds "$OUT/$1.xml" app.keyport.ide.TerminalPane; }
swipe() { # x1 y1 x2 y2
  adb shell input swipe "$1" "$2" "$3" "$4" 400; sleep 2; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0

# The block: 40 numbered lines, written by a pushed script rather than typed, so the row spends its time scrolling.
cat > "$OUT/kp_scroll.sh" <<'EOF'
i=1
while [ $i -le 40 ]; do printf 'L%03d\n' "$i"; i=$((i+1)); done
EOF
fixture_push "$OUT/kp_scroll.sh" kp_scroll.sh
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done
ctrl j; sleep 3
line "sh /sdcard/Download/kp_scroll.sh"; sleep 4

BEFORE=$(node_text ts-before)
B=$(bounds ts-before)
if [ -z "$BEFORE" ] || [ -z "$B" ]; then
  line="| TERMSCROLL-DOWN | a finger on the terminal scrolls its buffer | NO-SIGNAL: the TerminalPane node carried no text, so no scroll could be read | ts-before.xml |"
  echo "$line" >> "$OUT/results.md"; echo "$line"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi
set -- $B; X=$(( ($1 + $3) / 2 )); YTOP=$(( $2 + ($4 - $2) / 4 )); YBOT=$(( $2 + 3 * ($4 - $2) / 4 ))

# TERMSCROLL-DOWN: finger down (older lines), the newest leaves the window.
swipe "$X" "$YTOP" "$X" "$YBOT"
AFTER=$(node_text ts-after)
OLDER=$(printf '%s\n' "$AFTER" | grep -E '^L[0-9]{3}$' | while read -r l; do printf '%s\n' "$BEFORE" | grep -qxF "$l" || { echo "$l"; break; }; done)
text_attrs_row TERMSCROLL-DOWN "a finger dragged down the terminal reveals older lines and pushes the newest out (before: L040 $(ts_has "$BEFORE" L040), after: L040 $(ts_has "$AFTER" L040), arrived: ${OLDER:-none}; expect L040 1 -> 0 and a numbered line that was not on screen)" "$(ts_down_ok "$BEFORE" "$AFTER" L040 "${OLDER:-L000}")" "ts-before.xml ts-after.xml" "$BEFORE" "$AFTER"

# TERMSCROLL-UP: the return swipe brings the newest line back.
swipe "$X" "$YBOT" "$X" "$YTOP"
BACK=$(node_text ts-back)
text_attrs_row TERMSCROLL-UP "the return swipe brings the newest line back (after: L040 $(ts_has "$BACK" L040), expect 1)" "$(ts_up_ok "$BACK" L040)" "ts-back.xml" "$BACK"

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
if [ "$EXPECT" = noscroll ]; then
  # The control build: both rows must be RED. A green here means the row cannot see the feature.
  if grep -q "| TERMSCROLL-DOWN |.*| PASS |" "$OUT/results.md" || grep -q "| TERMSCROLL-UP |.*| PASS |" "$OUT/results.md"; then
    echo "QA CONTROL FAILED: a scroll row passed on a build with the gesture removed, so it does not measure scrolling"; exit 1
  fi
  echo "EXPECT=noscroll: both scroll rows went red on the build without the gesture, which is what this leg asks for"; exit 0
fi
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
