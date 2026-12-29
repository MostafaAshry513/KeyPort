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
# THE DEVICE'S OWN STATE, READ BEFORE THE INSTALL. A marker from an earlier script in this leg means the device answers
# adb and cannot dump; an install cannot change that, and 20 of them over 33 minutes is what the MB2 leg spent on it.
. "$(dirname "${BASH_SOURCE[0]}")/device_mark.inc.sh"

_install_stop() { # id feature why : the one stop both preconditions use
  local id=$1 feat=$2 why=$3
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

install_or_stop() { # [apk] [row id] [feature]
  local apk=${1:-${APK:-}} id=${2:-install} feat=${3:-APK install} adb=${ADB:-adb} said rc why
  # THE MARKER IS A MEMORY, AND A MEMORY IS NOT A MEASUREMENT. A device that failed 40 s ago may be fine now, and stopping
  # a whole leg on that would cost more than the install it saves - so the marker is re-checked with the read it is about,
  # one dump and no install. A device that answers it clears the marker and the leg carries on.
  if device_mark_read; then
    if declare -F dump_to >/dev/null 2>&1; then
      if dump_to _device-probe >/dev/null 2>&1; then
        device_mark_clear
      else
        _install_stop "$id" "$feat" "this device could not be read earlier in this leg and cannot be read now, so no install and no row below has a subject: $DEVICE_MARK_REASON (dump ${DEVICE_MARK_NAME:-?}, attempts=${DEVICE_MARK_ATTEMPTS:-?} settle=${DEVICE_MARK_SETTLE:-?}s, ${DEVICE_MARK_AGE}s ago, and the re-check just failed in the same way). A re-install cannot change a device that answers adb and cannot dump, so this is the leg's answer rather than another attempt"
      fi
    else
      _install_stop "$id" "$feat" "an earlier script in this leg found the device could not be read: $DEVICE_MARK_REASON (dump ${DEVICE_MARK_NAME:-?}, attempts=${DEVICE_MARK_ATTEMPTS:-?} settle=${DEVICE_MARK_SETTLE:-?}s, ${DEVICE_MARK_AGE}s ago). This script has no dump helper of its own to re-check it with, so the marker is the whole reading; a re-install cannot change a device that answers adb and cannot dump"
    fi
  fi
  said=$($adb install -r -t "$apk" 2>&1); rc=$?
  [ "$rc" = 0 ] && return 0
  # A DIFFERENTLY SIGNED PACKAGE IS NOT A DEAD DEVICE. When the device already carries an app.keyport.ide signed with another key, `adb install -r`
  # answers INSTALL_FAILED_UPDATE_INCOMPATIBLE, the EXIT trap fires with status 2 after the first row, and every row below goes unrun - 25 of them on
  # 47c82140. That is a precondition the leg can clear: uninstall the old package and retry the install ONCE. The ledger records which path it took and
  # quotes adb, so a reader can tell a clean install from a repaired one without inferring it.
  case "$said" in
    *INSTALL_FAILED_UPDATE_INCOMPATIBLE*)
      local un said2 rc2
      un=$($adb uninstall app.keyport.ide 2>&1)
      said2=$($adb install -r -t "$apk" 2>&1); rc2=$?
      if [ "$rc2" = 0 ]; then
        if [ -n "${OUT:-}" ] && [ -d "${OUT:-}" ]; then
          printf '| INSTALL-PATH | the APK under test is the one on the device | PASS | the first install returned INSTALL_FAILED_UPDATE_INCOMPATIBLE (a differently signed app.keyport.ide was already installed); it was uninstalled (adb said "%s") and the install was retried once and succeeded |\n' \
            "$(printf '%s' "$un" | tr '\n' ' ')" >> "$OUT/results.md"
        fi
        echo "install_or_stop: INSTALL_FAILED_UPDATE_INCOMPATIBLE -> uninstalled and retried once: success" >&2
        return 0
      fi
      why="the APK never reached the device, and the repair did not help: the first install returned INSTALL_FAILED_UPDATE_INCOMPATIBLE, app.keyport.ide was uninstalled (adb said \"$(printf '%s' "$un" | tr '\n' ' ')\"), and the retry returned $rc2 and said: $(printf '%s' "$said2" | tr '\n' ' ')"
      _install_stop "$id" "$feat" "$why"
      ;;
  esac
  why="the APK never reached the device, so no row below had a subject: adb install -r -t $apk returned $rc and said: $(printf '%s' "$said" | tr '\n' ' ' | cut -c1-400)"
  _install_stop "$id" "$feat" "$why"
}
