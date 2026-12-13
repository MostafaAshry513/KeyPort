#!/usr/bin/env bash
# Push one commit, by sha, to one branch - after checking it is the commit you meant.
# Usage: push_sha.sh <remote-url-with-token> <branch> <sha>
#
# WHY. A guard that refuses a commit is not a guard if the push on the next line runs anyway: at 18:10 the pre-commit
# check refused (worktree on the violation branch) and `git push HEAD:refs/heads/qa-ime-instr-clean` on the following
# line moved the clean ref onto the violation tip. Chaining is not enough either - a chain that is later edited, or a
# HEAD that moves between the check and the push, does the same thing. So the sha the guard printed is the sha that
# gets pushed, and nothing else can be.
set -u
url=$1; branch=$2; sha=$3
head=$(git rev-parse HEAD)
[ "$sha" = "$head" ] || { echo "push_sha: REFUSED - $sha is not HEAD ($head)" >&2; exit 1; }
git cat-file -e "$sha^{commit}" || { echo "push_sha: REFUSED - $sha is not a commit here" >&2; exit 1; }
[ -z "$(git status --porcelain)" ] || { echo "push_sha: REFUSED - working tree is dirty; commit or stash first" >&2; exit 1; }
echo "push_sha: pushing $sha -> refs/heads/$branch (HEAD is $head)"
# A PUSH THAT REPORTS "remote: Repository not found." HERE IS NOT EVIDENCE ABOUT AUTHORITY, AND IT IS NOT FIXED BY THE
# HTTP VERSION. On 2026-12-14 this host failed eight pushes across twenty minutes with that message, and while it was
# happening the API answered 200 for the repository with permissions admin/push/pull and x-oauth-scopes "repo", curl to
# the receive-pack endpoint with basic auth answered 200, and an anonymous request answered 401 "No anonymous write
# access." - so the repository existed and this account could write to it. The same push then succeeded on the default
# path, failed again on -c http.version=HTTP/1.1, and succeeded again on it: the fault comes and goes in bursts and the
# HTTP version is not the variable. What the evidence does not support is reading that message as a permission problem,
# which is why it is written down here rather than only in a report.
#
# SO THE PUSH IS RETRIED, AND THE RETRY IS SAFE: the sha guard above has already run, and pushing the same commit to the
# same ref twice is idempotent - the second attempt either lands it or the same refusal comes back and this exits 1.
attempt=1
while :; do
  git push "$url" "$sha:refs/heads/$branch" && break
  if [ "$attempt" -ge 12 ]; then echo "push_sha: push failed on all $attempt attempt(s)" >&2; exit 1; fi
  attempt=$((attempt+1))
  echo "push_sha: attempt $attempt, after a failed one - the message above is this host's network and not the guard" >&2
  sleep 5
done
