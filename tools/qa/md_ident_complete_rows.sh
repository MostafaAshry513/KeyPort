#!/usr/bin/env bash
# KeyPort identifier-completion rows (adb on an emulator). Usage: md_ident_complete_rows.sh app-debug.apk outdir
#
# WHY THIS EXISTS, AND WHY IT RUNS ON A BUILD THAT ALREADY EXISTS
#   TextMateLanguage owns a completer (IdentifierAutoComplete, autoCompleteEnabled true in its constructor) and the app
#   creates it with collectIdentifiers = true (Syntax.kt:173), so Ctrl+Space in a kotlin/go/rust/js file should offer
#   the identifiers the buffer already holds. That is a reading of published source, not a measurement, and the whole
#   question of whether the ten snippet packs are dead in nine languages turns on it. So this row measures the claim
#   itself, on any build that has the popup - no new build needed, nothing in the app changes to answer it.
#
#   The signal is the COMMITTED TEXT, not the popup's pixels. Type a unique name, go to a new line, type its prefix,
#   press Ctrl+Space and then Enter: if a completion is live, Enter commits it and the caret lands at the end of the
#   full name on that line; if nothing is live, Enter is a plain newline and the caret is on the next line at column 1.
#   The status bar reports Ln/Col, so the two outcomes are different numbers rather than a judgement about a picture.
#
#   THE CONTROL IS THE SAME KEYSTROKES IN A FILE WHERE THE NAME WAS NEVER TYPED. Without it, "the caret landed at
#   column 16" proves nothing: a build with a hardcoded list, or a popup that commits the typed word itself, could
#   satisfy the positive and mean nothing. The control requires the committed line NOT to be the full name.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
TXT_WAIT=0.7   # this driver waited 0.7 before the lib existed; the number is kept here
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
. "$(dirname "$0")/lib/screen.inc.sh"   # tapt_effect(): the tap, and the screen read that proves it landed
. "$(dirname "$0")/lib/saf_folder.inc.sh"   # saf_open_folder(): the whole picker grant, with the read-back
. "$(dirname "$0")/lib/logcount.inc.sh"   # dev_bytes(): a device byte count that can say it was not taken
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # the ledger names the build it measured, in its own words
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
CTRL=113; SHIFT=59
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
# lib_closure_check NAMED THIS MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS: the lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time.
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keyevent "$k"; sleep 0.5; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
# THE GUARD'S OWN HELPER. row_cells.inc.sh's row_guard_fail() calls alive() to tell a dead app from a missing helper, and
# a driver that does not define it makes bash answer 127, which the guard correctly reports as a harness fault - all four
# rows of this file came back NO-SIGNAL for exactly that on run 50644709821. The retry is caret_rows.sh's: one failed pidof
# is not a death certificate, because adb drops calls under load, and this row must not read that as a crash.
alive() { adb shell pidof "$PKG" >/dev/null 2>&1 || { sleep 2; adb shell pidof "$PKG" >/dev/null 2>&1; }; }

. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_window.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # crashed(): row_cells calls it on every cell and nothing else defines it
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"
. "$(cd "$(dirname "$0")" && pwd)/lib/storage.inc.sh"   # the all-files grant the picker needs
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_tap(): the node reader

texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
tree_open() { dump tq >/dev/null 2>&1; grep -q -E 'text="(kpproj|No folder|Ctrl+Shift+O to open a folder)[^"]*"' "$OUT/tq.xml"; }
want_open() { tree_open || { ctrl b; sleep 1; }; return 0; }
tap_text() { local xy; xy=$(text_attrs_tap "$OUT/$1.xml" "$2") || return 1; adb shell input tap $xy; sleep 1.5; return 0; }
tapt() { dump "$1" >/dev/null 2>&1; tap_text "$1" "$2"; }

# The fixture pair. probe.kt defines the name and ctrl.kt does not: everything else about them is identical, so the
# only difference between the positive and the control is whether the buffer ever held that identifier.
printf 'class Probe\n' > "$OUT/probe.kt"
printf 'class Ctrl\n' > "$OUT/ctrl.kt"
echo "== fixtures on the host:"; ls -l "$OUT/probe.kt" "$OUT/ctrl.kt" 2>&1
if [ ! -s "$OUT/probe.kt" ] || [ ! -s "$OUT/ctrl.kt" ]; then
  echo "| IDENT-FIXTURE | both fixtures exist on the runner | FAIL | the generator wrote no probe.kt/ctrl.kt; no row below it can mean anything |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; exit 1
fi

install_or_stop "$APK"
adb shell settings put global window_animation_scale 0; adb shell settings put global transition_animation_scale 0; adb shell settings put global animator_duration_scale 0
adb shell mkdir -p /sdcard/Documents/kpproj
adb push "$OUT/probe.kt" /sdcard/Documents/kpproj/probe.kt >/dev/null
adb push "$OUT/ctrl.kt" /sdcard/Documents/kpproj/ctrl.kt >/dev/null
adb shell am force-stop com.google.android.documentsui; fresh clear

if ! dev_bytes /sdcard/Documents/kpproj/probe.kt; then DEV=0; DEV_WHY="$LC_WHY"; else DEV=$LC_N; DEV_WHY=""; fi
if [ -n "$DEV_WHY" ]; then
  resn IDENT-FIXTURE "precondition, read from the device: probe.kt is on the device with bytes in it" "$DEV_WHY"
else
  res IDENT-FIXTURE "precondition, read from the device: probe.kt is $DEV bytes there and ctrl.kt was pushed beside it" $([ "$DEV" -gt 0 ] 2>/dev/null && echo 1 || echo 0) "see the ls output in this run's log"
fi

for try in 1 2 3; do
  dismiss_anr anrw 4; saf_open_folder kpproj safopen; SAF_OPEN_RC=$?; SAF_OPEN_WHY="$SAF_WHY"
  texts openchk >/dev/null 2>&1; grep -q 'package="app.keyport.ide"' "$OUT/openchk.xml" && grep -q 'kpproj' "$OUT/openchk.xml" && break
done
want_open
# THE TAP THAT OPENS THE FOLDER HAS TO CHANGE THE SCREEN. tapt_effect taps and then reads the screen again; a picker
  # that stayed put is a folder that never opened, and the row below it would judge an editor that was never reached.
  tapt_effect tree '^kpproj$' >/dev/null 2>&1 || true; sleep 1
# THE FALLBACK IS FOR A NODE THAT WAS NOT THERE, NOT FOR A SCREEN THAT DID NOT CHANGE: 2 is "nothing was pressed", 1 is
  # "the press did nothing", and only the first one is the looser pattern's business.
  tapt_effect tree '^probe\.kt$'; [ $? = 2 ] && tapt_effect tree 'probe'; sleep 3

# WHICH PATH THE FILE TOOK. The app logs every grammar resolution; "tm: source.kotlin -> resolved" is the TextMate
# language, which is the one that owns the completer this row is measuring. "not found" or a missing line would mean
# the editor was on EmptyLanguage or plain text, and then nothing below it is about TextMate at all.
PATHL=$(grep -o 'tm: source\.kotlin -> [a-z ]*' "$OUT/logcat-full.txt" | tail -1)
res IDENT-PATH "the file is on the TextMate path this row is about: the log carries '$PATHL' (expect 'tm: source.kotlin -> resolved')" $([ "$PATHL" = 'tm: source.kotlin -> resolved' ] && echo 1 || echo 0) "see logcat-full.txt"

# THE POSITIVE: a name defined above, its prefix typed below, Ctrl+Space, Enter.
key enter; txt "kpq_unique_name"; key enter; txt "kpq_un"; sleep 1
shot ident-before; texts ident-before >/dev/null
S1=$(status ident-before)
ctrl space; sleep 2; shot ident-popup
key enter; sleep 1; shot ident-after; texts ident-after >/dev/null
S2=$(status ident-after)
# len("kpq_unique_name") + 1 = 16: the caret at the end of the committed name on the line the prefix was typed on
res IDENT-COMPLETE-NAME "Ctrl+Space offers the identifier the buffer holds: with 'kpq_unique_name' typed above, the prefix 'kpq_un' ($S1) plus Ctrl+Space plus Enter commits it - caret at '$S2', expect Col 16 on the same line. A plain newline would be Ln+1, Col 1" $(echo "$S2" | grep -q 'Col 16' && echo 1 || echo 0) "see ident-before.png ident-popup.png ident-after.png"

# THE CONTROL: identical keystrokes in a file where the name was never typed. The committed line must NOT be the full
# name - if it is, the positive above proves nothing, because something other than the buffer produced it.
# 2 IS "NOTHING WAS PRESSED" AND 1 IS "THE PRESS DID NOTHING": the fallback is for the first, and the effect check is
# what tells them apart.
want_open; tapt_effect tree '^ctrl\.kt$'; [ $? = 2 ] && tapt_effect tree 'ctrl'; sleep 3
key enter; key enter; txt "kpq_un"; sleep 1
shot ident-ctrl-before; texts ident-ctrl-before >/dev/null
C1=$(status ident-ctrl-before)
ctrl space; sleep 2
key enter; sleep 1; shot ident-ctrl-after; texts ident-ctrl-after >/dev/null
C2=$(status ident-ctrl-after)
res IDENT-COMPLETE-CONTROL "control: the same keystrokes in ctrl.kt, where 'kpq_unique_name' was never typed, must NOT commit it - prefix at '$C1', after Enter '$C2', which must not be Col 16. If this is also Col 16 the popup is not reading the buffer and the row above measures nothing" $(echo "$C2" | grep -q 'Col 16' && echo 0 || echo 1) "see ident-ctrl-before.png ident-ctrl-after.png"

kill $LCPID 2>/dev/null; cat "$OUT/results.md"
