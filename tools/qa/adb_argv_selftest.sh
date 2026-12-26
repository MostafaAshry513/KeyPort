#!/usr/bin/env bash
# THE TWO-WORD ADB, WITHOUT A DEVICE.
#
# lib/device_select.inc.sh exports ADB="adb -s <serial>". A quoted "$ADB" then asks the shell for a program named
# "adb -s emulator-5554", and on 2026-12-26 that is what folder_open_rows.sh did on cbdf32f0: the boot read came back
# exit 127, the precondition row said so, the script exited 2, and thirteen rows behind it were written as "not run".
# A leg that measured nothing looked like a device that never booted.
#
# THREE CASES, ONE PER THING THE SPLIT MUST GET RIGHT:
#   one word      a leg that never set a serial is unchanged: the call is `adb`, exactly as before the split existed
#   two words     the words reach adb as words - the stub records `-s emulator-5554 shell getprop ...`, which is the
#                 sentence that cannot be produced by a program name with a space in it
#   a refusal     a command that does not exist must read as "adb could not be run (exit 127)" and NOT as a device that
#                 answered something other than 1: the probe's own three-outcome rule, on the shape that caused it
#
# SABOTAGE=1 makes adb_argv hand back the whole string as one element - the defect - and the two-word case reds. Without
# that, this file could only ever say that the code it ships with agrees with itself.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mktemp -d); LOG=$(mktemp); KVMFILE=$(mktemp)
trap 'rm -rf "$OUT" "$LOG" "$KVMFILE"' EXIT
chmod 600 "$KVMFILE"
fails=0; n=0
check() { n=$((n+1)); if [ "$2" = "$3" ]; then echo "  ok   $1"; else echo "  FAIL $1 (want $3, got $2)"; fails=$((fails+1)); fi; }
grep_row() { grep "^| $1 |" "$OUT/results.md" 2>/dev/null | head -1; }
probe() { echo "Ln 1, Col 1"; }
# the stub: records the words it was called with, and answers the boot read
# the stub answers what a device would, and can be told to answer like a command that cannot reach one: ADB_RC is its
# exit status, ADB_ERR what it writes to stderr, ADB_SAYS what the boot property reads (empty = a silent shell).
adb() {
  printf '%s\n' "$*" >> "$LOG"
  case "$*" in
    *getprop\ sys.boot_completed*)
      [ -n "${ADB_ERR:-}" ] && printf '%s\n' "$ADB_ERR" >&2
      [ -n "${ADB_SAYS-1}" ] && printf '%s\n' "${ADB_SAYS-1}"
      return "${ADB_RC:-0}" ;;
    *) : ;;
  esac
}
run() { # runs the two probes this file needs, on a harness that is otherwise healthy
  : > "$OUT/results.md"; : > "$LOG"
  ENV_ADB_TRIES=2 ENV_KVM_PATH="$KVMFILE" . "$HERE/lib/env_precondition.inc.sh"
  ENV_ADB_TRIES=2 ENV_KVM_PATH="$KVMFILE" env_precondition kvm adb >/dev/null 2>&1
  echo $?
}

echo "one word: a leg that never named a serial is unchanged"
unset ADB
rc=$(run)
check "the caller is told to carry on" "$rc" 0
check "ENV-ADB reads PASS" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" PASS
check "and the call was the plain command" "$(head -1 "$LOG")" "shell getprop sys.boot_completed"

echo "two words: ADB carries the device, and the device reaches adb as an argument"
ADB="adb -s emulator-5554"
rc=$(run)
check "the caller is told to carry on" "$rc" 0
check "ENV-ADB reads PASS - the read ran, and it was the device that answered" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" PASS
check "the serial arrived as a word of the call, not as part of a program name" \
      "$(head -1 "$LOG")" "-s emulator-5554 shell getprop sys.boot_completed"
check "and the row does not carry the 127 sentence" no \
      "$(grep_row ENV-ADB | grep -q 'exit 127' && echo yes || echo no)"

echo "a refusal: a command that does not exist is not a device that answered"
ADB="no-such-adb -s emulator-5554"
rc=$(run)
check "the caller is told to stop before the app rows" "$rc" 1
check "ENV-ADB reads MANUAL" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" MANUAL
check "and the row names the exit status rather than the device's answer" yes \
      "$(grep_row ENV-ADB | grep -q 'could not be run for the boot read (exit 127)' && echo yes || echo no)"

echo "a serial that names no device: adb answers, and it is not the device answering"
# THE OTHER WAY THIS SHAPE FAILS, and the one the 127 case does not cover: adb exists and runs, and the serial in ADB
# names nothing. Real adb writes "error: device 'X' not found" and exits 1, so the row must read as a command that could
# not reach the device - never as a device that answered something other than 1.
ADB="adb -s emulator-9999"; ADB_RC=1; ADB_ERR="error: device 'emulator-9999' not found"
rc=$(run)
unset ADB_RC ADB_ERR
check "the caller is told to stop before the app rows" "$rc" 1
check "ENV-ADB reads MANUAL" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" MANUAL
check "and the row quotes adb's own sentence about the device it could not reach" yes \
      "$(grep_row ENV-ADB | grep -q "error: device 'emulator-9999' not found" && echo yes || echo no)"
check "and it does not read as the device answering something other than 1" no \
      "$(grep_row ENV-ADB | grep -q 'answered' && echo yes || echo no)"

echo "a serial that names no device and a silent answer: the read is empty, and that is said as empty"
ADB="adb -s emulator-9999"; ADB_SAYS=""
rc=$(run)
unset ADB_SAYS
check "ENV-ADB reads MANUAL" "$(grep_row ENV-ADB | cut -d'|' -f4 | tr -d ' ')" MANUAL
check "and the row says the shell answered nothing, not that the device answered 0" yes \
      "$(grep_row ENV-ADB | grep -q 'answered nothing' && echo yes || echo no)"

echo
if [ "$fails" = 0 ]; then echo "adb argv: $n case(s), all green${SABOTAGE:+ (SABOTAGE=$SABOTAGE)}"; exit 0; fi
echo "adb argv: $fails of $n case(s) failed"; exit 1
