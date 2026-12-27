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
