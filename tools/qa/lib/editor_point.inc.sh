#!/usr/bin/env bash
ADB=${ADB:-adb}   # the adb binary: defaulted here so the name is never empty in this script
# editor_point.inc.sh - a tap point in the editor, read from the dump instead of written into the script.
#
# WHY THIS EXISTS. `adb shell input tap 400 600` and `400 700` are points in a 1080x2400 screen. On any other geometry
# they land in the tab strip, the menu bar or the rail; the tap misses the editor, no keyboard appears, and the row then
# reports a product failure for a device size. The editor is the app's own node - io.github.rosemoe.sora.widget.CodeEditor
# - and its bounds are in every dump that shows it, so the point is the middle of that node. On the 1080x2400 portrait
# dump the point is 600 861, which is not the constant and was never meant to be.
#
# CONTRACT
#   editor_xy DUMP      "x y" at the middle of the CodeEditor node; 1 when the dump has no such node.
#   tap_editor NAME     dumps NAME, taps the middle of the editor; on a dump with no editor node it taps nothing, sets
#                       EDITOR_TAP_WHY and returns 1, so a caller's own precondition row carries the reason instead of the
#                       row reddening on a tap that never had a target.
# Callers must have $OUT and dump, and $ADB (or plain adb when ADB is unset).

EDITOR_TAP_WHY=""

editor_xy() { # dump path -> "x y" of the middle of the editor, 1 when there is none
  python3 - "$1" <<'PYX'
import re,sys
try:
    x=open(sys.argv[1],errors='ignore').read()
except OSError:
    sys.exit(1)
# A NODE'S ATTRIBUTES CAN CONTAIN '>' AND USUALLY DO - a terminal screen holds shell redirects - so `<node [^>]*>` stops
# inside content-desc and the node parses as if it carried nothing. Attribute values are quoted, so the match allows a
# '>' that sits inside quotes; lib/text_attrs.inc.sh carries the same pattern and the reason.
for m in re.finditer(r'<node(?:[^>"\']|"[^"]*"|\'[^\']*\')*>',x):
    n=m.group(0)
    if 'CodeEditor' not in n: continue
    b=re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',n)
    if not b: continue
    l,t,r,bt=map(int,b.groups())
    print((l+r)//2,(t+bt)//2); sys.exit(0)
sys.exit(1)
PYX
}

tap_editor() { # dump name -> 0 when the editor was tapped, 1 with EDITOR_TAP_WHY saying why it was not
  EDITOR_TAP_WHY=""
  local name="$1" xy
  # THIS LIBRARY READS THE SCREEN ITSELF. It used to call the driver's dump(), and two of the five drivers that source it -
  # f19_pair.inc.sh and restore_enc_rows.sh - define no dump() at all, so the call was "command not found" and the tap
  # silently did not happen. lib_closure_check named both the moment the sweep landed: "sources lib/editor_point.inc.sh,
  # which calls dump(), and dump() is defined nowhere in that driver's closure". A dependency a driver may not have is not
  # a dependency; the dump is one adb call and it belongs here.
  ${ADB:-adb} shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1 || true
  ${ADB:-adb} exec-out cat /sdcard/u.xml > "$OUT/$name.xml" 2>/dev/null || true
  if xy=$(editor_xy "$OUT/$name.xml"); then
    ${ADB:-adb} shell input tap $xy; return 0
  fi
  EDITOR_TAP_WHY="the dump carried no CodeEditor node, so the editor was not tapped (there was nothing to derive the point from)"
  return 1
}
