#!/usr/bin/env bash
# apk_arg: the APK a leg was invoked with, refusing a flag where a path belongs.
#
# WHY THIS EXISTS. Every leg under tools/qa takes the APK as its first positional argument, and 102 of them assigned it
# with a bare `APK=$1` - so `lsp_typedef_rows.sh --selftest` set APK to the string "--selftest", ran the row against a
# device, and printed cells. Nothing failed, nothing said the flag had been ignored, and a reader of the output took the
# cells for a self-test result. A leg invoked as `script.sh <apk> --flag` is the same mistake one argument later, so both
# the first and the second positional are checked.
#
# THE CALLER MUST USE `||`. `exit` inside a command substitution ends only the subshell, so a guard that exits and a
# caller that ignores the status leaves the leg running with an empty APK - the swallowed-error shape this suite has been
# bitten by more than once:
#
#     . "$(dirname "$0")/lib/apk_arg.inc.sh"
#     APK=$(apk_arg "$@") || exit 2
#
# It returns rather than exits for exactly that reason: the status is what the caller acts on, and a function that ends
# its own subshell quietly is the defect, not the fix.
apk_arg() {
  local a
  for a in "${1-}" "${2-}"; do
    case "$a" in
      -*)
        printf 'harness: %s: refusing %s - this leg takes the APK as its first argument and has no such flag; nothing was run. usage: %s <apk> [outdir]\n' \
          "${0##*/}" "$a" "${0##*/}" >&2
        return 2
        ;;
    esac
  done
  printf '%s' "${1-}"
}

# install_or_stop: the APK on the device, or the row that says it never got there.
#
# WHY THIS EXISTS. 78 legs carried the same stop, character for character:
#
#   adb install -r -t "$APK" >/dev/null || { echo '| install | APK install | FAIL | adb install failed |' >> "$OUT/results.md"; kill $LCPID; exit 1; }
#
# Three defects in one line. It wrote FAIL, and a FAIL is a product claim: the APK never reached the device, so no row
# below had a subject and nothing about the app was measured - the stop is a precondition. It exited 1, so exit_tail
# never ran on it and the shared rule (the code reports whether the run measured, not what it found) did not apply to
# the commonest stop in the suite. And it sent adb's own words to /dev/null, so the cell said "adb install failed" and
# the reason existed only in a log nobody opened. On 2026-12-28 that is how a leg died: FAIL in the report, no reason,
# and the answer sitting in the run's own log.
#
# WHAT IT WRITES. precondition_row - MANUAL, NO-SIGNAL, with adb's return code and adb's last words in the cell - then
# the ledger, then exit 2. The ledger is printed here because on this path nothing prints it later: the row is written
# for a reader, and a row nobody prints is the silence this stop was supposed to break.
#
# WHY NO PASS ROW ON SUCCESS. A ledger whose only PASS row is the install would satisfy exit_tail's "no PASS row means
# the run proved nothing" test without one row having measured the app. A working install is the absence of a row;
# only its failure is a fact the ledger has to carry.
#
# THE ADB EXPANSION IS DELIBERATELY UNQUOTED. lib/device_select.inc.sh exports ADB as `adb -s <serial>`, so "$ADB" is
# one word and the leg measures the host. That is the defect adb_shape_check counts, and it is why this line does not
# call "$ADB" either.
install_or_stop() { # [apk] [row id] [feature]
  local apk=${1:-${APK:-}} id=${2:-install} feat=${3:-APK install} adb=${ADB:-adb} said rc why
  said=$($adb install -r -t "$apk" 2>&1); rc=$?
  [ "$rc" = 0 ] && return 0
  why="the APK never reached the device, so no row below had a subject: adb install -r -t $apk returned $rc and said: $(printf '%s' "$said" | tr '\n' ' ' | cut -c1-400)"
  if [ -n "${OUT:-}" ] && [ -d "${OUT:-}" ]; then
    . "$(dirname "${BASH_SOURCE[0]}")/row_precondition.inc.sh"
    precondition_row "$id" "$feat" "$why"
    [ -f "$OUT/results.md" ] && cat "$OUT/results.md"
  else
    printf 'install_or_stop: %s\n' "$why" >&2
  fi
  [ -n "${LCPID:-}" ] && kill "$LCPID" 2>/dev/null
  exit 2
}
