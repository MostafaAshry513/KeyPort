#!/usr/bin/env bash
# expect_selftest.sh - first_failure() must report the FIRST false condition, must treat anything that is not exactly "1" as
# false, and must print nothing when every condition holds. It is the helper that retires the class of assertion that could
# not fire: a complaint appended to a string and the string then tested for something else, which cost three runs on
# lsp_rename_cross_rows.sh and produced a false PASS on its CONTROL row.
set -u
cd "$(dirname "$0")" || exit 1
. ./lib/expect.inc.sh

# SABOTAGE=1 PUTS THE DEFECT BACK: the shape this helper replaced reported a complaint only if the string it appended to
# happened to fail the test that came after it, which it never did - so first_failure() that always says "fine" is that
# shape exactly. With the sabotage the same fixture must red on the first case.
[ "${SABOTAGE:-0}" = 1 ] && first_failure() { printf ''; }
ok=0; bad=0
check() { # name expected actual
  if [ "$2" = "$3" ]; then ok=$((ok+1)); printf '  ok   %s\n' "$1"
  else bad=$((bad+1)); printf '  FAIL %s (got "%s", want "%s")\n' "$1" "$3" "$2"; fi
}
check "all true prints nothing" "" "$(first_failure 'a' 1 'b' 1)"
check "the first false is the one reported" "b" "$(first_failure 'a' 1 'b' 0 'c' 0)"
check "a later false does not shadow an earlier one" "a" "$(first_failure 'a' 0 'b' 0)"
check "an empty condition is false, not true" "a" "$(first_failure 'a' '' 'b' 1)"
check "a word that is not 1 is false" "a" "$(first_failure 'a' yes)"
check "a sentence that mentions 1 is false" "a" "$(first_failure 'a' '1 of 2')"
check "no conditions at all prints nothing" "" "$(first_failure)"
check "an odd trailing name is ignored" "" "$(first_failure 'a' 1 'b')"
printf 'expect self-test: %d of %d cases as expected\n' "$ok" "$((ok+bad))"
[ "$bad" = 0 ]
