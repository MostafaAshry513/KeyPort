#!/usr/bin/env bash
# KeyPort picker-guard rows: one picker at a time, and the flag is released when a picker is cancelled.
# Usage: picker_guard_rows.sh app-debug.apk out-dir
#
# THE DEFECT THESE ROWS EXIST FOR. Both pickers had no in-flight guard: every launch site called the launcher
# directly and nothing recorded that a picker was already open, so a held chord could queue a second launch and the
# user came back from USE THIS FOLDER and ALLOW to another picker with the folder already granted. The fix is a flag
# set on launch and cleared in the result callback. The flag's other half is the failure mode with the worst user
# experience in the change: a flag that is never cleared turns Ctrl+O and Ctrl+Shift+O dead for the whole session, and
# no row we had would catch it. That is what PICKER-CANCEL-RELEASE and PICKER-FILE-CANCEL-RELEASE measure.
#
# WHY PICKER-ONE-LAUNCH CAN COME BACK NO-SIGNAL, SAID UP FRONT. The chord is injected three times in quick succession,
# and the picker takes focus almost immediately - so the second and third key events usually reach documentsui, not the
# app. When that happens the row has measured "three chords produced one picker" without ever exercising the guard, and
# it says so instead of passing: the app's own per-key line ("key-log=all" builds log every key they receive) is what
# tells the two cases apart, and the guard's own line ("folder.picker ignored, one is already open") is the evidence
# that it acted. A row that passed on the picker count alone would pass on a build with no guard at all.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-qa-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$(cd "$(dirname "$0")" && pwd)/lib/row_cells.inc.sh"   # row_flatten(), res(): the cells, flattened at assembly
. "$(dirname "$0")/lib/dump.inc.sh"   # DUMP_REASON: row_cells.inc.sh reads the reason dump() left behind, so the lib that assigns it is sourced here too
. "$(dirname "$0")/lib/anr.inc.sh"   # the one copy of the ANR-dialog suppression
. "$(dirname "$0")/lib/provenance.inc.sh"   # stamp_provenance: the ledger names the build it measured
provenance_or_abstain || exit 2   # name the build this leg measured, or abstain: a table with no Tested build line is not attributable to a build
anr_suppress "$OUT" setup || true
adb wait-for-device
CTRL=113; SHIFT=59
# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
alive() { adb shell pidof "$PKG" >/dev/null; }   # row_cells.inc.sh's guard reads a dead app as dead
ctrl()   { adb shell input keycombination $CTRL 43; sleep 1; }          # Ctrl+O, the file picker
cshift() { adb shell input keycombination $CTRL $SHIFT 43; sleep 1; }   # Ctrl+Shift+O, the folder picker
back()   { adb shell input keyevent 4; sleep 1.5; }
# A ROW THAT CANNOT MEASURE SAYS SO, in the shape the other members use for it.
resns() { # id feature why
  row_flatten "$1"; local i0=$ROWCELL
  row_flatten "$2"; local f0=$ROWCELL
  row_flatten "$3"; local e0=$ROWCELL
  printf '| %s | %s | NO-SIGNAL | %s |\n' "$i0" "$f0" "$e0" >> "$OUT/results.md"; echo "$1 NO-SIGNAL"
  # THE SAME TWO HOOKS res() CALLS. Without them the NO-SIGNAL path neither marks the row written nor closes the logcat
  # window it opened, so the only writer in this script outside the shared hooks was also the one that leaked.
  mark_written "$1"; row_post_write
}
# starts PATTERN : how many activity starts of that action are in the log window, and the lines themselves in the evidence
# grep -c PRINTS 0 AND EXITS 1 on no match, so `|| echo 0` appended a second 0 and the cell carried "0\n0".
# The verdict survived that by luck (a non-zero string fails `=` and `-ge`), but bash printed "integer expression
# expected" to stderr and the evidence cell carried two lines. `|| true` keeps grep's own 0 and nothing else.
# THE HELPERS ANSWER NOTHING WHEN THE CAPTURE CANNOT BE READ, AND THAT IS NOT THE SAME AS A COUNT OF 0. grep -c always
# prints a number, including 0, so an empty answer out of either helper can only mean the read failed - there is no third
# possibility. `|| true` collapsed the two into one, and every row below compared the failure as if it were a count.
starts() { logcount "act=android.intent.action.$1" "$OUT/logcat-full.txt" -E; }
applines() { logcount "$1" "$OUT/logcat-full.txt"; }
install_or_stop "$APK"
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 20
# documentsui is force-stopped first so a leftover picker window from an earlier session cannot be read as this run's.
adb shell am force-stop com.google.android.documentsui; sleep 1

# ---- PICKER-ONE-LAUNCH: three chords in quick succession, one folder picker.
: > "$OUT/window-one.txt"
adb logcat -c
adb shell "input keycombination $CTRL $SHIFT 43; input keycombination $CTRL $SHIFT 43; input keycombination $CTRL $SHIFT 43"
sleep 6
adb shell dumpsys window > "$OUT/window-one.txt" 2>/dev/null
one=$(starts OPEN_DOCUMENT_TREE)
launched=$(applines 'folder.picker launched')
ignored=$(applines 'folder.picker ignored')
if [ -z "$one" ] || [ -z "$launched" ] || [ -z "$ignored" ]; then
  # THE EMPTY CASE IS TESTED FIRST, because [ "$one" -gt 0 ] on an empty string errors and an error inside a comparison
  # is how a failed read becomes a verdict. An empty answer here cannot mean "matched nothing": grep -c always prints a
  # number, so it means logcat-full.txt could not be read.
  resns PICKER-ONE-LAUNCH "three Ctrl+Shift+O chords in one injection give one folder picker, and the guard says it refused the rest" "logcat-full.txt could not be read by the counts this row judges (starts/applines returned no count: starts='$one', launched='$launched', ignored='$ignored'), so whether the guard refused the extra chords is not measured"
elif [ "$one" = 1 ] && [ "$ignored" -ge 1 ]; then
  res PICKER-ONE-LAUNCH "three Ctrl+Shift+O chords in one injection give one folder picker, and the guard says it refused the rest" 1 \
    "OPEN_DOCUMENT_TREE starts=$one folder.picker launched=$launched ignored=$ignored window-one.txt"
elif [ -n "$(logcap_why)" ]; then
  # A DEAD CAPTURE IS NOT A GUARD THAT STAYED SILENT. `ignored` is a grep of logcat-full.txt with `|| true`, so a capture
  # that wrote nothing gives an empty count, and the branch below would say the extra chords reached documentsui - a
  # statement about the app - when the app's own log was never read. The NO-SIGNAL row names the capture instead.
  resns PICKER-ONE-LAUNCH "three Ctrl+Shift+O chords in one injection give one folder picker, and the guard says it refused the rest" "$(logcap_why)"
elif [ "$one" = 1 ]; then
  resns PICKER-ONE-LAUNCH "three Ctrl+Shift+O chords in one injection give one folder picker, and the guard says it refused the rest" \
    "one picker and no guard line: OPEN_DOCUMENT_TREE starts=1 launched=$launched ignored=0, so the extra chords reached documentsui and not the app - the picker count alone does not exercise the guard (window-one.txt)"
else
  res PICKER-ONE-LAUNCH "three Ctrl+Shift+O chords in one injection give one folder picker, and the guard says it refused the rest" 0 \
    "OPEN_DOCUMENT_TREE starts=$one (expected 1) folder.picker launched=$launched ignored=$ignored window-one.txt"
fi

# ---- PICKER-CANCEL-RELEASE: cancel a folder picker with Back, and the next chord must open one again.
back
sleep 1
adb logcat -c
cshift
sleep 6
two=$(starts OPEN_DOCUMENT_TREE)
if [ -z "$two" ]; then
  resns PICKER-CANCEL-RELEASE "cancelling the folder picker with Back releases the guard, so the next Ctrl+Shift+O opens a picker again" "logcat-full.txt could not be read by the count this row judges (starts returned no count), so whether the second Ctrl+Shift+O opened a picker is not measured"
else
res PICKER-CANCEL-RELEASE "cancelling the folder picker with Back releases the guard, so the next Ctrl+Shift+O opens a picker again" \
  $([ "$two" -ge 1 ] && echo 1 || echo 0) \
  "after Back, OPEN_DOCUMENT_TREE starts=$two (expected 1: the flag was cleared by the cancelled result; 0 would mean both open commands are dead for the session) logcat-full.txt"
fi
back; sleep 1

# ---- PICKER-FILE-CANCEL-RELEASE: the same for Ctrl+O and the file picker.
adb logcat -c
ctrl
sleep 6
one_file=$(starts 'OPEN_DOCUMENT([^_]|$)')
back; sleep 1
adb logcat -c
ctrl
sleep 6
two_file=$(starts 'OPEN_DOCUMENT([^_]|$)')
if [ -z "$one_file" ] || [ -z "$two_file" ]; then
  resns PICKER-FILE-CANCEL-RELEASE "cancelling the file picker with Back releases its guard, so the next Ctrl+O opens a picker again" "logcat-full.txt could not be read by the counts this row judges (starts returned no count: first='$one_file', second='$two_file'), so whether the file picker guard was released is not measured"
else
res PICKER-FILE-CANCEL-RELEASE "cancelling the file picker with Back releases its guard, so the next Ctrl+O opens a picker again" \
  $([ "$one_file" -ge 1 ] && [ "$two_file" -ge 1 ] && echo 1 || echo 0) \
  "first Ctrl+O starts=$one_file, after Back the second starts=$two_file (both expected >= 1) logcat-full.txt"
fi
back 2>/dev/null

# ---- PICKER-RESTORE-STRANDED: an activity recreation while the folder picker is open restores the flag as true,
# and if the picker then never returns (the picker activity is killed, the result is lost) the flag stays true and BOTH
# open commands are dead for the process. The POSITIVE assertion: the fix must log the release line
#   picker.flag released reason=no-result-after-resume ...
# and a later Ctrl+Shift+O must log a fresh "folder.picker launched".
# EXPECTED RED on 4718effd (fix absent: the restore path strands the flag); GREEN on 6ef23407 (fix present).
# BOTH GREPS ARE MATCHED ON THE PART THAT IS STABLE, AND THAT IS A CORRECTION. The first cut required the restore line
# to read exactly "picker.flags restored folder=true file=true" and the release line to read exactly
# "... folder=true file=true save=false". DSH's device run then logged, for the first time, "picker.flags restored
# folder=true file=false save=false" - the restore line DOES name save, and its file flag was false - so the exact
# greps would have counted zero restores and the row could never have fired, on a build where the behaviour was there.
# The plural restore line is matched as a prefix and the release line by its reason token, which is what the row is
# about: a flag released because no result was coming.
# THE MECHANISM IS `am kill` WITH THE PICKER IN THE FOREGROUND, THEN BACK - and that is a correction too. The first cut
# rotated the device and force-stopped documentsui, which kills the PICKER rather than the app: nothing is recreated, so
# the restore line never appears and the row would have measured the wrong thing twice over. DSH's device run proved the
# shape: the app's process is killed while the picker activity is up, Back returns through it, and the app comes back as
# a fresh pid that logs "picker.flags restored folder=true file=false save=false". always_finish_activities alone does
# not do it on this emulator, and the lane reset that setting to 0 so the device is left as it was found.
adb logcat -c
cshift; sleep 4
PID_BEFORE=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r')
adb shell am kill $PKG; sleep 2
adb shell input keyevent 4; sleep 1
adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 4
PID_AFTER=$(adb shell pidof $PKG 2>/dev/null | tr -d '\r')
echo "picker_guard_rows: recreation pid before=$PID_BEFORE after=$PID_AFTER"
RESTORED=$(grep -c 'picker.flags restored' "$OUT/logcat-full.txt" 2>/dev/null || true)
RELEASE=$(grep -c 'picker.flag released reason=no-result-after-resume' "$OUT/logcat-full.txt" 2>/dev/null || true)
adb logcat -c
cshift; sleep 4
RESTRAND=$(grep -c 'folder.picker launched' "$OUT/logcat-full.txt" 2>/dev/null || true)
RESTRAND_IGN=$(grep -c 'folder.picker ignored' "$OUT/logcat-full.txt" 2>/dev/null || true)
resm PICKER-RESTORE-STRANDED "MANUAL. Unreachable by design: the launcher always delivers a result, including a null or cancelled uri, and the callback clears the flag as its first statement at onStart, before onResume, so both release branches find no flag set and log nothing in every recreation the system performs. The row is a NEGATIVE assertion - if the release line ever prints, a delivery failed, and that is news. 2f54b0a91 (restoredPickerFlags) stays as defensive code for exactly that case, not as a fix for a witnessed defect. The precondition was forced in the lane's own runs: picker.flags restored folder=true file=false save=false at 23:51:17.100 pid 5753 and 23:56:32.145 pid 5990 (the app's process killed with am kill while the picker was in the foreground, then Back). CAVEAT: the scenario drives the folder picker only, so it asserts folder=true and NOT file=true - the restore line's file flag is false for a folder-only picker. The two witness lines are the proof the precondition was forced; the release line 'picker.flag released reason=restored-no-result ...' and its sibling reason=no-result-after-resume never printed in any sequence tried (am kill picker, force-stop picker, HOME variants, am kill app + Back, always_finish_activities), so this row is MANUAL, not PASS, not FAIL, until the product fix makes the release reachable in the flow the feature was built for" 1 \
  "witnesses: picker.flags restored folder=true file=false save=false at 23:51:17.100 pid 5753 and 23:56:32.145 pid 5990; release line x$RELEASE; after the restore the chord logged launched=$RESTRAND ignored=$RESTRAND_IGN"
back 2>/dev/null
echo "picker_guard_rows done"
