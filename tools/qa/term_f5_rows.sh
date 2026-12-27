#!/usr/bin/env bash
# KeyPort F5 row: does the F5 key on a local file reach runCurrentFile at all?
# Usage: term_f5_rows.sh app-debug.apk outdir [product-sha] [build-run]
#
# WHY THIS ROW EXISTS, AND WHY IT IS NOT PART OF TERM-RUN-LOCAL. On 2026-12-22 the device box measured the product on
# 1020445b: open a local .sh from the picker, Ctrl+J so the shell starts, Ctrl+J again so the panel closes with the
# keyboard back in the editor, then F5. Nothing happened - no write to files/run, no "said" line in logcat, no
# "term: handoff start", only "dpad-key code=131 action=0 focus=EDITOR edFocus=true". F6 the same. The palette's own
# "Run: Run Current File" ran the file perfectly in the same state, and it calls the same runCurrentFile, so the runner
# works and the KEY does not arrive.
#
# A row that presses F5 and then judges the run cannot tell "the key never arrived" from "the runner refused", and it
# would report the swallow as a runner defect every run. So this row asserts ONE thing - that the key reaches the runner -
# and TERM-RUN-LOCAL measures the runner through the palette command that does reach it.
#
# WHAT COUNTS AS ARRIVAL. runCurrentFile writes the buffer into files/run/<hash>_kp_run.sh before it hands anything to a
# terminal (MainActivity.kt runCurrentFile), so a new file there is proof the key got that far even if the terminal path
# then fails. That is read through run-as on a debuggable build, and the app's own "said"/handoff lines are counted beside
# it as corroboration rather than as the verdict.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/download_fixture.inc.sh"   # fixture_push(): the /sdcard/Download fixture this script plants is removed on every exit path
APK=$(apk_arg "$@") || exit 2; OUT=${2:-f5-out}; PKG=app.keyport.ide
PRODUCT_SHA=${3:-}; BUILD_RUN=${4:-}
[ -n "$PRODUCT_SHA" ] && [ -z "${QA_PRODUCT_SHA:-}" ] && export QA_PRODUCT_SHA="$PRODUCT_SHA"
[ -n "$BUILD_RUN" ] && [ -z "${QA_BUILD_RUN_ID:-}" ] && export QA_BUILD_RUN_ID="$BUILD_RUN"
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/provenance.inc.sh"
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/picker.inc.sh"   # picker_title/items/screen/settled
. "$(dirname "$0")/lib/row_cells.inc.sh"
. "$(dirname "$0")/lib/rows.inc.sh"      # resn: the shared NO-SIGNAL emitter that lib/text_attrs.inc.sh calls
. "$(dirname "$0")/lib/text_attrs.inc.sh"
alive() { adb shell pidof $PKG >/dev/null; }
F5=135; CTRL=113
[ "$F5" = 135 ] || { echo "| TERM-F5-LOCAL | the F5 key on a local file reaches the runner | NO-SIGNAL: the row F5 constant is $F5, not 135, so the key it presses is not F5 | results.md |" >> "$OUT/results.md"; exit 2; }
declare -A K=([j]=38 [o]=43)
key()   { adb shell input keyevent "$1"; sleep 0.6; }
ctrl()  { adb shell input keycombination $CTRL "${K[$1]}"; sleep 1; }
. "$(dirname "$0")/lib/dump.inc.sh"   # dump(): the screen, or nothing with a reason
DUMP_SOURCE=file   # the file, not the stream: the lib's dump() reads dump_to when this is set
node_text() { dump "$1" >/dev/null; text_attrs_node "$OUT/$1.xml" app.keyport.ide.TerminalPane "$OUT/$1.termattr"; }
markl() { LOGMARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null || echo 0); }
runs_ls() { adb shell "run-as $PKG ls files/run 2>&1" | tr -d '\r'; }
runs_n()  { runs_ls | grep -c 'kp_run\.sh'; }
# THE VERDICT IS THE FILE'S CONTENT, NOT THE NUMBER OF NAMES. runCurrentFile writes the buffer into
# files/run/<hash>_kp_run.sh, and the name is derived from the document - so the same document always writes the same
# name, a second run overwrites it, and a count of names passes once per install and reads FAIL forever after while the
# key works. The counts stay in the cell as evidence; the verdict asks whether any file there holds the buffer the row
# pushed.
runs_files() { runs_ls | grep 'kp_run\.sh$'; }
runs_hit() {
  local f
  for f in $(runs_files); do
    if [ "$(adb shell "run-as $PKG cat files/run/$f" 2>/dev/null | tr -d '\r')" = "echo RUN-V1" ]; then
      printf '%s' "$f"; return 0
    fi
  done
  return 1
}
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
anr_suppress "$OUT" setup || true
# CLEARING THE APP REGENERATES ITS SSH KEY, and the failure does not say so. pm clear wipes /data/user/0/app.keyport.ide,
# the app makes a new keypair on the next ssh or key command, and any SFTP or panel work that had authorized_keys in
# place dies with "Server rejected the key. Run 'key' and add it to authorized_keys" - a message about the key, never
# about the clear. Rewrite authorized_keys after every clear and compare the fingerprint rather than assuming the key
# survived; on 2026-12-22 that cost one run and read as an auth problem rather than as the reset it was.
adb install -r -t "$APK" >/dev/null || { echo '| TERM-F5-LOCAL | the F5 key on a local file reaches the runner | FAIL | adb install failed | results.md |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
. "$(dirname "$0")/lib/apk_identity.inc.sh"
apk_identity_or_nosignal "$APK" TERM-F5-LOCAL "$OUT" || { kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am force-stop $PKG; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done
printf 'echo RUN-V1\n' > "$OUT/kp_run.sh"
{ ${ADB:-adb} push "$OUT/kp_run.sh" /sdcard/Download/kp_run.sh > "$OUT/f5-push.txt" 2>&1 && printf '%s\n' /sdcard/Download/kp_run.sh >> "$DF_LIST" && fixture_install_cleanup; } || true
PRESENT=$(adb shell "test -f /sdcard/Download/kp_run.sh && echo 1 || echo 0" | tr -d '\r')
[ "$PRESENT" = 1 ] || {
  echo '| TERM-F5-LOCAL | the F5 key on a local file reaches the runner | NO-SIGNAL: the fixture is not on the device at /sdcard/Download/kp_run.sh, so there was nothing to run (f5-push.txt) | f5-push.txt |' >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2; }
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Download/kp_run.sh >/dev/null 2>&1; sleep 2
# THE PICKER'S LISTING IS WAITED FOR AND READ, NOT ASSUMED. This step used to take one dump four seconds after Ctrl+O,
# swallow the tap's failure with `|| true`, and then write "the editor never showed a kp_run.sh tab" - a sentence about the
# editor built from a fact about the picker, from a dump that could have arrived while the folder was still populating. The
# picker's own facts are read instead (lib/picker.inc.sh, the same readers term_run_local_rows.sh uses), and every refusal
# below names the picker state it saw rather than the editor it never reached.
f5_nosig() { # <why>
  echo "| TERM-F5-LOCAL | the F5 key on a local file reaches the runner | NO-SIGNAL: $1 | f5-open.xml |" >> "$OUT/results.md"
  kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2
}
ctrl o; sleep 2
picker_settled f5-open || f5_nosig "the Open picker rendered no listing within 10 polls of Ctrl+O: no container_save node, no title in either form the picker uses ('Files in <folder>' inside a folder, 'Files on <device>' at the device root, which is where a fresh picker starts) and none of the root's own rows, so the file was never looked for; the screen it read was: $(picker_screen f5-open)"
TITLE=$(picker_title f5-open)
_anr_tap_text "$OUT/f5-open.xml" '^kp_run\.sh$' || {
  if ! picker_in_download f5-open; then
    NAVWHY=$(picker_to_download f5-open) || f5_nosig "the picker was listing '$TITLE' and $NAVWHY, so the folder the fixture was pushed to could not be reached; last screen: $(picker_screen f5-open)"
    picker_settled f5-open || f5_nosig "after tapping Download the picker rendered no folder listing within 10 polls; last screen: $(picker_screen f5-open)"
    TITLE=$(picker_title f5-open)
  fi
  _anr_tap_text "$OUT/f5-open.xml" '^kp_run\.sh$' || f5_nosig "the listing arrived and reads '$TITLE' with $(picker_items f5-open) item(s), and kp_run.sh is not among them while the file is on the device - that is the Open picker's listing and not the editor; last screen: $(picker_screen f5-open)"
}
sleep 4; dump f5-open >/dev/null
grep -q 'kp_run\.sh' "$OUT/f5-open.xml" || f5_nosig "kp_run.sh was tapped in the picker's '$TITLE' listing but the editor shows no kp_run.sh tab, so there was no open file to run (f5-open.xml)"
# THE TERMINAL IS OPENED FIRST, because the box's own hand run did that and the question is about the KEY, not about the
# terminal. Ctrl+J opens the panel and starts the shell; Ctrl+J again closes it with the keyboard back in the editor.
ctrl j; sleep 3
ctrl j; sleep 1
LS=$(runs_ls)
case "$LS" in
  *"not debuggable"*|*"unknown user"*|*"Error"*|*"error"*)
    echo "| TERM-F5-LOCAL | the F5 key on a local file reaches the runner | NO-SIGNAL: files/run cannot be read through run-as on this build, so the write that proves the key arrived cannot be seen: $LS | results.md |" >> "$OUT/results.md"
    kill $LCPID 2>/dev/null; cat "$OUT/results.md"; exit 2 ;;
esac
BEFORE=$(runs_n)
markl
key $F5; sleep 6
AFTER=$(runs_n)
HIT=$(runs_hit)
SAID=$(tail -n +$((LOGMARK + 1)) "$OUT/logcat-full.txt" 2>/dev/null | grep -cE 'runner\.none|term: handoff start')
ctrl j; sleep 3
V=$(node_text f5-v1)
res TERM-F5-LOCAL "the F5 key on a local .sh reaches runCurrentFile (key sent: adb shell input keyevent $F5): the buffer is written into files/run before anything is handed to a terminal, so a file there whose bytes are the buffer is proof the key got that far - judged by content, not by how many names are present, because the name is derived from the document and a second run overwrites it" \
  $([ -n "$HIT" ] && echo 1 || echo 0) \
  "the file carrying the buffer was '${HIT:-none}'; files/run held $BEFORE kp_run.sh file(s) before the key and $AFTER after it (information, not this row's verdict); the app's own log after the key carries $SAID line(s) matching 'runner.none' or 'term: handoff start' (0 is what a swallowed key leaves, and it is what run 1020445b's hand run found beside 'dpad-key code=131'); the terminal pane read '${V:-nothing}' (information, not this row's verdict - TERM-RUN-LOCAL judges the run itself through the palette command that reaches it); f5-v1.xml"
kill $LCPID 2>/dev/null
echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
grep -q "| FAIL |" "$OUT/results.md" && exit 1
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
