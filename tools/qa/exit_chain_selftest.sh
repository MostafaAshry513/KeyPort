#!/usr/bin/env bash
# exit_chain_selftest.sh - the exit chain runs all three steps, in order, on every path.
#
# WHY THIS EXISTS. The chain is three steps that answer three different questions - which declared rows the ledger is
# missing, which rows stand on bytes this run never wrote, and whether the emulator is still at the size the script
# found it - and the failure this file is written against is a chain that drops a link on an error path. A flush that
# exits non-zero, a sweep that fails, a restore that fails: each of those is a normal thing to happen on a stopped run,
# and none of them may keep the next step from running. It also proves the trap is not displaced by a cleanup a script
# adds later, which is the shape eleven of these scripts had before this file existed.
#
# Exit 0 when every case passes, 1 when any fails.
set -u
cd "$(dirname "$0")/../.." || exit 1
pass=0; fail=0
check() { if eval "$2"; then echo "  ok   $1"; pass=$((pass+1)); else echo "  FAIL $1"; fail=$((fail+1)); fi; }
M=$(mktemp -d); export M; trap 'rm -rf "$M"' EXIT

# SABOTAGE=1 PUTS BACK THE FAULT THIS FILE EXISTS FOR, so the cases can be shown to fail rather than asserted to pass: the
# chain joined with && instead of steps that each run, which is what a failed flush skipping the sweep and the restore
# looks like. Every case that requires the next step then reds, and prepush runs this file both ways.
SABOTAGE=${SABOTAGE:-0}
# THE SWITCH IS READ AND THE READ IS CHECKED BEFORE ANY CASE JUDGES BY IT. ${SABOTAGE:-0} made "nobody set it" and
# "something set it to a value this file cannot read" the same silent 0 - a zero that means zero and a zero that means
# the read failed are not the same fact, which is the defect this file exists to catch one level down.
if ! case "$SABOTAGE" in 0|1) true ;; *) false ;; esac; then
  echo "SABOTAGE holds '$SABOTAGE', which is neither 0 nor 1"
  exit 2
fi
exit_chain_run_sabotaged() { # the chain as it looked before this file: one failed step and the rest never run
  local st=${1:-0}
  unrun_rows_on_exit "$st" "" && row_evidence_sweep && exit_chain_restore
}
chain_run() { if [ "$SABOTAGE" = 1 ]; then exit_chain_run_sabotaged "$@"; else exit_chain_run "$@"; fi }

# ---- a chain whose three steps are stubs that record themselves, so the order is a reading and not an assertion ----
chain_with() { # $1 = what the flush does, $2 = what the sweep does, $3 = what the restore does, $4 = EXIT_CHAIN_EXTRA
  local f=$1 s=$2 r=$3 x=${4:-}
  rm -f "$M/log"
  ( SABOTAGE=$SABOTAGE OUT=$M
    . tools/qa/lib/exit_chain.inc.sh
    trap - EXIT   # the case calls the chain directly; the installed trap would run it a second time
    unrun_rows_on_exit() { echo flush >> "$M/log"; eval "$f"; }
    row_evidence_sweep() { echo sweep >> "$M/log"; eval "$s"; }
    restorewm()          { echo restore >> "$M/log"; eval "$r"; }
    EXIT_CHAIN_EXTRA=$x
    chain_run 7 "" >/dev/null 2>&1
    echo "rc=$?" >> "$M/log" )
  tr '\n' ' ' < "$M/log"
}

check 'the chain runs flush, then sweep, then restore, and returns 0' \
  '[ "$(chain_with true true true)" = "flush sweep restore rc=0 " ]'
check 'a flush that FAILS does not skip the sweep or the restore' \
  '[ "$(chain_with false true true)" = "flush sweep restore rc=0 " ]'
check 'a sweep that FAILS does not skip the restore' \
  '[ "$(chain_with true false true)" = "flush sweep restore rc=0 " ]'
check 'a restore that FAILS does not skip the script'"'"'s own chain, and the status stays the chain'"'"'s' \
  '[ "$(chain_with true true false "echo extra >> $M/log")" = "flush sweep restore extra rc=0 " ]'
check 'a first step runs BEFORE the chain, for a script that needs its own ledger copy first' \
  '[ "$( ( OUT=$M; . tools/qa/lib/exit_chain.inc.sh; trap - EXIT; unrun_rows_on_exit(){ echo flush >> "$M/log"; }; row_evidence_sweep(){ echo sweep >> "$M/log"; }; restorewm(){ echo restore >> "$M/log"; }; rm -f "$M/log"; exit_chain_run 0 "echo first >> $M/log" >/dev/null 2>&1; tr "\n" " " < "$M/log" ) )" = "first flush sweep restore " ]'

# ---- the exit status the chain is handed is the script's, and the trap does not change it ----
STATUS=$(bash -c '
  . tools/qa/lib/exit_chain.inc.sh
  unrun_rows_on_exit() { return 1; }
  row_evidence_sweep() { return 1; }
  exit_chain_run "$?" ; exit 9' 2>/dev/null; echo $?)
check 'the script exit status is the run status, not the chain'"'"'s' '[ "$STATUS" = 9 ]'

# ---- a cleanup added later does not displace the chain, and is not stacked twice ----
CLEAN=$(bash -c '
  . tools/qa/lib/exit_chain.inc.sh
  unrun_rows_on_exit() { echo flush >> "$M/late"; }
  row_evidence_sweep() { echo sweep >> "$M/late"; }
  restorewm() { echo restore >> "$M/late"; }
  exit_trap_add "echo cleanup >> $M/late"
  exit_trap_add "echo cleanup >> $M/late"
  exit 0' 2>/dev/null; tr '\n' ' ' < "$M/late" 2>/dev/null)
check 'a cleanup trap added later runs WITH the chain, and adding it twice does not stack it' \
  '[ "$CLEAN" = "flush sweep restore cleanup " ]'

# ---- and the trap installed on source is a trap, not a comment ----
TRAPPED=$(bash -c '. tools/qa/lib/exit_chain.inc.sh; trap -p EXIT' 2>/dev/null)
check 'the sabotage switch is a real fault: with it on, a failed flush skips the sweep and the restore' \
  '[ "$( ( SABOTAGE=1; chain_with false true true ) )" = "flush rc=1 " ]'
check 'sourcing the file installs an EXIT trap that calls the chain' \
  'case "$TRAPPED" in *exit_chain_run*) : ;; *) false ;; esac'

# ---- A DEATH BY SIGNAL IS AN EXIT TOO, AND IT USED TO WRITE NOTHING ----
# run 51932400213's land_keyboard_flow.sh died with SIGSEGV and results.md held its header and no rows: bash does not run
# the EXIT trap when a signal kills it, so five declared ids were never written and the gate read them as five rows that
# failed. This case kills a child with SIGSEGV and requires the flush to have run and the status to be 128+11.
SIGMARK=$M/sig.txt
( SIGMARK="$SIGMARK" bash -c '
set -u
. tools/qa/lib/exit_chain.inc.sh
unrun_rows_on_exit() { printf "flushed:%s\n" "$1" >> "$SIGMARK"; }
row_evidence_sweep() { :; }
exit_chain_restore() { :; }
trap - EXIT
kill -SEGV $$
' ) >/dev/null 2>&1
SIGRC=$?
check 'a death by signal still flushes the rows, and the status is 128+11' \
  '[ "$SIGRC" = 139 ] && grep -q "flushed:139" "$SIGMARK"'

echo "exit_chain selftest: $pass passed, $fail failed"
[ "$fail" = 0 ]
