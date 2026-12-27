#!/usr/bin/env bash
# dump_abstain_selftest.sh - a row whose screen read failed abstains, and the emitter is what makes it.
#
# WHY THIS EXISTS
#   lib/dump.inc.sh's dump() answers non-zero and sets dump_reason when it cannot read the screen, but a row that ignored
#   the status judged whatever the file held. The emitter now abstains on dump_reason, so the row does not have to
#   remember - and this test is what says so: a failed dump, then a row writer, then the ledger line. The refusing case is
#   the SABOTAGE arm, which turns the branch off and must produce a FAIL, because a guard whose arm cannot go red is a
#   guard nobody has seen work.
# Run: bash tools/qa/lib/dump_abstain_selftest.sh   (no device, no network)
set -u
cd "$(dirname "${BASH_SOURCE[0]}")"
OUT=$(mktemp -d); export OUT
: > "$OUT/results.md"
# THE DEVICE IS A STUB THAT ALWAYS FAILS, which is the state this test is about: uiautomator leaves the previous file in
# place and the cat has nothing to copy.
. ./dump.inc.sh
. ./row_cells.inc.sh
# AFTER THE LIBS, because input_checked.inc.sh installs its own adb wrapper and a stub defined before it is
# overwritten. This one has to be the last word on adb for the test to control the failure.
# THE DEVICE IS THERE AND THE DUMP IS WHAT FAILS. get-state and pidof answer normally, so the device-lost guards stay
# quiet and the only thing that failed is the read this test is about.
adb() { case "$*" in
  *uiautomator*) echo "ERROR: could not get idle state." >&2; return 1 ;;
  *exec-out*) return 1 ;;
  *get-state*) echo device; return 0 ;;
  *pidof*) echo 12345; return 0 ;;
  *) return 0 ;; esac; }

# THE DEVICE STAYS UP FOR THIS TEST. Only the dump fails, so the device-lost and app-death branches must not answer for it -
# otherwise the row abstains for a reason that is not the one under test and the SABOTAGE arm cannot show a FAIL.
alive() { return 0; }
crashed() { return 1; }
device_ok() { return 0; }
pass=0; fail=0
ok() { if [ "$2" = "$3" ]; then pass=$((pass+1)); printf 'PASS %s\n' "$1"; else fail=$((fail+1)); printf 'FAIL %s (want %s, got %s)\n' "$1" "$3" "$2"; fi; }

dump probe >/dev/null 2>&1; ok 'a failed dump returns non-zero' "$?" 1
ok 'a failed dump names its reason' "$([ -n "${DUMP_REASON:-}" ] && echo yes || echo no)" 'yes'
ok 'a failed dump leaves an empty file, not yesterday'"'"'s screen' "$([ -s "$OUT/probe.xml" ] && echo nonempty || echo empty)" 'empty'

# THE EVIDENCE NAMES NO FILE, so the only guard that can answer here is the one under test: a cell naming probe.xml
# would trip the evidence check first, and both arms would abstain for a reason that is not the dump.
res ROW-A 'the feature' 0 'the screen this row read' >/dev/null
line=$(grep 'ROW-A' "$OUT/results.md" | tail -1)
ok 'the row abstains' "$(printf '%s' "$line" | cut -d'|' -f4 | tr -d ' ')" 'NO-SIGNAL'
ok 'the abstention names the read that failed' "$(printf '%s' "$line" | grep -c 'the screen could not be read')" 1

: > "$OUT/results.md"
SABOTAGE_DUMP_ABSTAIN=1 res ROW-B 'the feature' 0 'the screen this row read' >/dev/null
ok 'SABOTAGE: with the branch off the same row writes FAIL (this is the red)' \
   "$(grep 'ROW-B' "$OUT/results.md" | cut -d'|' -f4 | tr -d ' ')" 'FAIL'

# THE SUCCESS PATH IS UNCHANGED, AND THAT IS THE OTHER HALF. A dump that works leaves DUMP_REASON empty, so the branch above
# cannot fire and the row writes exactly the verdict it always wrote. Stubbing a WORKING dump here would mean faking the
# freshness proof the helper asks the device for, so this asserts the condition the branch actually reads: with no reason,
# both verdicts come out as the row measured them. Without this case the guard could be abstaining every row in the suite
# and the failure cases would still all pass.
DUMP_REASON=
: > "$OUT/results.md"
res ROW-C 'the feature' 1 'the screen this row read' >/dev/null
ok 'a row with no failed read keeps its PASS' "$(grep 'ROW-C' "$OUT/results.md" | cut -d'|' -f4 | tr -d ' ')" 'PASS'
: > "$OUT/results.md"
res ROW-D 'the feature' 0 'the screen this row read' >/dev/null
ok 'a row with no failed read keeps its FAIL' "$(grep 'ROW-D' "$OUT/results.md" | cut -d'|' -f4 | tr -d ' ')" 'FAIL'

printf '\n%d passed, %d failed\n' "$pass" "$fail"
rm -rf "$OUT"
[ "$fail" = 0 ]
