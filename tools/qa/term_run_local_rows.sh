#!/usr/bin/env bash
# KeyPort Run-on-a-local-file row: the Run command runs the open file in the LOCAL shell.
# Usage: term_run_local_rows.sh app-debug.apk outdir [product-sha] [build-run]
#
# What was missing: runCurrentFile sent every local file to the server and nowhere else, so with no SSH connection -
# the default on a fresh install - Run on a local script wrote nothing and toasted "Could not copy to the server".
# The feature writes the buffer into the shell's own HOME (filesDir/run) and runs it with sh, which in this app is
# the BusyBox ash it ships.
#
# THE ROW RUNS THE FILE TWICE, AND THE SECOND RUN IS THE POINT. A stale copy left in filesDir would make a second run
# print the first version and read as working. So the buffer is replaced between the two runs: the first script prints
# RUN-V1, the second prints RUN-V2, and the verdict requires RUN-V2 - a build that ran the file it wrote the first time
# cannot produce it.
#
# EXPECT=fix (default): the row must pass. EXPECT=norun: the same steps against a build whose localRunner returns null
# (tools/qa/mutations/local-run-off.patch), where the row must come back RED.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
APK=$(apk_arg "$@") || exit 2; OUT=${2:-tl-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
# THE BOX RUNS THIS ROW ALL DAY AND HAS NO CI ENVIRONMENT, so its own two values are put where the ledger reader already
# looks. Without this the line read "product unknown, build run unknown, harness unknown, run unknown (provenance gap:
# QA_PRODUCT_SHA is not in this job's environment)" - honest and useless. The third and fourth arguments are the product
# sha and the build run; an environment that already sets them wins, so CI is unchanged.
PRODUCT_SHA=${3:-}; BUILD_RUN=${4:-}
[ -n "$PRODUCT_SHA" ] && [ -z "${QA_PRODUCT_SHA:-}" ] && export QA_PRODUCT_SHA="$PRODUCT_SHA"
[ -n "$BUILD_RUN" ] && [ -z "${QA_BUILD_RUN_ID:-}" ] && export QA_BUILD_RUN_ID="$BUILD_RUN"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured, in its own words
stamp_provenance || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
F5=135; CTRL=113; SHIFT=59
# THE SHARED MAP, NOT A FOUR-ENTRY COPY OF IT. This file declared only the letters its two chords use, and its key()
# passed the argument straight to `input keyevent` - so `key enter` sent the NAME 'enter' to adb rather than a code, and a
# name adb does not resolve is a keypress that presses nothing while the row carries on. The map is now the shared one and
# key() resolves through it, which is the same defect and the same fix as lsp_typedef_rows.sh's `key esc`: a second map
# beside the shared one, and a lookup that could not tell a missing entry from a working key.
. "$(dirname "$0")/lib/keycodes.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
key()   { local _k="${K[$1]:-}"; [ -n "$_k" ] || { echo "harness: key() has no map entry for '$1' - the map holds ${#K[@]} keys (${!K[*]}); a key that expands to nothing presses nothing, so this is a harness fault and not a product one" >&2; exit 2; }; adb shell input keyevent "$_k"; sleep 0.6; }
ctrl()  { local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
cshift(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL $SHIFT "$k"; sleep 1; }
# THE RUN COMMAND IS DRIVEN FROM THE PALETTE, NOT FROM F5, AND THAT IS THE POINT OF THIS ROW. The device box measured the
# product on 1020445b: with a terminal opened and the keyboard back in the editor, F5 wrote nothing, logged no "said" line
# and no "term: handoff start", and left only "dpad-key code=131 action=0 focus=EDITOR edFocus=true" - the key never
# reached runCurrentFile. The palette's own command "Run: Run Current File (server terminal)" (MainActivity.kt:579) calls
# the same function and it ran the file perfectly. So this row measures the local runner through the route that reaches
# it, and the swallowed key gets a row of its own (term_f5_rows.sh) where it can be named instead of hiding here.
_menubar_xy() { # <dump.xml> -> "x y" for the top-most node whose text is exactly Run
  python3 - "$1" <<'PYX'
import re, sys
x = open(sys.argv[1], errors="ignore").read() if len(sys.argv) > 1 else ""
best = None
# The node pattern allows a '>' inside a quoted attribute, the same one lib/text_attrs.inc.sh uses: a terminal
# screen carries shell redirects in content-desc, and `<node [^>]*>` stops inside it.
for m in re.finditer(r"<node(?:[^>\"']|\"[^\"]*\"|'[^']*')*>", x):
    n = m.group(0)
    t = re.search(r' text="Run"', n)
    b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', n)
    if t and b:
        a = list(map(int, b.groups()))
        cy = (a[1] + a[3]) // 2
        if best is None or cy < best[0]:
            best = (cy, (a[0] + a[2]) // 2, cy)
if best:
    print(best[1], best[2])
PYX
}
menurun() { # <name> : open the top menu bar's Run menu and choose Run Current File; fail if the item is not offered
  local xy
  dump "$1a" >/dev/null || return 1
  xy=$(_menubar_xy "$OUT/$1a.xml")
  [ -n "$xy" ] || return 1
  adb shell input tap $xy; sleep 2
  dump "$1b" >/dev/null || return 1
  _anr_tap_text "$OUT/$1b.xml" '^Run Current File' || return 1
  sleep 1
}
palrun() { # dumpname : open the palette, type the command, and press Enter only when the palette offers it
  cshift p; sleep 2; txt "Run Current File"; sleep 2
  dump "$1" >/dev/null || return 1
  grep -q 'Run Current File' "$OUT/$1.xml" || return 1
  key enter; sleep 2
}
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason (see its header for the measurement)
. "$(dirname "$0")/lib/anr.inc.sh"

anr_suppress "$OUT" setup || true   # SOURCING THE LIB IS NOT SETUP: without this the ANR dialog can sit over the app and every row reads NO-SIGNAL.
. "$(dirname "$0")/lib/row_cells.inc.sh"

# alive() IS PART OF row_cells.inc.sh's CONTRACT AND IS NOT IN IT - res() and resn() call it to tell a dead app
# from a row that measured nothing. Without it every row here answers 127 and writes NO-SIGNAL.
alive() { adb shell pidof $PKG >/dev/null; }
# lib/doc_open.inc.sh IS SOURCED AND NO LONGER USED BY THIS ROW, which is stated rather than left to be discovered: this
# was its only caller, the picker route above replaced it, and helper_defs_check reds an include that no script sources.
# Deleting the lib is a decision for the parent, not a side effect of this change, so it stays sourced until that call.
. "$(dirname "$0")/lib/doc_open.inc.sh"
. "$(dirname "$0")/lib/picker.inc.sh"   # picker_title/items/screen/settled: the picker's own facts, shared with term_f5_rows.sh
. "$(cd "$(dirname "$0")" && pwd)/lib/text_attrs.inc.sh"   # text_attrs_node(): the pane's text, quote-aware, and which attribute it came from
# THE PANE'S TEXT IS READ THROUGH lib/text_attrs.inc.sh, NOT BY A COPY OF THE NODE PATTERN. The copy that stood here
# matched `<node [^>]*>`, which stops at the first '>' inside a quoted attribute - and a terminal screen holds shell
# redirects - so a pane whose screen carries one parsed as if it carried nothing. The lib's reader is quote-aware, prefers
# text and falls back to content-desc (the pane publishes its screen there), and records which attribute answered.
node_text() { dump "$1" >/dev/null; text_attrs_node "$OUT/$1.xml" app.keyport.ide.TerminalPane "$OUT/$1.termattr"; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }

adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell pm clear $PKG >/dev/null 2>&1 || true
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done

printf 'echo RUN-V1\n' > "$OUT/kp_run.sh"
# THE FIXTURE IS A STEP WITH ITS OWN EVIDENCE, and the push is no longer silent: `> /dev/null 2>&1` hid the one failure
# that makes the row unmeasurable - a file that never reached the device reads exactly like a picker that did not offer it.
if ! { ${ADB:-adb} push "$OUT/kp_run.sh" /sdcard/Download/kp_run.sh > "$OUT/tl-push.txt" 2>&1 && printf '%s\n' /sdcard/Download/kp_run.sh >> "$DF_LIST" && fixture_install_cleanup; }; then
  row="| TERM-RUN-LOCAL | F5 runs the open script in the local shell | NO-SIGNAL: the fixture could not be pushed to the device, so there was nothing to open (tl-push.txt) | tl-push.txt |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi
# THE FILE IS READ BACK OFF THE DEVICE, because a push that reports success and a file the picker can see are two facts.
# Run 50798667866's cell said the picker never showed kp_run.sh and could not say whether the file was there; this is the
# reading that tells a fixture that never landed from a picker that did not list it.
PRESENT=$(adb shell "test -f /sdcard/Download/kp_run.sh && echo 1 || echo 0" | tr -d '\r')
[ "$PRESENT" = 1 ] || {
  row="| TERM-RUN-LOCAL | F5 runs the open script in the local shell | NO-SIGNAL: the fixture is not on the device at /sdcard/Download/kp_run.sh after a push that reported success, so there was nothing for the picker to show | tl-push.txt |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }
# THE FILE IS OPENED THE WAY A USER OPENS ONE. The route here was a VIEW intent carrying a content:// URI, started from
# adb shell, and run 50790880303 measured what it produces: "the document kp_run.sh never appeared in a dump 25s after the
# VIEW intent". Two mechanisms can produce that and a device dump cannot tell them apart - the shell cannot delegate a URI
# grant it does not itself hold, or the app does not open a document handed to it by another app. This row does not need
# to tell them apart, because its subject is F5 on a local file: a user reaches that file through the app's own Open
# picker (Ctrl+O), and the picker route is proven on the same build - restore_enc's R-ENC-16LE-OPEN opens a local file
# through it in the same run. The VIEW-intent question, if it is one, is a question about the app and belongs in a row
# about the app rather than folded into this one.
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/kp_run.sh >/dev/null 2>&1; sleep 2
# THE APP SAYS WHETHER IT OPENED A PICKER, AND THAT IS A FACT NO DUMP CARRIES. launchFilePicker (MainActivity.kt:1330)
# logs "file.picker launched", and returns early with "file.picker ignored, one is already open" when its own state says a
# picker is still open - which is what a picker killed from under the app leaves behind. A row that reads only the screen
# cannot tell "the picker opened and did not list the file" from "no picker ever opened".
markl
ctrl o; sleep 4
PICKLOG=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -E 'file\.picker (launched|ignored|failed)' | tail -1)
open_failed() { # reason
  row="| TERM-RUN-LOCAL | F5 runs the open script in the local shell | NO-SIGNAL: $1 | tl-open.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
}
# THE PICKER'S LISTING HAS TO HAVE ARRIVED BEFORE ITS CONTENTS MEAN ANYTHING. This step used to take one dump four
# seconds after Ctrl+O and ask whether some node said kp_run.sh. A dump that arrived while the folder was still
# populating and a folder that genuinely lacks the file were the same input to it, so "the picker never showed it" was a
# claim about the file built out of a fact about the harness - and it was made on builds where the picker does list the
# file (fbcf9a00: text="kp_run.sh" text="12 B" under Files in Download). The three reads below are the picker's own
# facts: container_save is its confirm id and exists only while it is up, "Files in <folder>" is its listing title and
# exists only once a folder has rendered, and the size cells say what it is actually showing. None of them is a sleep
# long enough to hope with, and exhausting the poll is a NO-SIGNAL that names the picker rather than the file.
# THE OPEN STEP IS ITS OWN ROW, because it is its own claim. When the listing arrives and the file is not in it, that is
# a reading about the app's Open path and belongs in a row that says so; when no listing arrives, the run below has not
# been measured and this row says which of the two happened instead of folding both into one sentence. It is written with
# the shared res/resn emitters rather than a private echo, so the row index and every gate that reads it see the same
# thing the ledger does.
picker_settled tl-open || {
  resn TERM-OPEN-PICKER "the Open picker lists a script pushed to Download" "no folder listing rendered within 10 polls of Ctrl+O: no node carried the picker's container_save id and no 'Files in <folder>' title appeared, so nothing could be tapped (app log: ${PICKLOG:-no file.picker line at all}; last screen: $(picker_screen tl-open)); tl-open.xml"
  open_failed "the Open picker never rendered a folder listing within 10 polls of Ctrl+O, so the file was never looked for and the run below was not measured (last screen: $(picker_screen tl-open))"
}
TITLE=$(picker_title tl-open)
_anr_tap_text "$OUT/tl-open.xml" '^kp_run\.sh$' || {
  # THE FALLBACK TAPS ONLY A NODE IT CAN SEE, AND NAMES WHAT IT COULD NOT DO. It used to tap 'Show roots|Open drawer|
  # Navigate up' and then '^Downloads$' with both failures swallowed by `|| true`, and the sentence it wrote said the
  # file was missing "in Downloads or after switching to it" - a route it had never reached, because the picker's root
  # node is `Download`, singular, and the drawer's "Show roots" does nothing when tapped.
  if ! picker_in_download tl-open; then
    NAVWHY=$(picker_to_download tl-open) || {
      resn TERM-OPEN-PICKER "the Open picker lists a script pushed to Download" "the picker was listing '$TITLE' and $NAVWHY, so the folder the fixture was pushed to could not be reached; this is about the picker's navigation and not about the file (last screen: $(picker_screen tl-open)); tl-open.xml"
      open_failed "the picker was listing '$TITLE' and $NAVWHY, so kp_run.sh was never looked for (last screen: $(picker_screen tl-open))"
    }
    picker_settled tl-open || {
      resn TERM-OPEN-PICKER "the Open picker lists a script pushed to Download" "after tapping Download the picker rendered no folder listing within 10 polls, so the file was never looked for (last screen: $(picker_screen tl-open)); tl-open.xml"
      open_failed "after tapping Download the picker rendered no folder listing within 10 polls (last screen: $(picker_screen tl-open))"
    }
    TITLE=$(picker_title tl-open)
  fi
  _anr_tap_text "$OUT/tl-open.xml" '^kp_run\.sh$' || {
    res TERM-OPEN-PICKER "the Open picker lists a script pushed to Download" 0 "the listing arrived and reads '$TITLE' with $(picker_items tl-open) item(s), and kp_run.sh is not among them, while the file is on the device (read back after the push above); the listing is the picker's own, so this is a reading about the Open path rather than a dump that came too early (last screen: $(picker_screen tl-open))"
    open_failed "the picker listed '$TITLE' with $(picker_items tl-open) item(s) and kp_run.sh was not among them, so the file could not be opened and the run below was not measured (last screen: $(picker_screen tl-open))"
  }
}
res TERM-OPEN-PICKER "the Open picker lists a script pushed to Download" 1 "the listing arrived and reads '$(picker_title tl-open)' with $(picker_items tl-open) item(s), and kp_run.sh was in it and was tapped (tl-open.xml)"
sleep 4; dump tl-open >/dev/null || open_failed "no dump after tapping kp_run.sh in the picker"
grep -q 'kp_run\.sh' "$OUT/tl-open.xml" || open_failed "the picker was tapped but the editor shows no kp_run.sh tab (tl-open.xml)"
# THE BUFFER IS THE ROW'S OWN OR IT IS NO MEASUREMENT. The app writes a dirty buffer back over the file it opened,
# so a fixture pushed to /sdcard/Download can be replaced by whatever the app was carrying before the run. The editor
# must read the fixture the row pushed, or the row is measuring a file it does not control.
grep -q "echo RUN-V1" "$OUT/tl-open.xml" || open_failed "the editor opened kp_run.sh but its buffer does not read echo RUN-V1, so the app is carrying a buffer it did not take from the pushed fixture (tl-open.xml)"

# THE TERMINAL HAS TO EXIST BEFORE THE RUN, and the shell is created when the panel is opened and focused (Ctrl+J,
# togglePanel at MainActivity.kt:3104). The panel is then closed again so the keyboard is back in the editor: the run
# command needs the editor, and the pane stays alive behind it.
ctrl j; sleep 3
ctrl j; sleep 1
markl
menurun pal-run1 || {
  row="| TERM-RUN-LOCAL | the local runner runs the open script | NO-SIGNAL: the Run menu did not offer 'Run Current File' after Ctrl+Shift+P, so nothing was run (pal-run1.xml) | pal-run1.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }
sleep 8
V1=""
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do V1=$(node_text tl-v1); printf "%s\n" "$V1" | grep -qxF RUN-V1 && break; sleep 1; done
if ! printf "%s\n" "$V1" | grep -qxF RUN-V1; then
  row="| TERM-RUN-LOCAL | the local runner runs the open script | NO-SIGNAL: the first run printed nothing the row could read within 10 s of the Run command (tl-v1.txt, tl-v1.xml) | tl-v1.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
fi
# Replace the buffer IN THE EDITOR, so the second run cannot be satisfied by the file the first run wrote - and so the edit
# cannot land in the shell, which is what it did when this was typed after Ctrl+J (tl-v2.txt held "keyport$ echo RUN-V2").
ctrl j; sleep 1
ctrl a; sleep 1; txt "echo RUN-V2"; sleep 1
menurun pal-run2 || {
  row="| TERM-RUN-LOCAL | the local runner runs the open script | NO-SIGNAL: the Run menu did not offer 'Run Current File' for the second run, so the edited buffer was never run (pal-run2.xml) | pal-run2.xml |"
  echo "$row" >> "$OUT/results.md"; echo "$row"; kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }
sleep 5
V2=$(node_text tl-v2)
printf '%s\n' "$V1" > "$OUT/tl-v1.txt"; printf '%s\n' "$V2" > "$OUT/tl-v2.txt"
res TERM-RUN-LOCAL "the Run command on a local .sh runs it in the local shell, and the second run runs the EDITED buffer (driven from the top menu bar's Run > Run Current File (server terminal), the same runCurrentFile F5 calls, because F5 does not reach it on this build - that is term_f5_rows.sh's row and not this one; the buffer was edited in the editor between the runs) (first run: RUN-V1 $(printf '%s\n' "$V1" | grep -qxF RUN-V1 && echo yes || echo no); second run: RUN-V2 $(printf '%s\n' "$V2" | grep -qxF RUN-V2 && echo yes || echo no), which a stale copy cannot print)" "$(printf '%s\n' "$V1" | grep -qxF RUN-V1 && printf '%s\n' "$V2" | grep -qxF RUN-V2 && echo 1 || echo 0)" "tl-v1.txt tl-v2.txt pal-run1b.xml pal-run2b.xml"

kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
if [ "$EXPECT" = norun ]; then
  grep -q "| TERM-RUN-LOCAL |.*| PASS |" "$OUT/results.md" && { echo "QA CONTROL FAILED: the row passed on a build where localRunner returns null, so it does not measure the feature"; exit 1; }
  echo "EXPECT=norun: the row went red on the build without the local runner, which is what this leg asks for"; exit 0
fi
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
