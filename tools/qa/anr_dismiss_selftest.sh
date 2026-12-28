#!/usr/bin/env bash
# anr_dismiss_selftest.sh - dismiss_anr() reads the screen before it presses, and a failed read is not a screen.
#
# THE CASE THIS PINS. dismiss_anr() used to call tapt(), which lives in lib/screen.inc.sh - and screen.inc.sh's own header
# says it depends on this file, so the call was a cycle and twenty-six drivers that source anr.inc.sh and not screen.inc.sh
# inherited a helper nothing defined. It now takes its own dump through _anr_dump(). The risk in that move is the one
# dump_to() exists to prevent: a dump that fails while an older file sits at the same path, and a reader that opens the old
# screen and calls it the current one. So the cases here are about the READ, not the press: a failed dump must remove the
# stale file, say why, and press nothing.
#
# SABOTAGE=1 PUTS THE STALE READ BACK (the local target is not emptied first) and the case that requires it must then red.
set -u
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OUT=$(mktemp -d); WORK=$(mktemp -d); trap 'rm -rf "$OUT" "$WORK"' EXIT
DEV=$WORK/window_dump.xml
TAPS=$WORK/taps.txt
. "$(cd "$(dirname "$0")" && pwd)/lib/anr.inc.sh"   # written so a static reader can follow it: $HERE/lib/... is one of the 145 dynamic paths the check cannot resolve

# PAYLOAD kind=synthetic assumption="an ANR dialog is the framework's own window - the title Application Not Responding: plus the package, and a Wait button with bounds - so the reader finds a pressable Wait node and not the app's own text"
DIALOG='<hierarchy><node text="Application Not Responding: app.keyport.ide"/><node text="Wait" bounds="[100,200][300,260]"/></hierarchy>'
# PAYLOAD kind=synthetic assumption="a screen with no dialog carries no Wait or OK node at all, which is what the caller must tell apart from a dump that failed"
NODIALOG='<hierarchy><node text="Editor" bounds="[0,0][10,10]"/></hierarchy>'
BODY=""; DUMP_RC=0
fakeadb() { # the device, with the two things this test cares about: what the dump returns, and every tap that was sent
  case "$1" in
    shell) shift
      case "$1" in
        rm) rm -f "$DEV" ;;
        uiautomator) [ "$DUMP_RC" = 0 ] && printf '%s' "$BODY" > "$DEV"; return "$DUMP_RC" ;;
        input) printf '%s\n' "$*" >> "$TAPS"; [ "${FLIP:-0}" = 1 ] && BODY="$NODIALOG" ;;
      esac ;;
    exec-out) cat "$DEV" 2>/dev/null ;;
  esac
  return 0
}
ADB=fakeadb; DUMP_DEVICE_PATH=$DEV

if [ "${SABOTAGE:-0}" = 1 ]; then
  # THE PRE-FIX READ, MADE BY DELETING THE LINE THAT PREVENTS IT FROM THE REAL LIB rather than by writing a second copy of
  # _anr_dump() here: a copy would prove something about the copy. The line removed is the one that empties the local target
  # before the device is asked, so a dump that fails leaves the previous screen readable at the same path.
  before=$(grep -c 'rm -f "\$f"' "$HERE/lib/anr.inc.sh")
  sed '/rm -f "\$f".*# 2\. the local target is emptied/d' "$HERE/lib/anr.inc.sh" > "$WORK/anr-nostale.inc.sh"
  after=$(grep -c 'rm -f "\$f"' "$WORK/anr-nostale.inc.sh")
  [ "$after" -eq $((before - 1)) ] || { echo "SABOTAGE=1 removed $((before - after)) line(s), wanted exactly 1"; exit 2; }
  . "$WORK/anr-nostale.inc.sh"
fi

pass=0; fail=0
ck() { if [ "$2" = "$3" ]; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1 (want '$2', got '$3')"; fail=$((fail+1)); fi; }
taps() { [ -f "$TAPS" ] && wc -l < "$TAPS" | tr -d ' ' || echo 0; }
reset() { : > "$TAPS"; rm -f "$OUT"/*.xml "$DEV"; }

# A DIALOG IS PRESSED, AND IT IS GONE ON THE NEXT READ.
reset; BODY="$DIALOG"; DUMP_RC=0; FLIP=1
rc=0; dismiss_anr anr0 0 || rc=$?
ck 'a dialog on screen is pressed, and the call returns 0 once the screen is clean' "0" "$rc"
ck 'and exactly one press was sent' "1" "$(taps)"
FLIP=0

# A DIALOG THAT NEVER GOES IS NOT A SUCCESS.
reset; BODY="$DIALOG"; DUMP_RC=0
rc=0; dismiss_anr anr0 0 || rc=$?
ck 'a dialog that survives three presses returns 1' "1" "$rc"
ck 'and three presses were sent' "3" "$(taps)"

# NO DIALOG AT ALL: nothing is pressed.
reset; BODY="$NODIALOG"; DUMP_RC=0
rc=0; dismiss_anr anr0 0 || rc=$?
ck 'a screen with no Wait or OK returns 0' "0" "$rc"
ck 'and nothing was pressed' "0" "$(taps)"

# THE CASE THE MIRROR EXISTS FOR: THE DUMP FAILS AND AN OLDER SCREEN SITS AT THE SAME PATH.
reset; BODY="$DIALOG"; DUMP_RC=0
dismiss_anr anr0 0 >/dev/null 2>&1          # leave a real dump behind, showing a dialog
: > "$TAPS"
printf '%s' "$DIALOG" > "$OUT/anr0.xml"     # and an older copy at the path the reader would open
DUMP_RC=1                                    # now the dump fails
rc=0; dismiss_anr anr0 0 || rc=$?
ck 'a failed dump returns 2, not "no dialog left"' "2" "$rc"
ck 'and nothing was pressed on a screen that was never read' "0" "$(taps)"
ck 'and the stale dump is gone, so no reader can open it as the current screen' "no" "$([ -f "$OUT/anr0.xml" ] && echo yes || echo no)"
ck 'and the reason names the device file it could not read' "yes" "$(case "$ANR_DUMP_WHY" in *window_dump.xml*) echo yes;; *) echo no;; esac)"

echo "anr dismiss selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
