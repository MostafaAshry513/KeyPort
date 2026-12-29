#!/usr/bin/env bash
# editor_ready.sh - establish the editor as ONE step that can fail, instead of a precondition every row re-discovers.
#
# Usage: editor_ready.sh [seconds]        (APK/PKG come from lib/apk_arg.inc.sh and the environment, as in the row scripts)
#        editor_ready.sh --self-test
#
# WHY A STEP. On a fresh GitHub runner every row job is a cold boot, and the first-run state of a new image is a screen the
# app draws once: the welcome overlay, or the folder picker when nothing is open. A row that runs into it writes NO-SIGNAL
# after ninety-one seconds of dumps and the sentence points at the row. The setup is the harness's job, it is the same for
# every row job, and it belongs in one place where it can go red by name.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/lib/editor_ready.inc.sh"

if [ "${1:-}" = "--self-test" ]; then
  d=$(mktemp -d); trap 'rm -rf "$d"' EXIT
  printf '<hierarchy><node package="app.keyport.ide" text="Ln 12, Col 3"/></hierarchy>' > "$d/editor.xml"
  printf '<hierarchy><node text="Welcome to KeyPort"/><node text="Don'"'"'t show this again"/></hierarchy>' > "$d/welcome.xml"
  printf '<hierarchy><node text="Use this folder"/><node text="Folders look empty"/></hierarchy>' > "$d/picker.xml"
  printf '<hierarchy><node text="Allow all files access"/></hierarchy>' > "$d/banner.xml"
  printf '<hierarchy><node text="KeyPort isn'"'"'t responding"/></hierarchy>' > "$d/anr.xml"
  printf '<hierarchy></hierarchy>' > "$d/dead.xml"
  : > "$d/blank.xml"
  printf '<hierarchy><node package="app.keyport.ide" text="Settings"/></hierarchy>' > "$d/unknown.xml"
  bad=0; n=0
  for want in editor welcome picker banner anr dead blank unknown; do
    n=$((n+1)); got=$(screen_state "$d/$want.xml")
    if [ "$got" != "$want" ]; then echo "  FAIL $want classified as $got"; bad=$((bad+1)); fi
  done
  # THE SENTENCE IS THE POINT OF THE STEP: a state that names the welcome screen is what turns a row's NO-SIGNAL into a
  # statement about the harness.
  n=$((n+1)); case "$(screen_state_sentence welcome)" in *"welcome overlay was still up"*) ;; *) echo "  FAIL the welcome sentence does not name the overlay"; bad=$((bad+1));; esac
  n=$((n+1)); case "$(screen_state_sentence editor)" in *"editor is up"*) ;; *) echo "  FAIL the editor sentence"; bad=$((bad+1));; esac
  echo "editor_ready self-test: $n case(s), $bad wrong"
  [ "$bad" -eq 0 ]
  exit $?
fi

SECS=${1:-120}
OUT=${OUT:-editor-ready-out}; mkdir -p "$OUT"
# THE TAP THAT CLOSES THE WELCOME OVERLAY READS THE DUMP THIS SCRIPT ALREADY HAS, and it does that with a reader of its
# own because this driver can source none of the row scripts' libs: lib/screen.inc.sh's tapt() would pull in
# lib/text_attrs.inc.sh, which calls res() and resn(), and a setup step defines neither. It used to call tapt() anyway -
# a command that did not exist - so the `|| adb shell input tap 540 1500` beside it was the only thing that ever ran: a
# blind coordinate that presses whatever sits there on a layout that may not be this one. The step that establishes
# readiness is the last one that should be closing a first-run overlay by guessing where its button is.
tap_by_text() { # DUMPFILE TEXT -> "x y" of the node carrying TEXT, or nothing
  python3 - "$1" "$2" <<'PYX'
import sys, re, xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    sys.exit(0)
want = sys.argv[2]
for n in root.iter('node'):
    t = n.get('text') or n.get('content-desc') or ''
    if want in t:
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
        if m:
            x1, y1, x2, y2 = (int(v) for v in m.groups())
            print((x1 + x2) // 2, (y1 + y2) // 2)
            break
PYX
}
PKG=${PKG:-app.keyport.ide}
ADB=${ADB:-adb}
deadline=$(( $(date +%s) + SECS ))
state=blank; i=0
"$ADB" shell am force-stop "$PKG" >/dev/null 2>&1
"$ADB" shell am start -n "$PKG/.MainActivity" >/dev/null 2>&1
while [ "$(date +%s)" -lt "$deadline" ]; do
  i=$((i+1)); sleep 2
  "$ADB" shell uiautomator dump /sdcard/Download/editor-ready.xml >/dev/null 2>&1
  "$ADB" exec-out cat /sdcard/Download/editor-ready.xml > "$OUT/editor-ready-$i.xml" 2>/dev/null
  state=$(screen_state "$OUT/editor-ready-$i.xml")
  case "$state" in
    editor)
      echo "editor ready: the status line is on screen after $i dump(s)"; exit 0 ;;
    welcome)
      # THE FIRST-RUN OVERLAY IS THE HARNESS'S TO CLOSE, not a finding about the app. One tap on its own button, then the
      # loop reads the screen again; a tap that does not close it is named when the clock runs out.
      WELCOME_XY=$(tap_by_text "$OUT/editor-ready-$i.xml" "show this again")
      if [ -n "$WELCOME_XY" ]; then "$ADB" shell input tap $WELCOME_XY >/dev/null 2>&1
      else "$ADB" shell input tap 540 1500 >/dev/null 2>&1; fi
      sleep 2 ;;
    picker|banner)
      # A PICKER WITH NO PROJECT IS NOT SOMETHING A TAP CAN FIX HERE: the grant needs a folder the job supplies. The step
      # says so now rather than after the rows have each spent ninety seconds discovering it.
      echo "EDITOR-READY: FAILED - $(screen_state_sentence "$state") (after $i dump(s); see $OUT/editor-ready-$i.xml)" >&2
      exit 1 ;;
  esac
done
echo "EDITOR-READY: FAILED - $(screen_state_sentence "$state"), so no row below could have read the editor ($i dump(s) in ${SECS}s; see $OUT/editor-ready-$i.xml)" >&2
exit 1
