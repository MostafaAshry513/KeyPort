#!/usr/bin/env bash
# Push through the derived-table check, so a stale table cannot leave this clone.
#
# WHY THIS AND NOT ONLY THE HOOKS. This sandbox runs every git command with `-c core.hooksPath=/dev/null` on the command
# line, so a hook installed in .githooks does not run here - proven by `git config --show-origin --get-all core.hooksPath`
# reading "command line: /dev/null" above the repo's own value. The hooks are still in the tree for a clone that runs them;
# this wrapper is what makes the rule structural for the clone that does not, because it is the only way a push leaves.
#
# USAGE
#   tools/qa/push.sh <remote-url> [branch]      refuses when a derived table is stale, then pushes
#
# The remote URL carries a token when it is used with one; the output masks any x-access-token credential before printing.
set -uo pipefail
cd "$(dirname "$0")/../.." || exit 2

# THE IDENTITY LIVES IN ONE PLACE AND THIS IS WHERE IT IS SET. tools/qa/lib/identity.inc.sh names him once; this block makes
# the clone commit as him (so a commit cannot inherit whatever the sandbox has) and exports the same four fields, and
# commit_identity_check.py reads the same file - so the push and the check cannot disagree about who he is. The rule has
# been recorded since 2026-11-29 and nothing enforced it until 2026-12-20, when an audit found 130 of 2426 commits on
# main authored or committed by integrator@local, fix-owner@keyport.invalid, agent@instinct.com, mostafa@keyport.local,
# "QA harness" and four by "MustafaAshry513", the misspelling.
# shellcheck source=/dev/null
. tools/qa/lib/identity.inc.sh
git config user.name "$IDENTITY_NAME"
git config user.email "$IDENTITY_EMAIL"
export GIT_AUTHOR_NAME="$IDENTITY_NAME" GIT_AUTHOR_EMAIL="$IDENTITY_EMAIL"
export GIT_COMMITTER_NAME="$IDENTITY_NAME" GIT_COMMITTER_EMAIL="$IDENTITY_EMAIL"
# AND THE RANGE IS JUDGED BEFORE ANYTHING LEAVES. A commit already on the remote is history's problem, not this push's;
# what this push carries is what has to be his.
if [ -n "${KP_SKIP_IDENTITY:-}" ]; then
  echo "push: identity check SKIPPED by KP_SKIP_IDENTITY - a push that carries someone else's identity will not be caught" >&2
else
  python3 tools/qa/commit_identity_check.py || { echo "push: REFUSED - a commit in this range is not authored and committed as him; nothing was pushed. Re-author it (trees and messages unchanged) and push again." >&2; exit 1; }
fi

# AND THE COMMITS THIS PUSH WOULD ACTUALLY SEND ARE JUDGED, NOT JUST HEAD'S RANGE. The range above is origin/main..HEAD,
# which is the wrong population twice: a push of another ref sends commits that range never saw, and a clone whose
# origin/main is stale judges a range that is not what leaves. On 2026-12-20 a `git am` kept a patch author, an amend kept
# it too, commit_identity_check refused - and the push ran anyway because the caller had chained the commands. A check in
# the caller's command chain is a habit, not a gate; this is the gate, and it names the commits it is about.
PUSH_REF="${2:-HEAD}"
SENDING=$(git rev-list "$PUSH_REF" --not --remotes 2>/dev/null)
if [ -n "$SENDING" ]; then
  # shellcheck disable=SC2086
  python3 tools/qa/commit_identity_check.py --commits $SENDING || { echo "push: REFUSED - $PUSH_REF would send commit(s) that are not authored and committed as him; nothing was pushed." >&2; exit 1; }
fi

# AND THE HOOK IS INSTALLED BY THE PATH THAT PREPARES THE CLONE, NOT BY SOMEONE REMEMBERING. wf_lint redded the commit that
# added install_hooks.sh because no workflow called it, no matrix entry named it and no reachable script ran it - which is
# the same defect one level up: the enforcement existed and nothing ran it. This is the call that makes it reachable, and
# it is here rather than in the gate because a clone needs its hook before its first push, not after its first gate.
bash tools/qa/install_hooks.sh || { echo "push: REFUSED - the pre-push hook could not be installed; nothing was pushed" >&2; exit 1; }
[ "$#" -ge 1 ] || { echo "usage: tools/qa/push.sh <remote-url> [branch]" >&2; exit 2; }
# THE BRANCH THAT LEAVES IS THE ONE NAMED, NOT THE ONE CHECKED OUT. On 2026-12-20 a scratch branch was checked out in this
# worktree while the harness ref was the one named, so a tree nobody had run the rows against was what the remote got, and
# the gate dispatched on it spent six minutes going red before anyone saw why. `git push "$@"` below pushes $2, so the two
# names are compared here, before the offline pass is spent, and a mismatch is refused with both of them printed.
if [ "$#" -ge 2 ]; then
  head_ref=$(git rev-parse --abbrev-ref HEAD 2>/dev/null)
  if [ "$head_ref" != "$2" ]; then
    echo "push: REFUSED - the checked-out branch is '$head_ref' and the ref this push names is '$2'; nothing was pushed. This script pushes the named ref, so the two have to be the same branch." >&2
    exit 1
  fi
fi
# A LANDING BRANCH IS NAMED gate/*, BECAUSE THAT IS WHAT build.yml TRIGGERS ON. On 2026-12-29 two pushes went to
# branches called 'c20' and 'dedupe' and NEITHER STARTED A RUN: a branch with no run looks exactly like a branch whose
# run has not finished, and both look like a branch that is fine. The same commit re-pushed as gate/c20 started a run
# in seconds. refs/heads/main is not a landing branch and is exempt; everything else has to say gate/.
if [ "$#" -ge 2 ] && [ "$2" != "main" ]; then
  case "$2" in
    gate/*) ;;
    *) echo "push: REFUSED - a landing branch must be named gate/<something>, and '$2' triggers no workflow: the push would land nothing and look exactly like a push whose run had not finished. Rename the branch (a branch never pushed keeps its name) and push again." >&2
       exit 1 ;;
  esac
fi
# THE OFFLINE SET FIRST, BECAUSE THREE GATES ON 2026-12-14 WERE DISPATCHED ON TREES THAT FAILED A CHECK RUNNING LOCALLY IN
# UNDER A SECOND. THE SET IS DERIVED, NOT LISTED. This used to call preflight.sh, a hand-written list of ten checks; it
# missed table_selftest.sh, and it carried a label called "row-precondition" that ran the ledger generator's self-test
# while row_precondition_selftest.sh - the file that redded gate #78 that morning - was in no list at all, so a reader
# checking the list saw the name and concluded it was covered. prepush.py imports host_all and runs ITS registry, the one
# the host job itself runs, and refuses if the set it is about to run is smaller than that registry, so a check added to
# the gate is here the moment it is added. The 66 checks the old list did not cover take 59 seconds together, measured
# at 8f09dbdf.
# THE WALL CAN KILL THIS SCRIPT ITSELF, so it says the same thing the pass would: an unfinished pass is not a verdict.
trap 'echo "push: INCOMPLETE - the offline pass was stopped before it finished, so it has no verdict on this tree. Nothing was pushed and nothing failed: run the push again and the pass resumes where it stopped." >&2; exit 3' TERM INT
# THE INSTRUMENT'S OWN MUTATION IS NOT A CHANGE ANYBODY WROTE. 017ca5f0 committed lib/ready.inc.sh with the harness's
# -ne -> -eq flip in it because `git add -A` swept a killed pass's mutation into the commit; ready.inc.sh is sourced by every
# member, so a gate on that tree would have measured an inverted readiness predicate. The prepush refusal catches a mutation
# sitting uncommitted in the tree and caught nothing here, because it was already committed. This checks the shape instead:
# a declared helper target whose worktree copy, or whose net change over the range being pushed, is exactly one flipped
# comparison operator.

# THREE OUTCOMES, BECAUSE A REFUSAL THAT MEANS TWO THINGS MEANS NOTHING. RED is a verdict about the tree; INCOMPLETE is
# the pass running out of wall with nothing failed, and the next push resumes it. They used to share an exit code, so
# "push refused" could not be told apart from "the tree is bad".
# A LIB EDIT UN-CERTIFIES EVERY GATE ENTRY THAT SOURCES IT, AND THE COMMIT HAS TO SAY HOW MANY. bedd45d1 touched
# lib/row_cells.inc.sh and run 49360027994 found fourteen entries stale 22 minutes in. The range is what this push adds to
# the remote branch ($2), taken from the remote's own answer; a branch the remote does not have yet is checked against main.
if [ "$#" -ge 2 ]; then
  base=$(git ls-remote "$1" "refs/heads/$2" 2>/dev/null | cut -f1)
  if [ -n "$base" ] && git cat-file -e "$base^{commit}" 2>/dev/null; then rng="$base..HEAD"; else rng="origin/main..HEAD"; fi
else
  rng="origin/main..HEAD"
fi
# THE RANGE IS PASSED ON, NOT REPEATED. A commit that edits a gate member's own script moves that entry, and the entry can
# only be refreshed by a run on the new bytes - so the offline field check reports an ANNOUNCED move as STALE (named and
# counted) instead of refusing the push, and the count it must match is derived by the same reader that just ran above.
# The gate's own host-checks job runs that check with no range, so there an unannounced move is still a hard red, and
# gate-entry-post remains the enforcer that refuses to certify a stale entry.
if ! python3 tools/qa/lib_entries_check.py --range "$rng"; then
  echo "push: REFUSED - a commit in $rng edits a lib file or a gate member's script and does not state how many gate entries it moves (above); nothing was pushed." >&2
  exit 1
fi
# THE MUTATION GUARD JUDGES WHAT THIS PUSH ADDS, NOT THE BRANCH'S WHOLE HISTORY. It used to run with no range, which meant
# origin/main..HEAD - and once the rule widened to "any one-line lib change must be named", a legitimate one-line fix from
# 12 December (1f8aebd4, about kp-237's cold-start wait) refused every push of the branch. The range the entry rule below
# already computes is the right one: a commit that predates the rule is not judged by it, and the check derives that
# boundary itself so a sweep over a whole branch stays meaningful.
if ! python3 tools/qa/committed_mutation_check.py --range "$rng"; then
  echo "push: RED - this tree carries the mutation harness's own edit to a helper, or a shared helper moved without being named, in $rng (named above); nothing was pushed." >&2
  exit 1
fi
export KP_PUSHED_RANGE="$rng"
python3 tools/qa/prepush.py --summary
rc=$?
case "$rc" in
  0) : ;;
  1) echo "push: RED - a subject above failed, which is a verdict about this tree; nothing was pushed. A gate would find it at the cost of a dispatch." >&2
     exit 1 ;;
  3) echo "push: INCOMPLETE - the offline pass did not finish, so it has no verdict on this tree. Nothing was pushed and nothing failed: run the push again and the pass resumes where it stopped." >&2
     exit 3 ;;
  *) echo "push: REFUSED - prepush exited $rc, which is neither a pass, a red, nor an unfinished pass; nothing was pushed." >&2
     exit 1 ;;
esac
if ! bash tools/qa/derived_tables.sh --check; then
  echo "push: REFUSED - a derived table is stale; nothing was pushed. Regenerate with tools/qa/derived_tables.sh --stage" >&2
  exit 1
fi
# MAIN ONLY TAKES A TREE THAT HAS A GREEN BUILD, AND IT IS CHECKED HERE RATHER THAN REMEMBERED. On 2026-12-20 two commits
# went onto main whose Kotlin did not compile - both authors had said "NOT COMPILED, no SDK" on their bundles, and nobody
# treated it as a blocker, because the offline pass cannot compile an Android app and never says so. A broken tree may sit
# on a feature branch; that is what a branch is for. It may not sit on main.
# THE ORDER IS BRANCH, BUILD, MAIN: the branch push is what triggers the build, so this reads the build the branch push
# already started rather than starting one.
if [ "${2:-}" = "main" ]; then
  sha=$(git rev-parse HEAD)
  state=$(python3 - "$sha" <<'PYMAIN'
import json, subprocess, sys
sha = sys.argv[1]
try:
    out = subprocess.run(['gh', 'run', 'list', '--workflow', 'build.yml', '--limit', '30', '--json',
                          'headSha,status,conclusion'], capture_output=True, text=True, timeout=60)
    runs = json.loads(out.stdout or '[]')
except Exception as e:                                    # noqa: BLE001 - any failure is "unknown", never "green"
    print('UNKNOWN no build could be read (%s)' % e)
    raise SystemExit(0)
mine = [r for r in runs if r.get('headSha') == sha]
if not mine:
    print('NONE no build has been started for %s' % sha[:12])
elif any(r.get('status') == 'completed' and r.get('conclusion') == 'success' for r in mine):
    print('GREEN')
else:
    r = mine[0]
    print('%s %s' % (r.get('status'), r.get('conclusion') or 'no conclusion yet'))
PYMAIN
)
  case "$state" in
    GREEN) echo "push: main takes $sha - its build is green" ;;
    *) echo "push: REFUSED - refs/heads/main only takes a sha whose build is green, and $sha reads '$state'. Push the branch, let its build finish, then push main. A broken tree may sit on a branch; it may not sit on main." >&2
       exit 1 ;;
  esac
fi
git push "$@" 2>&1 | sed -E 's#x-access-token:[^@]*@#x-access-token:***@#g'
st=${PIPESTATUS[0]}
[ "$st" = 0 ] || { echo "push: git push exited $st" >&2; exit "$st"; }
echo "push: landed"
# THE BRANCH PUSH STARTS THE BUILD ITS OWN MAIN PUSH WILL REQUIRE, AND IT DOES IT HERE RATHER THAN IN A LIST SOMEWHERE.
# build.yml fires on pushes to main and master, on pull requests, and on dispatch - NOT on the landing branch. So "branch,
# build, main" had a hole in the middle that whoever remembered filled by hand, and the guard below it fails closed on a sha
# with no build, which means a forgotten dispatch reads as "main cannot be pushed" rather than as the missing step it is.
# Found by using the guard within a minute of writing it, which is the only way a guard like that gets tested.
if [ "${2:-}" != "main" ]; then
  if gh workflow run build.yml --ref "$2" >/dev/null 2>&1; then
    echo "push: started a build of $2 at $(git rev-parse --short HEAD) - wait for it green before pushing main"
  else
    echo "push: WARNING - the branch landed but its build could not be dispatched (gh workflow run build.yml --ref $2)." >&2
    echo "push: refs/heads/main cannot take this sha until a build of it is green; dispatch it by hand and re-run with main." >&2
  fi
fi
