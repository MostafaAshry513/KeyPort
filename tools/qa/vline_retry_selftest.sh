#!/usr/bin/env bash
# vline_retry must retry a mismatched line exactly once, say so in the cell, and never quietly pass a line it did not
# see arrive. Run 49376692343 sent "ls ..." and the terminal held "sl ..."; the row went NO-SIGNAL with one attempt.
#
# WHAT THIS RUNS. No device and no adb: vline is stubbed with a scripted list of readings, one per call, and the discard
# command is a counter. The four cases are the four things a retry can be:
#   first   the first attempt arrives                     -> 0, VR_RETRIED=0, no note, nothing discarded
#   retry   "sl ..." then the line                        -> 0, VR_RETRIED=1, the note names both attempts
#   twice   "sl ..." then "ls ...X"                       -> 1, the note names both attempts and both readings
#   nodisc  a mismatch with no discard command            -> 1, VR_RETRIED=0, the note says it was NOT retried
# The fifth check is static, because it is about the caller and not the helper: gap_rows.sh must put VR_NOTE in the row's
# cell and print the retry count in its summary, or a retried row reads as a clean pass and the count never exists.
set -uo pipefail
cd "$(dirname "$0")" || exit 2
fails=0
say() { printf '  %-5s %s\n' "$1" "$2"; }
. ./lib/vline_retry.inc.sh

# SABOTAGE=1 PUTS THE PRE-PATCH BEHAVIOUR BACK: one attempt, no discard, no retry, and a sentence that names only that
# attempt. Run 49376692343 is what that produced - a NO-SIGNAL over a swapped key. The fixture must then go red, because a
# fixture that stays green with the defect restored proves nothing.
if [ "${SABOTAGE:-0}" = 1 ]; then
  vline_retry() {
    VR_RETRIED=0; VR_COUNT=1; VR_NOTE=""
    vline "$1" && return 0
    VR_NOTE="sent '$1'; the terminal held '$TV_LAST' ($TV_WHY)"
    return 1
  }
fi

WANT='ls /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1'
READINGS=(); RI=0; DISCARDED=0
vline() { # the next scripted reading decides: 0 only when the terminal held the line asked for
  local want="$1" got
  got="${READINGS[$RI]:-<no more readings>}"; RI=$((RI+1))
  TV_LAST="$got"; TV_WHY="the fixture holds text the caller did not type ('${got:0:40}')"
  [ "$got" = "$want" ]
}
discard() { DISCARDED=$((DISCARDED+1)); }
reset() { READINGS=("$@"); RI=0; DISCARDED=0; }

reset "$WANT"
vline_retry "$WANT" discard; rc=$?
# THE CAUSE TOKEN IS THE HELPER'S, NOT THE CALLER'S. A caller that hand-writes one of the six can write a seventh, so the
# helper returns it: empty when the line arrived, input-mismatch when it did not. Both halves are asserted, because a
# token that is always set would put a cause on a passing row.
if [ "$rc" = 0 ] && [ -z "$VR_TOKEN" ]; then
  say PASS "a line that arrives carries no cause token"
else
  say FAIL "a line that arrives carries no cause token: rc=$rc token='$VR_TOKEN'"; fails=$((fails+1))
fi
reset "sl /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1"
vline_retry "$WANT" discard; rc=$?
if [ "$rc" = 1 ] && [ "$VR_TOKEN" = "input-mismatch" ]; then
  say PASS "a line that does not arrive carries input-mismatch"
else
  say FAIL "a line that does not arrive carries input-mismatch: rc=$rc token='$VR_TOKEN'"; fails=$((fails+1))
fi

reset "$WANT"
vline_retry "$WANT" discard; rc=$?
if [ "$rc" = 0 ] && [ "$VR_RETRIED" = 0 ] && [ "$VR_COUNT" = 1 ] && [ -z "$VR_NOTE" ] && [ "$DISCARDED" = 0 ]; then
  say PASS "first attempt arrives: 0, one attempt, no note, nothing discarded"
else
  say FAIL "first attempt arrives: rc=$rc retried=$VR_RETRIED count=$VR_COUNT discarded=$DISCARDED note='$VR_NOTE'"; fails=$((fails+1))
fi

reset "sl /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1" "$WANT"
vline_retry "$WANT" discard; rc=$?
case "$VR_NOTE" in
  *'passed on retry'*'sl /sdcard/kpproj'*"$WANT"*) named=1 ;;
  *) named=0 ;;
esac
if [ "$rc" = 0 ] && [ "$VR_RETRIED" = 1 ] && [ "$VR_COUNT" = 2 ] && [ "$DISCARDED" = 1 ] && [ "$named" = 1 ]; then
  say PASS "mismatch then the line: 0, marked retried, both attempts named in the cell sentence"
else
  say FAIL "mismatch then the line: rc=$rc retried=$VR_RETRIED count=$VR_COUNT discarded=$DISCARDED named=$named note='$VR_NOTE'"; fails=$((fails+1))
fi

reset "sl /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1" 'ls /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1X'
vline_retry "$WANT" discard; rc=$?
case "$VR_NOTE" in
  *'two attempts'*'sl /sdcard/kpproj'*'2>&1X'*) both=1 ;;
  *) both=0 ;;
esac
if [ "$rc" = 1 ] && [ "$VR_RETRIED" = 1 ] && [ "$VR_COUNT" = 2 ] && [ "$both" = 1 ]; then
  say PASS "two mismatches: 1, NO-SIGNAL sentence names both attempts and both readings"
else
  say FAIL "two mismatches: rc=$rc retried=$VR_RETRIED count=$VR_COUNT both=$both note='$VR_NOTE'"; fails=$((fails+1))
fi

reset "sl /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1"
vline_retry "$WANT"; rc=$?
case "$VR_NOTE" in
  *'NOT RETRIED'*) said=1 ;;
  *) said=0 ;;
esac
if [ "$rc" = 1 ] && [ "$VR_RETRIED" = 0 ] && [ "$VR_COUNT" = 1 ] && [ "$said" = 1 ] \
   && [ "$VR_TOKEN" = "input-mismatch" ]; then
  say PASS "no discard command: 1, not retried, the cell says why there was no retry, and the cause is named"
else
  say FAIL "no discard command: rc=$rc retried=$VR_RETRIED count=$VR_COUNT said=$said token='$VR_TOKEN' note='$VR_NOTE'"
  fails=$((fails+1))
fi

# THE CELL'S TOKEN COMES FROM THE HELPER, AND A HELPER THAT RETURNS NONE IS VISIBLE. A default at the call site would
# print a cause the caller typed; this asserts the two things vr_token_for_cell can say.
reset "sl /sdcard/kpproj > /data/data/app.keyport.ide/files/fs_ls 2>&1"
vline_retry "$WANT" discard; rc=$?
tok_cell=$(vr_token_for_cell)
if [ "$rc" = 1 ] && [ "$tok_cell" = "input-mismatch" ]; then
  say PASS "the cell gets the token the helper returned"
else
  say FAIL "the cell gets the token the helper returned: rc=$rc cell='$tok_cell'"; fails=$((fails+1))
fi
VR_TOKEN=""
tok_cell=$(vr_token_for_cell)
case "$tok_cell" in
  no-cause-token-returned*) said=1 ;;
  *) said=0 ;;
esac
if [ "$said" = 1 ]; then
  say PASS "a helper that names no cause writes that fact into the cell instead of a default"
else
  say FAIL "a helper that names no cause writes that fact into the cell: got '$tok_cell'"; fails=$((fails+1))
fi

# THE CALLER, STATIC. A helper that marks a retry the row never prints has changed nothing a reader can see.
if grep -q 'vline_retry "\$FS_WANT" ' gap_rows.sh && grep -q 'rows passed on retry' gap_rows.sh && grep -q 'FS_RETRY_CELL' gap_rows.sh; then
  say PASS "gap_rows.sh retries the typed line, puts the note in the cell and prints the retry count in its summary"
else
  say FAIL "gap_rows.sh does not call vline_retry, or drops the note or the summary count"; fails=$((fails+1))
fi

# THE REVOKE ROW, STATIC, AND FOR THE SAME REASON: run 49382005346's GAP-FS-REVOKE typed into a process that had never
# started a shell (pid 12179; the two shells were 8408 and 10376) and said only "fs-cat2 is empty". It has to assert the
# pane first, name its cause, and type through the verified line.
rev_ok=1
for want in 'shell_assert rev-shell' 'vline_retry "$FSRVLINE"' 'cause: $SHELL_CAUSE' 'cause: input did not match'; do
  grep -qF "$want" gap_rows.sh || { say FAIL "gap_rows.sh does not carry: $want"; fails=$((fails+1)); rev_ok=0; }
done
[ "$rev_ok" = 1 ] && say PASS "GAP-FS-REVOKE asserts the shell before typing, names its cause, and types through vline_retry"

echo "vline_retry_selftest: $fails case(s) wrong"
[ "$fails" = 0 ]
