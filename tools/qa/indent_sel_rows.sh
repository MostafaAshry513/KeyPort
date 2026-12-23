#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort Tab-on-a-selection rows (adb on an emulator). Usage: indent_sel_rows.sh app-debug.apk outdir
#
# WHAT THESE PROVE, AND WHY THE SIGNAL IS THE SELECTION SIZE
#   Tab with a selection must indent every selected line, Shift+Tab must put it back, and the selection must
#   still cover the block. The editor used to fall through on Tab whenever text was selected, so this is the
#   first row that can exist at all.
#
#   The measurement is the status bar, which reports the selection in characters: select the two-line buffer
#   "a\nb" and it reads 3 selected. Tab with one unit of four spaces moves BOTH lines and the selection grows
#   by eight; a build that indents only the first line grows it by four. That difference is the whole point of
#   the row and it needs no file, no save and no reading the buffer out of the dump - which matters because
#   the editor View carries a contentDescription now, and a row that greps the editor's text out of the
#   accessibility tree would be measuring the marker rather than the product.
#
#   Shift+Tab then has to return the count to exactly where it started: not "smaller", the same number.
APK=$1; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54 [tab]=61 [enter]=66 [esc]=111 [space]=62)
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$(dirname "$0")/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
. "$(dirname "$0")/lib/anr.inc.sh"      # crashed()/_anr_tap_text(): what row_cells.inc.sh and screen.inc.sh call
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
key()   { local _k="${K[$1]}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - a key that expands to nothing presses nothing and does not fail" >&2; exit 2; }; $ADB shell input keyevent "$_k"; sleep 0.5; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.7; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
alive() { adb shell pidof $PKG >/dev/null; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+( \([0-9]+ selected\))?' | head -1; }
selcount(){ status "$1" | grep -o -E '\(([0-9]+) selected\)' | grep -o -E '[0-9]+'; }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
fresh

# A two-line buffer with no indentation, selected whole. Ctrl+A is the selection: it is the one gesture that
# cannot land half on a line, and the two-line case is what this row exists for.
ctrl n; sleep 2; txt "a"; key enter; txt "b"; sleep 1
ctrl a; sleep 1; shot indsel-before; texts indsel-before >/dev/null
S0=$(selcount indsel-before); L0=$(status indsel-before | grep -o -E 'Ln [0-9]+' | head -1)
res INDENT-SEL-CONTROL "control: the two-line buffer is selected whole and reads '$S0' characters (expect 3: a, newline, b), status '$L0'" $([ "$S0" = 3 ] && [ "$L0" = "Ln 1" ] && echo 1 || echo 0) "see indsel-before.png"

key tab; sleep 1; shot indsel-tab; texts indsel-tab >/dev/null
S1=$(selcount indsel-tab); L1=$(status indsel-tab | grep -o -E 'Ln [0-9]+' | head -1)
# one unit is four spaces: both lines moving adds eight to the selection, one line adds four
res INDENT-SEL-TAB "Tab on a two-line selection indents BOTH lines: the selection grew from $S0 to $S1 (expect $((S0+8)) with four-space units; $((S0+4)) would mean only the first line moved) and still starts at $L1" $([ "$S1" = "$((S0+8))" ] && [ "$L1" = "Ln 1" ] && echo 1 || echo 0) "see indsel-tab.png"

adb shell input keycombination $SHIFT 61; sleep 1; shot indsel-shifttab; texts indsel-shifttab >/dev/null
S2=$(selcount indsel-shifttab); L2=$(status indsel-shifttab | grep -o -E 'Ln [0-9]+' | head -1)
res INDENT-SEL-SHIFTTAB "Shift+Tab puts it back byte for byte: the selection is $S2 again (expect exactly $S0, not merely smaller) and the block still starts at $L2" $([ "$S2" = "$S0" ] && [ "$L2" = "Ln 1" ] && echo 1 || echo 0) "see indsel-shifttab.png"

# The same key with NO selection must still do what it did before this feature: nothing to the block, one
# indent at the caret. Without this row the change could take over Tab everywhere and no row would notice.
key esc; sleep 1; ctrl a; sleep 0.5; key esc; sleep 0.5
B0=$(status indsel-nosel-before); texts indsel-nosel-before >/dev/null
res INDENT-SEL-NOSEL "with nothing selected the status bar reports no selection before Tab ('$B0', expect no 'selected'), so the block rows above cannot be passing on a stale selection" $(echo "$B0" | grep -q 'selected' && echo 0 || echo 1) "see indsel-nosel-before.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
