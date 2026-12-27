#!/usr/bin/env bash
# fresh_certified_selftest.sh - the cold-start wait reads a dump it took, not whatever file is on disk. Host only.
#
# THE DEFECT THIS PROVES. uiautomator leaves the previous file in place when it fails, which is what happens in the second
# or two after a force-stop. The wait used to be `texts boot | grep 'Ln N, Col'`, and texts reads $OUT/boot.xml whether or
# not that dump wrote it - so a failed dump handed back the PREVIOUS screen, and when that screen was the editor from
# before the restart the wait succeeded on its first pass and reported a cold start that never happened. World 2 below is
# that fixture, and its negative control is the old wait answering on it.
#
# Three worlds, a fake device, no adb: a device whose dump works, a device whose dump fails while an editor screen from
# before the restart is still on disk, and a member that defines its own dump() after sourcing the library - which must not
# be able to make the wait uncertified.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
mkdir -p "$OUT/bin"
export OUT
PKG=app.keyport.ide
FRESH_TIMEOUT=4
export PKG FRESH_TIMEOUT

# THE LIBRARY IS SOURCED ONCE, HERE. The wait resolves its adb command at call time, so a world that changes PATH is
# enough; re-sourcing it inside each world would be a second definition of the thing under test.
. "$(cd "$(dirname "$0")" && pwd)/lib/ready.inc.sh"

# lib_closure_check NAMED THESE MISSING ONCE IT COULD READ THE SOURCE LINES AND THE COMMAND WORDS. A lib this
# driver sources calls a helper nothing in its closure defines, and bash answers "command not found" at run time:
# ready.inc.sh's dismiss_welcome() then never dismisses the welcome overlay and the row reads NO-SIGNAL while
# looking like a product answer. Where this driver defines its own copy of a helper, that copy is below and wins.
. "$(dirname "$0")/lib/screen.inc.sh"   # texts/status/tapt/txt/ctrl: the helpers ready.inc.sh calls, in one home
. "$(dirname "$0")/lib/dump.inc.sh"     # dump_to(): what screen.inc.sh reads through
. "$(dirname "$0")/lib/anr.inc.sh"      # crashed()/_anr_tap_text(): what row_cells.inc.sh and screen.inc.sh call
. "$(dirname "$0")/lib/rows.inc.sh"     # resn(): the one shared NO-SIGNAL emitter text_attrs_row() calls
. "$(dirname "$0")/lib/row_cells.inc.sh"   # res(): the row writer text_attrs_row() calls
alive() { return 0; }   # host-only: row_cells' app guard is never reached here, but its name has to resolve
fake() { # $1 = ok | fail | welcome
# PAYLOAD kind=synthetic assumption="a cold start writes its first screen to /sdcard/u.xml and a dump that times out leaves the previous file in place rather than emptying it, so the failing mode returns a stale screen and not nothing - the shape a device has when uiautomator gives up"
  cat > "$OUT/bin/adb" <<FAKE
#!/usr/bin/env bash
mode=$1
case "\$*" in
  "shell date +%s") date +%s ;;
  "shell uiautomator dump"*)
    if [ "\$mode" = fail ]; then exit 1; fi
    if [ "\$mode" = welcome ]; then
      printf '%s' '<hierarchy><node text="Welcome" content-desc="" bounds="[0,0][1,1]" /></hierarchy>' > "\$OUT/u.xml"
    else
      printf '%s' '<hierarchy><node text="Ln 1, Col 1" content-desc="" bounds="[0,0][1,1]" /></hierarchy>' > "\$OUT/u.xml"
    fi ;;
  "shell test -s "*) [ -s "\$OUT/u.xml" ] && exit 0 || exit 1 ;;
  "shell stat -c %Y "*) [ -s "\$OUT/u.xml" ] && date +%s || exit 1 ;;
  "exec-out cat "*) cat "\$OUT/u.xml" 2>/dev/null ;;
  "shell rm -f "*) : ;;
  *) : ;;
esac
exit 0
FAKE
  chmod +x "$OUT/bin/adb"
}

fails=0; checks=0
check() { checks=$((checks+1)); if [ "$2" = 1 ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s   [%s]\n' "$1" "${3:-}"; fails=$((fails+1)); fi; }

# A STEP THAT KILLS THE SHELL STILL NAMES ITSELF. run 51932400213's land_keyboard_flow.sh job died with SIGSEGV
# between the fixture push and the first boot.xml: the artifact holds fixture-on-device.txt and no boot.xml, results.md
# has only its header, and the log says nothing between "1 file pushed" and "Segmentation fault (core dumped)". Four
# silent adb calls and a dump read identically from outside, so the run could not say which step it died in. The trace
# is printed BEFORE the step for exactly this case: a step that kills the shell never prints after it, and the last line
# of a dead run has to be the name of the step it was inside.
crash_out=$(bash -c '
set -u
. "$1/lib/ready.inc.sh"
PKG=app.keyport.ide
OUT=$(mktemp -d)
adb() { kill -SEGV $$; }
fresh clear
' _ "$HERE" 2>&1 || true)
case "$crash_out" in
  *"fresh: force-stop ..."*) check 'a cold start that dies names the step it died in' 1 ;;
  *) check 'a cold start that dies names the step it died in' 0 "the trace did not survive the step: ${crash_out:-no output}" ;;
esac

sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }

# the previous screen, on disk before anything starts: the editor's status line from before the restart
# PAYLOAD kind=synthetic assumption="the editor's status line reads 'Ln 1, Col 1' before any document is open, which is the text a stale screen carries and a fresh one cannot be confused with"
stale_screen() { printf '%s' '<hierarchy><node text="Ln 1, Col 1" content-desc="" bounds="[0,0][1,1]" /></hierarchy>' > "$OUT/u.xml"; rm -f "$OUT/dumps"; }

world() { # $1 = ok|fail : fresh library, fresh state, run fresh() once
  fake "$1"; stale_screen
  rm -f "$OUT/boot.xml" "$OUT/dump-stats.txt"
  PATH="$OUT/bin:$PATH"
  export PATH
  ( fresh ) >/dev/null 2>&1
}

# 1. A DEVICE THAT ANSWERS: the wait succeeds, and it did so on a dump this file took.
world ok; rc=$?
check 'a device that answers lets the wait succeed' "$(sab "$([ $rc = 0 ] && echo 1 || echo 0)")" "rc=$rc"

# 2. A DEVICE WHOSE DUMP FAILS, with the pre-restart editor screen still on disk: the wait must NOT succeed.
world fail; rc=$?
check 'a failed dump does not satisfy the wait, even with an editor screen on disk' "$([ $rc = 1 ] && echo 1 || echo 0)" "rc=$rc"

# 2b. THE NEGATIVE CONTROL: the old wait, on the same fixture, answers. If this ever stops being true, case 2 proves nothing.
stale_screen
texts_old() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb exec-out cat /sdcard/u.xml > "$OUT/old.xml" 2>/dev/null; grep -o 'text="[^"]*"' "$OUT/old.xml"; }
old_ok=0
PATH="$OUT/bin:$PATH"
if texts_old 2>/dev/null | grep -qE 'Ln [0-9]+, Col'; then old_ok=1; fi
check 'control: the old texts-based wait answers on the same stale fixture' "$old_ok" "old_ok=$old_ok"

# 3. A MEMBER'S OWN dump() CANNOT REACH THE WAIT: with a local dump that always "succeeds", the failed device still fails.
fake fail; stale_screen; rm -f "$OUT/boot.xml"
# PAYLOAD kind=synthetic assumption="a member script that defines its own dump() always succeeds, so the payload is a dump that answers while the device failed; the case asserts the library does not consult the member's version"
( PATH="$OUT/bin:$PATH"; dump() { printf '%s' '<hierarchy><node text="Ln 1, Col 1" /></hierarchy>'; }; fresh ) >/dev/null 2>&1; rc=$?
check "a member's own dump() cannot make the wait uncertified" "$([ $rc = 1 ] && echo 1 || echo 0)" "rc=$rc"

# 4. AND THE REASON NAMES THE DUMP, not the app: a wait that ended because no dump could be taken must say so.
( PATH="$OUT/bin:$PATH"; fresh >/dev/null 2>&1; printf '%s' "${FRESH_FAILED:-}" ) > "$OUT/ff.txt" 2>/dev/null
FRESH_FAILED=$(cat "$OUT/ff.txt")
case "${FRESH_FAILED:-}" in
  *dump*) ok=1 ;;
  *) ok=0 ;;
esac
check 'the failure names the dump when the dump is what failed' "$ok" "FRESH_FAILED=${FRESH_FAILED:-<empty>}"

# 5. READY_PATTERN IS WHAT KEEPS A MEMBER'S OWN READINESS TEST, and both directions are asserted: the library's default
# accepts a cleared app's Welcome screen, and a member that sets the status-line pattern does not. Without the second case
# the option could be a no-op and this file would still be green - and fold_rows.sh, whose rows all start from `fresh clear`,
# would be calling the cleared screen ready.
world welcome; rc=$?
check 'the default predicate accepts a cleared app on Welcome' "$(sab "$([ $rc = 0 ] && echo 1 || echo 0)")" "rc=$rc"
( export READY_PATTERN='Ln [0-9]+, Col'; fake welcome; stale_screen; rm -f "$OUT/boot.xml" "$OUT/dump-stats.txt"; PATH="$OUT/bin:$PATH"; export PATH; fresh ) >/dev/null 2>&1; rc=$?
check "a member's READY_PATTERN keeps the status line as the test" "$([ $rc = 1 ] && echo 1 || echo 0)" "rc=$rc"

printf 'fresh certified self-test: %d passed, %d failed\n' "$((checks-fails))" "$fails"
[ "$fails" = 0 ]
