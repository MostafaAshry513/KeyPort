#!/usr/bin/env bash
# Control for pick.inc.sh. The three answers have to be tellable apart at the call site, and the one this test exists for is
# the refusal: it shared 2 with "the list could not be read", so a row that found two APKs and a row whose listing failed
# arrived as the same number. 3 is the refusal now, 2 is reserved for a list nobody could read, and SABOTAGE=1 puts the old
# shared code back so this test can prove which line keeps them apart.
# Run: bash tools/qa/lib/pick_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
. ./pick.inc.sh
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

out=$(pick_one 'the fixture' one.apk); ok 'one candidate is returned' "$out" 'one.apk'
pick_one 'the fixture' one.apk >/dev/null; ok 'one candidate returns 0' "$?" 0
out=$(pick_one 'the fixture' 2>/dev/null); ok 'no candidate prints nothing' "${out:-none}" 'none'
pick_one 'the fixture' >/dev/null 2>&1; ok 'no candidate returns 1, not a refusal' "$?" 1
err=$(pick_one 'the fixture' one.apk two.apk 2>&1 >/dev/null); ok 'a refusal names every candidate' "$err" \
  'refusing: the fixture has 2 candidates and this reader will not choose between them: one.apk two.apk '
pick_one 'the fixture' one.apk two.apk >/dev/null 2>&1; ok 'a refusal returns 3, its own answer' "$?" 3
SABOTAGE=1 pick_one 'the fixture' one.apk two.apk >/dev/null 2>&1; ok 'SABOTAGE: the refusal reads as 2 again (the case above goes red)' "$?" 2

printf '\n%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" = 0 ]
