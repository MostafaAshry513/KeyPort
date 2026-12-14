#!/usr/bin/env bash
# kill_restore_selftest.sh - the mutation harness must leave the worktree byte-identical when it is killed mid-walk.
#
# THE DEFECT THIS EXISTS FOR. On 12 Dec the pre-push set was killed at 115 seconds; the harness's children outlived it
# and kept walking, and for a couple of minutes tools/qa/lib/type_verified.inc.sh held `-ge` where it should hold `-lt`
# while ready.inc.sh and anr.inc.sh were being rewritten. It was caught by a human noticing one unexpected modified file
# before a commit. The only other thing between that mutation and main was a dirty-tree refusal that exists for a
# different reason.
#
# WHAT IT ASSERTS. Run the helper operator, which is the mode that edits a shared library in place; kill it on the first
# observation of a dirty subject, which is the only moment the defect is live; then require `git status --porcelain`
# empty and the subject's bytes identical to its HEAD blob. A kill during the baseline phase proves nothing, and a
# `git status` poll costs longer than the mutation window lasts - it reports a clean tree it never tested - so the poll
# watches the subject's bytes with cmp and the kill goes on that edge.
#
# Usage: bash tools/qa/kill_restore_selftest.sh [worktree] [subject]
#   worktree  a tree to run in - a DEBUGGING AFFORDANCE, and deliberately not the default. Pointing this at a tree
#             someone is using re-creates the incident inside the tree it is checking, and the property that matters is
#             not "the harness restores" but "the harness cannot damage anything a concurrent reader is reading". A
#             scratch worktree at HEAD gives the second property directly and the first as a consequence.
#   subject   the file the kill must catch mid-mutation (default: tools/qa/lib/type_verified.inc.sh)
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
origin_repo=$(cd "$HERE/../.." && pwd)
# THE SUBJECT IS WHICHEVER DECLARED TARGET THE WALK REACHES FIRST, NOT A NAMED ONE. Watching one file made this test depend
# on the walk reaching it inside the poll window: on 2026-12-14 it FAILED with "the walk never mutated
# tools/qa/lib/type_verified.inc.sh, so this test proved nothing", on a machine busy with a full pass, when nothing was
# wrong with the harness - the window had simply not got that far down the subject list. A test whose verdict depends on
# which file the walk happens to touch first measures the schedule, not the restore.
subject=${2:-}
SIG=${SIG:-TERM}   # which signal the kill uses; the handler must cover TERM, INT and HUP alike

# THE WALK MUST NOT RUN IN A TREE ANYONE ELSE IS USING. The helper operator edits a shared library in place, so running
# it in the checkout races every other check that reads that file - which is the incident this exists for, re-created by
# its own test. With no argument the walk happens in a scratch worktree at HEAD, so this check is safe to run beside
# anything and the tree it reports on is the tree the harness will run in.
scratch=""
if [ $# -ge 1 ]; then
  repo=$1
else
  scratch=$(mktemp -d)/wt
  git -C "$origin_repo" worktree add -q --detach "$scratch" HEAD || {
    echo "  SKIP could not create a scratch worktree at HEAD, so the walk was not run"; exit 0; }
  trap 'git -C "$origin_repo" worktree remove --force "$scratch" >/dev/null 2>&1' EXIT
  repo=$scratch
fi

say() { printf '  %-4s %s\n' "$1" "$2"; }
# A CASE THAT CAN FAIL, PROVED BY MAKING IT FAIL. SABOTAGE=1 reports the kill as leaving the worktree changed even when it
# did not, so the per-case operator has a verdict to flip. Without a switch the harness reports "no case that can be
# flipped", which is the same finding as a case that cannot fail, one level up.
sab() { [ "${SABOTAGE:-0}" = 1 ] && echo 0 || echo "$1"; }

# every declared helper target is a candidate; the walk mutates them in place, one at a time
candidates=$(python3 - "$repo" <<'PY2'
import os, sys
sys.path.insert(0, os.path.join(sys.argv[1], 'tools', 'qa'))
import helper_targets
for t in sorted({'tools/qa/' + v[0] for v in helper_targets.TARGETS.values()}):
    if os.path.exists(os.path.join(sys.argv[1], t)):
        print(t)
PY2
)
if [ -n "$subject" ]; then candidates=$subject; fi
if [ -z "$candidates" ]; then
  say SKIP "no declared helper target is on this tree, so there is nothing to watch"
  exit 0
fi
first=$(printf '%s\n' "$candidates" | head -1)
if [ ! -f "$repo/$first" ]; then
  say SKIP "$repo/$first is not on this tree, so there is nothing to watch"
  exit 0
fi
# A SNAPSHOT PER CANDIDATE, so the poll can see any of them change and the verdict knows which one it caught.
snap=$(mktemp)
while IFS= read -r c; do
  [ -n "$c" ] || continue
  hb=$(git -C "$repo" rev-parse "HEAD:$c" 2>/dev/null)
  if [ -z "$hb" ]; then
    say SKIP "HEAD:$c cannot be resolved, so there is nothing to compare against"
    exit 0
  fi
  hs=$(git -C "$repo" cat-file -p "$hb" | sha256sum | cut -d' ' -f1)
  if [ "$(sha256sum "$repo/$c" | cut -d' ' -f1)" != "$hs" ]; then
    say FAIL "$c does not match HEAD before the test, so the tree is already dirty"
    exit 1
  fi
  printf '%s %s\n' "$c" "$hs" >> "$snap"
done <<EOF2
$candidates
EOF2
subject=$first
dirty=$(git -C "$repo" status --porcelain -uno)
if [ -n "$dirty" ]; then
  say FAIL "the worktree is not clean before the test:"
  printf '%s\n' "$dirty" | sed 's/^/       /'
  exit 1
fi

ref_copy=$(mktemp); cp "$repo/$subject" "$ref_copy"
cleanup() { rm -f "$ref_copy" "$snap"; [ -n "$scratch" ] && git -C "$origin_repo" worktree remove --force "$scratch" >/dev/null 2>&1; }
trap cleanup EXIT

# EXEC SO THE PID IS THE HARNESS. Backgrounding a subshell makes $! the subshell, and a SIGTERM to it leaves the walk
# running as an orphan - the test then reports a mutation that the harness was never told about, which is the instrument
# failing to reach the thing it measures. exec replaces the subshell with python, so the signal lands on the process that
# holds the restore handler.
( cd "$repo" && exec python3 tools/qa/mutation_harness.py --helper --kind shell ) >"$ref_copy.log" 2>&1 &
pid=$!
dirty_seen=0
for _ in $(seq 1 1200); do           # up to 60s at 50ms: any declared subject, whichever the walk reaches first
  while IFS=' ' read -r c hs; do
    [ -n "$c" ] || continue
    if [ "$(sha256sum "$repo/$c" | cut -d' ' -f1)" != "$hs" ]; then
      dirty_seen=1; subject=$c; head_sum=$hs
      break
    fi
  done < "$snap"
  [ "$dirty_seen" = 1 ] && break
  if ! kill -0 "$pid" 2>/dev/null; then break; fi
  sleep 0.05
done
if [ "$dirty_seen" = 0 ]; then
  kill -"$SIG" "$pid" 2>/dev/null; wait "$pid" 2>/dev/null
  say FAIL "the walk never mutated any declared helper target, so this test proved nothing - the kill has to land while the defect is live"
  exit 1
fi
kill -"$SIG" "$pid" 2>/dev/null
# THE CHILDREN MAY OUTLIVE THE PARENT: wait for the walk to settle before the verdict, or the check passes on a tree
# that is about to be written to.
for _ in $(seq 1 300); do
  sleep 0.1
  [ -z "$(git -C "$repo" status --porcelain -uno)" ] && break
done
wait "$pid" 2>/dev/null
after=$(git -C "$repo" status --porcelain -uno)
now_sum=$(sha256sum "$repo/$subject" | cut -d' ' -f1)
ok=0; { [ -z "$after" ] && [ "$now_sum" = "$head_sum" ]; } && ok=1
if [ "$(sab "$ok")" = 1 ]; then
  say PASS "killed mid-walk with SIG$SIG; the worktree is byte-identical to HEAD"
  exit 0
fi
# THE VERDICT IS A CONJUNCTION, SO THE FAILURE HAS TO SAY WHICH HALF FAILED. It read "the worktree was left changed"
# for all three ways this can go wrong, and two of them do not leave the status changed: bytes that differ from HEAD
# while `git status --porcelain -uno` prints nothing (a restore that wrote the wrong content, or a mode-only difference
# git reports elsewhere), and the SABOTAGE case, where nothing is wrong at all and the switch asked for this verdict.
# A FAIL that accuses the tree of a change the next line shows as empty is the shape that teaches a reader to skip the
# column. Each branch now prints only what it measured.
if [ -n "$after" ]; then
  say FAIL "killed mid-walk with SIG$SIG and the worktree was left changed:"
  printf '%s\n' "$after" | sed 's/^/       /'
  printf '       %s is %s, HEAD has %s\n' "$subject" "${now_sum:0:16}" "${head_sum:0:16}"
elif [ "$now_sum" != "$head_sum" ]; then
  say FAIL "killed mid-walk with SIG$SIG; git reports no change but $subject is not HEAD's bytes"
  printf '       %s is %s, HEAD has %s\n' "$subject" "${now_sum:0:16}" "${head_sum:0:16}"
else
  say FAIL "killed mid-walk with SIG$SIG and the worktree is byte-identical to HEAD; this verdict came from SABOTAGE=1"
fi
# The status read is `-uno`, so it never saw an untracked file: a copy the walk left behind is not what this asserts,
# and mutation_harness.py's clean_leftovers() is what removes those at the next entry.
git -C "$repo" checkout -- . 2>/dev/null && say NOTE "restored the worktree so this test can be re-run"
exit 1
