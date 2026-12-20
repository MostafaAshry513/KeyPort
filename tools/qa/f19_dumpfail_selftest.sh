#!/usr/bin/env bash
# f19_dumpfail_selftest.sh - prove the F19 DUMPFAIL line carries its reason into the row's NO-SIGNAL text.
#
# WHY THIS EXISTS
#   openfix runs in a command substitution, so a variable it sets is gone before the caller reads it. It used to do
#   DUMPWHY=$(dump_reason) and echo "DUMPFAIL 0": the row then printed "could not be certified ()" - empty parentheses
#   exactly where a reader needs the reason - and nothing failed, because an empty string is a perfectly good shell value.
#   This test drives the REAL openfix text and the REAL consumer line out of tools/qa/f19_pair.inc.sh against a dump that
#   fails, and asserts the reason reaches the row. SABOTAGE=1 restores the old shape and the test must go red.
#
# USAGE
#   bash tools/qa/f19_dumpfail_selftest.sh      exit 0 when the reason travels, 1 when it does not, 2 when extraction fails
set -u
INC=tools/qa/f19_pair.inc.sh
[ -f "$INC" ] || { echo "f19_dumpfail_selftest: $INC is missing"; exit 2; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

# The body of f19_pair() is moved verbatim, so openfix sits at column 0 and ends at a column-0 brace.
awk '/^openfix\(\) \{/{on=1} on{print} on && /^\}$/{exit}' "$INC" > "$tmp/openfix.sh"
grep -q '^openfix() {' "$tmp/openfix.sh" || { echo "f19_dumpfail_selftest: could not extract openfix from $INC"; exit 2; }
if [ "${SABOTAGE:-0}" = 1 ]; then
  sed -i 's|echo "DUMPFAIL \$(dump_reason)"|echo "DUMPFAIL 0"; DUMPWHY=$(dump_reason)|g' "$tmp/openfix.sh"
  echo "SABOTAGE=1: openfix reverted to the shape that loses the reason"
fi
# the consumer line, as it is in the file, so the parse under test is the shipped one
grep -m1 '^case "\$FS" in DUMPFAIL' "$INC" > "$tmp/consume.sh"
[ -s "$tmp/consume.sh" ] || { echo "f19_dumpfail_selftest: no DUMPFAIL consumer case in $INC"; exit 2; }
# SABOTAGE also restores the consumer as it was: reading a variable the command substitution threw away, so the row prints
# "could not be certified ()" and nothing in the run says so.
[ "${SABOTAGE:-0}" = 1 ] && : > "$tmp/consume.sh"

cat > "$tmp/harness.sh" <<'H'
dump()        { return 1; }
dump_reason() { printf 'the dump command failed: ERROR: could not get idle state.\n'; }
dump_row()    { :; }
fresh()       { :; }
saf_open()    { :; }
tapt()        { :; }
# openfix now taps the editor through lib/editor_point.inc.sh, so the stub stands in for it. It is a stub and not a
# fixture: this test is about the DUMPFAIL line, and the tap only has to not kill the harness.
tap_editor()  { :; }
EDITOR_TAP_WHY=""
sleep()       { :; }
adb()         { :; }
EOLSTATE()    { printf 'NOFILE\n'; }
H

out=$(cd "$(dirname "$INC")/.." && . "$tmp/harness.sh"; . "$tmp/openfix.sh"; FS=$(openfix lfonly.txt LF ""); printf '%s\n' "$FS")
FS=$out
FS_reason=${FS#DUMPFAIL }
FSTATE=${FS% *}; FRETRY=${FS#* }
DUMPWHY=''
# shellcheck disable=SC1090
. "$tmp/consume.sh"
line="the dump itself could not be certified ($DUMPWHY)"
pass=0; fail=0
ck() { if eval "$2"; then echo "PASS $1"; pass=$((pass+1)); else echo "FAIL $1"; fail=$((fail+1));
  echo "     openfix said: $FS"; echo "     FSTATE=$FSTATE DUMPWHY=[$DUMPWHY]"; echo "     row text: $line"; fi; }

ck 'openfix reports DUMPFAIL, not a fixture state' '[ "$FSTATE" = DUMPFAIL ]'
ck 'the reason travels in openfix output, not in a variable' 'grep -q "could not get idle state" <<< "$FS_reason"'
ck 'the row parenthetical is not empty' '[ -n "$DUMPWHY" ] && ! grep -q "()" <<< "$line"'
ck 'the row text names the dump failure' 'grep -q "could not get idle state" <<< "$line"'

echo "selftest: $pass passed, $fail failed"
[ "$fail" = 0 ] || exit 1
exit 0
