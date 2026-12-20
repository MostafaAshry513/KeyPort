#!/usr/bin/env bash
# Judge the range this push carries, as git itself sees it, before it leaves.
#
# WHY A HOOK AND NOT ONLY push.sh. push.sh judged the range and then a raw `git push` left with a commit it had refused -
# the check existed and the path around it did not. A rule that lives in a script you have to remember to use is the same
# defect as the written rule with no enforcement at all. Git calls this hook on every push, whoever is pushing and whether
# they remembered anything, so the range that leaves is the range that was judged. --no-verify still skips it, and that is
# a deliberate act rather than a habit.
#
# WHAT IT READS. git hands the hook one line per ref: <local ref> <local sha> <remote ref> <remote sha>. A remote sha of
# all zeros is a ref that does not exist yet, so the range is everything reachable from the local sha that no remote
# already has. Anything else is remote_sha..local_sha, which is exactly what the push adds.
set -uo pipefail
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo .)" || exit 0
ZERO=0000000000000000000000000000000000000000
status=0
while read -r local_ref local_sha remote_ref remote_sha; do
  [ -z "${local_sha:-}" ] && continue
  case "$local_sha" in *[!0]*) ;; *) continue ;; esac   # a deletion carries no commits
  if [ "$remote_sha" = "$ZERO" ]; then
    shas=$(git rev-list "$local_sha" --not --remotes 2>/dev/null)
    [ -z "$shas" ] && continue
    # shellcheck disable=SC2086
    python3 tools/qa/commit_identity_check.py --commits $shas || status=1
  else
    python3 tools/qa/commit_identity_check.py --range "$remote_sha..$local_sha" || status=1
  fi
done
if [ "$status" -ne 0 ]; then
  echo "pre-push: REFUSED - a commit in this push is not authored and committed as him. Nothing left. Re-author it" >&2
  echo "pre-push: (trees and messages unchanged) for the WHOLE range, not just the sha you noticed, then push again." >&2
fi
exit "$status"
