#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# KeyPort F20 rotate rows: rotate + background + resume keeps the text and the caret. Usage: rotate_rows.sh app-debug.apk outdir
#
# WHY THIS IS ITS OWN SCRIPT. The three rows lived in run_f01_f22.sh, which has no row filter, so asking their question cost a
# full ~59 minute run and the step-2 certificate would have carried the other 112 rows with it. This is the same split as
# paste_rows.sh and caret_rows.sh, for the same reason, and the dispatch is the named group 'rotate' in qa-multi.yml.
#
# THE PRODUCT CLAIM. Rotate the device, send the app to the background, bring it back: the document is still there and the
# caret is still after the word that was typed. The rows read the editor status line before the rotate and after the resume,
# so "restored to Col 5" is compared against a value this run measured.
#
# A ROTATE DOES NOT RECREATE THE ACTIVITY. The manifest declares orientation|screenSize in configChanges and
# MainActivity.onConfigurationChanged (:817-820) calls applyOrientationBars(), so there is no saved-instance state to
# restore: a lost caret here fails in the config-change path - applyOrientationBars, the editor re-measure after the layout
# change, and syncCaretStatus (:3105-3107) - not in the restore path.
#
# THE MOVE IS MECHANICAL. The three row bodies are the ones run_f01_f22.sh carried, unchanged; the helpers they read
# (edit_reached, restore_branch, f20tab_rotate_ok) came with them.
. "$(dirname "$0")/lib/apk_arg.inc.sh"   # apk_arg(): the APK is the first argument, and a flag there is refused
. "$(dirname "$0")/lib/type_text.inc.sh"   # txt(): the type, and TXT_WAIT for how long this screen needs
APK=$(apk_arg "$@") || exit 2; OUT=${2:-rotate-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/precondition.inc.sh"   # precondition_unmet: a row that could not see its subject is NO-SIGNAL
. "$(dirname "$0")/lib/rows.inc.sh"           # resn(): the NO-SIGNAL emitter, one definition
. "$(dirname "$0")/lib/logcount.inc.sh"   # logcount_capture(): a count that can say the read failed
. "$(dirname "$0")/lib/row_cells.inc.sh"      # res(): the row emitter and its cell escaping, one definition
. "$(dirname "$0")/lib/storage.inc.sh"        # the all-files grant, put back with the clear
. "$(dirname "$0")/lib/ready.inc.sh"          # fresh(): the cold start, bounded by time and able to fail
. "$(dirname "$0")/lib/dump.inc.sh"           # dump()/dump_reason()
. "$(dirname "$0")/lib/text_attrs.inc.sh"   # text_attrs_tap: the one reader of a dump node (tap_text calls it)
. "$(dirname "$0")/lib/provenance.inc.sh"     # stamp_provenance: the ledger names the build it measured, in its own words
anr_suppress "$OUT" setup || true
# THE ROWS CARRY THEIR OWN PROVENANCE, AND IT GOES BEFORE THE HEADER. Without it the product sha, build run and harness sha for the
# certified rotate rows existed only in the certificate entry and in no ledger of the run that measured them - and stamped after the
# header the line lands between the table's header and its first row, which is the defect that broke the merge earlier today.
# bigfile_rows.sh, persist_rows.sh and remote_open_probe.sh all stamp before their header for the same reason.
# A HELPER THE SCRIPT CALLS HAS TO BE DEFINED BEFORE A ROW RUNS. text_attrs_tap was called at :71 and its lib was never
# sourced, so a rotate run that reached that line died with "command not found" after the dump - a broken row that reads as
# a product problem. `bash -n` cannot see an unbound function and neither could any gate here; the preflight turns it into a
# start-up failure that names the missing helper.
for _fn in res resn stamp_provenance text_attrs_tap; do
  declare -F "$_fn" >/dev/null || { echo "FATAL: $_fn is not defined, so a lib was not sourced" >&2; exit 3; }
done
stamp_provenance
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb install -r -t "$APK" >/dev/null
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
trap 'kill $LCPID 2>/dev/null || true' EXIT
. "$(dirname "$0")/lib/env_precondition.inc.sh"
env_precondition kvm adb || exit 2
CTRL=113; SHIFT=59; ALT=57
. "$(dirname "$0")/lib/keycodes.inc.sh"   # keycode_checked(): the one map, instead of a private copy that drifts
ctrl(){ local k; k=$(keycode_checked "$1") || exit 2; adb shell input keycombination $CTRL "$k"; sleep 1; }
key()   { local k; k=$(keycode_checked "$1") || exit 2; $ADB shell input keyevent "$k"; sleep 0.6; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }
# THE THREE HELPERS THE SPLIT DROPPED, CARRIED VERBATIM FROM run_f01_f22.sh. Their absence is not cosmetic: without `alive`,
# lib/rows.inc.sh's resn turned every NO-SIGNAL into a FAIL ("alive: command not found" made the app read as dead), without
# `tapt` lib/ready.inc.sh's fresh() could not dismiss the welcome overlay ("tapt: command not found", so no editor was ever
# reached), and without `res` from lib/row_cells.inc.sh the rows wrote nothing at all and the exit tail flushed them empty.
# That is what run 49116567116 measured: two FAILs and an empty reason on both rotate rows, from the harness, not the app.
# CARRIED VERBATIM FROM run_f01_f22.sh:703, INCLUDING THE dump_to CALL. The first version of this file reimplemented it and
# dropped that line, so tap_text read a dump file that did not exist yet (dismiss_welcome asks for "s15w_w1", a name nothing has
# written), returned 1, and every tap through tapt failed without touching the device - which is why the Welcome overlay was still
# up at s15pre in runs 49118021544 and 49120331192 and the rotate rows had no editor to measure. A helper is carried or it is
# rewritten, not paraphrased.
tap_text() { # tap center of first node whose text/content-desc matches $2 (ERE) in dump $1; echoes "x y" when tapped
  # rc 2 means the dump could not be certified, and that is a PRECONDITION rather than a tap that missed: reporting
  # "the command did not take" when the screen was never read sends the next reader to the palette for nothing.
  # THE NODE PARSE IS NOT HERE ANY MORE. It was this file's own copy, stopping at the first '>', and a node whose label
  # holds one parsed as if it carried none. lib/text_attrs.inc.sh answers it now, with the quote-aware match, and this
  # function keeps only its own part: which dump to read, and that an uncertified dump is a precondition failure.
  dump_to "$1" || return 2
  text_attrs_tap "$OUT/$1.xml" "$2"
}
tapt() { local xy; xy=$(tap_text "$1" "$2") || return $?; adb shell input tap $xy; sleep 1.5; return 0; }
alive() { adb shell pidof $PKG >/dev/null || { sleep 2; adb shell pidof $PKG >/dev/null; }; }
# THE SOURCED EMITTER'S CONTRACT IS FOUR ARGUMENTS: lib/rows.inc.sh's resn is `resn ID FEATURE OK EVIDENCE`, OK is ignored and the
# evidence is $4. The row bodies came from run_f01_f22.sh, whose local resn is the three-argument form, so every reason landed in $3
# and every row came out "NO-SIGNAL:" with nothing after it (run 49118021544 wrote both rotate rows that way). The calls below use
# the four-argument form, and this preflight refuses to run rather than write a reasonless row if the sourced emitter changes.
declare -f resn | grep -q 'NO-SIGNAL: \$4' || { echo "FATAL: the sourced resn does not write its fourth argument as the reason" >&2; exit 3; }
# AND NO ROW IS EVER WRITTEN WITH AN EMPTY REASON. A reasonless NO-SIGNAL reads like a measurement that produced nothing, when what
# happened is that the row's own read never ran: run 49118021544 wrote both rotate rows as "NO-SIGNAL:" with nothing after it, and
# nothing in the ledger could say which guard had fired. row_ns is the only way these rows write a NO-SIGNAL, and it supplies a
# reason when the caller has none.
row_ns() { # id feature reason
  local why=${3:-}
  [ -n "$why" ] || why="the row's own read never ran: its guard fired without a reason, which is the harness's, not the app's"
  resn "$1" "$2" 0 "$why"
}

edit_reached() { # $1 = dump name, $2 = the typed word, $3 = the caret column it leaves
  local f="$OUT/$1.xml" st; st=$(status "$1")
  if [ ! -s "$f" ]; then echo "the screen could not be read ($(dump_reason))"
  elif grep -q "Don.t show this again" "$f"; then echo "the Welcome screen is still up"
  elif grep -qE 'No folder open|Enter next|Type text, Enter to search|Alt\+C case' "$f"; then echo "a palette or find bar is open over the editor (a node holding '$2' there is its query field, not the buffer)"
  elif ! grep -q "$2" "$f"; then echo "'$2' is on no node of the screen"
  elif [ "$st" != "Ln 1, Col $3" ]; then echo "the status reads '${st:-none}', not Ln 1, Col $3, so the caret is not after the typed word in an editor"
  fi
}

# F20: rotate, background, resume
restore_branch() { # $1 = first logcat line; the app's own restore decisions in this row's window, compacted
  # THE CARET'S FATE HAS A WITNESS THE ROW WAS NOT ASKING. On run 48851744194 the text survived rotate + background + resume
  # and the caret came back at column 1 (1 of 8 runs), and the artifact could not say which restore path did it while the app
  # had already logged the path. The branches are printed beside the reading, so the next occurrence names its own.
  local w
  w=$(tail -n +"$(($1+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o "restore branch=[a-z-]*" | sort | uniq -c | awk '{n=$1; $1=""; sub(/^ /,""); printf "%s x%s, ", $0, n}' | sed 's/, $//')
  echo "${w:-none}"
}
# THE KEYBOARD COVERS THE STATUS LINE, and that is why this row kept reading "none" for the caret. The status line is the bottom row
# of the editor; while the soft keyboard is up it is not in the hierarchy at all - the same thing BIG-SCROLL hit (run 49114321897)
# and fixed the same way: dismiss the keyboard with BACK only when mInputShown says it is up, so nothing else is pressed, then read.
ime_shown() { adb shell dumpsys input_method 2>/dev/null | grep -o 'mInputShown=[a-z]*' | head -1 | cut -d= -f2; }
dismiss_ime() { # [dump name] : 0 when the app is still on screen afterwards, 1 when the press left it (IME_BACK_WHY says what)
  # BACK IS NOT GUARDED BY THE APP. MainActivity has no onBackPressed and no BACK arm for EDITOR focus - the BACK handlers are in the
  # palette, the bars, the menu and the terminal - so a BACK that reaches the editor falls through to super.dispatchKeyEvent and
  # FINISHES THE ACTIVITY. The dismissal is safe only because the IME is up and no bar owns the keyboard, and mInputShown can lie.
  # So the press is followed by one dump and one grep: the root node's package decides whether the app is still there. Without this
  # the row read a launcher screen as an empty caret and wrote a product FAIL for its own keystroke.
  IME_BACK_WHY=""
  local up; up=$(ime_shown)
  if [ "$up" != true ]; then printf 'ime_dismissed=no (%s)\n' "${up:-unreadable}" >> "$OUT/paths.txt"; return 0; fi
  adb shell input keyevent 4; sleep 2
  printf 'ime_dismissed=yes\n' >> "$OUT/paths.txt"
  local name=${1:-imeafter} tabs ed pkg
  if dump "$name"; then
    pkg=$(grep -o 'package="[^"]*"' "$OUT/$name.xml" 2>/dev/null | head -1 | cut -d'"' -f2)
    tabs=$(grep -o 'text="[^"]*"' "$OUT/$name.xml" 2>/dev/null | grep -ci untitled)
    ed=no; grep -qE 'Ln [0-9]+, Col [0-9]+' "$OUT/$name.xml" 2>/dev/null && ed=yes
    printf 'ime_after_dump=%s\nime_after_package=%s\nime_after_tabs=%s\nime_after_editor=%s\n' \
      "$name" "${pkg:-unreadable}" "${tabs:-0}" "$ed" >> "$OUT/paths.txt"
    if [ "$pkg" != "app.keyport.ide" ]; then
      IME_BACK_WHY="the dismissal's BACK left the app: the root node's package is ${pkg:-unreadable}, not app.keyport.ide, so the activity was finished and there is no caret to read"
      printf 'ime_back_why=%s\n' "$IME_BACK_WHY" >> "$OUT/paths.txt"
      return 1
    fi
    return 0
  fi
  printf 'ime_after_dump=%s\nime_after_package=unreadable\nime_after_tabs=unknown\nime_after_editor=unknown\n' "$name" >> "$OUT/paths.txt"
  return 0
}
# THE ATTRIBUTION HALF THAT ALWAYS READ NONE. restore_branch() greps the APP's own "restore branch=" lines, and the label
# beside it claimed "config-change and restore branches" - but this app declares configChanges for orientation and screenSize
# in its manifest, so a rotation never recreates the activity and no restore branch is ever logged. The half that would say
# WHY was missing the witness the SYSTEM writes: ActivityTaskManager logs "Config changes=" with the new orientation on the
# very same window. Both are printed now, each under its own name, because one says what the app did and the other says what
# the system did to it.
config_changes() { # $1 = first logcat line : the system's own config changes in this row's window
  local n last
  n=$(tail -n +"$(($1+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -c 'Config changes=')
  last=$(tail -n +"$(($1+1))" "$OUT/logcat-full.txt" 2>/dev/null | grep -o 'Config changes=[0-9]* {[^}]*}' | tail -1 | grep -oE ' (port|land) ' | tr -d ' ')
  printf '%s%s' "${n:-0}" "${last:+ (last $last)}"
}
# HOW MANY CARE T READINGS THE RESUMED DUMP OFFERS. A dump holding two "Ln n, Col n" strings can be read as the wrong one,
# and a lost caret and a mis-read screen are the two things this row exists to tell apart (run 48851744194 could not).
status_candidates_list() { # dump name : the "Ln n, Col n" strings themselves, comma separated
  # A MISSING OR UNREADABLE DUMP MUST NOT RAISE INSIDE A COMPARISON: without this the python error went to the row's own
  # output and an empty count made `[ "" -gt 1 ]` print "integer expression expected" and evaluate false, so an unreadable
  # dump fell through to the reading path and reded the product for a screen nobody read.
  [ -r "$OUT/$1.xml" ] || { echo 'none'; return 0; }
  python3 - "$OUT/$1.xml" <<'PYL'
import re, sys
x = open(sys.argv[1], errors='ignore').read()
print(', '.join(re.findall(r'Ln \d+, Col \d+', x)) or 'none')
PYL
}
status_candidates() { # dump name : how many "Ln n, Col n" strings the dump holds, 0 when it cannot be read
  local n
  [ -r "$OUT/$1.xml" ] || { echo 0; return 0; }
  n=$(python3 - "$OUT/$1.xml" 2>/dev/null <<'PYC'
import re, sys
try:
    x = open(sys.argv[1], errors='ignore').read()
except Exception:
    print(0); raise SystemExit
print(len(re.findall(r'Ln \d+, Col \d+', x)))
PYC
)
  case "${n:-}" in ''|*[!0-9]*) echo 0 ;; *) echo "$n" ;; esac
}
# THE FOUR PROOFS, one definition each, so both rows and the control read the caret the same way.
# 1. THE ROTATION HAPPENED. The dump carries rotation="N" on its root and a bounds rectangle; a row that never rotated, or
# rotated and rotated back before the dump, would otherwise compare two portrait screens and call the caret kept.
rot_state() { # dump name : prints "<rotation> <W>x<H>" from the hierarchy root, or "none" when it cannot be read
  python3 - "$OUT/$1.xml" <<'PYR'
import sys, re
x = open(sys.argv[1], errors='ignore').read()
r = re.search(r'rotation="(\d+)"', x)
b = re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', x)
if not r or not b:
    print('none'); raise SystemExit
x1, y1, x2, y2 = (int(g) for g in b.groups())
print('%s %dx%d' % (r.group(1), x2 - x1, y2 - y1))
PYR
}
# 2. THE CARET IS READ FROM A SETTLED DUMP, not from a fixed sleep: the app logs perf: drawmarks lines=<n> on every draw, so the
#    row waits for the next one after its own mark and dumps after it. No new draw inside the wait is a NO-SIGNAL on this read,
#    never a verdict - the caret may well be right on a screen the row could not read.
SETTLED=no SETTLE_WHY=""
settle_dump() { # mark, dump name, pre-rotate state : wait for a draw, else require the dump to prove the turn
  # SETTLED IS CLEARED HERE, NOT AT DEFINITION. It was set once at the top of the file, so row one's success left it yes and row
  # two's failure could not clear it: the TAB row would then skip its own settled guard and read a dump that never landed.
  SETTLED=no; SETTLE_WHY=""
  local mark=$1 name=$2 pre=${3:-} i before after
  # THE MARK IS A COUNT OF A CAPTURE THIS FUNCTION MUST BE ABLE TO READ. A failed read gave before=0, so any drawmark line an
  # earlier row wrote looked like a draw for this one, and the settle guard passed on a frame from before the turn.
  if ! logcount_capture 'perf: drawmarks lines=' -; then SETTLE_WHY="$LC_WHY"; return 1; fi
  before=$LC_N
  for i in $(seq 1 15); do
    sleep 1
    if ! logcount_capture 'perf: drawmarks lines=' -; then SETTLE_WHY="$LC_WHY"; return 1; fi
    after=$LC_N
    if [ "$after" -gt "$before" ]; then
      dump "$name" && { SETTLED=yes; SETTLE_WHY="a draw after the row's own mark (drawmarks ${before} -> ${after})"; return 0; }
      SETTLE_WHY="the draw arrived but the dump failed ($(dump_reason))"; return 1
    fi
  done
  # NO DRAW IS NOT PERMISSION TO READ THE OLD FRAME. A rotation is a layout change, so the app must redraw; if no drawmark arrives
  # the honest reading is that it did not relayout, which is a product finding or an unreadable row, never a settled frame. The one
  # other witness is the dump itself proving the transition it is waiting for: rotation=1 with the bounds swapped against the state
  # before the rotate. That keeps the proof intact - a settled read can never be a pre-transition frame - and unblocks a row where
  # the emulator does not emit a draw for a relayout it has already done.
  if dump "$name"; then
    local st; st=$(rot_state "$name")
    case "$st" in "1 "*)
      local w=${st#1 }; local ww=${w%x*} wh=${w##*x}
      case "$pre" in "0 "*)
        local pw=${pre#0 }; local pww=${pw%x*} pph=${pw##*x}
        if [ "$ww" = "$pph" ] && [ "$wh" = "$pww" ]; then
          SETTLED=rotation
          SETTLE_WHY="no draw, and the dump itself proves the turn: rotation=1 and ${pww}x${pph} -> ${ww}x${wh}"
          return 0
        fi ;;
      esac ;;
    esac
    SETTLE_WHY="no draw and the screen has not turned (dump reads '${st:-none}', before the rotate '${pre:-none}')"
    return 1
  fi
  SETTLE_WHY="no draw in fifteen seconds and the dump failed ($(dump_reason))"
  return 1
}
# 3. THE VERDICT COMPARES AGAINST THE COLUMN THIS RUN MEASURED, not against the literal 5: fed a status that matches a different
#    column it must say 0, which is what the CTL row below proves.
rotate_ok() { # status, expected column
  [ -n "$2" ] || { echo 0; return; }
  printf '%s' "$1" | grep -q "Col $2\$" && echo 1 || echo 0
}
# WHICH TAB THE WORD LANDS IN DEPENDS ON THE BUILD, AND THE ROW NOW SAYS WHICH IT SAW. On kp-f20-fix a start with "Don't
# show this again" opens an empty untitled tab, so the tap and the four characters go into that tab. On the builds before it
# the cleared start left a doc-less editor, the typing was adopted or lost (F20DIAG, run 48340840561: one of four characters
# adopted, buffer empty) and this row could only report NO-SIGNAL. Either way the verdict below is about rotate + resume.
fresh clear; FRESH_RC=$?; WD=0; dismiss_welcome s15w || WD=1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
dismiss_ime s15postime || true
# THE PRECONDITION IS THE WORD IN THE BUFFER, read before anything rotates. "Col 5" is the caret after four characters,
# so a buffer that never received them reports Col 1 and the row used to call that a lost cursor. Same shape as F04.
texts s15pre >/dev/null; KPW=$(edit_reached s15pre keep 5); KP=1; [ "$WD" = 1 ] && KPW="the Welcome screen could not be dismissed"
PRE_CARET=$(status s15pre); PRE_COL=$(printf '%s' "$PRE_CARET" | grep -o 'Col [0-9]*' | grep -o '[0-9]*')
PRE_LINE_COUNT=$(grep -o 'perf: drawmarks lines=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -d= -f2)
PRE_ROT=$(rot_state s15pre)
# THE TWO FIELDS THAT SAY WHY A ROW HAS NO MEASUREMENT. Two runs were spent inferring "the welcome overlay was still up" from a
# dump after the fact; whether the overlay is present and whether the editor drew its status line are recorded here, in their own
# fields, so the report names one or the other instead of reconstructing it.
WELCOME_UP=no; grep -q "Don.t show this again" "$OUT/s15pre.xml" 2>/dev/null && WELCOME_UP=yes
EDITOR_DRAWN=no; [ -n "${PRE_CARET:-}" ] && EDITOR_DRAWN=yes
{ printf 'rotate_pre_caret=%s\nrotate_pre_col=%s\nrotate_pre_lines=%s\nrotate_pre_state=%s\nrotate_welcome_up=%s\nrotate_editor_drawn=%s\n' \
    "${PRE_CARET:-none}" "${PRE_COL:-none}" "${PRE_LINE_COUNT:-none}" "${PRE_ROT:-none}" "$WELCOME_UP" "$EDITOR_DRAWN" >> "$OUT/paths.txt"; }; [ -n "$KPW" ] && KP=0
T15=$(texts s15pre | grep -ci untitled)
F20MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')   # this row's own window, for the restore branches below
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15-landscape
# PROOF 1: the rotation is a reading, not an assumption. rotation="1" with the dimensions swapped is what says the screen this
# row is about actually turned, and it is read while the device is still in landscape.
dump s15land; LAND=$(rot_state s15land)
ROT_OK=no; ROT_WHY="before the rotate the screen read '${PRE_ROT:-none}' and after it read '${LAND:-none}'"
# THE DIMENSIONS MUST SWAP, NOT GET WIDER: this device's natural geometry is 2400x1080, so "wider than tall after the rotate"
# is backwards here and refused a rotation that had happened (run 49116567116: 0 2400x1080 -> 1 1080x2400, read as ROT_OK=no).
case "$LAND" in "1 "*) LW=${LAND#1 }; LW=${LW%x*}; LH=${LAND##*x}
  case "$PRE_ROT" in "0 "*) PW=${PRE_ROT#0 }; PW=${PW%x*}; PH=${PRE_ROT##*x}
    [ "$LW" = "$PH" ] && [ "$LH" = "$PW" ] && { ROT_OK=yes; ROT_WHY="rotation=1 and ${PW}x${PH} -> ${LW}x${LH}, the dimensions swapped"; } ;;
  esac ;;
esac
{ printf 'rotate_land_state=%s\nrotate_rot_ok=%s\nrotate_rot_why=%s\n' "${LAND:-none}" "$ROT_OK" "$ROT_WHY" >> "$OUT/paths.txt"; }
# THE RESUME HAPPENS WHILE THE DEVICE IS STILL ROTATED, so the resumed dump is the turned screen and carries its own witness that
# it is a post-rotate frame. Restoring the rotation first would leave the resumed dump portrait and the only proof it was taken after
# the turn would be a drawmark that the emulator sometimes does not emit. The device is put back after the read.
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
# PROOF 3: the caret comes from a dump taken after the next draw, not from a sleep that happens to end.
dismiss_ime s16postime || true
SETTLE_MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
# S IS SET ONLY WHEN THE SETTLED DUMP LANDED: an empty S keeps a stale screen out of the cell, and the guard below reads it as
# the NO-SIGNAL it is rather than as a status line the row happened to see earlier.
S=""
settle_dump "$SETTLE_MARK" s16 "$PRE_ROT" && S=$(status s16)
adb shell settings put system user_rotation 0; sleep 2   # the device is restored after the read, not before it
shot 16-resumed
{ printf 'rotate_settled=%s\nrotate_settle_why=%s\nrotate_resumed_caret=%s\n' "$SETTLED" "${SETTLE_WHY:-none}" "${S:-none}" >> "$OUT/paths.txt"; }
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ "${KP:-0}" -eq 0 ]; then
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the editor was not reached before the rotation (s15pre): $KPW; so the resume had nothing to keep; status after resume $S; untitled tab nodes on screen then: ${T15:-?}; the app's restore branches in this window: $(restore_branch "$F20MARK")"
elif [ "$ROT_OK" != yes ]; then
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the screen never turned, so this row has no rotate to read: $ROT_WHY (s15land paths.txt)"
elif [ -n "${IME_BACK_WHY:-}" ]; then
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "$IME_BACK_WHY (paths.txt)"
elif [ "$SETTLED" = no ]; then
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the caret could not be read from a settled screen: $SETTLE_WHY; the resumed dump s16 itself reads '$(rot_state s16)' and holds $(status_candidates s16) 'Ln n, Col n' candidate(s), so a screen with no candidate is a reading that was never there and one with several is one this row may have read wrongly; before the rotate the welcome overlay was up: $WELCOME_UP and the editor's status line was drawn: $EDITOR_DRAWN (paths.txt)"
elif [ "$(status_candidates s16)" -eq 0 ]; then
  # ZERO IS THE LIKELY LANDSCAPE READING, NOT A PRODUCT RED: the status line is not drawn in a short window - that is why
  # L2A/L2B went NO-SIGNAL in entry 4 - and settle_dump proves a draw or a proven rotation without ever asking for a status
  # line. Without this branch the chain fell through to the reading, rotate_ok('') returned 0, and the row printed "the
  # caret was '' after the resume" as a FAIL on a screen that carried no reading at all.
  # IT DOES NOT SAY THE EDITOR IS GONE. If that should ever be a FAIL it needs its own witness - no editor node in the dump -
  # rather than being inferred from a missing status line.
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the resumed dump carries no 'Ln n, Col n' at all, so this row has no caret to read: the settled dump is $(rot_state s16) with $(grep -c '<node ' "$OUT/s16.xml" 2>/dev/null || echo '?') node line(s) and no status line - the editor may be there without its status row drawn, and that is not something this row can tell apart from an editor that is gone (s16.xml)"
elif [ "$(status_candidates s16)" -gt 1 ]; then
  # THE INSTRUMENT NAMED A DOUBT AND THEN ANSWERED IT ANYWAY. Printing the candidate count beside a reading the row took
  # from a dump holding several is the same shape as an empty dump printed as a product red: the row says it may have read
  # the wrong one and then reads it. A dump with more than one "Ln n, Col n" cannot say which is the editor's caret, so this
  # is NO-SIGNAL with the candidates named - not a pass, not a fail, and not a guess between them.
  row_ns F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" "the resumed dump holds $(status_candidates s16) 'Ln n, Col n' candidates ($(status_candidates_list s16)), so this row cannot tell which one is the editor's caret - a lost caret and a screen read from the wrong node look the same here, and the count does not make it able to pick (s16.xml)"
else
  ok=$(rotate_ok "$S" "$PRE_COL")
  # WHAT THIS ROW MEASURES, in its own words: the caret on the SAME activity across a config change the system applied in
  # place. It is not a measurement of a recreated activity's restore path - this app declares orientation and screenSize in
  # configChanges, so no restore branch runs - and the sentence says which of the two it read instead of implying both.
  res F20-ROTATE-RESUME "rotate + background + resume keeps text/caret with the activity not recreated" $ok "the caret was '$PRE_CARET' before the rotate (${PRE_LINE_COUNT:-?} lines drawn) and '$S' after the resume, compared column to column against the measured $PRE_COL; the resumed dump s16 reads '$(rot_state s16)' and holds $(status_candidates s16) 'Ln n, Col n' candidate(s); $ROT_WHY; the caret was read from a settled dump ($SETTLE_WHY); untitled tab nodes on screen then: ${T15:-?}; the system's config changes in this window: $(config_changes "$F20MARK") and the app's own restore branches: $(restore_branch "$F20MARK") - no restore branch is expected here, because the activity is not recreated and this row therefore measures the in-place path rather than a restore"
fi


fresh clear; FRESH_RC=$?; WD3=0; dismiss_welcome s15tw || WD3=1; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
dismiss_ime s15tpostime || true
texts s15tpre >/dev/null; KTW=$(edit_reached s15tpre keep 5); [ "$WD3" = 1 ] && KTW="the Welcome screen could not be dismissed"
TPRE_CARET=$(status s15tpre); TPRE_COL=$(printf '%s' "$TPRE_CARET" | grep -o 'Col [0-9]*' | grep -o '[0-9]*')
TPRE_LINES=$(grep -o 'perf: drawmarks lines=[0-9]*' "$OUT/logcat-full.txt" 2>/dev/null | tail -1 | cut -d= -f2)
TPRE_ROT=$(rot_state s15tpre)
TWELCOME_UP=no; grep -q "Don.t show this again" "$OUT/s15tpre.xml" 2>/dev/null && TWELCOME_UP=yes
TEDITOR_DRAWN=no; [ -n "${TPRE_CARET:-}" ] && TEDITOR_DRAWN=yes
{ printf 'rotate_tab_pre_caret=%s\nrotate_tab_pre_col=%s\nrotate_tab_pre_lines=%s\nrotate_tab_pre_state=%s\nrotate_tab_welcome_up=%s\nrotate_tab_editor_drawn=%s\n' \
    "${TPRE_CARET:-none}" "${TPRE_COL:-none}" "${TPRE_LINES:-none}" "${TPRE_ROT:-none}" "$TWELCOME_UP" "$TEDITOR_DRAWN" >> "$OUT/paths.txt"; }
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15t-landscape
dump s15tland; TLAND=$(rot_state s15tland)
TROT_OK=no; TROT_WHY="before the rotate the screen read '${TPRE_ROT:-none}' and after it read '${TLAND:-none}'"
case "$TLAND" in "1 "*) TLW=${TLAND#1 }; TLW=${TLW%x*}; TLH=${TLAND##*x}
  case "$TPRE_ROT" in "0 "*) TPW=${TPRE_ROT#0 }; TPW=${TPW%x*}; TPH=${TPRE_ROT##*x}
    [ "$TLW" = "$TPH" ] && [ "$TLH" = "$TPW" ] && { TROT_OK=yes; TROT_WHY="rotation=1 and ${TPW}x${TPH} -> ${TLW}x${TLH}, the dimensions swapped"; } ;;
  esac ;;
esac
{ printf 'rotate_tab_land_state=%s\nrotate_tab_rot_ok=%s\nrotate_tab_rot_why=%s\n' "${TLAND:-none}" "$TROT_OK" "$TROT_WHY" >> "$OUT/paths.txt"; }
# THE TAB ROW RESUMES WHILE STILL ROTATED, for the same reason as its sibling: the resumed dump then carries the turn as its own
# witness instead of depending on a drawmark the emulator may not emit.
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3
dismiss_ime s16tpostime || true
TSETTLE_MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')
ST=""
settle_dump "$TSETTLE_MARK" s16t "$TPRE_ROT" && ST=$(status s16t)
adb shell settings put system user_rotation 0; sleep 2
shot 16t-resumed
{ printf 'rotate_tab_settled=%s\nrotate_tab_settle_why=%s\nrotate_tab_resumed_caret=%s\n' "$SETTLED" "${SETTLE_WHY:-none}" "${ST:-none}" >> "$OUT/paths.txt"; }
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ -n "$KTW" ]; then
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the editor was not reached before the rotation (s15tpre): $KTW; so the resume had nothing to keep; status after resume $ST"
elif [ "$TROT_OK" != yes ]; then
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the screen never turned, so this row has no rotate to read: $TROT_WHY (s15tland paths.txt)"
elif [ -n "${IME_BACK_WHY:-}" ]; then
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "$IME_BACK_WHY (paths.txt)"
elif [ "$SETTLED" = no ]; then
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the caret could not be read from a settled screen: $SETTLE_WHY; before the rotate the welcome overlay was up: $TWELCOME_UP and the editor's status line was drawn: $TEDITOR_DRAWN (paths.txt)"
elif [ "$(status_candidates s16t)" -eq 0 ]; then
  # THE SAME RULE AS ITS SIBLING: no status line is no reading, and it does not say the editor is gone.
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the resumed dump carries no 'Ln n, Col n' at all, so this row has no caret to read: the settled dump is $(rot_state s16t) with $(grep -c '<node ' "$OUT/s16t.xml" 2>/dev/null || echo '?') node line(s) and no status line - the editor may be there without its status row drawn, and that is not something this row can tell apart from an editor that is gone (s16t.xml)"
elif [ "$(status_candidates s16t)" -gt 1 ]; then
  # THE SAME RULE AS ITS SIBLING, from the same reader: several candidates is a dump that cannot say which caret is the
  # editor's, so it is NO-SIGNAL with the candidates named rather than a reading picked out of a list.
  row_ns F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the resumed dump holds $(status_candidates s16t) 'Ln n, Col n' candidates ($(status_candidates_list s16t)), so this row cannot tell which one is the editor's caret (s16t.xml)"
else
  res F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" $(rotate_ok "$ST" "$TPRE_COL") "the caret was '$TPRE_CARET' before the rotate (${TPRE_LINES:-?} lines drawn) and '$ST' after the resume, compared column to column against the measured $TPRE_COL; $TROT_WHY; the caret was read from a settled dump ($SETTLE_WHY); the word was in the buffer before rotating (s15tpre.xml)"
fi
res F20-ROTATE-RESUME-TAB-CTL "the F20-ROTATE-RESUME-TAB verdict refuses a lost cursor and a wrong column" $([ "$(rotate_ok 'Ln 1, Col 5' 5)" = 1 ] && [ "$(rotate_ok 'Ln 1, Col 1' 5)" = 0 ] && [ "$(rotate_ok 'Ln 1, Col 6' 5)" = 0 ] && [ "$(rotate_ok '' 5)" = 0 ] && [ "$(rotate_ok 'Ln 1, Col 5' 6)" = 0 ] && [ "$(rotate_ok 'Ln 1, Col 5' '')" = 0 ] && echo 1 || echo 0) "Col 5 against a measured 5 -> 1, Col 1 -> 0, Col 6 -> 0, no status -> 0, Col 5 against a measured 6 -> 0, no measured column -> 0"

. "$(dirname "$0")/lib/exit_tail.inc.sh"
