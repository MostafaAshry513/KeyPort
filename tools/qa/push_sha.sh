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
# HTTP/1.1, AND THE ERROR THAT MADE IT NECESSARY IS NOT ABOUT AUTHORITY. On 2026-12-14 four pushes in a row through this
# script failed with "remote: Repository not found." while the same push with -c http.version=HTTP/1.1 succeeded on its
# first attempt, and nothing about the token or the repository had changed between them: the API answered 200 for the repo
# with permissions admin/push/pull and x-oauth-scopes "repo", curl to the receive-pack endpoint with basic auth answered
# 200, and an anonymous request answered 401 "No anonymous write access." - so the repository was there and this account
# could write to it. Git over HTTP/2 reuses one multiplexed connection; forcing HTTP/1.1 makes each request its own
# connection, and that is what cleared it. Keep this flag, and keep the sentence: a push that reports "not found" here is
# not evidence of a permission problem.
git -c http.version=HTTP/1.1 push "$url" "$sha:refs/heads/$branch" || { echo "push_sha: push failed" >&2; exit 1; }
