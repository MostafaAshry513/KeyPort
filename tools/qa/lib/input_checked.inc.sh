#!/usr/bin/env bash
# input_checked.inc.sh - every `adb shell input` this tree sends is watched for the one failure that cannot be a fluke:
# the device refusing to parse the command at all.
#
# WHY THIS EXISTS. On 2026-12-22 the rename row's plain-Right pass was `adb shell input keycombination 22`, and a
# single-keycode keycombination is not valid on this device: it exits 255 with a Java exception from
# InputShellCommand.java:527, while `keycombination 113 22` exits 0. Six commands were rejected, no key event was sent,
# and the row went on to read a caret that had never moved and report a verdict about the walk. Measured statically, 931
# of the 1206 `adb shell input` invocations in this tree carry no status check at all - 445 inside loop bodies, 419
# inside helpers whose last statement is a sleep, so the keypress's exit code is discarded at the definition and no
# caller can recover it. Only 5 of 210 scripts run under `set -e`.
#
# WHAT IT DOES. `adb` is shadowed by a function that is a plain pass-through for every call except `shell input`. An
# input call is run with its streams captured and replayed unchanged, its exit status returned unchanged, and a non-zero
# result recorded in $OUT/input-failures.txt with the command, the rc and the device's own first stderr line.
#
# WHAT IT CALLS REFUSED, AND WHAT IT DELIBERATELY DOES NOT. A REFUSED command is rc 255 AND the device's own parse
# exception in stderr - the class that is deterministic, so no retry could ever have saved it. A transient non-zero is
# recorded and named but is NOT refused: 445 of the unchecked sites are retry loops that recover, and a row reddened by
# a flaky device teaches everyone to ignore the signal. Missing a class is better than a check people route around.
#
# TRANSPARENCY IS THE PRICE OF TOUCHING 931 CALL SITES. The wrapper must not change what already worked: stdout, stderr
# and exit status are byte-identical with and without it, and input_checked_selftest.sh runs the same commands both ways
# and compares them. Only the input command's two streams are captured and replayed, which is why a streaming call
# (`adb logcat`, `exec-out screencap`) is passed straight through and never buffered.
#
# CONTRACT
#   adb ...                        the wrapper. Everything that is not `shell input` goes to the real binary untouched.
#   INPUT_FAILED                   how many input commands have exited non-zero in this script.
#   INPUT_REFUSED                  the first refused command: "rc=255 adb <args> | the device said: <stderr line>".
#   INPUT_REFUSED_WHY              the sentence lib/row_cells.inc.sh's res() writes instead of a verdict.
#   $OUT/input-failures.txt        every non-zero input command, one line, timestamped.

# SABOTAGE SWITCH. KP_INPUT_WATCH_OFF=1 makes this file a plain pass-through: no capture, no refusal, no failures file.
# The self-test sets it when SABOTAGE=1, so the case that requires a refused command to read NO-SIGNAL writes PASS and the
# self-test exits 1. Without a switch the green would not prove the watch is what produced the verdict.
if [ "${KP_INPUT_WATCH_OFF:-0}" = 1 ]; then
  adb() { command adb "$@"; }
  INPUT_FAILED=0; INPUT_REFUSED=""; INPUT_REFUSED_WHY=""
  return 0
fi

INPUT_FAILED=${INPUT_FAILED:-0}
INPUT_REFUSED=${INPUT_REFUSED:-}
INPUT_REFUSED_WHY=${INPUT_REFUSED_WHY:-}

_input_is_input_cmd() { # "$@" -> 0 when this adb call is a shell input
  # THE SPELLING MATTERS. `adb shell input tap x y` passes the words separately; the rows' txt() helpers write
  # `adb shell "input text 'x'"`, one argument that begins with `input `. Both are the same command to the device.
  local prev="" a
  for a in "$@"; do
    if [ "$prev" = shell ]; then
      case "$a" in
        input|input\ *) return 0 ;;
        *) return 1 ;;
      esac
    fi
    prev=$a
  done
  return 1
}

_input_record() { # rc stderr-file args...
  local rc=$1 ef=$2 first line; shift 2
  first=$(head -1 "$ef" 2>/dev/null)
  line="rc=$rc adb $*${first:+ | $first}"
  INPUT_FAILED=$(( INPUT_FAILED + 1 ))
  if [ -n "${OUT:-}" ] && [ -d "${OUT:-}" ]; then
    printf '%s\t%s\n' "$(date -u +%FT%TZ)" "$line" >> "$OUT/input-failures.txt"
  fi
  # REFUSED: the device's own parse exception, and only that. rc 255 alone is not enough - it is also what a dead
  # server or a broken pipe returns, and those are the flaky class this file refuses to red a row for.
  if [ "$rc" = 255 ] && printf '%s' "$first" | grep -qE 'Exception|InputShellCommand|Error: java'; then
    if [ -z "$INPUT_REFUSED" ]; then
      INPUT_REFUSED="rc=255 adb $*${first:+ | the device said: $first}"
      INPUT_REFUSED_WHY="the device refused an input command: 'adb $*' exited 255 and said '${first:-nothing}', so no key or tap was sent for it and the rows below measured a screen that was never keyed"
    fi
  fi
}

adb_input_checked() { # the same argv the caller passed, run with its streams replayed and its status kept
  local rc=0 o e
  o=$(mktemp 2>/dev/null) || { command adb "$@"; return $?; }
  e=$(mktemp 2>/dev/null) || { rm -f "$o"; command adb "$@"; return $?; }
  command adb "$@" >"$o" 2>"$e" || rc=$?
  cat "$o"; cat "$e" >&2
  [ "$rc" = 0 ] || _input_record "$rc" "$e" "$@"
  rm -f "$o" "$e"
  return "$rc"
}

adb() {
  if _input_is_input_cmd "$@"; then adb_input_checked "$@"; return $?; fi
  command adb "$@"
}
