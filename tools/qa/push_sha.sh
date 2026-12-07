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
git push "$url" "$sha:refs/heads/$branch" || { echo "push_sha: push failed" >&2; exit 1; }
