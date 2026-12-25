#!/usr/bin/env bash
# kill_restore_selftest.sh - a tree a killed walk was editing is REFUSED, not quietly measured.
#
# THE DEFECT THIS EXISTS FOR. On 12 Dec the pre-push set was killed at 115 seconds; the harness's children outlived it and
# kept walking, and for a couple of minutes tools/qa/lib/type_verified.inc.sh held `-ge` where it should hold `-lt` while
# ready.inc.sh and anr.inc.sh were being rewritten in turn. It was caught by a human noticing one unexpected modified file
# before a commit. On 2026-12-25 the same shape came back as a leftover tools/qa/bigfile_rows.sh with one operator
# flipped, and the only thing that noticed was a check whose own message said it had found it by luck.
#
# WHY THIS NO LONGER RACES A KILL. The old version ran the helper operator and killed it on the first observation of a
# dirty subject. That observation no longer happens: the helper operator applies a shell mutation inside a WORKTREE now,
# so the tree under test is never edited, and the test failed with "the walk never mutated any declared helper target, so
# this test proved nothing" - a timing race that can only be flaky, watching for a defect the harness no longer produces
# in the tree.
#
# WHAT IT ASSERTS INSTEAD, deterministically: the journal a killed run leaves behind is what the next pass reads, so the
# journal is planted rather than raced for. A pass that finds an entry whose file is not what it holds must REFUSE - exit
# 2, name the file and the subject that was holding the pen, say it measured nothing - and put the file back. And with no
# journal the same command must run, so the refusal is caused by the entry and not by anything else.
#
# WHAT THE DETERMINISM COSTS, RECORDED SO NOBODY BUYS IT BACK. This file took about five seconds when it raced a kill and
# takes fifteen to twenty now, because it builds a worktree and runs the harness three times. The old version was faster
# and worth nothing: it could pass without the kill ever landing on the defect. If someone wants the seconds back, the
# thing they are trading is the only property this file has.
#
# Usage: bash tools/qa/kill_restore_selftest.sh
#   Runs in a scratch worktree at HEAD with its own HOME, so the journal it plants is nobody else's and no other check
#   reads it. Nothing in the real tree is written.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
origin_repo=$(cd "$HERE/../.." && pwd)
say() { printf '  %-4s %s\n' "$1" "$2"; }
# A CASE THAT CAN FAIL, PROVED BY MAKING IT FAIL. SABOTAGE=1 flips the expected exit of every check, so the per-case
# operator has a verdict to flip; without a switch this file has no case that can be made to fail.
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 1 || echo "$1"; }

scratch=$(mktemp -d)/wt
git -C "$origin_repo" worktree add -q --detach "$scratch" HEAD || {
  say SKIP "could not create a scratch worktree at HEAD, so nothing was measured"; exit 0; }
home=$(mktemp -d)
trap 'git -C "$origin_repo" worktree remove --force "$scratch" >/dev/null 2>&1; rm -rf "$home"' EXIT

fails=0
chk() { if [ "$2" = "$3" ]; then say ok "$1"; else say FAIL "$1 (want '$3', got '$2')"; fails=$((fails+1)); fi; }
said() { if printf '%s' "$1" | grep -q -- "$2"; then say ok "$3"; else say FAIL "$3 (no '$2' in the output)"; fails=$((fails+1)); fi; }

harness="$scratch/tools/qa/mutation_harness.py"

# WITH NO JOURNAL THE HARNESS RUNS. This is the other half of the claim: a refusal that fires on everything would pass
# the rest of this file while measuring nothing at all.
out=$(HOME="$home" python3 "$harness" --only aggregate_counts 2>&1); rc=$?
chk "with no journal the harness runs a subject" "$rc" "$(sab 0)"

# A JOURNAL ENTRY WHOSE FILE IS NOT WHAT IT HOLDS IS A KILLED RUN'S EDIT.
probe="$scratch/tools/qa/_kill_probe.txt"
printf 'mutated\n' > "$probe"
mkdir -p "$home/.cache"
printf '{"_kill_probe.txt": {"original": "original\\n", "subject": "probe_selftest.sh", "pid": 4242}}' \
  > "$home/.cache/keyport-qa-mutation-inflight.json"
out=$(HOME="$home" python3 "$harness" --only aggregate_counts 2>&1); rc=$?
chk "a journal entry left by a killed run refuses the pass" "$rc" "$(sab 2)"
said "$out" "REFUSED" "the refusal says REFUSED"
said "$out" "_kill_probe.txt" "the refusal names the file"
said "$out" "probe_selftest.sh" "the refusal names the subject that was holding the pen"
said "$out" "measured nothing" "the refusal says the pass measured nothing"
chk "the file the journal held is put back" "$(cat "$probe" 2>/dev/null)" "original"
chk "the journal is cleared, so the next pass can run" \
    "$([ -f "$home/.cache/keyport-qa-mutation-inflight.json" ] && echo present || echo cleared)" "cleared"

# AND THE PASS THAT FOLLOWS MEASURES. The refusal costs one invocation, not a wedged tree.
out=$(HOME="$home" python3 "$harness" --only aggregate_counts 2>&1); rc=$?
chk "the pass after the refusal runs" "$rc" "$(sab 0)"

if [ "$fails" -gt 0 ]; then
  echo "kill_restore_selftest: $fails case(s) failed"
  exit 1
fi
echo "kill_restore_selftest: all cases as expected"
