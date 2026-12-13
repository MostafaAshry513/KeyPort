#!/usr/bin/env bash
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
APK=$1; OUT=${2:-rotate-out}; PKG=app.keyport.ide
mkdir -p "$OUT"; : > "$OUT/results.md"
. "$(dirname "$0")/lib/anr.inc.sh"
. "$(dirname "$0")/lib/precondition.inc.sh"   # precondition_unmet: a row that could not see its subject is NO-SIGNAL
. "$(dirname "$0")/lib/rows.inc.sh"           # res/resn: the row emitters, one definition
. "$(dirname "$0")/lib/storage.inc.sh"        # the all-files grant, put back with the clear
. "$(dirname "$0")/lib/ready.inc.sh"          # fresh(): the cold start, bounded by time and able to fail
. "$(dirname "$0")/lib/dump.inc.sh"           # dump()/dump_reason()
anr_suppress "$OUT" setup || true
printf '| Step | Feature | Result | Evidence |\n| --- | --- | --- | --- |\n' >> "$OUT/results.md"
adb wait-for-device
adb install -r -t "$APK" >/dev/null
adb logcat -c
adb logcat -v threadtime > "$OUT/logcat-full.txt" & LCPID=$!
trap 'kill $LCPID 2>/dev/null || true' EXIT
. "$(dirname "$0")/lib/env_precondition.inc.sh"
env_precondition kvm adb || exit 2
CTRL=113; SHIFT=59; ALT=57
declare -A K=([a]=29 [b]=30 [c]=31 [d]=32 [e]=33 [f]=34 [g]=35 [h]=36 [i]=37 [j]=38 [k]=39 [l]=40 [m]=41 [n]=42 [o]=43 [p]=44 [q]=45 [r]=46 [s]=47 [t]=48 [u]=49 [v]=50 [w]=51 [x]=52 [y]=53 [z]=54)
ctrl()  { adb shell input keycombination $CTRL ${K[$1]}; sleep 1; }
key()   { adb shell input keyevent "${K[$1]}"; sleep 0.6; }
txt()   { local t="${1// /%s}"; t="${t//\'/}"; adb shell "input text '$t'"; sleep 0.8; }
shot()  { adb exec-out screencap -p > "$OUT/$1.png"; }
texts() { dump "$1" | grep -o 'text="[^"]*"' | sed 's/text="//;s/"$//' | grep -v '^$'; }
status(){ texts "$1" | grep -o -m1 -E 'Ln [0-9]+, Col [0-9]+' | head -1; }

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
# WHICH TAB THE WORD LANDS IN DEPENDS ON THE BUILD, AND THE ROW NOW SAYS WHICH IT SAW. On kp-f20-fix a start with "Don't
# show this again" opens an empty untitled tab, so the tap and the four characters go into that tab. On the builds before it
# the cleared start left a doc-less editor, the typing was adopted or lost (F20DIAG, run 48340840561: one of four characters
# adopted, buffer empty) and this row could only report NO-SIGNAL. Either way the verdict below is about rotate + resume.
fresh clear; FRESH_RC=$?; WD=0; dismiss_welcome s15w || WD=1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
# THE PRECONDITION IS THE WORD IN THE BUFFER, read before anything rotates. "Col 5" is the caret after four characters,
# so a buffer that never received them reports Col 1 and the row used to call that a lost cursor. Same shape as F04.
texts s15pre >/dev/null; KPW=$(edit_reached s15pre keep 5); KP=1; [ "$WD" = 1 ] && KPW="the Welcome screen could not be dismissed"; [ -n "$KPW" ] && KP=0
T15=$(texts s15pre | grep -ci untitled)
F20MARK=$(wc -l < "$OUT/logcat-full.txt" 2>/dev/null | tr -d ' ')   # this row's own window, for the restore branches below
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15-landscape; adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; S=$(status s16); shot 16-resumed
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ "${KP:-0}" -eq 0 ]; then
  resn F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" "the editor was not reached before the rotation (s15pre): $KPW; so the resume had nothing to keep; status after resume $S; untitled tab nodes on screen then: ${T15:-?}; the app's restore branches in this window: $(restore_branch "$F20MARK")"
else
  ok=0; echo "$S" | grep -q "Col 5" && ok=1; res F20-ROTATE-RESUME "rotate + background + resume keeps text/cursor" $ok "$S (the word was in the buffer before rotating; untitled tab nodes on screen then: ${T15:-?}; the app's restore branches in this window: $(restore_branch "$F20MARK"))"
fi


f20tab_rotate_ok() { printf '%s' "$1" | grep -q 'Col 5' && echo 1 || echo 0; }   # $1 status after the resume
f20tab_hotexit_ok() { [ "${1:-0}" -ge 1 ] && echo 1 || echo 0; }                  # $1 nodes holding the text after the restart
fresh clear; FRESH_RC=$?; WD3=0; dismiss_welcome s15tw || WD3=1; ctrl n; sleep 1; adb shell input tap 400 600; sleep 2; txt "keep"; sleep 1
texts s15tpre >/dev/null; KTW=$(edit_reached s15tpre keep 5); [ "$WD3" = 1 ] && KTW="the Welcome screen could not be dismissed"
adb shell settings put system accelerometer_rotation 0
adb shell settings put system user_rotation 1; sleep 3; shot 15t-landscape; adb shell settings put system user_rotation 0; sleep 3
adb shell input keyevent 3; sleep 15; adb shell am start -n $PKG/.MainActivity >/dev/null; sleep 3; ST=$(status s16t); shot 16t-resumed
if [ "${FRESH_RC:-0}" != 0 ]; then
  # A COLD START THAT NEVER ARRIVED IS NOT A VERDICT ABOUT THE PRODUCT. The library's fresh() returns 1 with the wait in
  # FRESH_SECONDS and the dump count in FRESH_ITERATIONS; a row that reads the screen after that is reading a screen that
  # was never ready, so it refuses and names the wait instead of printing whatever was there as a PASS or a FAIL.
  resn F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the app never reached the editor in ${FRESH_SECONDS:-?}s over ${FRESH_ITERATIONS:-?} dump(s) (the cold-start wait is the library's ${FRESH_TIMEOUT:-90}s deadline), so this row has no reading of the resume"
elif [ -n "$KTW" ]; then
  resn F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" "the editor was not reached before the rotation (s15tpre): $KTW; so the resume had nothing to keep; status after resume $ST"
else
  res F20-ROTATE-RESUME-TAB "rotate + background + resume keeps text/cursor (a tab opened with Ctrl+N first)" $(f20tab_rotate_ok "$ST") "$ST (the word was in the buffer before rotating, s15tpre.xml)"
fi
res F20-ROTATE-RESUME-TAB-CTL "the F20-ROTATE-RESUME-TAB verdict refuses a lost cursor and a wrong column" $([ "$(f20tab_rotate_ok 'Ln 1, Col 1')" = 0 ] && [ "$(f20tab_rotate_ok 'Ln 1, Col 6')" = 0 ] && [ "$(f20tab_rotate_ok '')" = 0 ] && [ "$(f20tab_rotate_ok 'Ln 1, Col 5')" = 1 ] && echo 1 || echo 0) "Col 1 -> 0, Col 6 -> 0, none -> 0, Col 5 -> 1"

. "$(dirname "$0")/lib/exit_tail.inc.sh"
