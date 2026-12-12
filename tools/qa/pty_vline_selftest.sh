#!/usr/bin/env bash
# pty_vline_selftest.sh - proves vline() only lets a row measure what actually arrived, in three worlds, with no device.
#
# The subject is pty_rows.sh's own vline(), sourced with PTY_HELPERS_ONLY=1, against a fake adb that decides what the
# terminal echoes. This is the case that failed in the field: run 48776342904 lost the leading "e" of "echo first", the
# shell ran "cho first", and PTY0b reported a FAIL about the terminal. The world that reproduces it must now come out
# NO-SIGNAL about the injection instead.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mktemp -d); trap 'rm -rf "$OUT"' EXIT
mkdir -p "$OUT/bin"
STATE="$OUT/typed"; : > "$STATE"
MODE="$OUT/mode"; echo exact > "$MODE"

# A FAKE DEVICE: `input text` appends what the terminal echoes (which the mode can corrupt), a dump renders the pane node
# with the current input line in content-desc and text="" - the shape run 48951416345's PTY0b.xml had - and every other
# adb call is a no-op that succeeds.
cat > "$OUT/bin/adb" <<'FAKE'
#!/usr/bin/env bash
mode=$(cat "$MODE"); state="$STATE"; tries="$OUT/tries"
case "$*" in
  "shell input text "*)
    n=$(( $(cat "$tries" 2>/dev/null || echo 0) + 1 )); echo "$n" > "$tries"
    all="$*"; t=${all#shell input text }; t=${t//\'/}; t=${t//%s/ }
    case "$mode" in
      drop-first) [ "$n" = 1 ] && t=${t#?} ;;
      drop-last)  [ "$n" = 1 ] && t=${t%?} ;;
      scramble)   [ "$n" = 1 ] && t=${t//echo/ecoh} ;;   # the shell echoes something that is not what was sent
    esac
    printf '%s' "$t" >> "$state" ;;
  shell\ uiautomator\ dump*) : ;;
  exec-out\ cat*) printf '%s' "<hierarchy><node class=\"app.keyport.ide.TerminalPane\" text=\"\" content-desc=\"KeyPort shell: BusyBox ash, tty /dev/pts/0&#10;keyport\$ $(cat "$state")\" bounds=\"[0,0][1,1]\" /></hierarchy>" ;;
  shell\ pidof*) : ;;
  *) : ;;
esac
exit 0
FAKE
chmod +x "$OUT/bin/adb"
export PATH="$OUT/bin:$PATH" STATE MODE OUT

# THE LIBRARY THE SUBJECT TYPES THROUGH IS SOURCED HERE, NOT ONLY THROUGH pty_rows.sh. pty_rows.sh sources
# lib/type_verified.inc.sh AFTER its helper guard, so under PTY_HELPERS_ONLY=1 that line never runs - and this fixture
# then read $TV_ATTEMPT and $TV_WHY, which only that library assigns. The unassigned-reads check caught it as two names
# read with nothing in the script or its libs assigning them, which is the same defect the row-side checks exist for,
# one level down: a fixture reading a value nothing in its own run sets.
# THE READER IS THE CALLER'S TO SUPPLY, and this fixture is the caller: the library refuses to type without one. vline()
# sets it too, but the fixture states it here so the script carries the contract it relies on rather than borrowing it
# from a function body twenty lines into another file.
TV_READER=tv_term_input
. "$(cd "$(dirname "$0")" && pwd)/lib/type_verified.inc.sh"

# pty_rows.sh reads $1 as the APK and $2 as the output dir before the helper guard, so the source call carries both:
# an APK placeholder, and this test's own OUT, or the helpers would write their dumps somewhere else.
# EXPORTED, THEN SOURCED PLAINLY. Written as one env-prefixed source line, this call was invisible to every reader that
# looks for `. <path>` - helper_defs_check reported vline and idle_wait as "called here but defined in another script",
# which is exactly what it says about a script that really does call a helper it never sources. The prefix is what made
# a correct line look like a broken one.
export PTY_HELPERS_ONLY=1 PKG=app.keyport.ide OUT="$OUT"
. "$HERE/pty_rows.sh" placeholder-apk "$OUT"

fails=0
check() { if [ "$2" = 1 ]; then printf '  PASS  %s\n' "$1"; else printf '  FAIL  %s   [%s]\n' "$1" "${3:-}"; fails=$((fails+1)); fi; }
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }

reset() { : > "$STATE"; rm -f "$OUT/tries"; echo "$1" > "$MODE"; }

# 1. WHAT ARRIVED IS WHAT WAS SENT: the row may measure, on the first attempt.
reset exact
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 1 ]; } && ok=1 || ok=0
check 'a clean delivery lets the row measure, attempt 1' "$(sab "$ok")" "rc=$rc attempt=$TV_ATTEMPT why=${TV_WHY:-none} xml=$(head -c 200 "$OUT/tvterm.xml" 2>/dev/null)"

# 2. THE FIELD CASE: the leading character never arrives. This must NOT be a verdict about the terminal.
reset drop-first
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && [ -n "$TV_WHY" ]; } && ok=1 || ok=0
check 'a lost leading character is refused, with a reason the cell can print' "$ok" "rc=$rc why=${TV_WHY:-none}"

# 3. A PARTIAL DELIVERY IS COMPLETED, NOT DOUBLED: the last character is missing, the retry sends only that, and the
#    shell ends up holding the command exactly once.
reset drop-last
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 0 ] && [ "$TV_ATTEMPT" = 2 ] && [ "$(cat "$STATE")" = "echo first > /sdcard/Download/pty0b.txt" ]; } && ok=1 || ok=0
check 'a partial delivery is completed on attempt 2, once' "$ok" "rc=$rc attempt=$TV_ATTEMPT state=$(cat "$STATE")"

# 3b. THE ECHO COMES BACK DIFFERENT, NOT MISSING: a shell that received something other than what was typed. This is the
#     case that reads the comparison itself - a helper that only checks "did anything arrive" passes it.
reset scramble
vline "echo first > /sdcard/Download/pty0b.txt"; rc=$?
{ [ "$rc" = 1 ] && [ -n "$TV_WHY" ]; } && ok=1 || ok=0
check 'an echo that differs from what was typed is refused' "$ok" "rc=$rc why=${TV_WHY:-none} state=$(cat "$STATE")"

# 4-5. THE INTERRUPT'S STATE, NOT A TYPED LINE: the shell is idle only when the pane's last line is a bare prompt. The
#      world where a command is still on the line must not read as idle, or PTY6 would type its marker into a shell that
#      is still sleeping and blame the interrupt.
reset exact
idle_wait w1 2 && rc=0 || rc=1
{ [ "$rc" = 0 ]; } && ok=1 || ok=0
check 'an empty input line after the prompt reads as idle' "$ok" "rc=$rc last=$(tv_term_input)"

printf '%s' "sleep 30" > "$STATE"
idle_wait w2 2 && rc=0 || rc=1
{ [ "$rc" = 1 ]; } && ok=1 || ok=0
check 'a command still on the line does not read as idle' "$ok" "rc=$rc last=$(tv_term_input)"

printf 'pty vline self-test: %d passed, %d failed\n' "$((6-fails))" "$fails"
[ "$fails" = 0 ]
