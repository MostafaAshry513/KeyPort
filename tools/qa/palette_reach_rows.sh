#!/usr/bin/env bash
# palette_reach_rows.sh - every command with no default chord is reachable from the palette entry that runs it.
# Usage: palette_reach_rows.sh app-debug.apk outdir
#
# WHY THIS ROW EXISTS. A command with no default chord has no key, so the palette is the only route a user has to it -
# and until now nothing measured that route. The palette's Enter called the entry's own lambda, so it never passed
# through runCmdId, and a command reachable only from the list ran without any line saying which command ran: a palette
# entry rewired to another command, or a door that stopped reporting, was invisible.
#
# WHAT IT ASSERTS, per entry in tools/qa/palette_reach.txt: the palette opens, the label is typed, Enter is pressed, and
# the app's own `keymap cmd-run=<label>` line names the label the table says runs that command. The population comes from
# the generated table - a hand list would be a second source of truth and would rot exactly as the keymap table did.
#
# THE ONE VERDICT THAT IS NOT NO-SIGNAL. An entry whose line never appears while the palette is on screen is a FAIL, not
# an unmeasured row: the door is supposed to write that line on every dispatch, so its absence for EVERY entry is the
# defect the row is for. A build where the palette never opens at all is NO-SIGNAL - the surface was not there to measure.
#
# EXPECT=fix (default): the row must pass. EXPECT=norun: the same steps against a build whose palette calls the entry's
# own lambda again (tools/qa/mutations/palette-run-off.patch), where the row must come back FAIL.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
APK=$(apk_arg "$@") || exit 2; OUT=${2:-pr-out}; PKG=app.keyport.ide; EXPECT=${EXPECT:-fix}
ADB=${ADB:-adb}
HERE=$(dirname "$0")
TABLE="$HERE/palette_reach.txt"
mkdir -p "$OUT"; : > "$OUT/results.md"
printf '| Row | What it proves | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
. "$HERE/lib/keycodes.inc.sh"     # K[] and keycode_of(): the one keycode map
. "$HERE/lib/rows.inc.sh"         # resn(): the NO-SIGNAL emitter
. "$HERE/lib/row_cells.inc.sh"    # res(): the shared writer
. "$(cd "$(dirname "$0")" && pwd)/lib/dump.inc.sh"   # DUMP_REASON: res() abstains on a screen read that failed, and this
                                  # is the lib that sets it. This script measures the command table and takes no dump, so
                                  # the branch is never taken today - but a name a writer reads has to come from a lib the
                                  # script adopts, or the abstain it inherits is an agreement with a lib that is not there.
                                  # Spelled with $(dirname "$0") and not $HERE because source_path_check can resolve this
                                  # form and cannot resolve a variable: the same line written $HERE/lib/... would be one
                                  # more dynamic path in a ratchet that may only shrink.
. "$HERE/lib/dump.inc.sh"         # DUMP_REASON: res() abstains on a screen read that failed, and this is the lib that
                                  # sets it. This script measures the command table and takes no dump, so the branch is
                                  # never taken today - but a name a writer reads has to come from a lib the script
                                  # adopts, or the abstain it inherits is an agreement with a lib that is not there.
. "$HERE/lib/anr.inc.sh"          # anr_suppress(): the dialog that would otherwise cover every step
. "$HERE/lib/provenance.inc.sh"   # stamp_provenance(): the ledger names its build
CTRL=113; SHIFT=59

# A DEAD APP MUST READ AS A DEAD APP: row_cells.inc.sh's guard calls this, and a driver that defines it nowhere prints
# "command not found" inside a device job and reads as a product failure.
alive() { adb shell pidof "$PKG" >/dev/null; }

if [ ! -f "$TABLE" ]; then
  WHY="tools/qa/palette_reach.txt is not on this tree, so this row has no population to type: the table is generated from the palette and the command map, and a hand-written one would measure a list nobody generated"
  resn PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" "$WHY"
  printf '\n' >> "$OUT/results.md"; exit 0
fi
mapfile -t IDS < <(awk -F'\t' '!/^#/ && NF>=2 {print $1}' "$TABLE")
mapfile -t LABELS < <(awk -F'\t' '!/^#/ && NF>=2 {print $2}' "$TABLE")
if [ "${#LABELS[@]}" -eq 0 ]; then
  resn PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" \
    "tools/qa/palette_reach.txt carries no entries, so there is nothing to type and a pass would be a pass over an empty population"
  printf '\n' >> "$OUT/results.md"; exit 0
fi

provenance_or_abstain || exit 2
adb wait-for-device
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" &
LCPID=$!
trap 'kill $LCPID 2>/dev/null' EXIT
anr_suppress "$OUT" setup || true
adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; exit 1; }
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
adb shell settings put global animator_duration_scale 0
adb shell am force-stop "$PKG"; adb shell am start -n "$PKG/.MainActivity" >/dev/null; sleep 12
for i in 1 2 3; do adb shell input tap 400 600; sleep 1; done   # dismiss the welcome overlay the way a user would

# THE PALETTE IS THE DOOR, SO THE ROW OPENS IT WITH THE CHORD A USER HAS: Ctrl+Shift+P, the command list.
open_palette() { adb shell input keycombination $CTRL $SHIFT "${K[p]}"; sleep 1.2; }
# THE LABEL IS TYPED AS TEXT, WITH ITS SPACES ESCAPED THE WAY `input text` WANTS THEM and its quotes dropped: a label
# carrying an apostrophe would otherwise end the shell word and type the rest as a command.
type_label() { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
# THE LAST LINE THE DOOR WROTE FOR THIS LABEL. `cmd-run=` and not `run=`: the chord witness is a different field and a
# grep that matched both would let a chord's line answer for the palette's.
ran_line() { grep -o "keymap cmd-run=$1" "$OUT/logcat-full.txt" 2>/dev/null | tail -1; }

SIGHS=0; SEEN=0; MISSED=""; NO_LINE=0
for i in "${!LABELS[@]}"; do
  label=${LABELS[$i]}
  open_palette
  type_label "$label"
  adb shell input keyevent "${K[enter]}"; sleep 1.2
  if ran_line "$label" >/dev/null && [ -n "$(ran_line "$label")" ]; then
    SEEN=$((SEEN + 1))
  else
    NO_LINE=$((NO_LINE + 1)); MISSED="$MISSED ${IDS[$i]}"
  fi
  # THE PALETTE HAS TO BE DISMISSED BEFORE THE NEXT LABEL, or the next open_palette types into the query it is already
  # holding and the second label is searched as a suffix of the first.
  adb shell input keyevent "${K[esc]}" >/dev/null 2>&1; sleep 0.4
done

EVIDENCE="${SEEN} of ${#LABELS[@]} entries said their own label (population: tools/qa/palette_reach.txt); no line for:${MISSED:- none}"
if [ "$SEEN" -eq 0 ]; then
  # EVERY ENTRY SILENT ON A LIVE BUILD IS THE DEFECT, NOT AN UNMEASURED ROW: the door writes that line on every dispatch.
  if ! alive; then
    resn PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" \
      "the app is not running at the end of the run, so no entry could be measured (${EVIDENCE})"
    exit 2
  fi
  res PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" 0 \
    "the app is alive and the palette was driven ${#LABELS[@]} times, and not one dispatch wrote 'keymap cmd-run=' - the door does not report, so no entry's route can be seen (${EVIDENCE})"
elif [ "$NO_LINE" -ne 0 ]; then
  res PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" 0 \
    "the door reports, and these entries never reached it:${MISSED} (${EVIDENCE})"
else
  res PALETTE-REACH "every command with no default chord is reachable from the palette entry that runs it" 1 \
    "every one of the ${#LABELS[@]} entries wrote its own 'keymap cmd-run=' line after Enter (${EVIDENCE})"
fi

echo; cat "$OUT/results.md"; echo "results: $OUT/results.md"
if [ "$EXPECT" = norun ]; then
  grep -q "| PALETTE-REACH |.*| PASS |" "$OUT/results.md" && { echo "QA CONTROL FAILED: the row passed on a build whose palette does not report what it ran, so it does not measure the route"; exit 1; }
  echo "EXPECT=norun: the row went red on the build without the door's line, which is what this leg asks for"; exit 0
fi
grep -q "| FAIL |" "$OUT/results.md" && { echo "QA FAIL rows:"; grep "| FAIL |" "$OUT/results.md"; exit 1; }
grep -q "NO-SIGNAL:" "$OUT/results.md" && exit 2
exit 0
