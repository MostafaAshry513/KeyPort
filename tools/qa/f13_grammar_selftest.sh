#!/usr/bin/env bash
# Self-test for the F13 row verdicts: no emulator, no APK, no logcat.
# Usage: f13_grammar_selftest.sh
#
# The verdicts are the f13*_ok predicates in f13_grammar_rows.sh; the row body only collects evidence. This runs each
# predicate on three kinds of evidence: what a working build produces (must pass), what each mutation produces (must
# fail), and the near misses that look right and are not. A predicate that passes a mutation's evidence cannot go red
# on a device, and a row that cannot go red is a row that protects nothing.
#
# ADB is pointed at a command that always fails: if the predicates-only guard ever leaks, this dies loudly instead of
# starting a run against a device that is not there.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
# the rows script reads its APK and outdir from $1/$2 before the guard, so the source supplies both and then returns
ADB=false F13_PREDICATES_ONLY=1 . "$HERE/f13_grammar_rows.sh" /dev/null /tmp/f13-selftest-out
N=0; BAD=0
chk() { # name expected actual
  N=$((N+1)); local r=PASS; [ "$2" = "$3" ] || { r=FAIL; BAD=$((BAD+1)); }
  printf '%-58s expect %s got %s  %s\n' "$1" "$2" "$3" "$r"
}
RESOLVED="tm: source.go -> resolved"
NOTFOUND="tm: source.go -> not found"
CREATEFAIL="tm: source.go -> create failed: IllegalStateException"

echo "== working build: every row must pass =="
# SABOTAGE=1 flips this case's expectation: mutation_harness.py requires every self-test to be able to fail.
WANT_F13=1; if [ "${SABOTAGE:-0}" = 1 ]; then WANT_F13=9; fi
chk "F13-GO: resolved, tab open"                 "$WANT_F13" "$(f13_ok f13.go "$RESOLVED" source.go)"
chk "F13BROKEN intact: 14 reported, 14 listed"   1 "$(f13intact_ok 0 14 14)"
chk "F13ABSENT control: intact tree"             1 "$(f13intact_ok 0 14 14)"

echo "== the picker precondition: three branches, told apart =="
# F13-RS and F13-DOCKER red on a 1080x2340 device because the old loop assumed the target was within five swipes. The
# verdict is pure, so the three outcomes are held here rather than on a device.
chk "picker: found"                               found "$(picker_verdict 1 1)"
chk "picker: list ended without the target"        ended "$(picker_verdict 0 0)"
chk "picker: still scrolling when the bound ran out" scrolling "$(picker_verdict 0 1)"

echo "== grammars-off.patch: the index parses and lists nothing =="
chk "F13-GO: not found"                          0 "$(f13_ok f13.go "$NOTFOUND" source.go)"
chk "F13-GO: no tm line at all"                  0 "$(f13_ok f13.go "" source.go)"
chk "F13BROKEN on that build: 0 reported, 0 listed, no failure line" 1 "$(f13intact_ok 0 0 0)"

echo "== grammars-broken.patch: the file is there and does not parse =="
chk "F13BROKEN: named, app up, python ok"        1 "$(f13broken_ok 1 1 1)"
chk "F13BROKEN: named, but the app died"         0 "$(f13broken_ok 1 0 1)"
chk "F13BROKEN: named, but python lost too"      0 "$(f13broken_ok 1 1 0)"
chk "F13BROKEN: nothing logged"                  0 "$(f13broken_ok 0 1 1)"

echo "== grammars-absent / grammars-missing-grammar: the file is not there =="
chk "F13ABSENT: named, no count claimed"         1 "$(f13gone_ok 1 0 1 1)"
chk "F13ABSENT: named, but a count claimed"      0 "$(f13gone_ok 1 1 1 1)"
chk "F13ABSENT: nothing logged"                  0 "$(f13gone_ok 0 0 1 1)"
chk "F13ABSENT: named, app died"                 0 "$(f13gone_ok 1 0 0 1)"
chk "F13ABSENT: named, python lost"              0 "$(f13gone_ok 1 0 1 0)"

echo "== near misses: the right-looking evidence in the wrong shape =="
chk "resolved line for a different scope"        0 "$(f13_ok f13.go "tm: source.c -> resolved" source.go)"
chk "tab missing"                                0 "$(f13_ok "" "$RESOLVED" source.go)"
chk "grammar present but the language failed"    0 "$(f13_ok f13.go "$CREATEFAIL" source.go)"
chk "a literal 9 against 14 entries in the index" 0 "$(f13intact_ok 0 9 14)"
chk "the main index's 10 against the extra's 14" 0 "$(f13intact_ok 0 10 14)"
chk "  (14 against 14 really does match)"        1 "$(f13count_ok 14 14)"
chk "  (no number at all never matches)"         0 "$(f13count_ok "" 14)"

echo; echo "checks $N, failed $BAD"
[ "$BAD" = 0 ] || exit 1
